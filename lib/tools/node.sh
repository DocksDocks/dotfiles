# shellcheck shell=bash
# Tool: Node.js LTS through mise. Cross-OS.
# Depends on local_bin_dir from lib/tools/uv.sh. The functions use USER_HOME,
# never HOME.

mise_bin() {
  printf '%s\n' "$(local_bin_dir)/mise"
}

mise_shims_dir() {
  printf '%s\n' "$USER_HOME/.local/share/mise/shims"
}

mise_cmd() {
  if [ -x "$(mise_bin)" ]; then
    printf '%s\n' "$(mise_bin)"
  else
    command -v mise
  fi
}

tool_node_present() {
  local mise

  mise="$(mise_cmd)" || return 1
  env "HOME=$USER_HOME" "$mise" where node >/dev/null 2>&1
}

# mise.run installs the mise binary to MISE_INSTALL_PATH without editing rc
# files. MISE_INSTALL_HELP=0 suppresses post-install activation hints.
tool_node_install() {
  local bin bin_dir installer mise

  bin="$(mise_bin)"
  bin_dir="$(local_bin_dir)"
  if [ ! -x "$bin" ] && ! have mise; then
    installer="$(cache_file mise-install.sh)"
    download https://mise.run "$installer" || return 1
    run env "HOME=$USER_HOME" "MISE_INSTALL_PATH=$bin" MISE_INSTALL_HELP=0 sh "$installer" || return 1
    path_prepend "$bin_dir"
  fi
  mise="$(mise_cmd)" || mise="$bin"
  run env "HOME=$USER_HOME" "$mise" use -g node@lts || return 1
  path_prepend "$bin_dir"
  path_prepend "$(mise_shims_dir)"
}
