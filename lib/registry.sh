# shellcheck shell=bash
# Declarative package table and the dispatcher that installs one row.
# A row is: id|label|bin|ubuntu spec|macos spec|link|groups
#   bin     A command name. When the adapter finds it, the package is present
#           (this covers snap and manual installs). "-" skips the check.
#   spec    "<method> <args...>". "-" is not supported on this OS (the summary
#           shows the link). "n/a" is not applicable (no link).
#   groups  Space-separated group tags (core, agents, desktop).

# The row order is the install order: a later row can need an earlier row.
registry_rows() {
  cat <<'EOF'
git|Git|-|apt git|formula git|https://git-scm.com/downloads|core
gh|GitHub CLI|-|apt_repo github-cli gh|formula gh|https://cli.github.com/|core
btop|btop|-|apt btop|formula btop|https://github.com/aristocratos/btop#installation|core
php|PHP (distro default, 8.5 on 26.04)|-|apt php-cli php-curl php-mbstring php-xml php-zip php-intl php-sqlite3 php-bcmath php-gd|formula php|https://www.php.net/downloads.php|core
composer|Composer|composer|tool composer|formula composer|https://getcomposer.org/download/|core
uv|uv|-|tool uv|tool uv|https://docs.astral.sh/uv/getting-started/installation/|core
python|Python (latest stable, uv)|-|tool python|tool python|https://www.python.org/downloads/|core
node|Node.js LTS (mise)|-|tool node|tool node|https://mise.jdx.dev/installing-mise.html|core
bun|Bun|-|tool bun|tool bun|https://bun.com/docs/installation|core
pnpm|pnpm|-|tool pnpm|tool pnpm|https://pnpm.io/installation|core
pnpm-store|pnpm global virtual store|-|tool pnpm_store|tool pnpm_store|https://pnpm.io/settings/node-modules|core
omp|omp|-|tool omp|tool omp|https://omp.sh/|agents
docks-kit|docks-kit|-|tool docks_kit|tool docks_kit|https://github.com/DocksDocks/docks-kit|agents
docks-kit-sync|docks-kit sync|-|tool docks_kit_sync|tool docks_kit_sync|https://github.com/DocksDocks/docks-kit|agents
claude|Claude Code|-|tool claude|tool claude|https://code.claude.com/docs/en/setup|agents
codex|Codex CLI|-|tool codex|tool codex|https://developers.openai.com/codex/cli|agents
agy|Antigravity CLI|-|tool agy|tool agy|https://antigravity.google/docs/getting-started|agents
docker|Docker Engine|-|apt_repo docker docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker-ce-rootless-extras uidmap dbus-user-session slirp4netns|cask docker-desktop Docker.app|https://docs.docker.com/get-started/get-docker/|core
docker-rootless|Docker rootless mode|-|tool docker_rootless|n/a|https://docs.docker.com/engine/security/rootless/|core
tailscale|Tailscale|-|apt_repo tailscale tailscale tailscale-archive-keyring|cask tailscale-app Tailscale.app|https://tailscale.com/download|core
chrome|Google Chrome|google-chrome|deb chrome|cask google-chrome Google Chrome.app|https://www.google.com/chrome/|desktop
github-desktop|GitHub Desktop|-|n/a|cask github GitHub Desktop.app|https://desktop.github.com/download/|desktop
tern|Tern|-|tool tern|tool tern|https://stencil.so/tern|desktop
EOF
}

# Fields of the row that registry_lookup found last.
ROW_ID=''
ROW_LABEL=''
ROW_BIN=''
ROW_UBUNTU=''
ROW_MACOS=''
ROW_LINK=''
# shellcheck disable=SC2034  # Part of registry_lookup row metadata for callers.
ROW_GROUPS=''

# Spec parsed by registry_parse_spec.
SPEC_METHOD=''
SPEC_ARGS=()

registry_lookup() {
  local id label bin ubuntu macos link groups

  while IFS='|' read -r id label bin ubuntu macos link groups; do
    if [ "$id" = "$1" ]; then
      ROW_ID="$id"
      ROW_LABEL="$label"
      ROW_BIN="$bin"
      ROW_UBUNTU="$ubuntu"
      ROW_MACOS="$macos"
      ROW_LINK="$link"
      # shellcheck disable=SC2034  # Part of registry_lookup row metadata for callers.
      ROW_GROUPS="$groups"
      return 0
    fi
  done < <(registry_rows)
  return 1
}

registry_ids() {
  local id rest

  while IFS='|' read -r id rest; do
    printf '%s\n' "$id"
  done < <(registry_rows)
}

registry_has_id() {
  local id rest

  while IFS='|' read -r id rest; do
    if [ "$id" = "$1" ]; then
      return 0
    fi
  done < <(registry_rows)
  return 1
}

registry_groups() {
  local id label bin ubuntu macos link groups group seen=' '

  while IFS='|' read -r id label bin ubuntu macos link groups; do
    for group in $groups; do
      case "$seen" in
        *" $group "*) ;;
        *)
          seen="$seen$group "
          printf '%s\n' "$group"
          ;;
      esac
    done
  done < <(registry_rows)
}

registry_has_group() {
  local id label bin ubuntu macos link groups

  [ -n "${1:-}" ] || return 1
  while IFS='|' read -r id label bin ubuntu macos link groups; do
    case " $groups " in
      *" $1 "*) return 0 ;;
    esac
  done < <(registry_rows)
  return 1
}

registry_group_ids() {
  local id label bin ubuntu macos link groups

  [ -n "${1:-}" ] || return 1
  while IFS='|' read -r id label bin ubuntu macos link groups; do
    case " $groups " in
      *" $1 "*) printf '%s\n' "$id" ;;
    esac
  done < <(registry_rows)
}

# Packages managed on the Windows host when running inside WSL2.
registry_wsl_na() {
  case "$1" in
    docker | docker-rootless | tailscale | chrome | tern) return 0 ;;
    *) return 1 ;;
  esac
}

# Effective spec for <id> on PLATFORM_OS (takes PLATFORM_WSL into account).
registry_row_spec() {
  local id="$1" ubuntu="$2" macos="$3"

  case "$PLATFORM_OS" in
    ubuntu)
      if [ "${PLATFORM_WSL:-0}" = 1 ] && registry_wsl_na "$id"; then
        printf 'n/a\n'
      else
        printf '%s\n' "$ubuntu"
      fi
      ;;
    macos) printf '%s\n' "$macos" ;;
    *) die "unknown platform: $PLATFORM_OS" ;;
  esac
}

# The spec of the row from registry_lookup for PLATFORM_OS.
registry_spec() {
  registry_row_spec "$ROW_ID" "$ROW_UBUNTU" "$ROW_MACOS"
}

# Split "<method> <args...>" into SPEC_METHOD and SPEC_ARGS. A cask spec has
# two arguments: the token and an app name that can contain spaces.
registry_parse_spec() {
  local spec="$1" rest token

  SPEC_METHOD="${spec%% *}"
  rest="${spec#"$SPEC_METHOD"}"
  rest="${rest# }"
  if [ "$SPEC_METHOD" = cask ]; then
    token="${rest%% *}"
    rest="${rest#"$token"}"
    SPEC_ARGS=("$token" "${rest# }")
  else
    IFS=' ' read -r -a SPEC_ARGS <<<"$rest"
  fi
}

registry_list() {
  local id label bin ubuntu macos link groups spec method

  printf '%-16s %-8s %-30s %s\n' ID GROUP LABEL "METHOD ($PLATFORM_OS)"
  while IFS='|' read -r id label bin ubuntu macos link groups; do
    spec="$(registry_row_spec "$id" "$ubuntu" "$macos")"
    method="${spec%% *}"
    if [ "$method" = - ]; then
      method='unsupported'
    fi
    printf '%-16s %-8s %-30s %s\n' "$id" "$groups" "$label" "$method"
  done < <(registry_rows)
}

# Generic capability and sync-type hooks for status and install dispatchers.
method_tool_supported() {
  declare -F "tool_${1}_supported" >/dev/null || return 0
  "tool_${1}_supported"
}

method_tool_is_sync() {
  declare -F "tool_${1:-}_is_sync" >/dev/null
}

registry_method_supported() {
  local method="$1"

  shift
  declare -F "method_${method}_supported" >/dev/null || return 0
  "method_${method}_supported" "$@"
}

# Read-only status of every registry row on this platform (no network, no writes).
registry_status() {
  local id label bin ubuntu macos link groups spec status color

  printf '  %-16s %-13s %-8s %s\n' ID STATUS GROUP LABEL
  while IFS='|' read -r id label bin ubuntu macos link groups; do
    spec="$(registry_row_spec "$id" "$ubuntu" "$macos")"
    case "$spec" in
      -)
        status='unsupported'
        color=33
        ;;
      n/a)
        status='n/a'
        color=2
        ;;
      *)
        registry_parse_spec "$spec"
        if ! registry_method_supported "$SPEC_METHOD" ${SPEC_ARGS[@]+"${SPEC_ARGS[@]}"}; then
          status='unsupported'
          color=33
        elif [ "$SPEC_METHOD" = tool ] && [ "${#SPEC_ARGS[@]}" -gt 0 ] &&
          method_tool_is_sync "${SPEC_ARGS[0]}"; then
          status='sync'
          color=36
        elif { [ "$bin" != - ] && os_has_command "$bin"; } ||
          { declare -F "method_${SPEC_METHOD}_present" >/dev/null &&
            "method_${SPEC_METHOD}_present" ${SPEC_ARGS[@]+"${SPEC_ARGS[@]}"} >/dev/null 2>&1; }; then
          status='present'
          color=32
        else
          status='missing'
          color=33
        fi
        ;;
    esac
    printf '  %-16s ' "$id"
    paint out "$color" "$(printf '%-13s' "$status")"
    printf ' %-8s %s\n' "$groups" "$label"
  done < <(registry_rows)
}

# Generic method for the cross-OS tools in lib/tools/*.sh. A missing tool
# function is a failure of this package only, not of the run.
method_tool_present() {
  declare -F "tool_${1}_present" >/dev/null || return 1
  "tool_${1}_present"
}

method_tool_install() {
  if ! declare -F "tool_${1}_install" >/dev/null; then
    warn "no installer function tool_${1}_install"
    return 1
  fi
  "tool_${1}_install"
}

# Record the result of a successful install. A dry-run only plans the work;
# mark_planned lets later packages accept the missing command of this one.
registry_record_success() {
  if [ "$DRY_RUN" = 1 ]; then
    out_flush
    mark_planned "$ROW_ID"
    record_result "$ROW_ID" "$ROW_LABEL" planned "$ROW_LINK"
  else
    log_status installed 'Installed.'
    record_result "$ROW_ID" "$ROW_LABEL" installed "$ROW_LINK"
  fi
}

# Install one registry row. Each outcome goes to the report; one failure
# never stops the run. An unchanged row joins the shared "Already present"
# line; every other row gets its own "==>" header.
install_package() {
  local spec rc

  registry_lookup "$1" || die "unknown package id: $1"
  spec="$(registry_spec)"
  case "$spec" in
    -)
      step "$ROW_LABEL ($ROW_ID)"
      log_status unsupported "Not supported on $PLATFORM_OS; install by hand: $ROW_LINK"
      record_result "$ROW_ID" "$ROW_LABEL" unsupported "$ROW_LINK"
      return 0
      ;;
    n/a)
      quiet_add "$ROW_ID (n/a)"
      record_result "$ROW_ID" "$ROW_LABEL" n/a '-'
      return 0
      ;;
  esac

  registry_parse_spec "$spec"
  if ! declare -F "method_${SPEC_METHOD}_present" >/dev/null ||
    ! declare -F "method_${SPEC_METHOD}_install" >/dev/null; then
    step "$ROW_LABEL ($ROW_ID)"
    warn "the $PLATFORM_OS adapter has no method '$SPEC_METHOD'"
    record_result "$ROW_ID" "$ROW_LABEL" failed "$ROW_LINK" "no method $SPEC_METHOD"
    return 0
  fi

  if { [ "$ROW_BIN" != - ] && os_has_command "$ROW_BIN"; } ||
    "method_${SPEC_METHOD}_present" ${SPEC_ARGS[@]+"${SPEC_ARGS[@]}"} >/dev/null; then
    quiet_add "$ROW_ID"
    record_result "$ROW_ID" "$ROW_LABEL" present "$ROW_LINK"
    return 0
  fi

  # The header prints with the first output of the install. A routine sync
  # that prints nothing joins the shared line instead.
  defer_step "$ROW_LABEL ($ROW_ID)"
  if "method_${SPEC_METHOD}_install" ${SPEC_ARGS[@]+"${SPEC_ARGS[@]}"}; then
    rc=0
  else
    rc=$?
  fi
  case "$rc" in
    0) registry_record_success ;;
    "$RC_SYNCED")
      if [ -n "$PENDING_STEP" ]; then
        quiet_add "$ROW_ID (synced)"
      elif [ "$DRY_RUN" != 1 ]; then
        log_status synced 'Synced.'
      fi
      record_result "$ROW_ID" "$ROW_LABEL" synced "$ROW_LINK"
      ;;
    "$RC_UNSUPPORTED")
      log_status unsupported "Not supported on $PLATFORM_OS $PLATFORM_ARCH; install by hand: $ROW_LINK"
      record_result "$ROW_ID" "$ROW_LABEL" unsupported "$ROW_LINK" "$PLATFORM_ARCH"
      ;;
    *)
      warn "$ROW_ID: install failed (exit code $rc)"
      record_result "$ROW_ID" "$ROW_LABEL" failed "$ROW_LINK" "exit code $rc"
      ;;
  esac
  end_step
  return 0
}

# Validate every id before any work, then install in registry order, so that
# a dependency always comes before the package that needs it. The ids go into
# an array first: an installer that reads stdin must not eat the id list.
install_packages() {
  local id selected=' '
  local -a ids

  for id in "$@"; do
    registry_has_id "$id" || die "unknown package id: $id (run ./install.sh list)"
    selected="$selected$id "
  done
  ids=()
  while IFS= read -r id; do
    if [ "$selected" = ' ' ]; then
      ids[${#ids[@]}]="$id"
      continue
    fi
    case "$selected" in
      *" $id "*) ids[${#ids[@]}]="$id" ;;
    esac
  done < <(registry_ids)
  for id in ${ids[@]+"${ids[@]}"}; do
    install_package "$id"
  done
}
