# Tests for install.ps1, shell/profile.ps1, and release/bootstrap.ps1 on Windows.
# Never deletes files; leaves its work directory in TEMP.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = [System.IO.Path]::GetFullPath($PSScriptRoot)
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $ScriptDir '..'))
$ShellExe = (Get-Process -Id $PID).Path
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Sys32 = Join-Path $env:SystemRoot 'System32'
$GitCmd = (Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
$GitDir = if ($null -ne $GitCmd) { Split-Path $GitCmd.Source -Parent } else { '' }

$TempBase = if ($env:TEMP) { $env:TEMP } elseif ($env:TMPDIR) { $env:TMPDIR } else { [System.IO.Path]::GetTempPath() }
$Work = Join-Path $TempBase ("windows-test-" + [System.Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $Work -Force | Out-Null
$script:Failures = 0

function Add-Failure {
  param([string]$Message)
  [Console]::Error.WriteLine("FAIL: $Message")
  $script:Failures++
}

function Assert-True {
  param([bool]$Cond, [string]$Message)
  if (-not $Cond) { Add-Failure $Message }
}

function Assert-Equal {
  param($Actual, $Expected, [string]$Message)
  if ($Actual -cne $Expected) {
    Add-Failure "$Message (got '$Actual', expected '$Expected')"
  }
}

function Assert-Contains {
  param([string]$Text, [string]$Needle, [string]$Message)
  if ($Text.IndexOf($Needle, [StringComparison]::Ordinal) -lt 0) {
    Add-Failure "$Message (output lacks '$Needle')"
  }
}

function Assert-NotContains {
  param([string]$Text, [string]$Needle, [string]$Message)
  if ($Text.IndexOf($Needle, [StringComparison]::Ordinal) -ge 0) {
    Add-Failure "$Message (output unexpectedly contains '$Needle')"
  }
}

function Invoke-PsFile {
  param([string]$File, [string[]]$CliArgs = @(), [hashtable]$Env = @{})
  $saved = @{}
  foreach ($k in $Env.Keys) {
    $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
    [Environment]::SetEnvironmentVariable($k, $Env[$k], 'Process')
  }
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $global:LASTEXITCODE = 0
  try {
    $out = & $script:ShellExe -NoProfile -ExecutionPolicy Bypass -File $File @CliArgs 2>&1
    $rc = [int]$global:LASTEXITCODE
    return @{ ExitCode = $rc; Output = ((@($out) | ForEach-Object { "$_" }) -join "`n") }
  } finally {
    $ErrorActionPreference = $prevPref
    foreach ($k in $Env.Keys) {
      [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
    }
  }
}

function Test-PowerShellSyntax {
  $files = @(
    (Join-Path $RepoRoot 'install.ps1'),
    (Join-Path $RepoRoot 'shell\profile.ps1'),
    (Join-Path $RepoRoot 'release\bootstrap.ps1'),
    (Join-Path $RepoRoot 'tests\windows.ps1')
  )
  foreach ($f in $files) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$tokens, [ref]$errors)
    if (@($errors).Count -gt 0) {
      Add-Failure "syntax parse errors in ${f}: $(@($errors)[0].Message)"
    }
  }
}

function New-TestCase {
  param([string]$Name)
  $dir = Join-Path $Work $Name
  $caseHome = Join-Path $dir 'home'
  $bin = Join-Path $dir 'bin'
  New-Item -ItemType Directory -Path $caseHome, $bin -Force | Out-Null
  return @{ Dir = $dir; Home = $caseHome; Bin = $bin }
}

function Test-CliAndGuards {
  $c = New-TestCase 'guards'
  $installer = Join-Path $RepoRoot 'install.ps1'

  $r = Invoke-PsFile $installer @('-Help') @{ DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }
  Assert-Equal $r.ExitCode 0 'help exit status'
  Assert-Contains $r.Output 'configs' 'help mentions configs'
  Assert-Contains $r.Output '@agents' 'help mentions @agents'
  Assert-Contains $r.Output 'docks-kit-sync' 'help mentions docks-kit-sync'

  $r = Invoke-PsFile $installer @('-DryRun', 'packages', 'no-such-pkg') @{ DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }
  Assert-Equal $r.ExitCode 2 'unknown package exit status'

  $r = Invoke-PsFile $installer @('-DryRun', 'packages', '@nope') @{ DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }
  Assert-Equal $r.ExitCode 2 'unknown group exit status'

  $r = Invoke-PsFile $installer @('packages', 'git') @{ DOTFILES_ARCH = 'amd64'; DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }
  Assert-Equal $r.ExitCode 1 'override without -DryRun fails'
}

function Test-DryRunAndGroups {
  $installer = Join-Path $RepoRoot 'install.ps1'

  # Dry-run all on amd64
  $c = New-TestCase 'dry-all'
  $dryPath = if ($GitDir) { "$($c.Bin);$GitDir;$Sys32" } else { "$($c.Bin);$Sys32" }
  $envAll = @{ DOTFILES_HOME = $c.Home; DOTFILES_ARCH = 'amd64'; PATH = $dryPath }
  $r = Invoke-PsFile $installer @('-DryRun') $envAll
  Assert-Equal $r.ExitCode 0 'dry-run all exit status'
  Assert-Contains $r.Output 'mise-install.ps1' 'dry-run all plans mise'
  Assert-Contains $r.Output 'claude-install.ps1' 'dry-run all plans claude'
  Assert-Contains $r.Output 'codex-install.ps1' 'dry-run all plans codex'
  Assert-Contains $r.Output 'agy-install.ps1' 'dry-run all plans agy'
  Assert-Contains $r.Output 'tern-install.ps1' 'dry-run all plans tern'
  Assert-Contains $r.Output 'agents\claude\settings.json' 'dry-run all plans agent configs'
  Assert-Contains $r.Output 'php (n/a)' 'dry-run all marks php n/a'
  Assert-Contains $r.Output 'composer (n/a)' 'dry-run all marks composer n/a'
  Assert-Contains $r.Output 'docker-rootless (n/a)' 'dry-run all marks docker-rootless n/a'
  Assert-NotContains $r.Output 'discord' 'dry-run all has no discord'
  Assert-NotContains $r.Output 'Failed' 'dry-run all has no failures'
  Assert-Equal (@(Get-ChildItem -LiteralPath $c.Home -Force).Count) 0 'dry-run all leaves home empty'

  # @agents with stub bun.exe and git.cmd
  $ca = New-TestCase 'group-agents'
  $bunBin = Join-Path $ca.Home '.bun\bin'
  New-Item -ItemType Directory -Path $bunBin -Force | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $bunBin 'bun.cmd'), "@echo off`r`nexit /b 0`r`n", $Utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $bunBin 'bun.exe'), '', $Utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $ca.Bin 'git.cmd'), "@echo off`r`nexit /b 0`r`n", $Utf8NoBom)
  $ra = Invoke-PsFile $installer @('-DryRun', 'packages', '@agents') @{
    DOTFILES_HOME = $ca.Home
    DOTFILES_ARCH = 'amd64'
    PATH          = "$($ca.Bin);$Sys32"
  }
  Assert-Equal $ra.ExitCode 0 'packages @agents exit status'
  Assert-Contains $ra.Output 'omp-install.ps1' '@agents plans omp'
  Assert-Contains $ra.Output 'docks-kit@latest' '@agents plans docks-kit'
  Assert-Contains $ra.Output 'claude-install.ps1' '@agents plans claude'
  Assert-NotContains $ra.Output 'mise-install.ps1' '@agents skips node'
  Assert-NotContains $ra.Output 'tern-install.ps1' '@agents skips tern'
  Assert-NotContains $ra.Output 'agents\claude\settings.json' '@agents skips configs'

  # Status on amd64 vs arm64
  $cs = New-TestCase 'status'
  $rsAmd64 = Invoke-PsFile $installer @('-DryRun', 'status') @{ DOTFILES_HOME = $cs.Home; DOTFILES_ARCH = 'amd64'; PATH = "$($cs.Bin);$Sys32" }
  Assert-Equal $rsAmd64.ExitCode 0 'status amd64 exit status'
  Assert-Contains $rsAmd64.Output '==> Packages' 'status prints Packages'
  Assert-Contains $rsAmd64.Output '==> Agent configs' 'status prints Agent configs'
  Assert-Contains $rsAmd64.Output '==> Shell' 'status prints Shell'
  Assert-Contains $rsAmd64.Output 'docks-kit-sync' 'status prints docks-kit-sync'

  $rsArm64 = Invoke-PsFile $installer @('-DryRun', 'status') @{ DOTFILES_HOME = $cs.Home; DOTFILES_ARCH = 'arm64'; PATH = "$($cs.Bin);$Sys32" }
  Assert-Equal $rsArm64.ExitCode 0 'status arm64 exit status'
  Assert-True ($rsArm64.Output -match 'docks-kit\s+unsupported') 'docks-kit unsupported on Windows arm64'
  Assert-True ($rsArm64.Output -match 'php\s+n/a') 'php n/a on Windows'
  Assert-True ($rsArm64.Output -match 'composer\s+n/a') 'composer n/a on Windows'
  Assert-True ($rsArm64.Output -match 'tern\s+missing') 'tern is supported and missing on Windows arm64'

  # The per-user install directory counts before a new terminal has it on PATH.
  $ct = New-TestCase 'tern-present'
  $ternDir = Join-Path $ct.Home 'AppData\Local\Programs\Tern'
  New-Item -ItemType Directory -Path $ternDir -Force | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $ternDir 'tern.exe'), '', $Utf8NoBom)
  $rt = Invoke-PsFile $installer @('-DryRun', 'packages', 'tern') @{ DOTFILES_HOME = $ct.Home; DOTFILES_ARCH = 'amd64'; PATH = "$($ct.Bin);$Sys32" }
  Assert-Equal $rt.ExitCode 0 'tern present exit status'
  Assert-NotContains $rt.Output 'tern-install.ps1' 'a present tern is not installed again'
}

function Test-AgentConfigsWindows {
  $c = New-TestCase 'configs'
  $installer = Join-Path $RepoRoot 'install.ps1'
  $envCfg = @{ DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }

  $r = Invoke-PsFile $installer @('configs') $envCfg
  Assert-Equal $r.ExitCode 0 'configs fresh install exit status'

  $claudeDest = Join-Path $c.Home '.claude\settings.json'
  $codexDest = Join-Path $c.Home '.codex\config.toml'
  $agyDest = Join-Path $c.Home '.gemini\antigravity-cli\settings.json'

  Assert-True (Test-Path -LiteralPath $claudeDest -PathType Leaf) 'claude config created'
  Assert-True (Test-Path -LiteralPath $codexDest -PathType Leaf) 'codex config created'
  Assert-True (Test-Path -LiteralPath $agyDest -PathType Leaf) 'agy config created'

  # Verify no UTF-8 BOM
  $bytes = [System.IO.File]::ReadAllBytes($claudeDest)
  Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) 'claude config has no UTF-8 BOM'

  # Add runtime keys to agy without changing managed keys -> in sync (merged)
  $runtimeAgy = @'
{
  "$schema": "https://antigravity.google/schemas/v1/settings.json",
  "showFeedbackSurvey": false,
  "showTips": false,
  "colorScheme": "colorblind-friendly dark",
  "trustedWorkspaces": ["C:\\demo\\repo"]
}
'@
  [System.IO.File]::WriteAllText($agyDest, $runtimeAgy, $Utf8NoBom)

  $rs = Invoke-PsFile $installer @('-DryRun', 'status') $envCfg
  Assert-Contains $rs.Output 'in sync (merged)' 'status shows agy in sync (merged)'

  $r2 = Invoke-PsFile $installer @('configs') $envCfg
  Assert-Equal $r2.ExitCode 0 'configs idempotent run exit status'
  $agyBackups = @(Get-ChildItem -LiteralPath (Split-Path $agyDest -Parent) -Filter 'settings.json.backup.*')
  Assert-Equal $agyBackups.Count 0 'no backup when agy managed keys are in sync'

  # Drift showTips on agy -> back up and merge while keeping trustedWorkspaces
  $driftedAgy = $runtimeAgy.Replace('"showTips": false', '"showTips": true')
  [System.IO.File]::WriteAllText($agyDest, $driftedAgy, $Utf8NoBom)
  Start-Sleep -Seconds 1
  $r3 = Invoke-PsFile $installer @('configs') $envCfg
  Assert-Equal $r3.ExitCode 0 'configs merge on drift exit status'
  $agyBackups2 = @(Get-ChildItem -LiteralPath (Split-Path $agyDest -Parent) -Filter 'settings.json.backup.*')
  Assert-Equal $agyBackups2.Count 1 'expected 1 backup on agy drift'

  $parsed = ConvertFrom-Json ([System.IO.File]::ReadAllText($agyDest, $Utf8NoBom))
  Assert-Equal $parsed.showTips $false 'merged agy restored showTips=false'
  Assert-Equal $parsed.colorScheme 'colorblind-friendly dark' 'merged agy kept colorScheme'
  Assert-Equal (@($parsed.trustedWorkspaces)[0]) 'C:\demo\repo' 'merged agy kept trustedWorkspaces'
}

function Test-ShellProfileWindows {
  $c = New-TestCase 'shell'
  $installer = Join-Path $RepoRoot 'install.ps1'
  $envSh = @{ DOTFILES_HOME = $c.Home; PATH = "$($c.Bin);$Sys32" }

  # Existing PS 7 profile gets backed up once and wired once.
  $ps7Rc = Join-Path $c.Home 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'
  New-Item -ItemType Directory -Path (Split-Path $ps7Rc -Parent) -Force | Out-Null
  [System.IO.File]::WriteAllText($ps7Rc, "# existing profile`n", $Utf8NoBom)

  $r = Invoke-PsFile $installer @('shell') $envSh
  Assert-Equal $r.ExitCode 0 'shell install exit status'

  $genProfile = Join-Path $c.Home '.docks_profile.ps1'
  Assert-True (Test-Path -LiteralPath $genProfile -PathType Leaf) 'generated .docks_profile.ps1 exists'
  $rcText = [System.IO.File]::ReadAllText($ps7Rc, $Utf8NoBom)
  Assert-Contains $rcText '# >>> docks profile >>>' 'PS 7 profile has block'
  Assert-Contains $rcText '# existing profile' 'PS 7 profile kept original content'
  $backups = @(Get-ChildItem -LiteralPath (Split-Path $ps7Rc -Parent) -Filter 'Microsoft.PowerShell_profile.ps1.backup.*')
  Assert-Equal $backups.Count 1 'expected 1 backup of PS 7 profile'

  # Idempotent second run
  Start-Sleep -Seconds 1
  $r2 = Invoke-PsFile $installer @('shell') $envSh
  Assert-Equal $r2.ExitCode 0 'shell second run exit status'
  $backups2 = @(Get-ChildItem -LiteralPath (Split-Path $ps7Rc -Parent) -Filter 'Microsoft.PowerShell_profile.ps1.backup.*')
  Assert-Equal $backups2.Count 1 'second run created no extra profile backup'

  # Verify PATH order and telemetry env vars when sourcing profile
  New-Item -ItemType Directory -Path (Join-Path $c.Home '.bun\bin'), (Join-Path $c.Home 'AppData\Local\pnpm\bin'), (Join-Path $c.Home '.local\bin'), (Join-Path $c.Home 'AppData\Local\mise\shims') -Force | Out-Null
  $probeFile = Join-Path $c.Dir 'probe.ps1'
  $probeCode = @"
. '$ps7Rc'
Write-Output ("DNT=`$env:DO_NOT_TRACK|DT=`$env:DISABLE_TELEMETRY|MEM=`$env:CLAUDE_CODE_DISABLE_AUTO_MEMORY")
Write-Output ("PATH=`$env:PATH")
"@
  [System.IO.File]::WriteAllText($probeFile, $probeCode, $Utf8NoBom)
  $rp = Invoke-PsFile $probeFile @() @{
    DOTFILES_HOME = $c.Home
    LOCALAPPDATA  = (Join-Path $c.Home 'AppData\Local')
    PATH          = $Sys32
  }
  Assert-Equal $rp.ExitCode 0 'profile probe exit status'
  Assert-Contains $rp.Output 'DNT=1|DT=1|MEM=1' 'profile exported privacy env vars'
  $pathLine = (($rp.Output -split "`n") | Where-Object { $_.StartsWith('PATH=') } | Select-Object -First 1)
  $parts = @(($pathLine.Substring(5) -split ';') | ForEach-Object { $_.TrimEnd('\', '/').ToLowerInvariant() })
  $idxBun = [Array]::IndexOf($parts, (Join-Path $c.Home '.bun\bin').ToLowerInvariant())
  $idxPnpm = [Array]::IndexOf($parts, (Join-Path $c.Home 'AppData\Local\pnpm\bin').ToLowerInvariant())
  $idxLocal = [Array]::IndexOf($parts, (Join-Path $c.Home '.local\bin').ToLowerInvariant())
  $idxMise = [Array]::IndexOf($parts, (Join-Path $c.Home 'AppData\Local\mise\shims').ToLowerInvariant())
  Assert-True ($idxBun -ge 0 -and $idxPnpm -gt $idxBun -and $idxLocal -gt $idxPnpm -and $idxMise -gt $idxLocal) 'Windows PATH order is bun > pnpm > .local\bin > mise\shims'
}

function Test-BootstrapWindows {
  if ($null -eq $script:GitCmd) {
    Write-Host 'SKIP: bootstrap test (git unavailable)'
    return
  }
  $assets = Join-Path $Work 'assets'
  New-Item -ItemType Directory -Path $assets -Force | Out-Null
  $tag = 'v0.0.0-test'
  $archive = Join-Path $assets "dotfiles-$tag.tar.gz"

  # Build archive from working tree using a temporary git index
  $tmpIdx = Join-Path $Work 'archive.index'
  $prevIdx = [Environment]::GetEnvironmentVariable('GIT_INDEX_FILE', 'Process')
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    [Environment]::SetEnvironmentVariable('GIT_INDEX_FILE', $tmpIdx, 'Process')
    & $script:GitCmd.Source -C $RepoRoot add -A
    if ($LASTEXITCODE -ne 0) { throw "git add failed (exit code $LASTEXITCODE)" }
    $tree = (& $script:GitCmd.Source -C $RepoRoot write-tree).Trim()
    if ($LASTEXITCODE -ne 0) { throw "git write-tree failed (exit code $LASTEXITCODE)" }
    & $script:GitCmd.Source -C $RepoRoot archive --format=tar.gz --prefix="dotfiles-$tag/" -o $archive $tree
    if ($LASTEXITCODE -ne 0) { throw "git archive failed (exit code $LASTEXITCODE)" }
  } finally {
    $ErrorActionPreference = $prevPref
    [Environment]::SetEnvironmentVariable('GIT_INDEX_FILE', $prevIdx, 'Process')
  }

  $sha = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
  $tpl = [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'release\bootstrap.ps1'), $Utf8NoBom)
  $rendered = Join-Path $Work 'boot-install.ps1'
  [System.IO.File]::WriteAllText($rendered, ($tpl.Replace('@DOTFILES_TAG@', $tag).Replace('@DOTFILES_SHA256@', $sha)), $Utf8NoBom)
  $badRendered = Join-Path $Work 'boot-tampered.ps1'
  [System.IO.File]::WriteAllText($badRendered, ($tpl.Replace('@DOTFILES_TAG@', $tag).Replace('@DOTFILES_SHA256@', ('0' * 64))), $Utf8NoBom)

  $baseUrl = ([Uri]($assets + '\')).AbsoluteUri

  # Valid download + unpack + list
  $cb = New-TestCase 'boot-ok'
  $rb = Invoke-PsFile $rendered @('-DryRun', 'list') @{
    DOTFILES_HOME        = $cb.Home
    DOTFILES_RELEASE_URL = $baseUrl
    DOTFILES_ARCH        = 'amd64'
    PATH                 = $Sys32
  }
  Assert-Equal $rb.ExitCode 0 'bootstrap valid exit status'
  Assert-Contains $rb.Output 'SHA-256 is correct' 'bootstrap verified SHA-256'
  Assert-Contains $rb.Output 'Platform: windows' 'bootstrap ran unpacked install.ps1'

  # Cached archive reuse with unreachable URL
  $rb2 = Invoke-PsFile $rendered @('-DryRun', 'list') @{
    DOTFILES_HOME        = $cb.Home
    DOTFILES_RELEASE_URL = 'file:///Z:/nonexistent-dotfiles-cache/'
    DOTFILES_ARCH        = 'amd64'
    PATH                 = $Sys32
  }
  Assert-Equal $rb2.ExitCode 0 'bootstrap cache reuse exit status'
  Assert-Contains $rb2.Output 'using verified cached archive' 'bootstrap reused verified cache'

  # Tampered cache must not be trusted
  $cachedArchive = Join-Path $cb.Home ".cache\dotfiles-install\release\dotfiles-$tag.tar.gz"
  [System.IO.File]::WriteAllText($cachedArchive, 'tampered', $Utf8NoBom)
  $rb3 = Invoke-PsFile $rendered @('-DryRun', 'list') @{
    DOTFILES_HOME        = $cb.Home
    DOTFILES_RELEASE_URL = 'file:///Z:/nonexistent-dotfiles-cache/'
    DOTFILES_ARCH        = 'amd64'
    PATH                 = $Sys32
  }
  Assert-True ($rb3.ExitCode -ne 0) 'bootstrap rejects tampered cache when offline'

  # Wrong SHA-256 never unpacks
  $ct = New-TestCase 'boot-tampered'
  $rt = Invoke-PsFile $badRendered @('-DryRun', 'list') @{
    DOTFILES_HOME        = $ct.Home
    DOTFILES_RELEASE_URL = $baseUrl
    PATH                 = $Sys32
  }
  Assert-True ($rt.ExitCode -ne 0) 'bootstrap rejects tampered SHA-256'
  Assert-Contains $rt.Output 'integrity check failed' 'bootstrap reports integrity failure'
  Assert-True (-not (Test-Path -LiteralPath (Join-Path $ct.Home ".cache\dotfiles-install\release\dotfiles-$tag"))) 'tampered archive was not unpacked'

  # Unrendered template rejects itself
  $cu = New-TestCase 'boot-unrendered'
  $ru = Invoke-PsFile (Join-Path $RepoRoot 'release\bootstrap.ps1') @('-DryRun', 'list') @{
    DOTFILES_HOME = $cu.Home
    PATH          = $Sys32
  }
  Assert-True ($ru.ExitCode -ne 0) 'unrendered bootstrap.ps1 exits non-zero'
  Assert-Contains $ru.Output 'this is the template release/bootstrap.ps1' 'unrendered bootstrap explains error'

  # HTTP release URL rejected
  $ch = New-TestCase 'boot-http'
  $rh = Invoke-PsFile $rendered @('-DryRun', 'list') @{
    DOTFILES_HOME        = $ch.Home
    DOTFILES_RELEASE_URL = 'http://example.com/'
    PATH                 = $Sys32
  }
  Assert-True ($rh.ExitCode -ne 0) 'bootstrap rejects http:// URL'
  Assert-Contains $rh.Output 'DOTFILES_RELEASE_URL must start with https://' 'bootstrap reports https rule'
}

Test-PowerShellSyntax
Test-CliAndGuards
Test-DryRunAndGroups
Test-AgentConfigsWindows
Test-ShellProfileWindows
Test-BootstrapWindows

Write-Host "Work directory (kept, not deleted): $Work"
if ($script:Failures -ne 0) {
  [Console]::Error.WriteLine("$($script:Failures) windows check(s) failed")
  exit 1
}
Write-Host 'windows tests passed'
