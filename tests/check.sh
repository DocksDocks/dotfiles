#!/usr/bin/env bash
# Shared lint and test entrypoint used locally and in CI / Release workflows.
# Bash 3.2 compatible so macOS can invoke: /bin/bash tests/check.sh --test
#
# Usage: tests/check.sh [--lint | --test]

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"

run_lint=1
run_test=1

case "${1:-}" in
  '') ;;
  --lint)
    run_lint=1
    run_test=0
    ;;
  --test)
    run_lint=0
    run_test=1
    ;;
  *)
    printf 'Usage: %s [--lint | --test]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

if [ "$run_lint" = 1 ]; then
  if ! command -v shellcheck >/dev/null 2>&1; then
    printf 'error: shellcheck is missing\n' >&2
    exit 1
  fi
  (
    cd "$repo_root"
    shellcheck --version
    shellcheck -x install.sh release.sh xfce.sh .githooks/pre-commit \
      release/bootstrap.sh lib/*.sh lib/os/*.sh lib/tools/*.sh tests/*.sh
    shellcheck -s sh shell/*.sh
  )
fi

if [ "$run_test" = 1 ]; then
  if [ -e "$repo_root/.git" ]; then
    "$BASH" "$repo_root/.githooks/pre-commit" --all
  fi
  "$BASH" "$repo_root/tests/repo-hygiene.sh"
  "$BASH" "$repo_root/tests/pre-commit.sh"
  "$BASH" "$repo_root/tests/shell-profile.sh"
  "$BASH" "$repo_root/tests/install-dry-run.sh"
  "$BASH" "$repo_root/tests/agent-configs.sh"
  "$BASH" "$repo_root/tests/bootstrap.sh"
fi
