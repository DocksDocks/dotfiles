#!/usr/bin/env bash
# Tests for agent CLI config templates and agent config helpers.
# Validates JSON/TOML syntax, fresh install (mode 0600), idempotency,
# merge-json preservation of runtime keys, selective backups on drift, and
# dry-run isolation. The test never deletes files; it leaves its work
# directory in TMPDIR.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/agent-configs.XXXXXX")"
failures=0

# Globals required by lib/core.sh, lib/report.sh, and lib/tools/*.sh.
# shellcheck disable=SC2034  # Read by sourced lib/core.sh and lib/tools/*.sh.
REPO_ROOT="$repo_root"
# shellcheck disable=SC2034  # Read by sourced lib/core.sh and lib/tools/*.sh.
DRY_RUN=0
# shellcheck disable=SC2034  # Read by sourced lib/core.sh and lib/tools/*.sh.
USER_HOME="$work/home"
# shellcheck disable=SC2034  # Read by sourced lib/core.sh and lib/tools/*.sh.
CACHE_DIR="$USER_HOME/.cache/dotfiles-install"
# shellcheck disable=SC2034  # Read by sourced lib/core.sh and lib/tools/*.sh.
RUN_TIMESTAMP='20260101-000000'

# shellcheck source=../lib/core.sh
. "$repo_root/lib/core.sh"
# shellcheck source=../lib/report.sh
. "$repo_root/lib/report.sh"
# shellcheck source=../lib/tools/uv.sh
. "$repo_root/lib/tools/uv.sh"
# shellcheck source=../lib/tools/agents.sh
. "$repo_root/lib/tools/agents.sh"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

count_backups() {
  local count=0 file

  for file in "$1".backup.*; do
    [ -e "$file" ] && count=$((count + 1))
  done
  printf '%s\n' "$count"
}

file_mode() {
  if stat -c '%a' "$1" >/dev/null 2>&1; then
    stat -c '%a' "$1"
  else
    stat -f '%Lp' "$1"
  fi
}

all_configs_in_sync() {
  local _cid src_rel dest_rel mode

  while IFS='|' read -r _cid src_rel dest_rel mode; do
    agent_config_in_sync "$repo_root/$src_rel" "$USER_HOME/$dest_rel" "$mode" || return 1
  done < <(agent_config_pairs)
}

validate_templates() {
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'SKIP: python3 unavailable; skipping JSON/TOML syntax validation\n'
    return 0
  fi

  if ! python3 - "$repo_root/agents/claude/settings.json" "$repo_root/agents/agy/settings.json" <<'PY'; then
import json
import sys

with open(sys.argv[1], 'rb') as f:
    claude = json.load(f)
assert claude['autoMemoryEnabled'] is False
assert claude['disableBundledSkills'] is True
assert claude['disableClaudeAiConnectors'] is True
assert claude['syncClaudeAiSkills'] is False
assert claude['syncClaudeAiPlugins'] is False
env = claude['env']
assert env['DISABLE_TELEMETRY'] == '1'
assert env['DO_NOT_TRACK'] == '1'
assert env['CLAUDE_CODE_DISABLE_AUTO_MEMORY'] == '1'
assert 'CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC' not in env
assert 'DISABLE_AUTOUPDATER' not in env
assert 'CLAUDE_CODE_DISABLE_CLAUDE_MDS' not in env

with open(sys.argv[2], 'rb') as f:
    agy = json.load(f)
assert agy['showFeedbackSurvey'] is False
assert agy['showTips'] is False
assert 'enableTelemetry' not in agy
PY
    fail 'JSON validation or invariant check failed for agent settings templates'
  fi

  if ! python3 - "$repo_root/agents/codex/config.toml" <<'PY'; then
import sys
try:
    import tomllib
except ImportError:
    sys.exit(0)

with open(sys.argv[1], 'rb') as f:
    c = tomllib.load(f)
assert c['analytics']['enabled'] is False
assert c['otel']['metrics_exporter'] == 'none'
assert c['feedback']['enabled'] is False
assert c['memories']['generate_memories'] is False
assert c['memories']['use_memories'] is False
assert c['features']['memories'] is False
assert c['skills']['bundled']['enabled'] is False
assert c['skills']['include_instructions'] is False
assert c['plugins']['_default']['enabled'] is False
assert c['apps']['_default']['enabled'] is False
PY
    fail 'TOML validation or invariant check failed for agents/codex/config.toml'
  fi
}

test_fresh_and_idempotent() {
  local _cid src_rel dest_rel mode src dest

  mkdir -p "$USER_HOME"
  if all_configs_in_sync; then
    fail 'fresh home: agent_config_in_sync returned 0 before install'
  fi

  install_agent_configs >/dev/null || fail 'fresh home: install_agent_configs failed'

  if ! all_configs_in_sync; then
    fail 'fresh home: agent_config_in_sync returned non-zero after install'
  fi

  while IFS='|' read -r _cid src_rel dest_rel mode; do
    src="$repo_root/$src_rel"
    dest="$USER_HOME/$dest_rel"
    if [ ! -f "$dest" ]; then
      fail "fresh home: missing installed file $dest_rel"
      continue
    fi
    cmp -s "$src" "$dest" || fail "fresh home: $dest_rel differs from $src_rel"
    [ "$(file_mode "$dest")" = 600 ] || fail "fresh home: $dest_rel mode is not 600"
    [ "$(count_backups "$dest")" = 0 ] || fail "fresh home: $dest_rel got an unexpected backup"
  done < <(agent_config_pairs)

  # Second run must change nothing and create no backups.
  RUN_TIMESTAMP='20260101-000001'
  install_agent_configs >/dev/null || fail 'second run: install_agent_configs failed'
  while IFS='|' read -r _cid _src_rel dest_rel _mode; do
    dest="$USER_HOME/$dest_rel"
    [ "$(count_backups "$dest")" = 0 ] || fail "second run: $dest_rel created a backup"
  done < <(agent_config_pairs)
}

test_agy_merge_json() {
  local agy_src="$repo_root/agents/agy/settings.json"
  local agy_dest="$USER_HOME/.gemini/antigravity-cli/settings.json"
  local status_out

  if ! command -v python3 >/dev/null 2>&1; then
    printf 'SKIP: python3 unavailable; skipping agy merge-json tests\n'
    return 0
  fi

  # Case A: runtime keys added while managed keys still match template -> no rewrite.
  cat >"$agy_dest" <<'EOF'
{
  "$schema": "https://antigravity.google/schemas/v1/settings.json",
  "showFeedbackSurvey": false,
  "showTips": false,
  "colorScheme": "colorblind-friendly dark",
  "trustedWorkspaces": ["/tmp/demo"]
}
EOF
  if ! agent_config_in_sync "$agy_src" "$agy_dest" merge-json; then
    fail 'agy merge-json: reported out of sync when only runtime keys were added'
  fi
  status_out="$(NO_COLOR=1 status_agent_configs)"
  printf '%s\n' "$status_out" | grep -Fq 'in sync (merged)' ||
    fail 'agy merge-json: status did not report "in sync (merged)"'

  RUN_TIMESTAMP='20260101-000002'
  install_agent_configs >/dev/null || fail 'agy merge-json case A: install failed'
  [ "$(count_backups "$agy_dest")" = 0 ] || fail 'agy merge-json case A: created unexpected backup'

  # Case B: managed key drifted alongside runtime keys -> back up and merge.
  cat >"$agy_dest" <<'EOF'
{
  "$schema": "https://antigravity.google/schemas/v1/settings.json",
  "showFeedbackSurvey": false,
  "showTips": true,
  "colorScheme": "colorblind-friendly dark",
  "trustedWorkspaces": ["/tmp/demo"]
}
EOF
  if agent_config_in_sync "$agy_src" "$agy_dest" merge-json; then
    fail 'agy merge-json case B: failed to detect drifted managed key'
  fi
  status_out="$(NO_COLOR=1 status_agent_configs)"
  printf '%s\n' "$status_out" | grep -Fq 'drifted' ||
    fail 'agy merge-json case B: status did not report "drifted"'

  RUN_TIMESTAMP='20260101-000003'
  install_agent_configs >/dev/null || fail 'agy merge-json case B: install failed'
  [ "$(count_backups "$agy_dest")" = 1 ] || fail 'agy merge-json case B: expected 1 backup'
  [ "$(file_mode "$agy_dest")" = 600 ] || fail 'agy merge-json case B: mode is not 600'
  agent_config_in_sync "$agy_src" "$agy_dest" merge-json || fail 'agy merge-json case B: still out of sync after merge'

  if ! python3 - "$agy_dest" <<'PY'; then
import json
import sys

with open(sys.argv[1], 'rb') as f:
    data = json.load(f)
assert data['showFeedbackSurvey'] is False
assert data['showTips'] is False
assert data['colorScheme'] == 'colorblind-friendly dark'
assert data['trustedWorkspaces'] == ['/tmp/demo']
PY
    fail 'agy merge-json case B: merged output lost runtime keys or missed managed updates'
  fi

  # Case C: corrupt JSON -> back up and recover cleanly with template defaults.
  printf '{broken\n' >"$agy_dest"
  if agent_config_in_sync "$agy_src" "$agy_dest" merge-json; then
    fail 'agy merge-json case C: invalid JSON reported in sync'
  fi
  RUN_TIMESTAMP='20260101-000004'
  install_agent_configs >/dev/null 2>&1 || fail 'agy merge-json case C: install failed'
  [ "$(count_backups "$agy_dest")" = 2 ] || fail 'agy merge-json case C: expected backup of invalid JSON'
  [ "$(file_mode "$agy_dest")" = 600 ] || fail 'agy merge-json case C: mode is not 600'
  agent_config_in_sync "$agy_src" "$agy_dest" merge-json || fail 'agy merge-json case C: not in sync after recovery'
}

test_selective_backup_on_drift() {
  local claude_dest="$USER_HOME/.claude/settings.json"
  local codex_dest="$USER_HOME/.codex/config.toml"
  local agy_dest="$USER_HOME/.gemini/antigravity-cli/settings.json"
  local agy_backups_before claude_old='{"drifted": "claude"}' codex_old='# drifted codex' backup

  agy_backups_before="$(count_backups "$agy_dest")"
  printf '%s\n' "$claude_old" >"$claude_dest"
  printf '%s\n' "$codex_old" >"$codex_dest"

  if all_configs_in_sync; then
    fail 'drift: all_configs_in_sync returned 0 on drifted configs'
  fi

  RUN_TIMESTAMP='20260101-000005'
  install_agent_configs >/dev/null || fail 'drift: install_agent_configs failed'

  if ! all_configs_in_sync; then
    fail 'drift: all_configs_in_sync returned non-zero after sync'
  fi

  cmp -s "$repo_root/agents/claude/settings.json" "$claude_dest" || fail 'drift: claude config not restored'
  cmp -s "$repo_root/agents/codex/config.toml" "$codex_dest" || fail 'drift: codex config not restored'

  [ "$(count_backups "$claude_dest")" = 1 ] || fail 'drift: expected 1 backup for claude'
  [ "$(count_backups "$codex_dest")" = 1 ] || fail 'drift: expected 1 backup for codex'
  [ "$(count_backups "$agy_dest")" = "$agy_backups_before" ] || fail 'drift: unchanged agy config got an extra backup'

  for backup in "$claude_dest".backup.*; do
    [ "$(cat "$backup")" = "$claude_old" ] || fail 'drift: claude backup does not hold drifted content'
  done
  for backup in "$codex_dest".backup.*; do
    [ "$(cat "$backup")" = "$codex_old" ] || fail 'drift: codex backup does not hold drifted content'
  done
}

test_dry_run_isolation() {
  local saved_home="$USER_HOME" saved_cache="$CACHE_DIR"
  local dry_home="$work/dry-home"
  local claude_dest="$dry_home/.claude/settings.json"
  local agy_dest="$dry_home/.gemini/antigravity-cli/settings.json"
  local claude_marker='{"dry_run_marker": true}'
  local agy_marker='{"showTips": true, "keep": 1}'
  local out="$work/dry-run.log"

  USER_HOME="$dry_home"
  CACHE_DIR="$USER_HOME/.cache/dotfiles-install"
  mkdir -p "${claude_dest%/*}" "${agy_dest%/*}"
  printf '%s\n' "$claude_marker" >"$claude_dest"
  printf '%s\n' "$agy_marker" >"$agy_dest"

  DRY_RUN=1
  RUN_TIMESTAMP='20260101-000006'
  install_agent_configs >"$out" 2>&1 || fail 'dry-run: install_agent_configs failed'
  DRY_RUN=0

  grep -Fq '[dry-run] cp -p' "$out" || fail 'dry-run: output lacks backup dry-run command'
  grep -Fq '[dry-run] install -m 0600' "$out" || fail 'dry-run: output lacks install dry-run command'
  grep -Fq 'Plan: merge managed JSON keys from agents/agy/settings.json' "$out" ||
    fail 'dry-run: output lacks merge-json plan log'
  [ "$(cat "$claude_dest")" = "$claude_marker" ] || fail 'dry-run: modified claude config'
  [ "$(cat "$agy_dest")" = "$agy_marker" ] || fail 'dry-run: modified agy config'
  [ "$(count_backups "$claude_dest")" = 0 ] || fail 'dry-run: created backup for claude'
  [ "$(count_backups "$agy_dest")" = 0 ] || fail 'dry-run: created backup for agy'
  [ ! -e "$CACHE_DIR/agent-config-agy.json" ] || fail 'dry-run: staged merged file into cache'

  USER_HOME="$saved_home"
  CACHE_DIR="$saved_cache"
}

validate_templates
test_fresh_and_idempotent
test_agy_merge_json
test_selective_backup_on_drift
test_dry_run_isolation

printf 'Work directory (kept, not deleted): %s\n' "$work"
if [ "$failures" -ne 0 ]; then
  printf '%s agent-configs check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'agent-configs tests passed\n'
