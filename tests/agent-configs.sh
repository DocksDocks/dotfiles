#!/usr/bin/env bash
# Tests for agent CLI config templates and tool_agent_configs_* helpers.
# Validates JSON/TOML syntax, fresh install (mode 0600), idempotency, selective
# backups on drift, and dry-run isolation. The test never deletes files; it
# leaves its work directory in TMPDIR.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/agent-configs.XXXXXX")"
failures=0

# Globals required by lib/core.sh and lib/tools/*.sh.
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
  local src_rel dest_rel src dest

  mkdir -p "$USER_HOME"
  if tool_agent_configs_present; then
    fail 'fresh home: tool_agent_configs_present returned 0 before install'
  fi

  tool_agent_configs_install >/dev/null || fail 'fresh home: install failed'

  if ! tool_agent_configs_present; then
    fail 'fresh home: tool_agent_configs_present returned non-zero after install'
  fi

  while IFS='|' read -r src_rel dest_rel; do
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
  tool_agent_configs_install >/dev/null || fail 'second run: install failed'
  while IFS='|' read -r _src_rel dest_rel; do
    dest="$USER_HOME/$dest_rel"
    [ "$(count_backups "$dest")" = 0 ] || fail "second run: $dest_rel created a backup"
  done < <(agent_config_pairs)
}

test_selective_backup_on_drift() {
  local claude_dest="$USER_HOME/.claude/settings.json"
  local codex_dest="$USER_HOME/.codex/config.toml"
  local agy_dest="$USER_HOME/.gemini/antigravity-cli/settings.json"
  local claude_old='{"drifted": "claude"}'
  local codex_old='# drifted codex'
  local backup

  printf '%s\n' "$claude_old" >"$claude_dest"
  printf '%s\n' "$codex_old" >"$codex_dest"

  if tool_agent_configs_present; then
    fail 'drift: tool_agent_configs_present returned 0 on drifted configs'
  fi

  RUN_TIMESTAMP='20260101-000002'
  tool_agent_configs_install >/dev/null || fail 'drift: install failed'

  if ! tool_agent_configs_present; then
    fail 'drift: tool_agent_configs_present returned non-zero after sync'
  fi

  cmp -s "$repo_root/agents/claude/settings.json" "$claude_dest" || fail 'drift: claude config not restored'
  cmp -s "$repo_root/agents/codex/config.toml" "$codex_dest" || fail 'drift: codex config not restored'
  cmp -s "$repo_root/agents/agy/settings.json" "$agy_dest" || fail 'drift: agy config changed unexpectedly'

  [ "$(count_backups "$claude_dest")" = 1 ] || fail 'drift: expected 1 backup for claude'
  [ "$(count_backups "$codex_dest")" = 1 ] || fail 'drift: expected 1 backup for codex'
  [ "$(count_backups "$agy_dest")" = 0 ] || fail 'drift: unchanged agy config got a backup'

  for backup in "$claude_dest".backup.*; do
    [ "$(cat "$backup")" = "$claude_old" ] || fail 'drift: claude backup does not hold drifted content'
  done
  for backup in "$codex_dest".backup.*; do
    [ "$(cat "$backup")" = "$codex_old" ] || fail 'drift: codex backup does not hold drifted content'
  done
}

test_dry_run_isolation() {
  local claude_dest="$USER_HOME/.claude/settings.json"
  local marker='{"dry_run_marker": true}'
  local out="$work/dry-run.log"

  printf '%s\n' "$marker" >"$claude_dest"
  if tool_agent_configs_present; then
    fail 'dry-run: tool_agent_configs_present returned 0 on drifted claude config'
  fi

  DRY_RUN=1
  RUN_TIMESTAMP='20260101-000003'
  tool_agent_configs_install >"$out" 2>&1 || fail 'dry-run: install failed'
  DRY_RUN=0

  grep -Fq '[dry-run] cp -p' "$out" || fail 'dry-run: output lacks backup dry-run command'
  grep -Fq '[dry-run] install -m 0600' "$out" || fail 'dry-run: output lacks install dry-run command'
  [ "$(cat "$claude_dest")" = "$marker" ] || fail 'dry-run: modified claude config'
  [ "$(count_backups "$claude_dest")" = 1 ] || fail 'dry-run: created a backup file'
}

validate_templates
test_fresh_and_idempotent
test_selective_backup_on_drift
test_dry_run_isolation

printf 'Work directory (kept, not deleted): %s\n' "$work"
if [ "$failures" -ne 0 ]; then
  printf '%s agent-configs check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'agent-configs tests passed\n'
