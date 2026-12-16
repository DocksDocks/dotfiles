#!/usr/bin/env bash
# Repository hygiene checks enforcing AGENTS.md rules:
# - no rm, mv, or find -delete in installer/library/shell/bootstrap scripts
# - no Bash 4+ syntax in Bash 3.2 compatible scripts
# - every shellcheck disable directive includes a one-line reason
# - no unescaped $HOME/${HOME} in lib/ (outside literal rc snippets)
# - every registry package id is documented in README.md
# - every workflow action is pinned to a 40-char commit SHA
# - release.yml triggers only on workflow_dispatch

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"
failures=0

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

strip_comments() {
  grep -Ev '^[[:space:]]*#' "$1" || true
}

check_no_delete_or_move() {
  local file matches
  local -a files=(
    "$repo_root/install.sh"
    "$repo_root/release/bootstrap.sh"
    "$repo_root"/lib/*.sh
    "$repo_root"/lib/os/*.sh
    "$repo_root"/lib/tools/*.sh
    "$repo_root"/shell/*.sh
  )

  for file in ${files[@]+"${files[@]}"}; do
    [ -f "$file" ] || continue
    matches="$(
      strip_comments "$file" |
        grep -En '(^|[[:space:];&|(`])(rm|mv)([[:space:]]|$)|find[[:space:]].*-delete' || true
    )"
    if [ -n "$matches" ]; then
      fail "forbidden rm/mv/find -delete in ${file#"$repo_root"/}: $matches"
    fi
  done
}

check_bash32_compat() {
  local file matches pattern
  local -a files=(
    "$repo_root/install.sh"
    "$repo_root/release/bootstrap.sh"
    "$repo_root/.githooks/pre-commit"
    "$repo_root"/lib/*.sh
    "$repo_root"/lib/os/*.sh
    "$repo_root"/lib/tools/*.sh
    "$repo_root"/tests/*.sh
  )

  # Bracketed character classes prevent this script from matching its own source.
  pattern='declare[[:space:]]+[-]A|map''file|read''array|\$\{[^}]*([,][,]|[\^][\^])\}|\[\[[[:space:]]+[-]v|local[[:space:]]+[-]n|[|]&|[&]>>|cop''roc|printf[[:space:]]+[^;]*%\([^)]*\)[T]'
  for file in ${files[@]+"${files[@]}"}; do
    [ -f "$file" ] || continue
    matches="$(strip_comments "$file" | grep -En "$pattern" || true)"
    if [ -n "$matches" ]; then
      fail "Bash 4+ syntax in ${file#"$repo_root"/}: $matches"
    fi
  done
}

check_shellcheck_disable_reasons() {
  local file line
  local -a files=(
    "$repo_root/install.sh"
    "$repo_root/release.sh"
    "$repo_root/xfce.sh"
    "$repo_root/.githooks/pre-commit"
    "$repo_root/release/bootstrap.sh"
    "$repo_root"/lib/*.sh
    "$repo_root"/lib/os/*.sh
    "$repo_root"/lib/tools/*.sh
    "$repo_root"/shell/*.sh
    "$repo_root"/tests/*.sh
  )

  for file in ${files[@]+"${files[@]}"}; do
    [ -f "$file" ] || continue
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      if ! printf '%s\n' "$line" | grep -Eq '^[[:space:]]*#[[:space:]]*shellcheck[[:space:]]+disable=SC[0-9]+(,[[:space:]]*SC[0-9]+)*[[:space:]]+#[[:space:]]*[^[:space:]]'; then
        fail "shellcheck disable without reason in ${file#"$repo_root"/}: $line"
      fi
    done < <(grep -E '^[[:space:]]*#[[:space:]]*shellcheck[[:space:]]+disable=' "$file" || true)
  done
}

check_lib_no_home() {
  local file matches
  local -a files=(
    "$repo_root"/lib/*.sh
    "$repo_root"/lib/os/*.sh
    "$repo_root"/lib/tools/*.sh
  )

  for file in ${files[@]+"${files[@]}"}; do
    [ -f "$file" ] || continue
    # shellcheck disable=SC2016  # Strip literal \$HOME text before scanning for unescaped $HOME.
    matches="$(
      strip_comments "$file" |
        sed 's/\\\$HOME//g' |
        grep -En '\$\{?HOME\}?([^A-Za-z0-9_]|$)' || true
    )"
    if [ -n "$matches" ]; then
      fail "lib/ must use USER_HOME, not HOME (${file#"$repo_root"/}): $matches"
    fi
  done
}

check_registry_documented() {
  local id rest

  while IFS='|' read -r id rest; do
    [ -n "$id" ] || continue
    if ! grep -Fq "| \`$id\` |" "$repo_root/README.md"; then
      fail "registry package '$id' is missing from README.md package table"
    fi
  done < <(awk '/^registry_rows\(\)/,/^EOF/' "$repo_root/lib/registry.sh" | grep '|')
}

check_workflows() {
  local file line rel

  for file in "$repo_root"/.github/workflows/*.yml "$repo_root"/.github/workflows/*.yaml; do
    [ -f "$file" ] || continue
    rel="${file#"$repo_root"/}"
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      if ! printf '%s\n' "$line" | grep -Eq '@[0-9a-f]{40}([[:space:]]|$)'; then
        fail "unpinned action in $rel: $line"
      fi
    done < <(strip_comments "$file" | grep -E '^[[:space:]]*(-[[:space:]]*)?uses:' || true)
  done

  if ! strip_comments "$repo_root/.github/workflows/release.yml" | grep -Eq '^[[:space:]]*workflow_dispatch:'; then
    fail 'release.yml must keep workflow_dispatch trigger'
  fi
  if strip_comments "$repo_root/.github/workflows/release.yml" | grep -Eq '^[[:space:]]*(push|pull_request|pull_request_target|schedule):'; then
    fail 'release.yml must not have push, pull_request, or schedule triggers'
  fi
}

check_powershell_hygiene() {
  local file matches posix_ids ps_ids
  local -a ps_files=(
    "$repo_root/install.ps1"
    "$repo_root/shell/profile.ps1"
    "$repo_root/release/bootstrap.ps1"
  )

  for file in ${ps_files[@]+"${ps_files[@]}"}; do
    if [ ! -f "$file" ]; then
      fail "missing PowerShell file: ${file#"$repo_root"/}"
      continue
    fi
    matches="$(
      strip_comments "$file" |
        grep -Eiw '(^|[^A-Za-z0-9_-])(Remove-Item|Move-Item|del|rm|mv|ri|mi)([^A-Za-z0-9_-]|$)' || true
    )"
    if [ -n "$matches" ]; then
      fail "forbidden delete/move cmdlet in ${file#"$repo_root"/}: $matches"
    fi
  done

  if [ -f "$repo_root/install.ps1" ]; then
    posix_ids="$(awk '/^registry_rows\(\)/,/^EOF/' "$repo_root/lib/registry.sh" | grep '|' | cut -d'|' -f1)"
    ps_ids="$(
      awk '/^\$Registry = @\(/,/^\)/' "$repo_root/install.ps1" |
        sed -n "s/^[[:space:]]*@{[[:space:]]*Id[[:space:]]*=[[:space:]]*'\([^']*\)'.*/\1/p"
    )"
    if [ "$posix_ids" != "$ps_ids" ]; then
      fail "package registry mismatch between lib/registry.sh and install.ps1"
    fi
  fi
}

check_no_delete_or_move
check_bash32_compat
check_shellcheck_disable_reasons
check_lib_no_home
check_registry_documented
check_workflows
check_powershell_hygiene

if [ "$failures" -ne 0 ]; then
  printf '%s repo-hygiene check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'repo-hygiene tests passed\n'
