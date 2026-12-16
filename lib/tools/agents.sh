# shellcheck shell=bash
# Tools: Claude Code, Codex CLI, Antigravity CLI (agy), and their raw configs.
# Cross-OS. The functions use USER_HOME, never HOME.

tool_claude_present() {
  [ -x "$(local_bin_dir)/claude" ] || have claude
}

# The native Claude Code installer places the binary in ~/.local/bin and
# prints a PATH hint without editing shell rc files.
tool_claude_install() {
  local installer

  installer="$(cache_file claude-install.sh)"
  download https://claude.ai/install.sh "$installer" || return 1
  run env "HOME=$USER_HOME" bash "$installer" || return 1
  path_prepend "$(local_bin_dir)"
}

tool_codex_present() {
  [ -x "$(local_bin_dir)/codex" ] || have codex
}

# Prepending BIN_DIR to PATH makes the Codex installer skip rc-file edits, and
# CODEX_NON_INTERACTIVE=1 skips interactive prompts.
tool_codex_install() {
  local bin_dir codex_home installer

  bin_dir="$(local_bin_dir)"
  codex_home="$USER_HOME/.codex"
  installer="$(cache_file codex-install.sh)"
  download https://chatgpt.com/codex/install.sh "$installer" || return 1
  run env "HOME=$USER_HOME" "PATH=$bin_dir:$PATH" "CODEX_HOME=$codex_home" \
    "CODEX_INSTALL_DIR=$bin_dir" CODEX_NON_INTERACTIVE=1 sh "$installer" || return 1
  path_prepend "$bin_dir"
}

tool_agy_present() {
  [ -x "$(local_bin_dir)/agy" ] || have agy
}

# The Antigravity CLI installer calls "agy install --dir <dir>" without
# --skip-path or --skip-aliases, so point HOME at a throwaway directory under
# CACHE_DIR while targeting USER_HOME/.local/bin.
tool_agy_install() {
  local bin_dir fake_home installer

  bin_dir="$(local_bin_dir)"
  fake_home="$CACHE_DIR/agy-home"
  installer="$(cache_file agy-install.sh)"
  download https://antigravity.google/cli/install.sh "$installer" || return 1
  run mkdir -p "$fake_home" || return 1
  run env "HOME=$fake_home" bash "$installer" --dir "$bin_dir" || return 1
  path_prepend "$bin_dir"
}

# Source-to-destination pairs under REPO_ROOT and USER_HOME.
agent_config_pairs() {
  cat <<'EOF'
agents/claude/settings.json|.claude/settings.json
agents/codex/config.toml|.codex/config.toml
agents/agy/settings.json|.gemini/antigravity-cli/settings.json
EOF
}

agent_config_in_sync() {
  [ -f "$2" ] && cmp -s "$1" "$2"
}

tool_agent_configs_present() {
  local src_rel dest_rel src dest

  while IFS='|' read -r src_rel dest_rel; do
    src="$REPO_ROOT/$src_rel"
    dest="$USER_HOME/$dest_rel"
    [ -r "$src" ] || return 1
    agent_config_in_sync "$src" "$dest" || return 1
  done < <(agent_config_pairs)
}

tool_agent_configs_install() {
  local src_rel dest_rel src dest dest_dir existed

  while IFS='|' read -r src_rel dest_rel; do
    src="$REPO_ROOT/$src_rel"
    dest="$USER_HOME/$dest_rel"
    dest_dir="${dest%/*}"
    if [ ! -r "$src" ]; then
      warn "missing agent config template: $src"
      return 1
    fi
    if agent_config_in_sync "$src" "$dest"; then
      continue
    fi
    if [ ! -d "$dest_dir" ]; then
      run mkdir -p "$dest_dir" || return 1
    fi
    existed=0
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      existed=1
    fi
    backup_file "$dest" || return 1
    run install -m 0600 "$src" "$dest" || return 1
    if [ "$DRY_RUN" != 1 ]; then
      if [ "$existed" = 1 ]; then
        log "Updated $dest (backup: $(backup_path "$dest"))"
      else
        log "Created $dest"
      fi
    fi
  done < <(agent_config_pairs)
  return 0
}

# Print per-file sync status for tracked agent configs (read-only).
status_agent_configs() {
  local src_rel dest_rel src dest state color

  while IFS='|' read -r src_rel dest_rel; do
    src="$REPO_ROOT/$src_rel"
    dest="$USER_HOME/$dest_rel"
    if [ -f "$dest" ] && [ -r "$src" ] && cmp -s "$src" "$dest"; then
      state='in sync'
      color=32
    elif [ -e "$dest" ] || [ -L "$dest" ]; then
      state='drifted'
      color=33
    else
      state='missing'
      color=33
    fi
    printf '  %-48s ' "$dest"
    paint out "$color" "$state"
    printf '\n'
  done < <(agent_config_pairs)
}
