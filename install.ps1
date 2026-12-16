# Install packages, raw agent configs, PowerShell profile, and Git hooks for
# the DocksDocks dotfiles on Windows 10/11 (PowerShell 5.1+ and PowerShell 7+).
# Run with -Help for usage.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$RepoRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$RC_UNSUPPORTED = 3
$RC_SYNCED = 4

# Declarative package registry matching lib/registry.sh order and IDs.
# Groups: core, agents, desktop.
$Registry = @(
  @{ Id = 'git';            Label = 'Git';                        Group = 'core';    Method = 'winget'; Args = @('Git.Git');                Bin = 'git';      Link = 'https://git-scm.com/downloads';               Paths = @() }
  @{ Id = 'gh';             Label = 'GitHub CLI';                 Group = 'core';    Method = 'winget'; Args = @('GitHub.cli');             Bin = 'gh';       Link = 'https://cli.github.com/';                   Paths = @() }
  @{ Id = 'btop';           Label = 'btop';                       Group = 'core';    Method = 'winget'; Args = @('aristocratos.btop4win');  Bin = 'btop4win'; Link = 'https://github.com/aristocratos/btop4win';    Paths = @() }
  @{ Id = 'php';            Label = 'PHP';                        Group = 'core';    Method = 'n/a';    Args = @();                       Bin = '';         Link = '-';                                         Paths = @() }
  @{ Id = 'composer';       Label = 'Composer';                   Group = 'core';    Method = 'n/a';    Args = @();                       Bin = '';         Link = '-';                                         Paths = @() }
  @{ Id = 'uv';             Label = 'uv';                         Group = 'core';    Method = 'tool';   Args = @('uv');                   Bin = '';         Link = 'https://docs.astral.sh/uv/getting-started/installation/'; Paths = @() }
  @{ Id = 'python';         Label = 'Python (latest stable, uv)'; Group = 'core';    Method = 'tool';   Args = @('python');               Bin = '';         Link = 'https://www.python.org/downloads/';         Paths = @() }
  @{ Id = 'node';           Label = 'Node.js LTS (mise)';         Group = 'core';    Method = 'tool';   Args = @('node');                 Bin = '';         Link = 'https://mise.jdx.dev/installing-mise.html'; Paths = @() }
  @{ Id = 'bun';            Label = 'Bun';                        Group = 'core';    Method = 'tool';   Args = @('bun');                  Bin = '';         Link = 'https://bun.com/docs/installation';         Paths = @() }
  @{ Id = 'pnpm';           Label = 'pnpm';                       Group = 'core';    Method = 'tool';   Args = @('pnpm');                 Bin = '';         Link = 'https://pnpm.io/installation';              Paths = @() }
  @{ Id = 'pnpm-store';     Label = 'pnpm global virtual store';  Group = 'core';    Method = 'tool';   Args = @('pnpm_store');           Bin = '';         Link = 'https://pnpm.io/settings/node-modules';     Paths = @() }
  @{ Id = 'omp';            Label = 'omp';                        Group = 'agents';  Method = 'tool';   Args = @('omp');                  Bin = '';         Link = 'https://omp.sh/';                           Paths = @() }
  @{ Id = 'docks-kit';      Label = 'docks-kit';                  Group = 'agents';  Method = 'tool';   Args = @('docks_kit');            Bin = '';         Link = 'https://github.com/DocksDocks/docks-kit';   Paths = @() }
  @{ Id = 'docks-kit-sync'; Label = 'docks-kit sync';             Group = 'agents';  Method = 'tool';   Args = @('docks_kit_sync');       Bin = '';         Link = 'https://github.com/DocksDocks/docks-kit';   Paths = @() }
  @{ Id = 'claude';         Label = 'Claude Code';                Group = 'agents';  Method = 'tool';   Args = @('claude');               Bin = '';         Link = 'https://code.claude.com/docs/en/setup';     Paths = @() }
  @{ Id = 'codex';          Label = 'Codex CLI';                  Group = 'agents';  Method = 'tool';   Args = @('codex');                Bin = '';         Link = 'https://developers.openai.com/codex/cli';   Paths = @() }
  @{ Id = 'agy';            Label = 'Antigravity CLI';            Group = 'agents';  Method = 'tool';   Args = @('agy');                  Bin = '';         Link = 'https://antigravity.google/docs/getting-started'; Paths = @() }
  @{ Id = 'docker';         Label = 'Docker Desktop';             Group = 'core';    Method = 'winget'; Args = @('Docker.DockerDesktop');   Bin = 'docker';   Link = 'https://docs.docker.com/get-started/get-docker/'; Paths = @('ProgramFiles\Docker\Docker\resources\bin\docker.exe') }
  @{ Id = 'docker-rootless'; Label = 'Docker rootless mode';      Group = 'core';    Method = 'n/a';    Args = @();                       Bin = '';         Link = '-';                                         Paths = @() }
  @{ Id = 'tailscale';      Label = 'Tailscale';                  Group = 'core';    Method = 'winget'; Args = @('Tailscale.Tailscale');    Bin = 'tailscale'; Link = 'https://tailscale.com/download';           Paths = @('ProgramFiles\Tailscale\tailscale.exe', 'ProgramFilesX86\Tailscale\tailscale.exe') }
  @{ Id = 'chrome';         Label = 'Google Chrome';              Group = 'desktop'; Method = 'winget'; Args = @('Google.Chrome');          Bin = 'chrome';   Link = 'https://www.google.com/chrome/';            Paths = @('ProgramFiles\Google\Chrome\Application\chrome.exe', 'ProgramFilesX86\Google\Chrome\Application\chrome.exe', 'LocalAppData\Google\Chrome\Application\chrome.exe') }
  @{ Id = 'github-desktop'; Label = 'GitHub Desktop';             Group = 'desktop'; Method = 'winget'; Args = @('GitHub.GitHubDesktop');   Bin = '';         Link = 'https://desktop.github.com/download/';      Paths = @('LocalAppData\GitHubDesktop\GitHubDesktop.exe') }
)

$AgentConfigPairs = @(
  @{ Id = 'claude'; SrcRel = 'agents\claude\settings.json';           DestRel = '.claude\settings.json';               Mode = 'replace' }
  @{ Id = 'codex';  SrcRel = 'agents\codex\config.toml';              DestRel = '.codex\config.toml';                  Mode = 'replace' }
  @{ Id = 'agy';    SrcRel = 'agents\agy\settings.json';              DestRel = '.gemini\antigravity-cli\settings.json'; Mode = 'merge-json' }
)

$TernDownloadUrl = 'https://build.stencil.so/tern'
$TernWaitlistUrl = 'https://stencil.so/tern'

$DryRun = $false
$ShowHelp = $false
$Command = ''
$PackageIds = New-Object 'System.Collections.Generic.List[string]'
$PlannedIds = New-Object 'System.Collections.Generic.HashSet[string]'
$Results = New-Object 'System.Collections.Generic.List[hashtable]'

$UserHome = ''
$UserLocalAppData = ''
$CacheDir = ''
$RunTimestamp = (Get-Date -Format 'yyyyMMdd-HHmmss')
$PlatformArch = ''
$PlatformVersion = ''

$QuietLineOpen = $false
$QuietLineLen = 0
$QuietLineWidth = 100
$PendingStep = ''
$WingetWarned = $false

# Output & core helpers -------------------------------------------------------

function Test-ColorEnabled {
  if ($env:NO_COLOR -or ($env:TERM -eq 'dumb')) { return $false }
  try { return -not [Console]::IsOutputRedirected } catch { return $false }
}

$UseColor = Test-ColorEnabled

function Flush-Output {
  if ($script:QuietLineOpen) {
    Write-Host ''
    $script:QuietLineOpen = $false
    $script:QuietLineLen = 0
  }
  if (-not [string]::IsNullOrEmpty($script:PendingStep)) {
    $hdr = $script:PendingStep
    $script:PendingStep = ''
    Write-StepHeader $hdr
  }
}

function Write-Paint {
  param([string]$Code, [string]$Text)
  if ($script:UseColor) {
    $esc = [char]27
    Write-Host -NoNewline "$esc[${Code}m$Text$esc[0m"
  } else {
    Write-Host -NoNewline $Text
  }
}

function Get-StatusColor {
  param([string]$Status)
  switch ($Status) {
    'installed'   { return '32' }
    'planned'     { return '36' }
    'unsupported' { return '33' }
    'failed'      { return '31' }
    default       { return '2' }
  }
}

function Write-StepHeader {
  param([string]$Text)
  Flush-Output
  Write-Paint '1' "==> $Text"
  Write-Host ''
}

function Set-DeferredStep {
  param([string]$Text)
  $script:PendingStep = $Text
}

function Clear-DeferredStep {
  $script:PendingStep = ''
}

function Add-QuietItem {
  param([string]$Item)
  $script:PendingStep = ''
  $prefix = 'Already present:'
  if (-not $script:QuietLineOpen) {
    Write-Paint '32' '+'
    Write-Host -NoNewline ' '
    Write-Paint '2' $prefix
    $script:QuietLineOpen = $true
    $script:QuietLineLen = $prefix.Length + 2
    $sep = ' '
  } else {
    $sep = ', '
  }
  if (($script:QuietLineLen + $sep.Length + $Item.Length) -gt $script:QuietLineWidth) {
    Write-Paint '2' ','
    Write-Host ''
    $sep = '  '
    $script:QuietLineLen = 0
  }
  Write-Paint '2' "$sep$Item"
  $script:QuietLineLen += $sep.Length + $Item.Length
}

function Write-LogLine {
  param([string]$Message)
  Flush-Output
  Write-Host $Message
}

function Write-StatusLine {
  param([string]$Status, [string]$Message)
  Flush-Output
  Write-Paint (Get-StatusColor $Status) $Message
  Write-Host ''
}

function Write-WarnLine {
  param([string]$Message)
  Flush-Output
  [Console]::Error.WriteLine("warning: $Message")
}

function Stop-Installer {
  param([string]$Message)
  Flush-Output
  [Console]::Error.WriteLine("error: $Message")
  exit 1
}

function Test-CommandExists {
  param([string]$Name)
  $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  return ($null -ne $cmd)
}

function Get-CommandPath {
  param([string]$Name)
  $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($null -eq $cmd) { return $null }
  return $cmd.Source
}

function Add-SessionPathPrepend {
  param([string]$Dir)
  if ([string]::IsNullOrWhiteSpace($Dir)) { return }
  $target = $Dir.TrimEnd('\', '/')
  $parts = @()
  if (-not [string]::IsNullOrEmpty($env:PATH)) {
    foreach ($entry in ($env:PATH -split ';')) {
      if ([string]::IsNullOrWhiteSpace($entry)) { continue }
      if ($entry.TrimEnd('\', '/') -ine $target) { $parts += $entry }
    }
  }
  $env:PATH = (@($target) + $parts) -join ';'
}

function Invoke-Native {
  param([scriptblock]$Command)
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $global:LASTEXITCODE = 0
  try {
    & $Command
    if (Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue) {
      return [int]$global:LASTEXITCODE
    }
    return 0
  } finally {
    $ErrorActionPreference = $prev
  }
}

function Invoke-WithEnv {
  param([hashtable]$Vars, [scriptblock]$Script)
  $saved = @{}
  foreach ($k in $Vars.Keys) {
    $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
    [Environment]::SetEnvironmentVariable($k, $Vars[$k], 'Process')
  }
  try {
    & $Script
  } finally {
    foreach ($k in $Vars.Keys) {
      [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
    }
  }
}

function Write-DryRunLine {
  param([string]$Line)
  Flush-Output
  Write-Host "[dry-run] $Line"
}

function Format-CommandArgs {
  param([string[]]$Parts)
  $quoted = @()
  foreach ($p in $Parts) {
    if ($p -match '[\s"]') {
      $escaped = $p -replace '"', '\"'
      $quoted += "`"$escaped`""
    } else {
      $quoted += $p
    }
  }
  return ($quoted -join ' ')
}

function Invoke-StepCommand {
  param(
    [string]$Executable,
    [string[]]$Arguments = @(),
    [hashtable]$Env = @{}
  )
  if ($script:DryRun) {
    $prefix = ''
    if ($Env.Count -gt 0) {
      $pairs = @()
      foreach ($k in ($Env.Keys | Sort-Object)) {
        $pairs += "$k=$($Env[$k])"
      }
      $prefix = ($pairs -join ' ') + ' '
    }
    $cmdText = Format-CommandArgs (@($Executable) + $Arguments)
    Write-DryRunLine "$prefix$cmdText"
    return 0
  }
  Flush-Output
  $rc = Invoke-WithEnv $Env {
    Invoke-Native { & $Executable @Arguments }
  }
  return $rc
}

function Get-CachePath {
  param([string]$Name)
  return (Join-Path $script:CacheDir $Name)
}

function Get-DownloadFile {
  param([string]$Url, [string]$Dest)

  $fullDest = [System.IO.Path]::GetFullPath($Dest)
  $fullCache = [System.IO.Path]::GetFullPath($script:CacheDir) + '\'
  if (-not $fullDest.StartsWith($fullCache, [StringComparison]::OrdinalIgnoreCase)) {
    Write-WarnLine "download target must be under $($script:CacheDir): $Dest"
    return $false
  }
  if ($Url -cnotlike 'https://*') {
    Write-WarnLine "refusing non-HTTPS download URL: $Url"
    return $false
  }
  if ($script:DryRun) {
    Write-DryRunLine "Invoke-WebRequest -Uri $Url -OutFile $Dest -TimeoutSec 300"
    return $true
  }
  $parent = Split-Path -Parent $Dest
  if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
  }
  if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  }
  try {
    Invoke-WebRequest -Uri $Url -OutFile $Dest -TimeoutSec 300 -UseBasicParsing
    return $true
  } catch {
    Write-WarnLine "download failed ($Url): $_"
    return $false
  }
}

function Get-BackupPath {
  param([string]$Path)
  return "$Path.backup.$($script:RunTimestamp)"
}

function Backup-TargetFile {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) { return $true }
  $backup = Get-BackupPath $Path
  if (Test-Path -LiteralPath $backup) { return $true }
  if ($script:DryRun) {
    Write-DryRunLine "Copy-Item -LiteralPath $Path -Destination $backup"
    return $true
  }
  try {
    Copy-Item -LiteralPath $Path -Destination $backup -Force
    return $true
  } catch {
    Write-WarnLine "backup failed for ${Path}: $_"
    return $false
  }
}

function Write-Utf8NoBom {
  param([string]$Path, [string]$Content)
  $parent = Split-Path -Parent $Path
  if (-not [string]::IsNullOrEmpty($parent) -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
  }
  [System.IO.File]::WriteAllText($Path, $Content, $script:Utf8NoBom)
}

function Add-Planned {
  param([string]$Id)
  $null = $script:PlannedIds.Add($Id)
}

function Test-Planned {
  param([string]$Id)
  return $script:PlannedIds.Contains($Id)
}

function Assert-ToolCmd {
  param([string]$Cmd, [string]$DepId)
  if (Test-CommandExists $Cmd) { return $true }
  if ($script:DryRun -and (Test-Planned $DepId)) { return $true }
  Write-WarnLine "$Cmd is missing; install $DepId first"
  return $false
}

function Record-Result {
  param(
    [string]$Id,
    [string]$Label,
    [string]$Status,
    [string]$Link,
    [string]$Detail = ''
  )
  $script:Results.Add(@{
    Id     = $Id
    Label  = $Label
    Status = $Status
    Link   = $Link
    Detail = $Detail
  })
}

# Usage & argument parsing ----------------------------------------------------

function Get-RegistryRow {
  param([string]$Id)
  foreach ($row in $script:Registry) {
    if ($row.Id -ceq $Id) { return $row }
  }
  return $null
}

function Get-RegistryGroups {
  $seen = New-Object 'System.Collections.Generic.HashSet[string]'
  $groups = @()
  foreach ($row in $script:Registry) {
    foreach ($g in ($row.Group -split '\s+')) {
      if (-not [string]::IsNullOrWhiteSpace($g) -and $seen.Add($g)) {
        $groups += $g
      }
    }
  }
  return $groups
}

function Show-Usage {
  $idNames = @()
  foreach ($r in $script:Registry) { $idNames += $r.Id }
  $groupNames = @()
  foreach ($g in (Get-RegistryGroups)) { $groupNames += "@$g" }

  Write-Host @"
Usage: install.ps1 [-DryRun|-n] [all | packages [id|@group...] | configs | shell | hooks | list | status]
       install.ps1 -Help

Commands:
  all       Enable Git hooks, install packages, sync agent configs, and wire
            the PowerShell profile. This is the default.
  packages  Install all packages, or only the given ids or @group names.
  configs   Sync raw agent CLI configurations from agents\.
  shell     Wire the shared PowerShell profile into profile files.
  hooks     Enable the Git hooks of this repository (.githooks).
  list      Show the packages and install methods for Windows.
  status    Show package, config, shell, and hook status without changes.

Options:
  -n, -DryRun  Show the commands, but make no changes.
  -h, -Help    Show this help.

Environment (only with -DryRun, configs, or shell):
  DOTFILES_ARCH=amd64|arm64  Override detected Windows CPU architecture.
  DOTFILES_HOME=<path>       Override target home directory for tests.

Package groups:
  $($groupNames -join ' ')

Package ids (install order):
  $($idNames -join ' ')
"@
}

function Stop-UsageError {
  param([string]$Message)
  [Console]::Error.WriteLine("error: $Message")
  [Console]::Error.WriteLine('Run install.ps1 -Help for usage.')
  exit 2
}

function Parse-InstallerArgs {
  param([string[]]$CliArgs)
  $validCommands = @('all', 'packages', 'configs', 'shell', 'hooks', 'list', 'status')
  $groups = Get-RegistryGroups

  foreach ($arg in $CliArgs) {
    if ($arg -ceq '-n' -or $arg -ceq '-DryRun' -or $arg -ceq '--dry-run') {
      $script:DryRun = $true
      continue
    }
    if ($arg -ceq '-h' -or $arg -ceq '-Help' -or $arg -ceq '--help') {
      $script:ShowHelp = $true
      continue
    }
    if ($arg.StartsWith('-')) {
      Stop-UsageError "unknown option: $arg"
    }
    if ([string]::IsNullOrEmpty($script:Command)) {
      if ($validCommands -contains $arg) {
        $script:Command = $arg
      } else {
        Stop-UsageError "unknown command: $arg"
      }
    } elseif ($script:Command -eq 'packages') {
      if ($arg.StartsWith('@')) {
        $grp = $arg.Substring(1)
        if ([string]::IsNullOrWhiteSpace($grp) -or ($groups -notcontains $grp)) {
          Stop-UsageError "unknown package group: $arg"
        }
        foreach ($row in $script:Registry) {
          if (($row.Group -split '\s+') -contains $grp) {
            $script:PackageIds.Add($row.Id)
          }
        }
      } else {
        $row = Get-RegistryRow $arg
        if ($null -eq $row) {
          Stop-UsageError "unknown package id: $arg"
        }
        $script:PackageIds.Add($arg)
      }
    } else {
      Stop-UsageError "the $($script:Command) command takes no arguments: $arg"
    }
  }
  if ([string]::IsNullOrEmpty($script:Command)) {
    $script:Command = 'all'
  }
}

# Platform & paths ------------------------------------------------------------

function Initialize-Platform {
  $archOverride = $env:DOTFILES_ARCH
  $homeOverride = $env:DOTFILES_HOME

  if ($archOverride -or $homeOverride) {
    if (-not $script:DryRun -and ($script:Command -ne 'shell') -and ($script:Command -ne 'configs')) {
      Stop-Installer 'DOTFILES_ARCH and DOTFILES_HOME require -DryRun (or configs/shell)'
    }
    Write-WarnLine "override active: DOTFILES_ARCH='$archOverride' DOTFILES_HOME='$homeOverride'"
  }

  $rawHome = if ($homeOverride) { $homeOverride } elseif ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
  if ([string]::IsNullOrWhiteSpace($rawHome)) {
    Stop-Installer 'USERPROFILE or HOME must be set'
  }
  $script:UserHome = $rawHome.TrimEnd('\', '/')
  if (-not (Test-Path -LiteralPath $script:UserHome -PathType Container)) {
    Stop-Installer "home directory does not exist: $($script:UserHome)"
  }

  $defaultProfile = if ($env:USERPROFILE) { $env:USERPROFILE.TrimEnd('\', '/') } else { '' }
  if ($env:LOCALAPPDATA -and ($script:UserHome -ieq $defaultProfile)) {
    $script:UserLocalAppData = $env:LOCALAPPDATA.TrimEnd('\', '/')
  } else {
    $script:UserLocalAppData = Join-Path $script:UserHome 'AppData\Local'
  }
  $script:CacheDir = Join-Path $script:UserHome '.cache\dotfiles-install'

  if ($archOverride) {
    switch ($archOverride.ToLowerInvariant()) {
      'amd64' { $script:PlatformArch = 'amd64' }
      'arm64' { $script:PlatformArch = 'arm64' }
      default { Stop-Installer "DOTFILES_ARCH must be amd64 or arm64; found '$archOverride'" }
    }
    $script:PlatformVersion = 'override'
  } else {
    $rawArch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    switch ($rawArch.ToUpperInvariant()) {
      'AMD64' { $script:PlatformArch = 'amd64' }
      'ARM64' { $script:PlatformArch = 'arm64' }
      default { Stop-Installer "unsupported Windows architecture: $rawArch (use amd64 or arm64)" }
    }
    $script:PlatformVersion = [Environment]::OSVersion.Version.ToString()
  }
}

function Get-LocalBinDir {
  return (Join-Path $script:UserHome '.local\bin')
}

function Get-BunDir {
  return (Join-Path $script:UserHome '.bun')
}

function Get-PnpmHomeDir {
  return (Join-Path $script:UserLocalAppData 'pnpm')
}

function Get-MiseExe {
  return (Join-Path (Get-LocalBinDir) 'mise.exe')
}

function Get-MiseShimsDir {
  return (Join-Path $script:UserLocalAppData 'mise\shims')
}

function Resolve-KnownPath {
  param([string]$Spec)
  if ($Spec -like 'ProgramFiles\*') {
    if ($env:DOTFILES_HOME) { return '' }
    if ([string]::IsNullOrEmpty($env:ProgramFiles)) { return '' }
    return (Join-Path $env:ProgramFiles $Spec.Substring('ProgramFiles\'.Length))
  }
  if ($Spec -like 'ProgramFilesX86\*') {
    if ($env:DOTFILES_HOME) { return '' }
    $x86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)', 'Process')
    if ([string]::IsNullOrEmpty($x86)) { return '' }
    return (Join-Path $x86 $Spec.Substring('ProgramFilesX86\'.Length))
  }
  if ($Spec -like 'LocalAppData\*') {
    return (Join-Path $script:UserLocalAppData $Spec.Substring('LocalAppData\'.Length))
  }
  return $Spec
}

function Test-RowHasKnownPath {
  param([hashtable]$Row)
  foreach ($rel in $Row.Paths) {
    $p = Resolve-KnownPath $rel
    if (-not [string]::IsNullOrEmpty($p) -and (Test-Path -LiteralPath $p -PathType Leaf)) {
      return $true
    }
  }
  return $false
}

function Get-ShellExePath {
  $pwshCmd = Get-CommandPath 'pwsh.exe'
  if ($pwshCmd) { return $pwshCmd }
  $pwshPlain = Get-CommandPath 'pwsh'
  if ($pwshPlain) { return $pwshPlain }
  $winPs = Get-CommandPath 'powershell.exe'
  if ($winPs) { return $winPs }
  return 'powershell.exe'
}

# winget method ---------------------------------------------------------------

function Test-WingetPresent {
  param([string]$PkgId, [hashtable]$Row)
  if (-not [string]::IsNullOrEmpty($Row.Bin) -and (Test-CommandExists $Row.Bin)) {
    return $true
  }
  if (Test-RowHasKnownPath $Row) {
    return $true
  }
  if (-not (Test-CommandExists 'winget')) {
    return $false
  }
  $rc = Invoke-Native {
    winget list --exact --id $PkgId --accept-source-agreements 2>$null | Out-Null
  }
  return ($rc -eq 0)
}

function Install-WingetPackage {
  param([string]$PkgId)
  if (-not (Test-CommandExists 'winget')) {
    if ($script:DryRun) {
      Write-DryRunLine "winget install --exact --id $PkgId --accept-package-agreements --accept-source-agreements --silent"
      return 0
    }
    if (-not $script:WingetWarned) {
      Write-WarnLine 'winget is missing; install App Installer from the Microsoft Store or install packages by hand'
      $script:WingetWarned = $true
    }
    return 1
  }
  $rc = Invoke-StepCommand 'winget' @(
    'install', '--exact', '--id', $PkgId,
    '--accept-package-agreements', '--accept-source-agreements', '--silent'
  )
  if ($rc -eq 0) { return 0 }
  return 1
}

# Cross-OS tool installers (Windows implementations) --------------------------

function Find-UvCmd {
  $localUv = Join-Path (Get-LocalBinDir) 'uv.exe'
  if (Test-Path -LiteralPath $localUv -PathType Leaf) { return $localUv }
  return (Get-CommandPath 'uv')
}

function Test-ToolUvPresent {
  return (Test-Path -LiteralPath (Join-Path (Get-LocalBinDir) 'uv.exe') -PathType Leaf)
}

function Install-ToolUv {
  $binDir = Get-LocalBinDir
  $installer = Get-CachePath 'uv-install.ps1'
  if (-not (Get-DownloadFile 'https://astral.sh/uv/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer) @{
    UV_NO_MODIFY_PATH = '1'
    UV_INSTALL_DIR    = $binDir
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  return 0
}

function Test-ToolPythonPresent {
  $binDir = Get-LocalBinDir
  if (-not ((Test-Path -LiteralPath (Join-Path $binDir 'python3.exe')) -or
            (Test-Path -LiteralPath (Join-Path $binDir 'python.exe')))) {
    return $false
  }
  $uv = Find-UvCmd
  if (-not $uv) { return $false }
  $rc = Invoke-Native { & $uv python find --managed-python 2>$null | Out-Null }
  return ($rc -eq 0)
}

function Get-LatestStablePython {
  param([string]$UvExe)
  $script:TmpPyOut = @()
  $rc = Invoke-Native {
    $script:TmpPyOut = & $UvExe python list --only-downloads 2>$null
  }
  if ($rc -ne 0) { return $null }
  foreach ($line in @($script:TmpPyOut)) {
    if ("$line" -cmatch '^cpython-([0-9]+\.[0-9]+)\.[0-9]+-') {
      return $Matches[1]
    }
  }
  return $null
}

function Install-ToolPython {
  $binDir = Get-LocalBinDir
  if (Test-ToolUvPresent) { Add-SessionPathPrepend $binDir }
  if (-not (Assert-ToolCmd 'uv' 'uv')) { return 1 }
  $uv = Find-UvCmd
  if (-not $uv) {
    Write-DryRunLine 'uv python install <latest-stable> --default'
    return 0
  }
  $ver = Get-LatestStablePython $uv
  if ([string]::IsNullOrEmpty($ver)) {
    Write-WarnLine "cannot find a stable CPython in 'uv python list --only-downloads'"
    return 1
  }
  $rc = Invoke-StepCommand $uv @('python', 'install', $ver, '--default') @{
    UV_PYTHON_BIN_DIR = $binDir
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  return 0
}

function Find-MiseCmd {
  $localMise = Get-MiseExe
  if (Test-Path -LiteralPath $localMise -PathType Leaf) { return $localMise }
  return (Get-CommandPath 'mise')
}

function Test-ToolNodePresent {
  $mise = Find-MiseCmd
  if (-not $mise) { return $false }
  $rc = Invoke-WithEnv @{ HOME = $script:UserHome; USERPROFILE = $script:UserHome } {
    Invoke-Native { & $mise where node 2>$null | Out-Null }
  }
  return ($rc -eq 0)
}

function Install-ToolNode {
  $binDir = Get-LocalBinDir
  $miseExe = Get-MiseExe
  if (-not (Test-Path -LiteralPath $miseExe -PathType Leaf) -and -not (Test-CommandExists 'mise')) {
    $installer = Get-CachePath 'mise-install.ps1'
    if (-not (Get-DownloadFile 'https://mise.run/powershell' $installer)) { return 1 }
    $shellExe = Get-ShellExePath
    $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer) @{
      HOME                     = $script:UserHome
      USERPROFILE              = $script:UserHome
      MISE_INSTALL_PATH        = $miseExe
      MISE_INSTALL_MODIFY_PATH = '0'
      MISE_QUIET               = '1'
    }
    if ($rc -ne 0) { return 1 }
    Add-SessionPathPrepend $binDir
  }
  $mise = Find-MiseCmd
  if (-not $mise) { $mise = $miseExe }
  $rc2 = Invoke-StepCommand $mise @('use', '-g', 'node@lts') @{
    HOME        = $script:UserHome
    USERPROFILE = $script:UserHome
  }
  if ($rc2 -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  Add-SessionPathPrepend (Get-MiseShimsDir)
  return 0
}

function Find-BunCmd {
  $bunExe = Join-Path (Get-BunDir) 'bin\bun.exe'
  if (Test-Path -LiteralPath $bunExe -PathType Leaf) { return $bunExe }
  return (Get-CommandPath 'bun')
}

function Test-ToolBunPresent {
  return (Test-Path -LiteralPath (Join-Path (Get-BunDir) 'bin\bun.exe') -PathType Leaf)
}

function Install-ToolBun {
  $bunDir = Get-BunDir
  $installer = Get-CachePath 'bun-install.ps1'
  if (-not (Get-DownloadFile 'https://bun.sh/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer,
    '-NoPathUpdate', '-NoCompletions'
  ) @{
    BUN_INSTALL = $bunDir
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend (Join-Path $bunDir 'bin')
  return 0
}

function Find-PnpmCmd {
  $pnpmHome = Get-PnpmHomeDir
  foreach ($candidate in @((Join-Path $pnpmHome 'pnpm.exe'), (Join-Path $pnpmHome 'bin\pnpm.exe'))) {
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
  }
  return (Get-CommandPath 'pnpm')
}

function Test-ToolPnpmPresent {
  $pnpmHome = Get-PnpmHomeDir
  return ((Test-Path -LiteralPath (Join-Path $pnpmHome 'pnpm.exe') -PathType Leaf) -or
          (Test-Path -LiteralPath (Join-Path $pnpmHome 'bin\pnpm.exe') -PathType Leaf))
}

function Install-ToolPnpm {
  $pnpmHome = Get-PnpmHomeDir
  $installer = Get-CachePath 'pnpm-install.ps1'
  if (-not (Get-DownloadFile 'https://get.pnpm.io/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer) @{
    PNPM_HOME           = $pnpmHome
    PNPM_NO_MODIFY_PATH = '1'
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $pnpmHome
  Add-SessionPathPrepend (Join-Path $pnpmHome 'bin')
  return 0
}

function Test-ToolPnpmStorePresent {
  $pnpm = Find-PnpmCmd
  if (-not $pnpm) { return $false }
  $script:TmpPnpmVal = $null
  $rc = Invoke-Native { $script:TmpPnpmVal = (& $pnpm config get --global virtualStoreType 2>$null) }
  if ($rc -ne 0) { return $false }
  $val = "$($script:TmpPnpmVal)".Trim()
  return ($val -eq 'global')
}

function Install-ToolPnpmStore {
  $pnpmHome = Get-PnpmHomeDir
  if (Test-ToolPnpmPresent) {
    Add-SessionPathPrepend $pnpmHome
    Add-SessionPathPrepend (Join-Path $pnpmHome 'bin')
  }
  if (-not (Assert-ToolCmd 'pnpm' 'pnpm')) { return 1 }
  $pnpm = Find-PnpmCmd
  if (-not $pnpm) { $pnpm = 'pnpm' }
  $rc = Invoke-StepCommand $pnpm @('config', 'set', '--global', 'virtualStoreType', 'global')
  if ($rc -ne 0) { return 1 }
  return 0
}

function Test-ToolOmpPresent {
  return (Test-Path -LiteralPath (Join-Path (Get-LocalBinDir) 'omp.exe') -PathType Leaf)
}

function Install-ToolOmp {
  $binDir = Get-LocalBinDir
  $installer = Get-CachePath 'omp-install.ps1'
  if (-not (Get-DownloadFile 'https://omp.sh/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer, '-Binary') @{
    PI_INSTALL_DIR = $binDir
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  return 0
}

function Test-ToolDocksKitSupported {
  return ($script:PlatformArch -eq 'amd64')
}

function Test-ToolDocksKitPresent {
  $binDir = Join-Path (Get-BunDir) 'bin'
  foreach ($name in @('docks-kit.exe', 'docks-kit.cmd', 'docks-kit.ps1', 'docks-kit')) {
    if (Test-Path -LiteralPath (Join-Path $binDir $name)) { return $true }
  }
  return $false
}

function Install-ToolDocksKit {
  if (-not (Test-ToolDocksKitSupported)) { return $script:RC_UNSUPPORTED }
  $bunDir = Get-BunDir
  if (Test-ToolBunPresent) { Add-SessionPathPrepend (Join-Path $bunDir 'bin') }
  if (-not (Assert-ToolCmd 'bun' 'bun')) { return 1 }
  $bun = Find-BunCmd
  if (-not $bun) { $bun = 'bun' }
  $rc = Invoke-StepCommand $bun @('add', '-g', '--no-cache', 'docks-kit@latest') @{
    BUN_INSTALL = $bunDir
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend (Join-Path $bunDir 'bin')
  return 0
}

function Test-ToolDocksKitSyncSupported {
  return (Test-ToolDocksKitSupported)
}

function Test-ToolDocksKitSyncIsSync {
  return $true
}

function Test-ToolDocksKitSyncPresent {
  return $false
}

function Install-ToolDocksKitSync {
  if (-not (Test-ToolDocksKitSupported)) { return $script:RC_UNSUPPORTED }
  if ((Test-ToolBunPresent) -or (Test-ToolDocksKitPresent)) { Add-SessionPathPrepend (Join-Path (Get-BunDir) 'bin') }
  if (Test-ToolOmpPresent) { Add-SessionPathPrepend (Get-LocalBinDir) }
  if (-not (Assert-ToolCmd 'docks-kit' 'docks-kit')) { return 1 }
  if (-not (Assert-ToolCmd 'omp' 'omp')) { return 1 }
  if (-not (Assert-ToolCmd 'git' 'git')) { return 1 }

  if ($script:DryRun) {
    $null = Invoke-StepCommand 'docks-kit' @('sync')
    return $script:RC_SYNCED
  }

  $logFile = Get-CachePath 'docks-kit-sync.log'
  if (-not (Test-Path -LiteralPath $script:CacheDir -PathType Container)) {
    New-Item -ItemType Directory -Path $script:CacheDir -Force | Out-Null
  }
  $dkOutput = @()
  $script:TmpDkOut = @()
  $rc = Invoke-Native { $script:TmpDkOut = (& docks-kit sync 2>&1) }
  $dkOutput = @($script:TmpDkOut)
  $text = ($dkOutput -join "`n")
  Write-Utf8NoBom -Path $logFile -Content ($text + "`n")
  if ($rc -ne 0) {
    Flush-Output
    if ($text) { Write-Host $text }
    return 1
  }
  if ($text -match '(?i)warn|skip|error|fail') {
    Flush-Output
    Write-Host $text
  }
  return $script:RC_SYNCED
}

function Test-ToolClaudePresent {
  if (Test-Path -LiteralPath (Join-Path (Get-LocalBinDir) 'claude.exe') -PathType Leaf) { return $true }
  return (Test-CommandExists 'claude')
}

function Install-ToolClaude {
  $binDir = Get-LocalBinDir
  $installer = Get-CachePath 'claude-install.ps1'
  if (-not (Get-DownloadFile 'https://claude.ai/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer) @{
    HOME        = $script:UserHome
    USERPROFILE = $script:UserHome
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  return 0
}

function Test-ToolCodexPresent {
  $codexExe = Join-Path $script:UserLocalAppData 'Programs\OpenAI\Codex\bin\codex.exe'
  if (Test-Path -LiteralPath $codexExe -PathType Leaf) { return $true }
  return (Test-CommandExists 'codex')
}

function Install-ToolCodex {
  $codexHome = Join-Path $script:UserHome '.codex'
  $installer = Get-CachePath 'codex-install.ps1'
  if (-not (Get-DownloadFile 'https://chatgpt.com/codex/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer) @{
    HOME                  = $script:UserHome
    USERPROFILE           = $script:UserHome
    CODEX_HOME            = $codexHome
    CODEX_NON_INTERACTIVE = '1'
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend (Join-Path $script:UserLocalAppData 'Programs\OpenAI\Codex\bin')
  return 0
}

function Test-ToolAgyPresent {
  if (Test-Path -LiteralPath (Join-Path (Get-LocalBinDir) 'agy.exe') -PathType Leaf) { return $true }
  return (Test-CommandExists 'agy')
}

function Install-ToolAgy {
  $binDir = Get-LocalBinDir
  $installer = Get-CachePath 'agy-install.ps1'
  if (-not (Get-DownloadFile 'https://antigravity.google/cli/install.ps1' $installer)) { return 1 }
  $shellExe = Get-ShellExePath
  $rc = Invoke-StepCommand $shellExe @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer,
    '--dir', $binDir, '--skip-path'
  ) @{
    HOME        = $script:UserHome
    USERPROFILE = $script:UserHome
  }
  if ($rc -ne 0) { return 1 }
  Add-SessionPathPrepend $binDir
  return 0
}

# Package dispatcher ----------------------------------------------------------

function Test-RowSupported {
  param([hashtable]$Row)
  if ($Row.Method -eq '-') { return $false }
  if ($Row.Method -eq 'tool') {
    if ($Row.Args[0] -eq 'docks_kit') { return (Test-ToolDocksKitSupported) }
    if ($Row.Args[0] -eq 'docks_kit_sync') { return (Test-ToolDocksKitSyncSupported) }
  }
  return $true
}

function Test-RowIsSync {
  param([hashtable]$Row)
  return (($Row.Method -eq 'tool') -and ($Row.Args[0] -eq 'docks_kit_sync'))
}

function Test-RowPresent {
  param([hashtable]$Row)
  if (-not [string]::IsNullOrEmpty($Row.Bin) -and (Test-CommandExists $Row.Bin)) {
    return $true
  }
  switch ($Row.Method) {
    'winget' { return (Test-WingetPresent $Row.Args[0] $Row) }
    'tool' {
      switch ($Row.Args[0]) {
        'uv'             { return (Test-ToolUvPresent) }
        'python'         { return (Test-ToolPythonPresent) }
        'node'           { return (Test-ToolNodePresent) }
        'bun'            { return (Test-ToolBunPresent) }
        'pnpm'           { return (Test-ToolPnpmPresent) }
        'pnpm_store'     { return (Test-ToolPnpmStorePresent) }
        'omp'            { return (Test-ToolOmpPresent) }
        'docks_kit'      { return (Test-ToolDocksKitPresent) }
        'docks_kit_sync' { return (Test-ToolDocksKitSyncPresent) }
        'claude'         { return (Test-ToolClaudePresent) }
        'codex'          { return (Test-ToolCodexPresent) }
        'agy'            { return (Test-ToolAgyPresent) }
      }
    }
  }
  return $false
}

function Invoke-RowInstall {
  param([hashtable]$Row)
  switch ($Row.Method) {
    'winget' { return (Install-WingetPackage $Row.Args[0]) }
    'tool' {
      switch ($Row.Args[0]) {
        'uv'             { return (Install-ToolUv) }
        'python'         { return (Install-ToolPython) }
        'node'           { return (Install-ToolNode) }
        'bun'            { return (Install-ToolBun) }
        'pnpm'           { return (Install-ToolPnpm) }
        'pnpm_store'     { return (Install-ToolPnpmStore) }
        'omp'            { return (Install-ToolOmp) }
        'docks_kit'      { return (Install-ToolDocksKit) }
        'docks_kit_sync' { return (Install-ToolDocksKitSync) }
        'claude'         { return (Install-ToolClaude) }
        'codex'          { return (Install-ToolCodex) }
        'agy'            { return (Install-ToolAgy) }
      }
    }
  }
  return 1
}

function Install-PackageRow {
  param([hashtable]$Row)
  if ($Row.Method -eq '-') {
    Write-StepHeader "$($Row.Label) ($($Row.Id))"
    Write-StatusLine 'unsupported' "Not supported on Windows; install by hand: $($Row.Link)"
    Record-Result $Row.Id $Row.Label 'unsupported' $Row.Link
    return
  }
  if ($Row.Method -eq 'n/a') {
    Add-QuietItem "$($Row.Id) (n/a)"
    Record-Result $Row.Id $Row.Label 'n/a' '-'
    return
  }
  if (Test-RowPresent $Row) {
    Add-QuietItem $Row.Id
    Record-Result $Row.Id $Row.Label 'present' $Row.Link
    return
  }
  Set-DeferredStep "$($Row.Label) ($($Row.Id))"
  $rc = Invoke-RowInstall $Row
  switch ($rc) {
    0 {
      if ($script:DryRun) {
        Flush-Output
        Add-Planned $Row.Id
        Record-Result $Row.Id $Row.Label 'planned' $Row.Link
      } else {
        Write-StatusLine 'installed' 'Installed.'
        Record-Result $Row.Id $Row.Label 'installed' $Row.Link
      }
    }
    $script:RC_SYNCED {
      if (-not [string]::IsNullOrEmpty($script:PendingStep)) {
        Add-QuietItem "$($Row.Id) (synced)"
      } elseif (-not $script:DryRun) {
        Write-StatusLine 'synced' 'Synced.'
      }
      Record-Result $Row.Id $Row.Label 'synced' $Row.Link
    }
    $script:RC_UNSUPPORTED {
      Write-StatusLine 'unsupported' "Not supported on Windows $($script:PlatformArch); install by hand: $($Row.Link)"
      Record-Result $Row.Id $Row.Label 'unsupported' $Row.Link $script:PlatformArch
    }
    default {
      Write-WarnLine "$($Row.Id): install failed (exit code $rc)"
      Record-Result $Row.Id $Row.Label 'failed' $Row.Link "exit code $rc"
    }
  }
  Clear-DeferredStep
}

function Invoke-InstallPackages {
  param([string[]]$SelectedIds)
  $selectedSet = New-Object 'System.Collections.Generic.HashSet[string]'
  foreach ($sid in $SelectedIds) { $null = $selectedSet.Add($sid) }
  foreach ($row in $script:Registry) {
    if (($selectedSet.Count -eq 0) -or $selectedSet.Contains($row.Id)) {
      Install-PackageRow $row
    }
  }
}

# Agent config sync (replace + merge-json) ------------------------------------

function ConvertTo-OrderedValue {
  param($Value)
  if ($null -eq $Value) { return $null }
  if ($Value -is [System.Collections.IDictionary]) {
    $h = [ordered]@{}
    foreach ($k in $Value.Keys) {
      $h[$k] = ConvertTo-OrderedValue $Value[$k]
    }
    return $h
  }
  if ($Value -is [PSCustomObject]) {
    $h = [ordered]@{}
    foreach ($prop in $Value.PSObject.Properties) {
      $h[$prop.Name] = ConvertTo-OrderedValue $prop.Value
    }
    return $h
  }
  if (($Value -is [System.Collections.IList]) -or ($Value -is [System.Array])) {
    $list = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in $Value) {
      $list.Add((ConvertTo-OrderedValue $item))
    }
    return ,$list.ToArray()
  }
  return $Value
}

function Read-JsonOrdered {
  param([string]$Path)
  $raw = [System.IO.File]::ReadAllText($Path, $script:Utf8NoBom)
  $parsed = ConvertFrom-Json -InputObject $raw
  return (ConvertTo-OrderedValue $parsed)
}

function Test-JsonValueEqual {
  param($Want, $Have)
  if ($null -eq $Want) { return ($null -eq $Have) }
  if ($null -eq $Have) { return $false }
  if ($Want -is [System.Collections.IDictionary]) {
    if (-not ($Have -is [System.Collections.IDictionary])) { return $false }
    return (Test-JsonSubset $Want $Have)
  }
  if ($Want -is [bool]) {
    return (($Have -is [bool]) -and ($Want -eq $Have))
  }
  if ($Want -is [string]) {
    return (($Have -is [string]) -and ($Want -ceq $Have))
  }
  if (($Want -is [System.Collections.IList]) -or ($Want -is [System.Array])) {
    if (-not (($Have -is [System.Collections.IList]) -or ($Have -is [System.Array]))) { return $false }
    if ($Want.Count -ne $Have.Count) { return $false }
    for ($i = 0; $i -lt $Want.Count; $i++) {
      if (-not (Test-JsonValueEqual $Want[$i] $Have[$i])) { return $false }
    }
    return $true
  }
  if ($Have -is [bool] -or $Have -is [string]) { return $false }
  try {
    return ([decimal]$Want -eq [decimal]$Have)
  } catch {
    return $false
  }
}

function Test-JsonSubset {
  param([System.Collections.IDictionary]$Want, [System.Collections.IDictionary]$Have)
  foreach ($key in $Want.Keys) {
    if (-not $Have.Contains($key)) { return $false }
    if (-not (Test-JsonValueEqual $Want[$key] $Have[$key])) { return $false }
  }
  return $true
}

function Merge-JsonDict {
  param([System.Collections.IDictionary]$Base, [System.Collections.IDictionary]$Overlay)
  $result = [ordered]@{}
  foreach ($k in $Base.Keys) {
    $result[$k] = $Base[$k]
  }
  foreach ($k in $Overlay.Keys) {
    $val = $Overlay[$k]
    if (($val -is [System.Collections.IDictionary]) -and $result.Contains($k) -and ($result[$k] -is [System.Collections.IDictionary])) {
      $result[$k] = Merge-JsonDict $result[$k] $val
    } else {
      $result[$k] = $val
    }
  }
  return $result
}

function Test-FilesByteEqual {
  param([string]$PathA, [string]$PathB)
  if (-not (Test-Path -LiteralPath $PathA -PathType Leaf)) { return $false }
  if (-not (Test-Path -LiteralPath $PathB -PathType Leaf)) { return $false }
  $a = [System.IO.File]::ReadAllBytes($PathA)
  $b = [System.IO.File]::ReadAllBytes($PathB)
  if ($a.Length -ne $b.Length) { return $false }
  for ($i = 0; $i -lt $a.Length; $i++) {
    if ($a[$i] -ne $b[$i]) { return $false }
  }
  return $true
}

function Test-AgentConfigInSync {
  param([string]$Src, [string]$Dest, [string]$Mode)
  if (-not (Test-Path -LiteralPath $Dest -PathType Leaf)) { return $false }
  if ($Mode -eq 'merge-json') {
    if (Test-FilesByteEqual $Src $Dest) { return $true }
    try {
      $want = Read-JsonOrdered $Src
      $have = Read-JsonOrdered $Dest
      if (-not ($want -is [System.Collections.IDictionary]) -or -not ($have -is [System.Collections.IDictionary])) {
        return $false
      }
      return (Test-JsonSubset $want $have)
    } catch {
      return $false
    }
  }
  return (Test-FilesByteEqual $Src $Dest)
}

function Install-AgentConfigs {
  foreach ($pair in $script:AgentConfigPairs) {
    $cid = $pair.Id
    $id = "config:$cid"
    $src = Join-Path $RepoRoot $pair.SrcRel
    $dest = Join-Path $script:UserHome $pair.DestRel
    $destDir = Split-Path -Parent $dest
    $label = "Agent config $dest"

    Set-DeferredStep $label
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
      Write-WarnLine "missing agent config template: $src"
      Record-Result $id $label 'failed' '-' 'missing template'
      Clear-DeferredStep
      continue
    }
    if (Test-AgentConfigInSync $src $dest $pair.Mode) {
      Add-QuietItem "config:$cid"
      Record-Result $id $label 'present' '-'
      Clear-DeferredStep
      continue
    }
    if (-not (Test-Path -LiteralPath $destDir -PathType Container)) {
      if ($script:DryRun) {
        Write-DryRunLine "New-Item -ItemType Directory -Path $destDir -Force"
      } else {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
      }
    }
    $existed = Test-Path -LiteralPath $dest
    if (-not (Backup-TargetFile $dest)) {
      Record-Result $id $label 'failed' '-' 'backup failed'
      Clear-DeferredStep
      continue
    }

    if (($pair.Mode -eq 'merge-json') -and $existed) {
      $staged = Get-CachePath "agent-config-$cid.json"
      if ($script:DryRun) {
        Write-LogLine "Plan: merge managed JSON keys from $($pair.SrcRel) into $dest"
        Write-DryRunLine "Copy-Item -LiteralPath $staged -Destination $dest"
        Record-Result $id $label 'planned' '-'
      } else {
        Flush-Output
        try {
          $want = Read-JsonOrdered $src
          $cur = [ordered]@{}
          try {
            $loaded = Read-JsonOrdered $dest
            if ($loaded -is [System.Collections.IDictionary]) {
              $cur = $loaded
            } else {
              Write-WarnLine "invalid JSON object in ${dest}; replacing with template defaults"
            }
          } catch {
            Write-WarnLine "invalid JSON in ${dest}; replacing with template defaults"
          }
          $merged = Merge-JsonDict $cur $want
          $jsonText = (ConvertTo-Json -InputObject $merged -Depth 20) + "`n"
          Write-Utf8NoBom -Path $staged -Content $jsonText
          Copy-Item -LiteralPath $staged -Destination $dest -Force
          Write-LogLine "Updated $dest (merged managed keys; backup: $(Get-BackupPath $dest))"
          Record-Result $id $label 'installed' '-' 'merged'
        } catch {
          Write-WarnLine "merge failed for ${dest}: $_"
          Record-Result $id $label 'failed' '-' 'merge failed'
        }
      }
      Clear-DeferredStep
      continue
    }

    if ($script:DryRun) {
      Write-DryRunLine "Copy-Item -LiteralPath $src -Destination $dest"
      Record-Result $id $label 'planned' '-'
    } else {
      try {
        Copy-Item -LiteralPath $src -Destination $dest -Force
        if ($existed) {
          Write-LogLine "Updated $dest (backup: $(Get-BackupPath $dest))"
          Record-Result $id $label 'installed' '-' 'updated'
        } else {
          Write-LogLine "Created $dest"
          Record-Result $id $label 'installed' '-'
        }
      } catch {
        Write-WarnLine "install failed for ${dest}: $_"
        Record-Result $id $label 'failed' '-' 'install failed'
      }
    }
    Clear-DeferredStep
  }
}

function Show-AgentConfigsStatus {
  foreach ($pair in $script:AgentConfigPairs) {
    $src = Join-Path $RepoRoot $pair.SrcRel
    $dest = Join-Path $script:UserHome $pair.DestRel
    if ((Test-Path -LiteralPath $src -PathType Leaf) -and (Test-AgentConfigInSync $src $dest $pair.Mode)) {
      if (($pair.Mode -eq 'merge-json') -and -not (Test-FilesByteEqual $src $dest)) {
        $state = 'in sync (merged)'
      } else {
        $state = 'in sync'
      }
      $color = '32'
    } elseif (Test-Path -LiteralPath $dest) {
      $state = 'drifted'
      $color = '33'
    } else {
      $state = 'missing'
      $color = '33'
    }
    Write-Host -NoNewline ('  {0,-50} ' -f $dest)
    Write-Paint $color $state
    Write-Host ''
  }
}

# PowerShell profile wiring ---------------------------------------------------

$ProfileBlockBegin = '# >>> docks profile >>>'
$ProfileBlockEnd = '# <<< docks profile <<<'

function Get-PsProfileTargets {
  return @(
    (Join-Path $script:UserHome 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'),
    (Join-Path $script:UserHome 'Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1')
  )
}

function Get-RenderedPsProfile {
  $src = Join-Path $RepoRoot 'shell\profile.ps1'
  $body = [System.IO.File]::ReadAllText($src, $script:Utf8NoBom)
  $header = @(
    '# ~\.docks_profile.ps1: generated by the dotfiles installer (windows).',
    '# Source: shell\profile.ps1 in the dotfiles repository.',
    '# Do not edit this file: .\install.ps1 shell replaces a changed copy.',
    ''
  ) -join "`n"
  return ($header + $body)
}

function Get-ProfileBlockText {
  return (@(
    '',
    $script:ProfileBlockBegin,
    '# Added by the dotfiles installer. Delete this block to unlink ~\.docks_profile.ps1.',
    '$_dotfilesHome = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { $HOME }',
    '$_dotfilesProfile = Join-Path $_dotfilesHome ''.docks_profile.ps1''',
    'if (Test-Path -LiteralPath $_dotfilesProfile -PathType Leaf) { . $_dotfilesProfile }',
    $script:ProfileBlockEnd,
    ''
  ) -join "`n")
}

function Test-PsProfileHasBlock {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
  $text = [System.IO.File]::ReadAllText($Path, $script:Utf8NoBom)
  return ($text.IndexOf($script:ProfileBlockBegin, [StringComparison]::Ordinal) -ge 0)
}

function Install-ShellProfile {
  $target = Join-Path $script:UserHome '.docks_profile.ps1'
  $rendered = Get-RenderedPsProfile
  $id = 'shell:.docks_profile.ps1'
  $label = "Shell profile $target"

  Set-DeferredStep $label
  $existed = Test-Path -LiteralPath $target
  $inSync = $false
  if (Test-Path -LiteralPath $target -PathType Leaf) {
    $current = [System.IO.File]::ReadAllText($target, $script:Utf8NoBom)
    if ($current -ceq $rendered) { $inSync = $true }
  }
  if ($inSync) {
    Add-QuietItem '.docks_profile.ps1'
    Record-Result $id $label 'present' '-'
  } elseif ($script:DryRun) {
    Flush-Output
    Write-Host "[dry-run] write $target from shell\profile.ps1"
    Record-Result $id $label 'planned' '-'
  } else {
    Flush-Output
    try {
      Write-Utf8NoBom -Path $target -Content $rendered
      if ($existed) {
        Write-StatusLine 'installed' 'Updated.'
        Record-Result $id $label 'installed' '-' 'updated'
      } else {
        Write-StatusLine 'installed' 'Installed.'
        Record-Result $id $label 'installed' '-'
      }
    } catch {
      Record-Result $id $label 'failed' '-' 'cannot write profile'
    }
  }
  Clear-DeferredStep

  foreach ($rc in (Get-PsProfileTargets)) {
    $rcName = Split-Path -Leaf (Split-Path -Parent $rc)
    $rcId = "shell:$rcName"
    $rcLabel = "PowerShell rc $rc"
    Set-DeferredStep $rcLabel
    if (Test-PsProfileHasBlock $rc) {
      Add-QuietItem $rcName
      Record-Result $rcId $rcLabel 'present' '-'
      Clear-DeferredStep
      continue
    }
    Flush-Output
    $block = Get-ProfileBlockText
    if ($script:DryRun) {
      $null = Backup-TargetFile $rc
      Write-Host "[dry-run] append to ${rc}:$block"
      Record-Result $rcId $rcLabel 'planned' '-'
      Clear-DeferredStep
      continue
    }
    if (-not (Backup-TargetFile $rc)) {
      Record-Result $rcId $rcLabel 'failed' '-' 'backup failed'
      Clear-DeferredStep
      continue
    }
    try {
      $existing = ''
      if (Test-Path -LiteralPath $rc -PathType Leaf) {
        $existing = [System.IO.File]::ReadAllText($rc, $script:Utf8NoBom)
      }
      $toWrite = if ([string]::IsNullOrEmpty($existing)) {
        $block.TrimStart("`r", "`n")
      } elseif ($existing.EndsWith("`n")) {
        $existing + $block
      } else {
        $existing + "`n" + $block
      }
      Write-Utf8NoBom -Path $rc -Content $toWrite
      Write-StatusLine 'installed' 'Installed.'
      Record-Result $rcId $rcLabel 'installed' '-'
    } catch {
      Record-Result $rcId $rcLabel 'failed' '-' 'append failed'
    }
    Clear-DeferredStep
  }
}

function Show-ShellStatus {
  $target = Join-Path $script:UserHome '.docks_profile.ps1'
  $rendered = Get-RenderedPsProfile
  if (-not (Test-Path -LiteralPath $target)) {
    $state = 'missing'; $color = '33'
  } elseif ((Test-Path -LiteralPath $target -PathType Leaf) -and ([System.IO.File]::ReadAllText($target, $script:Utf8NoBom) -ceq $rendered)) {
    $state = 'in sync'; $color = '32'
  } else {
    $state = 'outdated'; $color = '33'
  }
  Write-Host -NoNewline ('  {0,-50} ' -f $target)
  Write-Paint $color $state
  Write-Host ''

  foreach ($rc in (Get-PsProfileTargets)) {
    if (Test-PsProfileHasBlock $rc) {
      $rState = 'wired'; $rColor = '32'
    } else {
      $rState = 'missing'; $rColor = '33'
    }
    Write-Host -NoNewline ('  {0,-50} ' -f $rc)
    Write-Paint $rColor $rState
    Write-Host ''
  }
}

# Git hooks & Tern optional hint ----------------------------------------------

function Install-GitHooks {
  $id = 'hooks'
  $label = 'Git hooks (.githooks)'
  Set-DeferredStep $label
  if (($script:Command -eq 'all') -and -not (Test-Path -LiteralPath (Join-Path $RepoRoot '.git'))) {
    Add-QuietItem "$id (n/a)"
    Record-Result $id $label 'n/a' '-' 'not a Git working tree'
    Clear-DeferredStep
    return
  }
  if (-not (Assert-ToolCmd 'git' 'git')) {
    Record-Result $id $label 'failed' '-' 'git is missing'
    Clear-DeferredStep
    return
  }
  $inTree = (Invoke-Native { git -C $RepoRoot rev-parse --is-inside-work-tree 2>$null | Out-Null }) -eq 0
  if (-not $inTree) {
    Write-WarnLine "$RepoRoot is not a Git working tree"
    Record-Result $id $label 'failed' '-' 'not a Git working tree'
    Clear-DeferredStep
    return
  }
  $current = ''
  $script:TmpHook = $null
  $null = Invoke-Native { $script:TmpHook = (git -C $RepoRoot config --local --get core.hooksPath 2>$null) }
  if ($script:TmpHook) { $current = "$($script:TmpHook)".Trim() }
  if ($current -eq '.githooks') {
    Add-QuietItem $id
    Record-Result $id $label 'present' '-'
    Clear-DeferredStep
    return
  }
  $rc = Invoke-StepCommand 'git' @('-C', $RepoRoot, 'config', '--local', 'core.hooksPath', '.githooks')
  if ($rc -eq 0) {
    Write-LogLine "Hooks path: $(Join-Path $RepoRoot '.githooks')"
    Record-Result $id $label $(if ($script:DryRun) { 'planned' } else { 'installed' }) '-'
  } else {
    Record-Result $id $label 'failed' '-' 'git config failed'
  }
  Clear-DeferredStep
}

function Show-HooksStatus {
  if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot '.git'))) {
    $state = 'n/a (not a Git clone)'; $color = '2'
  } elseif (-not (Test-CommandExists 'git')) {
    $state = 'git missing'; $color = '33'
  } else {
    $current = ''
    $script:TmpHookSt = $null
    $null = Invoke-Native { $script:TmpHookSt = (git -C $RepoRoot config --local --get core.hooksPath 2>$null) }
    if ($script:TmpHookSt) { $current = "$($script:TmpHookSt)".Trim() }
    if ($current -eq '.githooks') {
      $state = 'enabled (.githooks)'; $color = '32'
    } else {
      $state = 'not enabled'; $color = '33'
    }
  }
  Write-Host -NoNewline ('  {0,-50} ' -f 'Git hooks')
  Write-Paint $color $state
  Write-Host ''
}

function Test-TernPresent {
  if (Test-CommandExists 'tern') { return $true }
  if (Test-Path -LiteralPath (Join-Path (Get-LocalBinDir) 'tern.exe') -PathType Leaf) { return $true }
  if (Test-Path -LiteralPath (Join-Path $script:UserHome '.tern\bin\tern.exe') -PathType Leaf) { return $true }
  if (Test-Path -LiteralPath (Join-Path $script:UserLocalAppData 'Programs\Tern\tern.exe') -PathType Leaf) { return $true }
  return $false
}

function Show-TernHint {
  if (Test-TernPresent) { return }
  Write-Host ''
  Write-Paint '33' 'Tern (Stencil Labs) is missing. It is invite only; download it by hand:'
  Write-Host ''
  Write-Host "  $($script:TernDownloadUrl)"
  Write-Host "  Waitlist: $($script:TernWaitlistUrl)"
}

function Show-TernStatus {
  if (Test-TernPresent) { $state = 'present'; $color = '32' } else { $state = 'missing'; $color = '33' }
  Write-Host -NoNewline ('  {0,-50} ' -f 'Tern (Stencil Labs)')
  Write-Paint $color $state
  Write-Host ''
}

# List, Status, and Summary ---------------------------------------------------

function Show-RegistryList {
  Write-Host ('{0,-16} {1,-8} {2,-30} {3}' -f 'ID', 'GROUP', 'LABEL', 'METHOD (windows)')
  foreach ($row in $script:Registry) {
    $m = if ($row.Method -eq '-') { 'unsupported' } else { $row.Method }
    Write-Host ('{0,-16} {1,-8} {2,-30} {3}' -f $row.Id, $row.Group, $row.Label, $m)
  }
}

function Show-AllStatus {
  Write-StepHeader 'Packages'
  Write-Host ('  {0,-16} {1,-13} {2,-8} {3}' -f 'ID', 'STATUS', 'GROUP', 'LABEL')
  foreach ($row in $script:Registry) {
    if ($row.Method -eq '-') {
      $st = 'unsupported'; $col = '33'
    } elseif ($row.Method -eq 'n/a') {
      $st = 'n/a'; $col = '2'
    } elseif (-not (Test-RowSupported $row)) {
      $st = 'unsupported'; $col = '33'
    } elseif (Test-RowIsSync $row) {
      $st = 'sync'; $col = '36'
    } elseif (Test-RowPresent $row) {
      $st = 'present'; $col = '32'
    } else {
      $st = 'missing'; $col = '33'
    }
    Write-Host -NoNewline ('  {0,-16} ' -f $row.Id)
    Write-Paint $col ('{0,-13}' -f $st)
    Write-Host (' {0,-8} {1}' -f $row.Group, $row.Label)
  }
  Write-Host ''
  Write-StepHeader 'Agent configs'
  Show-AgentConfigsStatus
  Write-Host ''
  Write-StepHeader 'Shell'
  Show-ShellStatus
  Write-Host ''
  Write-StepHeader 'Hooks'
  Show-HooksStatus
  Write-Host ''
  Write-StepHeader 'Optional'
  Show-TernStatus
}

function Show-Summary {
  Flush-Output
  Write-Host ''
  Write-StepHeader 'Summary'
  $order = @('installed', 'planned', 'present', 'synced', 'n/a', 'unsupported', 'failed')
  $compact = @('present', 'synced', 'n/a')
  $titles = @{
    installed   = 'Installed'
    planned     = 'Planned (dry-run, no changes made)'
    present     = 'Already present'
    synced      = 'Routine syncs (run every time)'
    'n/a'       = 'Not applicable on this platform'
    unsupported = 'Not supported here; install by hand'
    failed      = 'Failed'
  }
  $newCount = 0
  foreach ($status in $order) {
    $groupItems = @($script:Results | Where-Object { $_.Status -eq $status })
    if ($groupItems.Count -eq 0) { continue }
    if ($status -eq 'installed' -or $status -eq 'planned') { $newCount += $groupItems.Count }
    $col = Get-StatusColor $status
    Write-Host ''
    if ($compact -contains $status) {
      Write-Paint $col "$($titles[$status]): $($groupItems.Count)"
      Write-Host ''
      continue
    }
    Write-Paint "1;$col" "$($titles[$status]) ($($groupItems.Count)):"
    Write-Host ''
    foreach ($item in $groupItems) {
      $line = "  - $($item.Label) [$($item.Id)]"
      if (-not [string]::IsNullOrEmpty($item.Detail)) { $line += " ($($item.Detail))" }
      if (($status -eq 'failed' -or $status -eq 'unsupported') -and -not [string]::IsNullOrEmpty($item.Link) -and $item.Link -ne '-') {
        Write-Paint $col "$line`: $($item.Link)"
      } else {
        Write-Paint $col $line
      }
      Write-Host ''
    }
  }
  if ($newCount -eq 0) {
    Write-Host ''
    Write-StatusLine 'present' 'Nothing new to install.'
  }
}

# Main ------------------------------------------------------------------------

Parse-InstallerArgs ([string[]]@($args))
if ($ShowHelp) {
  Show-Usage
  exit 0
}
Initialize-Platform
Write-LogLine "Platform: windows $PlatformVersion $PlatformArch"

if ($Command -eq 'list') {
  Show-RegistryList
  exit 0
}
if ($Command -eq 'status') {
  Show-AllStatus
  exit 0
}
if ($DryRun) {
  Write-LogLine 'Dry-run: the commands show, but nothing changes.'
}

switch ($Command) {
  'all' {
    Install-GitHooks
    Invoke-InstallPackages @()
    Install-AgentConfigs
    Install-ShellProfile
  }
  'packages' { Invoke-InstallPackages $PackageIds.ToArray() }
  'configs'  { Install-AgentConfigs }
  'shell'    { Install-ShellProfile }
  'hooks'    { Install-GitHooks }
}

Show-Summary
Show-TernHint
$failedCount = @($script:Results | Where-Object { $_.Status -eq 'failed' }).Count
if ($failedCount -gt 0) { exit 1 }
exit 0
