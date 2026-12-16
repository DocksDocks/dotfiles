# One-line Windows installer for the DocksDocks dotfiles. Each release publishes
# this file as its install.ps1 asset:
#
#   irm https://github.com/DocksDocks/dotfiles/releases/latest/download/install.ps1 | iex
#
# To pass arguments (such as -DryRun), save or wrap with a scriptblock:
#
#   & ([scriptblock]::Create((irm https://github.com/DocksDocks/dotfiles/releases/latest/download/install.ps1))) -DryRun
#
# This file is a template. The release workflow puts the release tag and the
# SHA-256 of the release archive in place of the two placeholders below. It
# verifies the SHA-256 before unpacking anything, and never installs a branch.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$BootName = 'dotfiles-install'
$BootRepoUrl = 'https://github.com/DocksDocks/dotfiles'

function Write-BootSay {
  param([string]$Message)
  [Console]::Error.WriteLine("${BootName}: $Message")
}

function Stop-Boot {
  param([string]$Message)
  [Console]::Error.WriteLine("${BootName}: error: $Message")
  exit 1
}

function Test-BootRelease {
  param([string]$Tag, [string]$Sha)

  if ("$Tag$Sha" -like '*@*') {
    Stop-Boot "this is the template release/bootstrap.ps1, not a release asset; use the install.ps1 asset of a release: $BootRepoUrl/releases"
  }
  if ($Tag -cnotmatch '^v[0-9][A-Za-z0-9._-]*$') {
    Stop-Boot "the release tag is not valid: '$Tag'"
  }
  if ($Sha -cnotmatch '^[0-9a-f]{64}$') {
    Stop-Boot "the SHA-256 in this script is not valid: '$Sha'"
  }
}

function Get-BootHome {
  $raw = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } elseif ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
  if ([string]::IsNullOrWhiteSpace($raw)) {
    Stop-Boot 'USERPROFILE or HOME must be set'
  }
  $resolved = $raw.TrimEnd('\', '/')
  if (-not (Test-Path -LiteralPath $resolved -PathType Container)) {
    Stop-Boot "home directory does not exist: $resolved"
  }
  return $resolved
}

function Get-BootReleaseBaseUrl {
  param([string]$Tag)
  $url = $env:DOTFILES_RELEASE_URL
  if ([string]::IsNullOrWhiteSpace($url)) {
    return "$BootRepoUrl/releases/download/$Tag/"
  }
  if ($url -cnotmatch '^(https://.+|file:///.+)') {
    Stop-Boot "DOTFILES_RELEASE_URL must start with https:// or file:///; found '$url'"
  }
  return ($url.TrimEnd('/') + '/')
}

function Get-BootSha256 {
  param([string]$Path)
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Invoke-BootDownload {
  param([string]$Url, [string]$OutFile)

  if ($Url -like 'file:///*') {
    $localPath = ([Uri]$Url).LocalPath
    if (-not (Test-Path -LiteralPath $localPath -PathType Leaf)) {
      throw "file not found: $localPath"
    }
    Copy-Item -LiteralPath $localPath -Destination $OutFile -Force
    return
  }
  if ($Url -cnotlike 'https://*') {
    throw "refusing non-HTTPS URL: $Url"
  }
  if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  }
  Invoke-WebRequest -Uri $Url -OutFile $OutFile -TimeoutSec 300 -UseBasicParsing
}

function Invoke-BootMain {
  param([string[]]$ForwardArgs)

  $tag = '@DOTFILES_TAG@'
  $sha = '@DOTFILES_SHA256@'

  Test-BootRelease -Tag $tag -Sha $sha
  $bootHome = Get-BootHome
  $tarExe = ''
  if ($env:SystemRoot) {
    $sysTar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (Test-Path -LiteralPath $sysTar -PathType Leaf) {
      $tarExe = $sysTar
    }
  }
  if ([string]::IsNullOrEmpty($tarExe)) {
    $tarCmd = Get-Command tar.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $tarCmd) {
      $tarCmd = Get-Command tar -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    if ($null -ne $tarCmd) {
      $tarExe = $tarCmd.Source
    }
  }
  if ([string]::IsNullOrEmpty($tarExe)) {
    Stop-Boot 'tar is required to unpack the release archive'
  }

  $baseUrl = Get-BootReleaseBaseUrl -Tag $tag
  if ($env:DOTFILES_RELEASE_URL) {
    Write-BootSay "DOTFILES_RELEASE_URL is set; the release comes from $baseUrl"
  }

  $name = "dotfiles-$tag"
  $dir = Join-Path $bootHome '.cache\dotfiles-install\release'
  $archive = Join-Path $dir "$name.tar.gz"
  if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
  }

  $archiveUrl = "$baseUrl$name.tar.gz"
  if ((Test-Path -LiteralPath $archive -PathType Leaf) -and ((Get-BootSha256 -Path $archive) -ceq $sha)) {
    Write-BootSay "Release ${tag}: using verified cached archive ($sha)"
  } else {
    Write-BootSay "Release ${tag}: download $archiveUrl"
    try {
      Invoke-BootDownload -Url $archiveUrl -OutFile $archive
    } catch {
      Stop-Boot "the download failed: $archiveUrl"
    }

    $actual = Get-BootSha256 -Path $archive
    if ($actual -cne $sha) {
      Stop-Boot "integrity check failed: the SHA-256 of $archive is $actual, but release $tag needs $sha. The file is damaged or changed. Nothing was unpacked."
    }
    Write-BootSay "SHA-256 is correct: $sha"
  }

  $previousPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $tarExe -xzf $archive -C $dir
    $tarExit = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousPref
  }
  if ($tarExit -ne 0) {
    Stop-Boot "failed to unpack $archive (exit code $tarExit)"
  }

  $installer = Join-Path $dir "$name\install.ps1"
  if (-not (Test-Path -LiteralPath $installer -PathType Leaf)) {
    Stop-Boot "the archive has no $name\install.ps1"
  }
  Write-BootSay "Unpacked to $(Join-Path $dir $name)"

  & $installer @ForwardArgs
  if (Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue) {
    if ($null -ne $global:LASTEXITCODE -and $global:LASTEXITCODE -ne 0) {
      exit $global:LASTEXITCODE
    }
  }
}

& {
  param([string[]]$Forward)
  Invoke-BootMain -ForwardArgs $Forward
} ([string[]]@($args))
