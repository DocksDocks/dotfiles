# Dotfiles

A cross-platform installer and shared shell profile for development machines on
Ubuntu, WSL2 (Ubuntu), macOS, and Windows 10/11.

[`install.sh`](install.sh) (Ubuntu / WSL2 / macOS) and
[`install.ps1`](install.ps1) (Windows PowerShell 5.1+ / 7+) detect the operating
system and CPU architecture, then install the registry packages cleanly. A second
run changes nothing when every package is present. `--dry-run` (`-DryRun`)
prints every command and changes nothing.

The repository tracks only reviewed configuration and scripts. Credentials,
environment files, caches, logs, and machine-specific state stay local.

## Installation

Run the installer of the latest release. You do not need a clone:

**Ubuntu / WSL2 / macOS:**

```bash
curl -fsSL https://github.com/DocksDocks/dotfiles/releases/latest/download/install.sh | bash
```

Do a dry run first. The words after `--` go to the installer, so every command
of [Usage](#usage) works:

```bash
curl -fsSL https://github.com/DocksDocks/dotfiles/releases/latest/download/install.sh | bash -s -- --dry-run
curl -fsSL https://github.com/DocksDocks/dotfiles/releases/latest/download/install.sh | bash -s -- --dry-run packages @core @agents
curl -fsSL https://github.com/DocksDocks/dotfiles/releases/latest/download/install.sh | bash -s -- --dry-run packages gh docker
```

**Windows (PowerShell):**

```powershell
irm https://github.com/DocksDocks/dotfiles/releases/latest/download/install.ps1 | iex
```

With arguments (such as `-DryRun` or `packages @core @agents`):

```powershell
& ([scriptblock]::Create((irm https://github.com/DocksDocks/dotfiles/releases/latest/download/install.ps1))) -DryRun
```

The `install.sh` / `install.ps1` of a release is a small bootstrap script
([`release/bootstrap.sh`](release/bootstrap.sh),
[`release/bootstrap.ps1`](release/bootstrap.ps1)). It contains the tag of its
release and the SHA-256 of `dotfiles-<tag>.tar.gz`. It downloads the archive
into `~/.cache/dotfiles-install/release/` (`%USERPROFILE%\.cache\dotfiles-install\release\`),
checks the SHA-256 before unpacking anything, and runs the installer inside the
archive with your arguments. Thus release `vX.Y.Z` always installs exactly
`vX.Y.Z`.

A release is not a Git clone, so the summary shows the Git hooks as not
applicable.

### Verify a release

Each release has four assets: `install.sh`, `install.ps1`,
`dotfiles-<tag>.tar.gz`, and `SHA256SUMS`. Each asset has a GitHub artifact
attestation, which proves that the release workflow of this repository built the
file. Download the files from the URL of one tag, because the `latest` URLs can
change between two downloads:

```bash
base=https://github.com/DocksDocks/dotfiles/releases/download/vX.Y.Z
curl -fsSL -O "$base/install.sh" -O "$base/install.ps1" -O "$base/SHA256SUMS"
sha256sum --check --ignore-missing SHA256SUMS
gh attestation verify install.sh --repo DocksDocks/dotfiles
gh attestation verify install.ps1 --repo DocksDocks/dotfiles
```

On macOS, use `shasum -a 256 --check --ignore-missing SHA256SUMS`. On Windows PowerShell, compare `(Get-FileHash install.ps1 -Algorithm SHA256).Hash`.

## Contents

| Path | Purpose |
| --- | --- |
| [`install.sh`](install.sh) | Entry point for Ubuntu / WSL2 / macOS: arguments, guards, and command dispatch |
| [`install.ps1`](install.ps1) | Entry point for Windows (PowerShell 5.1+ and 7+) |
| [`lib/`](lib/) | Core functions, platform detection, package registry, summary, and shell wiring |
| [`lib/os/`](lib/os/) | One adapter per Unix OS, and the rootless Docker tool for Ubuntu |
| [`lib/tools/`](lib/tools/) | Cross-platform Unix tool installers |
| [`agents/`](agents/) | Raw debloated configurations for Claude Code, Codex CLI, and Antigravity CLI |
| [`shell/`](shell/) | Shared Unix (`profile.sh` + Linux/macOS parts) and Windows (`profile.ps1`) profiles |
| [`.githooks/`](.githooks/) | Pre-commit hook |
| [`release/`](release/) | Bootstrap templates (`bootstrap.sh`, `bootstrap.ps1`) for each release |
| [`release.sh`](release.sh) | Starts the release workflow |
| [`.github/`](.github/) | Push/PR CI workflow (`ci.yml`), release workflow, Dependabot configuration, and pull request template |
| [`.agents/skills/verify/`](.agents/skills/verify/SKILL.md) | Agent skill that checks the installer end to end in dry-run mode |
| [`xfce.sh`](xfce.sh), [`xfce4/`](xfce4/) | Separate Xfce desktop tool and its assets |
| [`tests/`](tests/) | Bash and PowerShell test suites |

## Supported platforms

| Platform | Architectures | Package manager |
| --- | --- | --- |
| Ubuntu 26.04 or later (including WSL2) | amd64, arm64 | apt, vendor apt repositories, vendor `.deb` files |
| macOS | arm64 (Apple Silicon), Intel | Homebrew formulae and casks |
| Windows 10/11 | amd64, arm64 | `winget` and official vendor PowerShell installers |

On other platforms, the installer stops with an error.

- **WSL2 (Ubuntu 26.04+):** detected automatically via `WSL_DISTRO_NAME`,
  `WSL_INTEROP`, or `/proc/sys/kernel/osrelease`. Host-managed packages
  (`docker`, `docker-rootless`, `tailscale`, `chrome`, `tern`) become `n/a`.
- **Windows:** `php`, `composer`, and `docker-rootless` are `n/a`.
  `docks-kit` / `docks-kit-sync` support Windows `amd64` only (`arm64` reports
  `unsupported`). Interactive prompts, path handling, and `winget` installs
  preserve existing files and never delete or move anything.
- **Intel Macs:** the official Homebrew installer does not support Intel. The
  installer uses a `brew` that is already present. Without `brew`, it reports
  each Homebrew item as unsupported. The tools with their own vendor installer
  (uv, Python, mise / Node.js, Bun, pnpm, omp, Claude Code, Codex CLI,
  Antigravity CLI, Tern) do not need Homebrew. `docks-kit` supports Linux and
  Apple Silicon macOS (not Intel Macs).
- **Rosetta 2 terminal on Apple Silicon:** the installer restarts itself as
  native arm64 code, because Homebrew does not run under Rosetta.
- **Bash:** all Unix scripts run on Bash 3.2, the Bash that macOS ships.
  `xfce.sh` is the exception: it needs Bash 4 and a running Xfce desktop.

## Usage

Clone the repository to work on it or to use the Git hooks. Run the installer
with `--dry-run` first, and read the commands that it prints:

```bash
git clone https://github.com/DocksDocks/dotfiles.git
cd dotfiles
./install.sh --dry-run
./install.sh
```

Do not run the installer as root. It asks for the sudo password once, when a
step needs root.

```text
./install.sh [--dry-run|-n] [all | packages [id|@group...] | configs | shell | hooks | list | status]
```

| Command | Effect |
| --- | --- |
| `all` (default) | Enables the Git hooks, installs all packages, syncs agent configs, wires the shell profile, and prints the summary |
| `packages [id\|@group...]` | Installs all packages, or only the given ids / `@group` names (`@core`, `@agents`, `@desktop`) in registry order, and prints the summary |
| `configs` | Syncs raw debloated agent configs from [`agents/`](agents/) |
| `shell` | Wires the shell profile into the rc files |
| `hooks` | Sets `core.hooksPath` of this clone to `.githooks` |
| `list` | Prints the registry (with groups) for this platform |
| `status` | Shows package, config, shell, and hook status without making changes |

An unknown id or group stops the run before any change. Before it installs packages,
the installer prepares the system. On Ubuntu, it installs `ca-certificates`,
`curl`, and `unzip`. On Apple Silicon, it installs Homebrew when `brew` is
missing.

For tests, `DOTFILES_OS` (`ubuntu` or `macos`), `DOTFILES_ARCH` (`amd64` or
`arm64`), and `DOTFILES_WSL` (`0` or `1`, Ubuntu only) replace the detected
platform. The installer accepts them only with `--dry-run`, `configs`, or
`shell`.

Rootless Docker needs a login session of your user. Run the installer from a
desktop terminal or an SSH login, not through `sudo` or `su`.

## Packages

`lib/registry.sh` lists the packages in install order, with group tags
(`core`, `agents`, `desktop`). A `-` means that the platform is not supported,
and the summary prints the download link. `n/a` means that the package does not
apply to the platform.

| Id | Group | Ubuntu / WSL2 | macOS | Windows | Notes |
| --- | --- | --- | --- | --- | --- |
| `git` | `core` | apt `git` | formula `git` | winget `Git.Git` | |
| `gh` | `core` | apt repo `github-cli` | formula `gh` | winget `GitHub.cli` | GitHub CLI |
| `btop` | `core` | apt `btop` | formula `btop` | winget `aristocratos.btop4win` | |
| `php` | `core` | apt `php-*` | formula `php` | n/a | PHP CLI + extensions (`php8.5-*` on Ubuntu 26.04) |
| `composer` | `core` | tool `composer` | formula `composer` | n/a | Ubuntu: official installer into `~/.local/bin` |
| `uv` | `core` | tool `uv` | tool `uv` | tool `uv` | Official installer into `~/.local/bin` |
| `python` | `core` | tool `python` | tool `python` | tool `python` | Latest stable CPython through uv, as default `python3` |
| `node` | `core` | tool `node` | tool `node` | tool `node` | Node.js LTS through `mise` (`mise use -g node@lts`) |
| `bun` | `core` | tool `bun` | tool `bun` | tool `bun` | Official installer into `~/.bun` |
| `pnpm` | `core` | tool `pnpm` | tool `pnpm` | tool `pnpm` | Official installer into `PNPM_HOME` |
| `pnpm-store` | `core` | tool `pnpm_store` | tool `pnpm_store` | tool `pnpm_store` | Sets the pnpm global virtual store |
| `omp` | `agents` | tool `omp` | tool `omp` | tool `omp` | Official installer (`--binary` / `-Binary`) into `~/.local/bin` |
| `docks-kit` | `agents` | tool `docks_kit` | tool `docks_kit` | tool `docks_kit` | `bun add -g --no-cache docks-kit@latest` (Linux, macOS arm64, Windows amd64) |
| `docks-kit-sync` | `agents` | tool `docks_kit_sync` | tool `docks_kit_sync` | tool `docks_kit_sync` | Runs `docks-kit sync` on every run |
| `claude` | `agents` | tool `claude` | tool `claude` | tool `claude` | Official native installer |
| `codex` | `agents` | tool `codex` | tool `codex` | tool `codex` | Official standalone installer |
| `agy` | `agents` | tool `agy` | tool `agy` | tool `agy` | Official native installer |
| `docker` | `core` | apt repo `docker` | cask `docker-desktop` | winget `Docker.DockerDesktop` | WSL2: `n/a` |
| `docker-rootless` | `core` | tool `docker_rootless` | n/a | n/a | Ubuntu rootless daemon; WSL2: `n/a` |
| `tailscale` | `core` | apt repo `tailscale` | cask `tailscale-app` | winget `Tailscale.Tailscale` | WSL2: `n/a` |
| `chrome` | `desktop` | `.deb` `chrome` | cask `google-chrome` | winget `Google.Chrome` | WSL2: `n/a` |
| `github-desktop` | `desktop` | n/a | cask `github` | winget `GitHub.GitHubDesktop` | GitHub publishes no Linux build |
| `tern` | `desktop` | tool `tern` | tool `tern` | tool `tern` | Official installer; Tern then updates itself. WSL2: `n/a` |

Methods: `apt` installs from the Ubuntu archive. `apt_repo` first adds the
vendor key and apt source. `deb` downloads a vendor `.deb` file. `formula` and
`cask` use Homebrew. `tool` calls a `tool_<name>_present` and
`tool_<name>_install` pair in `lib/tools/` or `lib/os/`.

## Installer behavior

- The installer skips a present package and never upgrades one. On Ubuntu, a
  command that is already on `PATH` (for example from a snap) also counts as
  present.
- The scripts never delete or move a file. Before a change to an existing
  file, the installer copies it to `<file>.backup.<timestamp>`. Under `/etc`,
  the copy gets an extra `.bak`, because apt ignores `.bak` files.
- Downloads, vendor installer scripts included, go to
  `~/.cache/dotfiles-install`. The installer never pipes a download into a
  shell.
- Vendor installers do not edit rc files. Only the profile block changes them.
- One failure does not stop the run. The exit status is 1 when any item
  failed.
- The summary lists new, unsupported, and failed items, with a download link
  for each unsupported or failed item. Present items and routine syncs show as
  counts. `NO_COLOR=1` turns the colors off.
- The output of the last `docks-kit sync` stays in
  `~/.cache/dotfiles-install/docks-kit-sync.log`. The run shows it only when it
  reports a warning, a skipped step, or an error.
- On Linux, the browser blocks of Tern need a web engine, which the installer
  does not add. See
  [Getting Started](https://docs.stencil.so/tern/guide/getting-started.html).

## Shell profile

The `shell` command (and `all`) writes `~/.docks_profile` from
`shell/profile.sh` and the Linux or macOS part. The file is a copy, so it keeps
working when the clone moves. Then the command appends one block that sources
the file to each rc file: `~/.bashrc` on Ubuntu, `~/.zshrc` and
`~/.bash_profile` on macOS. The block is between `# >>> docks profile >>>` and
`# <<< docks profile <<<`. The installer does not change an rc file that
already has the block.

The profile sets `PATH`, `BUN_INSTALL`, `PNPM_HOME`, and other tool variables. It
puts `~/.local/share/mise/shims` on `PATH` immediately (covering POSIX `sh` and
non-interactive shells) and runs `mise activate` in interactive `bash` and
`zsh` sessions. It also loads `~/.config/secrets.env` when that file exists.
Keep tokens in that file, never in the repository.

On Windows, `.\install.ps1 shell` copies [`shell/profile.ps1`](shell/profile.ps1)
to `~\.docks_profile.ps1` without a backup and wires it into both PowerShell 7+
(`~\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`) and Windows
PowerShell 5.1 (`~\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`),
putting `mise` shims + `mise activate pwsh` and the same privacy/debloat env vars
into your session.

- After a change to `shell/`, run `./install.sh shell` (or `.\install.ps1 shell`).
  It replaces `~/.docks_profile` (`~\.docks_profile.ps1`) without a backup. Do not
  edit that file by hand.
- To unlink the profile, delete the block from the rc file.
- The installer warns when an rc file sets `PNPM_HOME`, `BUN_INSTALL`,
  `DOCKER_HOST`, or `ANDROID_HOME` outside the block. Remove these duplicates
  by hand.

## After the installation

Open a new terminal, so that the shell profile is active. Then:

1. Connect Tailscale: `sudo tailscale up`.
2. Sign in to the desktop applications.
3. Ubuntu: make sure that Docker runs in rootless mode.
   `docker info --format '{{.SecurityOptions}}'` must contain `name=rootless`.
4. Authenticate the GitHub CLI: `gh auth login`.

## omp configuration

docks-kit owns the omp configuration, not this repository. The
`docks-kit-sync` package runs `docks-kit sync` on every run. To update the
configuration without a full run, run `docks-kit sync`.

## Agent CLI configuration

The tracked raw configurations in [`agents/`](agents/) target:

- `~/.claude/settings.json` (`agents/claude/settings.json`, `replace`)
- `~/.codex/config.toml` (`agents/codex/config.toml`, `replace`)
- `~/.gemini/antigravity-cli/settings.json` (`agents/agy/settings.json`, `merge-json`)

They disable telemetry, analytics, error reporting, feedback surveys,
auto-memory, bundled/cloud-synced skills, plugins, and app connectors while
keeping repository `CLAUDE.md`/`AGENTS.md` files, native subagents, and CLI
auto-updates enabled. `./install.sh configs` (and `all`) is idempotent and
copies any differing target file to `<file>.backup.<timestamp>` first. For
`merge-json` files (`agy`), only the managed template keys are checked and
deep-merged so local runtime keys such as `trustedWorkspaces` and `colorScheme`
are preserved.

Note for Antigravity CLI (`agy`): `agy` stores **Enable Telemetry** with your
Google account rather than in `settings.json` (and strips the deprecated
`enableTelemetry` key on startup). Turn **Enable Telemetry** off once inside
`agy` via `/config` (Account section). When an ACP host launches `agy acp`,
`--disable-telemetry` and `--include-default-customizations=false` are controlled
by the host.

## Xfce desktop

`xfce.sh` is a separate tool, and `install.sh` never calls it. It changes the
settings of a running Xfce desktop and needs sudo. It saves every setting that
it touches before the first change.

```bash
./xfce.sh           # apply
./xfce.sh status    # compare the current settings with the wanted settings
./xfce.sh revert    # restore the saved settings
```

See [`xfce4/README.md`](xfce4/README.md).

## Security

Tracked files never contain secrets, credential stores, `.env` files, session
data, logs, caches, or machine-specific paths. Each machine signs in to its
accounts after the installation.

The pre-commit hook in `.githooks/` scans the staged files. It rejects:

- sensitive file names and runtime directories;
- private keys, common token formats, and assigned secrets;
- credentials in URLs;
- email addresses and absolute home paths;
- binary files and Git submodules.

The hook reports the category and the path, never the value. GitHub secret
scanning and push protection are a second guard on the remote. Do not use
`git commit --no-verify` in this repository.

## Releases

A person starts every release. Push the commits to `main`, then run
[`release.sh`](release.sh):

```bash
./release.sh --dry-run        # show the next version, start nothing
./release.sh                  # next patch version: v1.2.3 -> v1.2.4
./release.sh minor            # v1.2.3 -> v1.3.0 (also: major, or vX.Y.Z)
```

The script needs the GitHub CLI (`gh auth login`). It stops when the clone is
not on `main`, has uncommitted changes, or differs from `origin/main`. It asks
for a confirmation (`--yes` skips it), starts the
[`Release`](.github/workflows/release.yml) workflow, follows the run, and
prints the release URL. It never creates a tag itself. Without the script, run
`gh workflow run release.yml --ref main -f version=vX.Y.Z`.

The workflow has four jobs:

1. **Test and build** (`ubuntu-latest`) has read-only permissions. It checks the
   version and tag order, runs [`tests/check.sh`](tests/check.sh) (shellcheck,
   pre-commit secret/path checks, and all Bash tests), builds the archive with
   `git archive`, renders both [`release/bootstrap.sh`](release/bootstrap.sh)
   (`install.sh`) and [`release/bootstrap.ps1`](release/bootstrap.ps1)
   (`install.ps1`) with the version and archive SHA-256, writes `SHA256SUMS`,
   and smoke-tests the built `install.sh` against the archive.
2. **Test on macOS (Bash 3.2)** (`macos-latest`) has read-only permissions and
   runs [`tests/check.sh`](tests/check.sh) (`--test`) under system `/bin/bash`.
3. **Test on Windows (PowerShell)** (`windows-latest`) has read-only permissions,
   syntax-checks all `.ps1` scripts under Windows PowerShell 5.1, and runs
   [`tests/windows.ps1`](tests/windows.ps1) under PowerShell 7+.
4. **Attest and publish** (`ubuntu-latest`, needing all three test jobs) has
   write permissions and runs no repository code. It checks the assets against
   `SHA256SUMS`, attests each asset, tags the tested commit, and publishes the
   release.

Rules for releases:

- Never move or delete a published tag. The `install.sh` of a release contains
  the SHA-256 of its archive. To fix a release, publish a new version.
- Enable release immutability (Settings → Releases), so that nobody can change
  a published release.
- The publish job uses the `release` environment. There you can require a
  reviewer for each release.
- Dependabot updates the pinned actions every week.
- For tests, `DOTFILES_RELEASE_URL` replaces the URL of the release assets, for
  example with a `file://` directory. The SHA-256 check still applies.

## Adding a package

Follow [Adding a package](AGENTS.md#adding-a-package) in `AGENTS.md`.

## Tests

Run the full lint, pre-commit, and test suite from the repository root with
`bash tests/check.sh`, or run an individual suite such as
`bash tests/install-dry-run.sh`.

| Test | Checks |
| --- | --- |
| `tests/check.sh` | Shared runner for `shellcheck`, `.githooks/pre-commit --all`, and all suites (`--lint`, `--test`) |
| `tests/repo-hygiene.sh` | Static safety, Bash 3.2, shellcheck reason, docs, and workflow pin checks |
| `tests/pre-commit.sh` | The pre-commit hook: each blocked category, large files, staged content, and `--all` |
| `tests/install-dry-run.sh` | Dry runs of the installer across platforms, groups, `configs`, and `status` |
| `tests/shell-profile.sh` | The rc block, `mise` shims/activation, and the shell profile |
| `tests/agent-configs.sh` | Raw agent config syntax, installs, `merge-json`, backups, and dry-run isolation |
| `tests/bootstrap.sh` | The release bootstrap: a local archive, cache reuse, `file` and `curl \| bash` forms, integrity failures, and the unrendered template |
| `tests/windows.ps1` | PowerShell syntax checks, Windows CLI/groups/configs/`merge-json`, profile wiring, and Windows `bootstrap.ps1` end-to-end |
