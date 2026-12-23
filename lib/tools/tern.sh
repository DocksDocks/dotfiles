# shellcheck shell=bash
# Tool: Tern (Stencil Labs) through the official installer. Cross-OS.
# Depends on local_bin_dir from lib/tools/uv.sh. The functions use USER_HOME,
# never HOME.

# Linux: the installer unpacks into ~/.local/share/tern/build and links `tern`
# into ~/.local/bin; a portable build makes the same link. "-x" follows the
# link, so a link to a deleted build does not count. macOS: Tern.app links the
# command only at its first launch, so the app bundle counts too.
tool_tern_present() {
  if have tern || [ -x "$(local_bin_dir)/tern" ] ||
    [ -x "$USER_HOME/.local/share/tern/build/tern" ]; then
    return 0
  fi
  if [ -z "${DOTFILES_OS:-}" ] && [ -d /Applications/Tern.app ]; then
    return 0
  fi
  [ -d "$USER_HOME/Applications/Tern.app" ]
}

# The installer checks the build against a signed manifest and edits no rc
# file. It prints a command that edits one when the bin directory is not on
# PATH, so the directory goes on PATH first.
tool_tern_install() {
  local bin_dir installer

  bin_dir="$(local_bin_dir)"
  installer="$(cache_file tern-install.sh)"
  download https://stencil.so/tern.sh "$installer" || return 1
  path_prepend "$bin_dir"
  run env "HOME=$USER_HOME" "TERN_BIN_DIR=$bin_dir" sh "$installer"
}
