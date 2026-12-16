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

# Config id, source template under REPO_ROOT, destination under USER_HOME,
# and sync mode ("replace" or "merge-json").
agent_config_pairs() {
  cat <<'EOF'
claude|agents/claude/settings.json|.claude/settings.json|replace
codex|agents/codex/config.toml|.codex/config.toml|replace
agy|agents/agy/settings.json|.gemini/antigravity-cli/settings.json|merge-json
EOF
}

# Print Python 3 command when available; used for merge-json config sync.
agent_python_cmd() {
  if have python3; then
    command -v python3
  elif [ -x "$(local_bin_dir)/python3" ]; then
    printf '%s\n' "$(local_bin_dir)/python3"
  else
    return 1
  fi
}

# Return 0 when every key/nested dict value in JSON template <src> exists with
# the same type and value inside JSON file <dest>. Quiet.
agent_json_in_sync() {
  local src="$1" dest="$2" py

  [ -f "$dest" ] || return 1
  if cmp -s "$src" "$dest"; then
    return 0
  fi
  py="$(agent_python_cmd)" || return 1
  "$py" - "$src" "$dest" 2>/dev/null <<'PY'
import json
import sys


def subset_matches(want, have):
    if not isinstance(want, dict) or not isinstance(have, dict):
        return False
    for key, value in want.items():
        if key not in have:
            return False
        actual = have[key]
        if isinstance(value, dict):
            if not isinstance(actual, dict) or not subset_matches(value, actual):
                return False
        elif type(actual) is not type(value) or actual != value:
            return False
    return True


try:
    with open(sys.argv[1], 'rb') as f:
        want = json.load(f)
    with open(sys.argv[2], 'rb') as f:
        have = json.load(f)
except Exception:
    sys.exit(1)

sys.exit(0 if subset_matches(want, have) else 1)
PY
}

# Deep-merge managed JSON keys from <src> onto existing <dest> and write to
# <out> with mode 0600, preserving unknown runtime keys in <dest>.
agent_json_merge_to() {
  local src="$1" dest="$2" out="$3" py

  py="$(agent_python_cmd)" || return 1
  "$py" - "$src" "$dest" "$out" <<'PY'
import json
import os
import sys


def deep_merge(base, overlay):
    result = dict(base)
    for key, value in overlay.items():
        if isinstance(value, dict) and isinstance(result.get(key), dict):
            result[key] = deep_merge(result[key], value)
        else:
            result[key] = value
    return result


with open(sys.argv[1], 'rb') as f:
    want = json.load(f)
if not isinstance(want, dict):
    sys.stderr.write(f'error: {sys.argv[1]} must be a JSON object\n')
    sys.exit(1)

cur = {}
try:
    with open(sys.argv[2], 'rb') as f:
        loaded = json.load(f)
    if isinstance(loaded, dict):
        cur = loaded
    else:
        sys.stderr.write(
            f'warning: invalid JSON in {sys.argv[2]}; replacing with template defaults\n'
        )
except (OSError, json.JSONDecodeError):
    sys.stderr.write(
        f'warning: invalid JSON in {sys.argv[2]}; replacing with template defaults\n'
    )

merged = deep_merge(cur, want)
fd = os.open(sys.argv[3], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, 'w', encoding='utf-8') as f:
    f.write(json.dumps(merged, indent=2) + '\n')
PY
}

agent_config_in_sync() {
  local src="$1" dest="$2" mode="${3:-replace}"

  case "$mode" in
    merge-json) agent_json_in_sync "$src" "$dest" ;;
    *) [ -f "$dest" ] && cmp -s "$src" "$dest" ;;
  esac
}

# Sync every tracked agent config file from agents/ into USER_HOME.
# Replace-mode files require exact content match; merge-json preserves local
# runtime keys while keeping managed settings in sync.
install_agent_configs() {
  local cid src_rel dest_rel mode id src dest dest_dir label existed staged

  while IFS='|' read -r cid src_rel dest_rel mode; do
    [ -n "$cid" ] || continue
    id="config:$cid"
    src="$REPO_ROOT/$src_rel"
    dest="$USER_HOME/$dest_rel"
    dest_dir="${dest%/*}"
    label="Agent config $dest"

    defer_step "$label"
    if [ ! -r "$src" ]; then
      warn "missing agent config template: $src"
      record_result "$id" "$label" failed - 'missing template'
      end_step
      continue
    fi
    if agent_config_in_sync "$src" "$dest" "$mode"; then
      quiet_add "config:$cid"
      record_result "$id" "$label" present -
      end_step
      continue
    fi
    if [ ! -d "$dest_dir" ]; then
      if ! run mkdir -p "$dest_dir"; then
        record_result "$id" "$label" failed - 'mkdir failed'
        end_step
        continue
      fi
    fi
    existed=0
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      existed=1
    fi
    if ! backup_file "$dest"; then
      record_result "$id" "$label" failed - 'backup failed'
      end_step
      continue
    fi
    if [ "$mode" = merge-json ] && [ "$existed" = 1 ]; then
      if agent_python_cmd >/dev/null 2>&1; then
        staged="$(cache_file "agent-config-$cid.json")"
        if [ "$DRY_RUN" = 1 ]; then
          log "Plan: merge managed JSON keys from $src_rel into $dest"
          if run install -m 0600 "$staged" "$dest"; then
            record_result "$id" "$label" planned -
          else
            record_result "$id" "$label" failed - 'dry-run failed'
          fi
        else
          out_flush
          if mkdir -p "$CACHE_DIR" &&
            agent_json_merge_to "$src" "$dest" "$staged" &&
            run install -m 0600 "$staged" "$dest"; then
            log "Updated $dest (merged managed keys; backup: $(backup_path "$dest"))"
            record_result "$id" "$label" installed - merged
          else
            record_result "$id" "$label" failed - 'merge failed'
          fi
        fi
        end_step
        continue
      fi
      warn "python3 is missing; replacing $dest instead of merging JSON keys"
    fi
    if run install -m 0600 "$src" "$dest"; then
      if [ "$DRY_RUN" = 1 ]; then
        record_result "$id" "$label" planned -
      elif [ "$existed" = 1 ]; then
        log "Updated $dest (backup: $(backup_path "$dest"))"
        record_result "$id" "$label" installed - updated
      else
        log "Created $dest"
        record_result "$id" "$label" installed -
      fi
    else
      record_result "$id" "$label" failed - 'install failed'
    fi
    end_step
  done < <(agent_config_pairs)
  return 0
}

# Print per-file sync status for tracked agent configs (read-only).
status_agent_configs() {
  local cid src_rel dest_rel mode src dest state color

  while IFS='|' read -r cid src_rel dest_rel mode; do
    [ -n "$cid" ] || continue
    src="$REPO_ROOT/$src_rel"
    dest="$USER_HOME/$dest_rel"
    if [ -r "$src" ] && agent_config_in_sync "$src" "$dest" "$mode"; then
      if [ "$mode" = merge-json ] && ! cmp -s "$src" "$dest"; then
        state='in sync (merged)'
      else
        state='in sync'
      fi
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
