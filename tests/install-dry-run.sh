#!/usr/bin/env bash
# Dry-run tests for install.sh on Ubuntu and on a mocked macOS.
# A dry-run must not change anything: stubs for sudo, apt-get, and brew
# record each call that would change the system, and the test home must stay
# empty. The test never deletes files; it leaves its work directory in TMPDIR.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/install-dry-run.XXXXXX")"
failures=0

# The version check of the installer, so the skip below uses the same rule.
# shellcheck source=../lib/platform.sh
. "$repo_root/lib/platform.sh"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

# A stub that records its arguments in the marker file and fails.
write_marker_stub() {
  local path="$1" marker="$2"

  # shellcheck disable=SC2016  # $0 and $* belong to the stub, not to this script.
  printf '#!/bin/sh\nprintf "%%s\\n" "$0 $*" >> "%s"\nexit 1\n' "$marker" >"$path"
  chmod +x "$path"
}

# A curl stub with empty responses so dry-runs make no network calls.
write_curl_stub() {
  cat >"$1" <<'EOF'
#!/bin/sh
exit 22
EOF
  chmod +x "$1"
}

# A brew stub: no formula or cask is installed, and every change is recorded.
write_brew_stub() {
  local path="$1" marker="$2"

  cat >"$path" <<EOF
#!/bin/sh
case "\$1" in
  list) exit 1 ;;
  shellenv) exit 0 ;;
  --prefix) printf '/opt/homebrew\n' ;;
  *) printf '%s\n' "brew \$*" >> "$marker"; exit 1 ;;
esac
EOF
  chmod +x "$path"
}

new_case() {
  local name="$1"

  case_dir="$work/$name"
  case_home="$case_dir/home"
  case_bin="$case_dir/bin"
  case_marker="$case_dir/changes.log"
  case_out="$case_dir/output.log"
  mkdir -p "$case_home" "$case_bin"
  write_marker_stub "$case_bin/sudo" "$case_marker"
  write_marker_stub "$case_bin/apt-get" "$case_marker"
  write_curl_stub "$case_bin/curl"
}

# Run install.sh in a clean environment. Extra VAR=value words go before the
# first argument that does not contain '='. XDG_RUNTIME_DIR passes through,
# because the rootless Docker checks need the login session of the user.
run_installer() {
  local -a vars=()

  while [ "$#" -gt 0 ]; do
    case "$1" in
      *=*)
        vars[${#vars[@]}]="$1"
        shift
        ;;
      *) break ;;
    esac
  done
  if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    vars[${#vars[@]}]="XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR"
  fi
  set +e
  env -i HOME="$case_home" PATH="$case_bin:/usr/bin:/bin" TERM=dumb \
    ${vars[@]+"${vars[@]}"} "$repo_root/install.sh" "$@" >"$case_out" 2>&1
  case_status=$?
  set -e
}

expect_status() {
  if [ "$case_status" != "$1" ]; then
    fail "$2: exit status $case_status, expected $1 (see $case_out)"
    tail -n 40 "$case_out" >&2 || true
  fi
}

expect_output() {
  if ! grep -Fq -- "$1" "$case_out"; then
    fail "$2: output lacks '$1' (see $case_out)"
  fi
}

expect_no_output() {
  if grep -Fq -- "$1" "$case_out"; then
    fail "$2: output contains '$1' (see $case_out)"
  fi
}

expect_no_output_regex() {
  if grep -Eq -- "$1" "$case_out"; then
    fail "$2: output matches /$1/ (see $case_out)"
  fi
}

expect_no_changes() {
  if [ -s "$case_marker" ]; then
    fail "$1: a dry-run called a changing command: $(head -n 1 "$case_marker")"
  fi
  if [ -n "$(find "$case_home" -mindepth 1 -print -quit)" ]; then
    fail "$1: a dry-run wrote into the home directory $case_home"
  fi
}

test_ubuntu_all() {
  local name='ubuntu dry-run' version

  if [ "$(uname -s)" != Linux ] || [ "$(platform_os_release_value ID || true)" != ubuntu ]; then
    printf 'SKIP: %s (needs an Ubuntu host)\n' "$name"
    return 0
  fi
  # GitHub-hosted runners use Ubuntu releases before 26.04, which install.sh
  # refuses.
  version="$(platform_os_release_value VERSION_ID || true)"
  if ! platform_ubuntu_version_supported "$version"; then
    printf "SKIP: %s (needs Ubuntu 26.04 or later; found Ubuntu '%s')\n" "$name" "$version"
    return 0
  fi
  if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
    printf 'SKIP: %s (needs a login session; XDG_RUNTIME_DIR is not set)\n' "$name"
    return 0
  fi
  new_case ubuntu
  run_installer --dry-run
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output 'UV_NO_MODIFY_PATH=1' "$name"
  expect_output 'mise-install.sh' "$name"
  expect_output 'MISE_INSTALL_PATH=' "$name"
  expect_output 'MISE_INSTALL_HELP=0' "$name"
  expect_output 'use -g node@lts' "$name"
  expect_output 'SHELL=/bin/sh BUN_INSTALL=' "$name"
  expect_output 'bun add -g --no-cache docks-kit@latest' "$name"
  expect_output 'docks-kit sync' "$name"
  expect_no_output 'docks-kit sync omp' "$name"
  expect_output 'claude-install.sh' "$name"
  expect_output 'codex-install.sh' "$name"
  expect_output 'CODEX_NON_INTERACTIVE=1' "$name"
  expect_output 'agy-install.sh' "$name"
  expect_output 'agy-home' "$name"
  expect_output 'agents/claude/settings.json' "$name"
  expect_output 'agents/codex/config.toml' "$name"
  expect_output 'agents/agy/settings.json' "$name"
  expect_output "ENV=$case_home/.cache/dotfiles-install/pnpm-setup.rc" "$name"
  expect_output '[shell:.bashrc]' "$name"
  expect_output 'tern-install.sh' "$name"
  expect_no_output 'brew install' "$name"
  # Git is present on every Ubuntu host that runs this test, so the summary
  # must show the present group as one count line, not as a list.
  expect_output 'Already present: ' "$name"
  expect_no_output_regex 'Already present \([0-9]' "$name"
  expect_output 'Routine syncs (run every time): 1' "$name"
}

test_macos_arm64() {
  local name='macOS arm64 dry-run'

  new_case macos-arm64
  write_brew_stub "$case_bin/brew" "$case_marker"
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=arm64 --dry-run
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output '[dry-run] brew install gh' "$name"
  expect_output '[dry-run] brew install php' "$name"
  expect_output '[dry-run] brew install --cask docker-desktop' "$name"
  expect_output '[dry-run] brew install --cask tailscale-app' "$name"
  expect_output '[dry-run] brew install --cask github' "$name"
  expect_output 'mise-install.sh' "$name"
  expect_output 'use -g node@lts' "$name"
  expect_output 'bun add -g --no-cache docks-kit@latest' "$name"
  expect_output 'docks-kit sync' "$name"
  expect_no_output 'docks-kit sync omp' "$name"
  expect_output 'claude-install.sh' "$name"
  expect_output 'codex-install.sh' "$name"
  expect_output 'CODEX_NON_INTERACTIVE=1' "$name"
  expect_output 'agy-install.sh' "$name"
  expect_output 'agy-home' "$name"
  expect_output 'agents/claude/settings.json' "$name"
  expect_output 'agents/codex/config.toml' "$name"
  expect_output 'agents/agy/settings.json' "$name"
  expect_output 'tern-install.sh' "$name"
  expect_output "PNPM_HOME=$case_home/Library/pnpm" "$name"
  expect_output 'Not applicable on this platform: 1' "$name"
  expect_output 'Routine syncs (run every time): 1' "$name"
  expect_output '[shell:.zshrc]' "$name"
  expect_output '[shell:.bash_profile]' "$name"
  expect_no_output 'apt-get' "$name"
  expect_no_output 'Failed' "$name"
}

test_macos_intel_without_brew() {
  local name='macOS Intel without Homebrew'

  new_case macos-intel
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=amd64 --dry-run packages git chrome uv
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output 'https://brew.sh/' "$name"
  expect_output 'Git [git] (amd64): https://git-scm.com/downloads' "$name"
  expect_output 'Google Chrome [chrome] (amd64): https://www.google.com/chrome/' "$name"
  expect_output 'uv [uv]' "$name"
  expect_no_output 'brew install' "$name"
}

test_guards() {
  new_case guards
  run_installer DOTFILES_OS=macos packages git
  expect_status 1 'override without --dry-run'
  expect_output 'platform override requires --dry-run' 'override without --dry-run'
  expect_no_changes 'override without --dry-run'

  run_installer --dry-run packages no-such-package
  expect_status 2 'unknown package id'

  run_installer --help
  expect_status 0 'help'
  expect_output 'docks-kit-sync' 'help'
  expect_output 'configs' 'help'
  expect_output '@agents' 'help'

  run_installer --dry-run packages @nope
  expect_status 2 'unknown package group'
  expect_output 'unknown package group: @nope' 'unknown package group'

  case_home=/
  run_installer --dry-run list
  expect_status 1 'HOME=/'
  expect_output 'HOME must be an absolute path other than /' 'HOME=/'
}

# Tern installs through the official installer only while no usable Tern
# exists. A link to a deleted portable build must not count as present. The
# platform overrides let the cases run on every host.
test_tern() {
  local name='Tern'

  new_case tern-missing
  run_installer DOTFILES_OS=ubuntu DOTFILES_WSL=0 --dry-run packages tern
  expect_status 0 "$name (missing)"
  expect_no_changes "$name (missing)"
  expect_output 'tern-install.sh https://stencil.so/tern.sh' "$name (missing)"
  expect_output "HOME=$case_home TERN_BIN_DIR=$case_home/.local/bin sh" "$name (missing)"

  mkdir -p "$case_home/.local/bin"
  ln -s "$case_home/deleted/tern" "$case_home/.local/bin/tern"
  run_installer DOTFILES_OS=ubuntu DOTFILES_WSL=0 --dry-run packages tern
  expect_status 0 "$name (dangling link)"
  expect_output 'tern-install.sh' "$name (dangling link)"

  mkdir -p "$case_home/deleted"
  printf '#!/bin/sh\nexit 0\n' >"$case_home/deleted/tern"
  chmod +x "$case_home/deleted/tern"
  run_installer DOTFILES_OS=ubuntu DOTFILES_WSL=0 --dry-run packages tern
  expect_status 0 "$name (linked build)"
  expect_output 'Already present: tern' "$name (linked build)"
  expect_no_output 'tern-install.sh' "$name (linked build)"

  # Before its first launch, Tern.app has no command on PATH.
  new_case tern-app
  mkdir -p "$case_home/Applications/Tern.app"
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=amd64 --dry-run packages tern
  expect_status 0 "$name (macOS app)"
  expect_output 'Already present: tern' "$name (macOS app)"
  expect_no_output 'tern-install.sh' "$name (macOS app)"
}

# omp installs only as the official binary. A bun global omp, also on PATH,
# does not count as present, so the installer plans the binary install.
test_omp_binary() {
  local name='omp binary'

  new_case omp
  mkdir -p "$case_home/.bun/bin"
  printf '#!/bin/sh\nexit 0\n' >"$case_home/.bun/bin/omp"
  chmod +x "$case_home/.bun/bin/omp"
  run_installer DOTFILES_OS=ubuntu "PATH=$case_home/.bun/bin:$case_bin:/usr/bin:/bin" \
    --dry-run packages omp
  expect_status 0 "$name"
  expect_output 'omp-install.sh --binary' "$name"
  expect_no_output 'BUN_INSTALL=' "$name"
}

test_docks_kit_macos_intel() {
  local name='docks-kit on macOS Intel'

  new_case docks-kit-intel
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=amd64 --dry-run packages docks-kit docks-kit-sync
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output 'docks-kit [docks-kit] (amd64): https://github.com/DocksDocks/docks-kit' "$name"
  expect_output 'docks-kit sync [docks-kit-sync] (amd64): https://github.com/DocksDocks/docks-kit' "$name"
}

test_ubuntu_wsl() {
  local name='ubuntu WSL2'

  new_case wsl-status
  run_installer DOTFILES_OS=ubuntu DOTFILES_ARCH=amd64 DOTFILES_WSL=1 --dry-run status
  expect_status 0 "$name (status)"
  expect_no_changes "$name (status)"
  expect_output 'Platform: ubuntu override (resolute, wsl) amd64' "$name (status)"
  grep -Eq 'docker[[:space:]]+n/a' "$case_out" || fail "$name: docker not n/a on WSL2"
  grep -Eq 'docker-rootless[[:space:]]+n/a' "$case_out" || fail "$name: docker-rootless not n/a on WSL2"
  grep -Eq 'tailscale[[:space:]]+n/a' "$case_out" || fail "$name: tailscale not n/a on WSL2"
  grep -Eq 'chrome[[:space:]]+n/a' "$case_out" || fail "$name: chrome not n/a on WSL2"
  grep -Eq 'github-desktop[[:space:]]+n/a' "$case_out" || fail "$name: github-desktop not n/a on WSL2"
  grep -Eq 'tern[[:space:]]+n/a' "$case_out" || fail "$name: tern not n/a on WSL2"
  grep -Eq 'git[[:space:]]+(present|missing)' "$case_out" || fail "$name: git status wrong on WSL2"

  new_case wsl-dry-run
  run_installer DOTFILES_OS=ubuntu DOTFILES_ARCH=amd64 DOTFILES_WSL=1 --dry-run
  expect_status 0 "$name (all)"
  expect_no_changes "$name (all)"
  expect_output 'docker (n/a)' "$name (all)"
  expect_output 'docker-rootless (n/a)' "$name (all)"
  expect_output 'tailscale (n/a)' "$name (all)"
  expect_output 'chrome (n/a)' "$name (all)"
  expect_output 'tern (n/a)' "$name (all)"
  expect_output 'mise-install.sh' "$name (all)"
  expect_output 'claude-install.sh' "$name (all)"
  expect_no_output 'tailscale-archive-keyring' "$name (all)"
  expect_no_output 'Failed' "$name (all)"

  new_case wsl-macos-guard
  run_installer DOTFILES_OS=macos DOTFILES_WSL=1 --dry-run list
  expect_status 1 "$name (macos guard)"
  expect_output 'DOTFILES_WSL=1 requires ubuntu' "$name (macos guard)"
}

test_status_command() {
  local name='status command'

  new_case status
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=arm64 --dry-run status
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output '==> Packages' "$name"
  expect_output '==> Agent configs' "$name"
  expect_output '==> Shell' "$name"
  expect_output '==> Hooks' "$name"
  expect_no_output 'agent-configs' "$name"
}

test_package_groups() {
  local name='package groups'

  # @agents alone assumes bun (from @core) is already installed; with bun
  # present it must plan only the agent tools and skip @core/@desktop/configs.
  new_case group-agents
  mkdir -p "$case_home/.bun/bin"
  printf '#!/bin/sh\nexit 0\n' >"$case_home/.bun/bin/bun"
  chmod +x "$case_home/.bun/bin/bun"
  run_installer DOTFILES_OS=ubuntu DOTFILES_ARCH=amd64 --dry-run packages @agents
  expect_status 0 "$name (@agents)"
  expect_output 'omp-install.sh' "$name (@agents)"
  expect_output 'docks-kit' "$name (@agents)"
  expect_output 'docks-kit sync' "$name (@agents)"
  expect_output 'claude-install.sh' "$name (@agents)"
  expect_output 'codex-install.sh' "$name (@agents)"
  expect_output 'agy-install.sh' "$name (@agents)"
  expect_no_output 'brew install' "$name (@agents)"
  expect_no_output 'tailscale-archive-keyring' "$name (@agents)"
  expect_no_output 'google-chrome' "$name (@agents)"
  expect_no_output 'agents/claude/settings.json' "$name (@agents)"

  # Combining @core @agents works on a completely empty home (e.g. headless VPS).
  new_case group-core-agents
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=arm64 --dry-run packages @core @agents
  expect_status 0 "$name (@core @agents)"
  expect_no_changes "$name (@core @agents)"
  expect_output 'bun-install.sh' "$name (@core @agents)"
  expect_output 'bun add -g --no-cache docks-kit@latest' "$name (@core @agents)"
  expect_output 'docks-kit sync' "$name (@core @agents)"
  expect_output 'claude-install.sh' "$name (@core @agents)"
  expect_no_output 'google-chrome' "$name (@core @agents)"
  expect_no_output 'github-desktop' "$name (@core @agents)"
  expect_no_output 'brew install --cask github' "$name (@core @agents)"
  expect_no_output 'tern-install.sh' "$name (@core @agents)"

  new_case group-desktop
  write_brew_stub "$case_bin/brew" "$case_marker"
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=arm64 --dry-run packages @desktop
  expect_status 0 "$name (@desktop)"
  expect_no_changes "$name (@desktop)"
  expect_output '[dry-run] brew install --cask google-chrome' "$name (@desktop)"
  expect_output '[dry-run] brew install --cask github' "$name (@desktop)"
  expect_output 'tern-install.sh' "$name (@desktop)"
  expect_no_output '[dry-run] brew install gh' "$name (@desktop)"
  expect_no_output 'uv-install.sh' "$name (@desktop)"
}

test_configs_command() {
  local name='configs command'

  new_case configs
  write_brew_stub "$case_bin/brew" "$case_marker"
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=arm64 --dry-run configs
  expect_status 0 "$name"
  expect_no_changes "$name"
  expect_output 'agents/claude/settings.json' "$name"
  expect_output 'agents/codex/config.toml' "$name"
  expect_output 'agents/agy/settings.json' "$name"
  expect_no_output 'brew' "$name"
}

test_status_platform_accuracy() {
  local name='status accuracy'

  new_case status-ubuntu-arm64
  run_installer DOTFILES_OS=ubuntu DOTFILES_ARCH=arm64 --dry-run status
  expect_status 0 "$name (ubuntu arm64)"
  grep -Eq 'github-desktop[[:space:]]+n/a' "$case_out" || fail "$name: github-desktop not n/a on ubuntu arm64"
  grep -Eq 'docks-kit-sync[[:space:]]+sync' "$case_out" || fail "$name: docks-kit-sync not sync"

  new_case status-macos-intel
  run_installer DOTFILES_OS=macos DOTFILES_ARCH=amd64 --dry-run status
  expect_status 0 "$name (macos amd64)"
  grep -Eq 'docks-kit[[:space:]]+unsupported' "$case_out" || fail "$name: docks-kit not unsupported on macos amd64"
  grep -Eq 'git[[:space:]]+unsupported' "$case_out" || fail "$name: git not unsupported without brew on macos amd64"
  grep -Eq 'uv[[:space:]]+missing' "$case_out" || fail "$name: uv not missing on macos amd64"
  grep -Eq 'claude[[:space:]]+missing' "$case_out" || fail "$name: claude not missing on macos amd64"
}

test_ubuntu_all
test_macos_arm64
test_macos_intel_without_brew
test_guards
test_tern
test_omp_binary
test_docks_kit_macos_intel
test_ubuntu_wsl
test_status_command
test_package_groups
test_configs_command
test_status_platform_accuracy

printf 'Work directory (kept, not deleted): %s\n' "$work"
if [ "$failures" -ne 0 ]; then
  printf '%s dry-run check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'install.sh dry-run tests passed\n'
