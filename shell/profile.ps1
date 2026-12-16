# Shared interactive PowerShell profile for Windows (PS 5.1+ and PS 7+).
# install.ps1 copies this file to ~\.docks_profile.ps1 and sources it from
# the PowerShell profile files. Do not edit ~/.docks_profile.ps1 by hand.

$_dotfilesHome = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { $HOME }
$env:BUN_INSTALL = Join-Path $_dotfilesHome '.bun'
$env:PNPM_HOME = if ($env:LOCALAPPDATA) {
  Join-Path $env:LOCALAPPDATA 'pnpm'
} else {
  Join-Path $_dotfilesHome '.pnpm'
}

& {
  function Add-DotfilesPathPrepend {
    param([string]$Dir)
    if ([string]::IsNullOrWhiteSpace($Dir) -or -not (Test-Path -LiteralPath $Dir -PathType Container)) {
      return
    }
    $target = $Dir.TrimEnd('\', '/')
    $parts = @()
    if (-not [string]::IsNullOrEmpty($env:PATH)) {
      foreach ($entry in ($env:PATH -split ';')) {
        if ([string]::IsNullOrWhiteSpace($entry)) { continue }
        if ($entry.TrimEnd('\', '/') -ine $target) {
          $parts += $entry
        }
      }
    }
    $env:PATH = (@($target) + $parts) -join ';'
  }

  function Add-DotfilesPathAppend {
    param([string]$Dir)
    if ([string]::IsNullOrWhiteSpace($Dir) -or -not (Test-Path -LiteralPath $Dir -PathType Container)) {
      return
    }
    $target = $Dir.TrimEnd('\', '/')
    if (-not [string]::IsNullOrEmpty($env:PATH)) {
      foreach ($entry in ($env:PATH -split ';')) {
        if ($entry.TrimEnd('\', '/') -ieq $target) {
          return
        }
      }
    }
    $env:PATH = if ([string]::IsNullOrEmpty($env:PATH)) { $target } else { "$env:PATH;$target" }
  }

  # Android SDK tools (after system tools).
  if ($env:ANDROID_HOME) {
    Add-DotfilesPathAppend (Join-Path $env:ANDROID_HOME 'cmdline-tools\latest\bin')
    Add-DotfilesPathAppend (Join-Path $env:ANDROID_HOME 'platform-tools')
    Add-DotfilesPathAppend (Join-Path $env:ANDROID_HOME 'emulator')
  } elseif ($env:LOCALAPPDATA) {
    $androidSdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
    if (Test-Path -LiteralPath $androidSdk -PathType Container) {
      $env:ANDROID_HOME = $androidSdk
      Add-DotfilesPathAppend (Join-Path $androidSdk 'cmdline-tools\latest\bin')
      Add-DotfilesPathAppend (Join-Path $androidSdk 'platform-tools')
      Add-DotfilesPathAppend (Join-Path $androidSdk 'emulator')
    }
  }

  # Secrets stay outside the repository.
  $secretsFile = Join-Path $_dotfilesHome '.config\secrets.env'
  if (Test-Path -LiteralPath $secretsFile -PathType Leaf) {
    foreach ($rawLine in (Get-Content -LiteralPath $secretsFile -Encoding UTF8)) {
      $line = $rawLine.Trim()
      if ([string]::IsNullOrEmpty($line) -or $line.StartsWith('#')) {
        continue
      }
      if ($line -match '^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        $name = $Matches[1]
        $val = $Matches[2].Trim()
        if (($val.Length -ge 2) -and (
            ($val.StartsWith('"') -and $val.EndsWith('"')) -or
            ($val.StartsWith("'") -and $val.EndsWith("'"))
          )) {
          $val = $val.Substring(1, $val.Length - 2)
        }
        [Environment]::SetEnvironmentVariable($name, $val, 'Process')
      }
    }
  }

  # PATH precedence (last prepend wins: bun > pnpm > ~\.local\bin > Codex > mise\shims > ~\.opencode\bin).
  Add-DotfilesPathPrepend (Join-Path $_dotfilesHome '.opencode\bin')
  $miseShims = if ($env:MISE_SHIMS_DIR) {
    $env:MISE_SHIMS_DIR
  } elseif ($env:MISE_DATA_DIR) {
    Join-Path $env:MISE_DATA_DIR 'shims'
  } elseif ($env:XDG_DATA_HOME) {
    Join-Path $env:XDG_DATA_HOME 'mise\shims'
  } elseif ($env:LOCALAPPDATA) {
    Join-Path $env:LOCALAPPDATA 'mise\shims'
  } else {
    Join-Path $_dotfilesHome '.local\share\mise\shims'
  }
  Add-DotfilesPathPrepend $miseShims
  if ($env:LOCALAPPDATA) {
    Add-DotfilesPathPrepend (Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin')
  }
  Add-DotfilesPathPrepend (Join-Path $_dotfilesHome '.local\bin')
  Add-DotfilesPathPrepend $env:PNPM_HOME
  Add-DotfilesPathPrepend (Join-Path $env:PNPM_HOME 'bin')
  Add-DotfilesPathPrepend (Join-Path $env:BUN_INSTALL 'bin')
}

# Cross-tool telemetry opt-out and Claude Code debloat defaults.
# Native config files (~\.claude\settings.json, ~\.codex\config.toml,
# ~\.gemini\antigravity-cli\settings.json) carry the full settings so GUI
# hosts such as T3 Code apply them without sourcing an interactive shell.
$env:DO_NOT_TRACK = '1'
$env:DISABLE_TELEMETRY = '1'
$env:DISABLE_ERROR_REPORTING = '1'
$env:DISABLE_FEEDBACK_COMMAND = '1'
$env:CLAUDE_CODE_DISABLE_AUTO_MEMORY = '1'
$env:CLAUDE_CODE_DISABLE_BUNDLED_SKILLS = '1'
$env:CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY = '1'
$env:CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL = '1'
$env:ENABLE_CLAUDEAI_MCP_SERVERS = 'false'

function pf {
  $h = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { $HOME }
  Set-Location (Join-Path $h 'projects')
}

function claude {
  $cmd = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($null -eq $cmd) {
    throw 'claude is not installed or not on PATH'
  }
  & $cmd.Source --thinking-display summarized @args
}

function clauded {
  $cmd = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($null -eq $cmd) {
    throw 'claude is not installed or not on PATH'
  }
  & $cmd.Source --dangerously-skip-permissions @args
}

# mise interactive activation (shims above cover non-interactive shells)
if (-not [Console]::IsInputRedirected) {
  $_dotfilesMise = Get-Command mise -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($null -ne $_dotfilesMise) {
    try {
      $_dotfilesMiseHook = (& $_dotfilesMise.Source activate pwsh 2>$null | Out-String)
      if (-not [string]::IsNullOrWhiteSpace($_dotfilesMiseHook)) {
        Invoke-Expression $_dotfilesMiseHook
      }
    } catch {
    }
  }
}
