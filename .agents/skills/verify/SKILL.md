---
name: verify
description: "Use when checking a change to the dotfiles installer end to end: run install.sh in dry-run mode, read the plan and the status, check the error path, load the shell profile, and install a local release. Not for lint or the full test suite (run bash tests/check.sh), or a release."
metadata:
  updated: "2026-12-23"
---

# Verify dotfiles

`install.sh` is a command-line installer that a person runs on Ubuntu, WSL2, or macOS. Run each command from the repository root as a normal user, not as root.

Never run `install.sh` without `--dry-run`, except for the read-only `status` and `list` commands.

## Prerequisites

| Need | Check command | Expected result |
|---|---|---|
| A supported host (Ubuntu 26.04 or later, or macOS) | `./install.sh list` | exit 0 and a first line that starts with `Platform:` |
| docks-kit, for the temporary folder | `docks-kit --version` | a version number |

## Start

```bash
run="$(docks-kit scratch new verify | tail -n 1)"
echo "verify folder: $run"
test -d "$run" && echo ready
```

If the shell does not keep variables between blocks, set `run` to the printed folder first.

Ready when: the last line is `ready`.

## Drive and inspect

| Id | Flow | Command | Expected result |
|---|---|---|---|
| V1 | Show the status of this machine | `./install.sh status` | exit 0, one row for each registry package, and the sections `Packages`, `Agent configs`, `Shell`, and `Hooks` |
| V2 | Plan a full install on this machine | `./install.sh --dry-run` | exit 0, the line `Dry-run: the commands show, but nothing changes.`, a `Summary`, and no `Failed` group |
| V3 | Plan for another platform | `DOTFILES_OS=macos DOTFILES_ARCH=arm64 ./install.sh --dry-run packages gh` | exit 0 and `[dry-run] brew install gh` |
| V4 | Refuse an unknown package | `./install.sh --dry-run packages no-such-package` | exit 2 and `error: unknown package id: no-such-package` |
| V5 | Write and load the shell profile in a test home | `TMPDIR="$run" bash tests/shell-profile.sh` | exit 0 and `shell profile tests passed` |
| V6 | Install a local release through the bootstrap | `TMPDIR="$run" bash tests/bootstrap.sh` | exit 0 and `bootstrap tests passed` |

`install.ps1` needs Windows. The `Windows (PowerShell)` job of the `CI` workflow runs `tests/windows.ps1`; read its result after the push.

## Stop and clean up

```bash
docks-kit scratch remove "$run"
test ! -e "$run" && echo clean
```

Clean when: the last line is `clean`.

## Failure signs

| Sign | Meaning | Next step |
|---|---|---|
| V2 plans a package that is on the machine | Its `*_present` check is wrong | Fix the check in `lib/tools/` or `lib/os/`, then run V1 and V2 again |
| `no installer function tool_<name>_install` | The registry row names a tool that no file defines | Add the function pair in `lib/tools/<name>.sh` |
