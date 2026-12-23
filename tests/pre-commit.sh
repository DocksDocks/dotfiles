#!/usr/bin/env bash
# Tests for .githooks/pre-commit in a temporary repository. Each sample is
# split into adjacent strings, so that the hook does not reject this file. The
# test never deletes files; it leaves its work directory in TMPDIR.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/pre-commit-test.XXXXXX")"
github_token='gh''p_aaaaaaaaaaaaaaaaaaaaaaaaaaaa'
home_path='/ho''me/someone/file'
failures=0
case_count=0

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  failures=$((failures + 1))
}

# Each case gets its own repository in $repo.
new_repo() {
  case_count=$((case_count + 1))
  repo="$work/$case_count"
  git init -q "$repo"
}

run_hook() {
  hook_status=0
  hook_output="$(cd "$repo" && "$BASH" "$repo_root/.githooks/pre-commit" "$@" 2>&1)" || hook_status=$?
}

expect_pass() {
  [ "$hook_status" = 0 ] || fail "$1: the hook rejected a safe file: $hook_output"
}

# expect_blocked <case> <reason> <path>
expect_blocked() {
  [ "$hook_status" = 1 ] || fail "$1: exit status $hook_status, expected 1"
  case "$hook_output" in
    *"pre-commit: blocked $2: $3"*) ;;
    *) fail "$1: the output lacks '$2: $3': $hook_output" ;;
  esac
}

# Both modes must report each file under its category. One repository holds
# all samples, so the test also covers several matching files in one commit.
test_content_categories() {
  local mode index
  local -a reasons=() contents=()

  add_sample() {
    reasons[${#reasons[@]}]="$1"
    contents[${#contents[@]}]="$2"
  }
  add_sample 'a private-key block' '-----BEGIN RSA PRIV''ATE KEY-----'
  add_sample 'an AWS access-key identifier' 'AK''IAABCDEFGHIJKLMNOP'
  add_sample 'a GitHub token' "$github_token"
  add_sample 'an OpenAI-style API token' 'sk''-proj-aaaaaaaaaaaaaaaaaaaaaaaa'
  add_sample 'an Anthropic API token' 'sk''-ant-aaaaaaaaaaaaaaaaaaaaaaaa'
  add_sample 'a common service token' 'hf''_aaaaaaaaaaaaaaaaaaaaaaaa'
  add_sample 'an assigned credential value' 'pass''word = "abcdefgh1234"'
  add_sample 'credentials embedded in a URL' 'https:''//user:pw@host/path'
  add_sample 'an email address' 'someone''@example.com'
  add_sample 'an absolute user-home path' "$home_path"

  new_repo
  for index in "${!reasons[@]}"; do
    printf 'first line\n%s\n' "${contents[$index]}" >"$repo/file-$index.txt"
  done
  # A file with this name must not end the file list of the scan.
  printf 'safe\n' >"$repo/--"
  git -C "$repo" add .
  for mode in staged --all; do
    if [ "$mode" = --all ]; then
      run_hook --all
    else
      run_hook
    fi
    for index in "${!reasons[@]}"; do
      expect_blocked "$mode" "${reasons[$index]}" "file-$index.txt"
    done
  done
}

test_sensitive_names() {
  local path
  local -a names=(.env deploy/.ENV.production id_rsa certs/Server.PEM .omp/config.yml)

  new_repo
  mkdir "$repo/deploy" "$repo/certs" "$repo/.omp"
  for path in "${names[@]}"; do
    printf 'safe\n' >"$repo/$path"
  done
  git -C "$repo" add -f .
  run_hook
  for path in "${names[@]}"; do
    expect_blocked "name $path" 'sensitive filename or runtime path' "$path"
  done
}

# The match is at the start of a file that is larger than a pipe buffer.
test_large_file() {
  local line=0

  new_repo
  {
    printf '%s\n' "$github_token"
    while [ "$line" -lt 5000 ]; do
      printf 'a safe line of text that fills the pipe buffer: %s\n' "$line"
      line=$((line + 1))
    done
  } >"$repo/large file.txt"
  git -C "$repo" add 'large file.txt'
  run_hook
  expect_blocked 'large file' 'a GitHub token' 'large file.txt'
}

# A commit takes the staged content, not the working tree.
test_staged_content() {
  new_repo
  printf '%s\n' "$github_token" >"$repo/file.txt"
  git -C "$repo" add file.txt
  printf 'clean\n' >"$repo/file.txt"
  run_hook
  expect_blocked 'staged secret, clean working tree' 'a GitHub token' file.txt

  git -C "$repo" add file.txt
  printf '%s\n' "$github_token" >"$repo/file.txt"
  run_hook
  expect_pass 'clean staged file, unstaged secret'
}

test_file_types() {
  local commit

  new_repo
  printf 'a\0b\n' >"$repo/data.bin"
  git -C "$repo" add data.bin
  run_hook
  expect_blocked 'binary' 'a binary file' data.bin
  run_hook --all
  expect_blocked 'binary with --all' 'a binary file' data.bin

  new_repo
  ln -s "$home_path" "$repo/link"
  git -C "$repo" add link
  run_hook
  expect_blocked 'link' 'an absolute user-home path' link

  new_repo
  commit="$(git -C "$repo_root" rev-parse HEAD 2>/dev/null)" ||
    commit=1111111111111111111111111111111111111111
  git -C "$repo" update-index --add --cacheinfo "160000,$commit,module"
  run_hook
  expect_blocked 'submodule' 'a submodule in this allowlisted repository' module
}

test_safe_files() {
  new_repo
  run_hook
  expect_pass 'nothing staged'
  run_hook --all
  expect_pass 'no tracked files'

  printf 'KEY=\n' >"$repo/.env.example"
  printf 'See ~/projects.\n' >"$repo/notes [1].md"
  git -C "$repo" add .
  run_hook
  expect_pass 'safe files'
  run_hook --all
  expect_pass 'safe files with --all'
}

# A scanner that cannot read the repository must not accept the commit.
test_git_failure() {
  new_repo
  printf 'safe\n' >"$repo/file.txt"
  git -C "$repo" add file.txt
  printf 'broken' >"$repo/.git/index"
  run_hook
  [ "$hook_status" != 0 ] || fail 'the hook passed with an unreadable index'
}

test_content_categories
test_sensitive_names
test_large_file
test_staged_content
test_file_types
test_safe_files
test_git_failure

printf 'Work directory (kept, not deleted): %s\n' "$work"
if [ "$failures" -ne 0 ]; then
  printf '%s pre-commit check(s) failed\n' "$failures" >&2
  exit 1
fi
printf 'pre-commit tests passed\n'
