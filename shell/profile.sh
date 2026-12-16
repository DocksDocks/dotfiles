# shellcheck shell=sh
# Shared interactive shell profile for bash and zsh (POSIX sh syntax).
# install.sh builds ~/.docks_profile from this file: it puts the content of
# profile.linux.sh or profile.macos.sh in place of the @os-profile@ line.

# Put an existing directory first in PATH. An earlier copy of the directory
# is removed, so PATH never gets a duplicate and the precedence stays fixed
# (for example when ~/.profile already added ~/.local/bin).
_dotfiles_path_prepend() {
  [ -d "$1" ] || return 0
  _dotfiles_path=":$PATH:"
  case "$_dotfiles_path" in
    *":$1:"*)
      _dotfiles_path="${_dotfiles_path%%:"$1":*}:${_dotfiles_path#*:"$1":}"
      ;;
  esac
  _dotfiles_path="${_dotfiles_path#:}"
  _dotfiles_path="${_dotfiles_path%:}"
  PATH="$1${_dotfiles_path:+:$_dotfiles_path}"
}

# Append a directory to PATH when it exists and is not in PATH yet.
_dotfiles_path_append() {
  [ -d "$1" ] || return 0
  case ":$PATH:" in
    *":$1:"*) ;;
    *) PATH="${PATH:+$PATH:}$1" ;;
  esac
}

# OS-specific settings. They set PNPM_HOME, and ANDROID_HOME when the SDK exists.
# @os-profile@

# Android SDK tools (after the system tools).
if [ -n "${ANDROID_HOME:-}" ]; then
  _dotfiles_path_append "$ANDROID_HOME/cmdline-tools/latest/bin"
  _dotfiles_path_append "$ANDROID_HOME/platform-tools"
  _dotfiles_path_append "$ANDROID_HOME/emulator"
fi

# Secrets stay outside the repository.
# shellcheck source=/dev/null # The file is user-specific and not in the repository.
[ -r "$HOME/.config/secrets.env" ] && . "$HOME/.config/secrets.env"

# Cross-tool telemetry opt-out and Claude Code debloat defaults.
# Native config files (~/.claude/settings.json, ~/.codex/config.toml,
# ~/.gemini/antigravity-cli/settings.json) carry the full settings so GUI
# hosts such as T3 Code apply them without sourcing an interactive shell.
export DO_NOT_TRACK=1
export DISABLE_TELEMETRY=1
export DISABLE_ERROR_REPORTING=1
export DISABLE_FEEDBACK_COMMAND=1
export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1
export CLAUDE_CODE_DISABLE_BUNDLED_SKILLS=1
export CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY=1
export CLAUDE_CODE_DISABLE_OFFICIAL_MARKETPLACE_AUTOINSTALL=1
export ENABLE_CLAUDEAI_MCP_SERVERS=false
alias clauded='claude --dangerously-skip-permissions'
alias claude='claude --thinking-display summarized'
alias pf='cd "$HOME/projects"'

# PATH. The last prepend wins: bun > pnpm > ~/.local/bin > opencode.
export BUN_INSTALL="$HOME/.bun"
_dotfiles_path_prepend "$HOME/.opencode/bin"
_dotfiles_path_prepend "$HOME/.local/bin"
if [ -n "${PNPM_HOME:-}" ]; then
  _dotfiles_path_prepend "$PNPM_HOME/bin"
fi
_dotfiles_path_prepend "$BUN_INSTALL/bin"
export PATH

# nvm (put the default Node on PATH immediately; load nvm.sh on first nvm call)
export NVM_DIR="$HOME/.nvm"
_dotfiles_nvm_bin=''
if [ -s "$NVM_DIR/nvm.sh" ]; then
  _dotfiles_nvm_alias='default'
  _dotfiles_nvm_hops=0
  while [ "$_dotfiles_nvm_hops" -lt 8 ] && [ -r "$NVM_DIR/alias/$_dotfiles_nvm_alias" ]; do
    _dotfiles_nvm_next=''
    IFS= read -r _dotfiles_nvm_next <"$NVM_DIR/alias/$_dotfiles_nvm_alias" || [ -n "$_dotfiles_nvm_next" ] || break
    _dotfiles_nvm_alias="$_dotfiles_nvm_next"
    _dotfiles_nvm_hops=$((_dotfiles_nvm_hops + 1))
  done
  if [ -n "${_dotfiles_nvm_alias:-}" ] && [ -d "$NVM_DIR/versions/node/$_dotfiles_nvm_alias/bin" ]; then
    _dotfiles_nvm_bin="$NVM_DIR/versions/node/$_dotfiles_nvm_alias/bin"
  else
    case "${_dotfiles_nvm_alias:-}" in
      v[0-9]*)
        _dotfiles_nvm_ver="$(
          find "$NVM_DIR/versions/node" -maxdepth 1 -mindepth 1 2>/dev/null |
            sed 's#.*/##' |
            awk -v p="$_dotfiles_nvm_alias" '$0 == p || index($0, p ".") == 1' |
            LC_ALL=C sort -t. -k1.2,1n -k2,2n -k3,3n |
            tail -n 1
        )"
        if [ -n "$_dotfiles_nvm_ver" ] && [ -d "$NVM_DIR/versions/node/$_dotfiles_nvm_ver/bin" ]; then
          _dotfiles_nvm_bin="$NVM_DIR/versions/node/$_dotfiles_nvm_ver/bin"
        fi
        ;;
    esac
  fi
  if [ -n "$_dotfiles_nvm_bin" ]; then
    _dotfiles_path_prepend "$_dotfiles_nvm_bin"
    export PATH
    nvm() {
      unset -f nvm
      # shellcheck source=/dev/null # nvm is installed at run time.
      . "$NVM_DIR/nvm.sh"
      if [ -n "${BASH_VERSION:-}" ] && [ -s "$NVM_DIR/bash_completion" ]; then
        # shellcheck source=/dev/null # nvm is installed at run time.
        . "$NVM_DIR/bash_completion"
      fi
      nvm "$@"
    }
  else
    # shellcheck source=/dev/null # nvm is installed at run time.
    . "$NVM_DIR/nvm.sh"
    if [ -n "${BASH_VERSION:-}" ] && [ -s "$NVM_DIR/bash_completion" ]; then
      # shellcheck source=/dev/null # nvm is installed at run time.
      . "$NVM_DIR/bash_completion"
    fi
  fi
fi

# rokit
if [ -r "$HOME/.rokit/env" ]; then
  # shellcheck source=/dev/null # rokit is installed at run time.
  . "$HOME/.rokit/env"
fi

unset _dotfiles_path _dotfiles_nvm_alias _dotfiles_nvm_next _dotfiles_nvm_hops _dotfiles_nvm_bin _dotfiles_nvm_ver
unset -f _dotfiles_path_prepend _dotfiles_path_append
