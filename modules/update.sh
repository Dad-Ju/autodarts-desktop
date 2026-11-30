#!/bin/bash
# Copy this tree into place and refresh it from Git on boot.

DEFAULT_REPO_URL="https://github.com/dartflight-labs/ad-kiosk.git"
RUNNER_STATE_DIR=/var/lib/autodarts-runner
PENDING_MAJOR_FILE="${RUNNER_STATE_DIR}/pending-major"
MIGRATIONS_DONE_FILE="${RUNNER_STATE_DIR}/migrations.done"
MAJOR_ETA_MINUTES="${MAJOR_ETA_MINUTES:-15}"

read_version_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    tr -d '[:space:]' <"$path"
  else
    printf '0.0.0'
  fi
}

installed_version() {
  read_version_file "${INSTALL_ROOT}/VERSION"
}

version_parts() {
  local v="${1:-0.0.0}"
  local major=0 minor=0 patch=0
  IFS=. read -r major minor patch <<<"$v" || true
  major="${major:-0}"
  minor="${minor:-0}"
  patch="${patch:-0}"
  printf '%s %s %s' "$major" "$minor" "$patch"
}

# Prints: major | minor | patch | same | older
classify_bump() {
  local from="$1"
  local to="$2"
  local fa fb fc ta tb tc
  read -r fa fb fc <<<"$(version_parts "$from")"
  read -r ta tb tc <<<"$(version_parts "$to")"
  if [[ "$ta" -gt "$fa" ]]; then
    printf 'major'
  elif [[ "$ta" -eq "$fa" && "$tb" -gt "$fb" ]]; then
    printf 'minor'
  elif [[ "$ta" -eq "$fa" && "$tb" -eq "$fb" && "$tc" -gt "$fc" ]]; then
    printf 'patch'
  elif [[ "$ta" -eq "$fa" && "$tb" -eq "$fb" && "$tc" -eq "$fc" ]]; then
    printf 'same'
  else
    printf 'older'
  fi
}

ensure_state_dir() {
  install -d -m 0755 "$RUNNER_STATE_DIR"
}

write_pending_major() {
  local from="$1"
  local to="$2"
  ensure_state_dir
  cat >"$PENDING_MAJOR_FILE" <<EOF
FROM_VERSION=${from}
TARGET_VERSION=${to}
ETA_MINUTES=${MAJOR_ETA_MINUTES}
CONFIRMED=0
EOF
}

read_pending_major() {
  [[ -f "$PENDING_MAJOR_FILE" ]] || return 1
  # shellcheck disable=SC1090
  source "$PENDING_MAJOR_FILE"
}

confirm_pending_major() {
  ensure_state_dir
  if [[ ! -f "$PENDING_MAJOR_FILE" ]]; then
    return 1
  fi
  sed -i 's/^CONFIRMED=.*/CONFIRMED=1/' "$PENDING_MAJOR_FILE"
}

clear_pending_major() {
  rm -f "$PENDING_MAJOR_FILE"
}

relink_runner() {
  chown -R root:root "$INSTALL_ROOT"
  chmod 0755 "${INSTALL_ROOT}/setup.sh" "${INSTALL_ROOT}/bin/"* 2>/dev/null || true
  chmod 0755 "$INSTALL_ROOT" "${INSTALL_ROOT}/bin" "${INSTALL_ROOT}/modules" "${INSTALL_ROOT}/share" 2>/dev/null || true
  chmod -R a+rX "$INSTALL_ROOT"
  find "$INSTALL_ROOT" -type f \( -name '*.sh' -o -path '*/bin/*' -o -name 'xinitrc' -o -name 'openbox-autostart' \) -exec sed -i 's/\r$//' {} + 2>/dev/null || true
  ln -sfn "${INSTALL_ROOT}/setup.sh" /usr/local/sbin/autodarts-runner
  local cmd
  for cmd in "${INSTALL_ROOT}/bin/"*; do
    [[ -f "$cmd" ]] || continue
    ln -sfn "$cmd" "/usr/local/bin/$(basename "$cmd")"
  done
}

updater_fingerprint() {
  if [[ -f "${INSTALL_ROOT}/modules/update.sh" ]]; then
    sha256sum "${INSTALL_ROOT}/modules/update.sh" | awk '{print $1}'
  else
    printf 'missing'
  fi
}

# Ledger of applied migration basenames (one per line). Fresh setup seeds every
# migration shipped in the tree so upgrade one-shots are skipped on new boards.
migration_basename_list() {
  local dir="${INSTALL_ROOT}/migrations" mig
  [[ -d "$dir" ]] || return 0
  shopt -s nullglob
  for mig in "$dir"/[0-9]*.sh; do
    [[ -f "$mig" ]] || continue
    basename "$mig"
  done
  shopt -u nullglob
}

seed_migrations_done() {
  # Only when explicitly allowed (fresh `setup`): never during major re-entry, or a
  # failed pending run could be skipped by seeding the ledger without executing.
  [[ "${AUTODARTS_ALLOW_MIG_SEED:-0}" == 1 ]] || return 0
  ensure_state_dir
  [[ -f "$MIGRATIONS_DONE_FILE" ]] && return 0
  local tmp count
  tmp="$(mktemp)"
  migration_basename_list | sort -u >"$tmp"
  count="$(wc -l <"$tmp" | tr -d ' ')"
  install -m 0644 "$tmp" "$MIGRATIONS_DONE_FILE"
  rm -f "$tmp"
  log "Seeded migrations.done (${count} entries)"
}

migration_is_done() {
  local name="$1"
  [[ -f "$MIGRATIONS_DONE_FILE" ]] || return 1
  grep -Fxq "$name" "$MIGRATIONS_DONE_FILE"
}

migration_mark_done() {
  local name="$1"
  ensure_state_dir
  touch "$MIGRATIONS_DONE_FILE"
  if ! grep -Fxq "$name" "$MIGRATIONS_DONE_FILE"; then
    printf '%s\n' "$name" >>"$MIGRATIONS_DONE_FILE"
  fi
}

# Run only migrations missing from migrations.done. Failed scripts stay pending.
run_pending_migrations() {
  local from="${1:-}" to="${2:-}"
  local mig dir name rc=0
  dir="${INSTALL_ROOT}/migrations"
  [[ -d "$dir" ]] || return 0
  from="${from:-$(installed_version)}"
  to="${to:-$from}"
  shopt -s nullglob
  for mig in "$dir"/[0-9]*.sh; do
    [[ -f "$mig" ]] || continue
    name="$(basename "$mig")"
    if migration_is_done "$name"; then
      continue
    fi
    log "Running migration ${name}"
    if FROM_VERSION="$from" TO_VERSION="$to" INSTALL_ROOT="$INSTALL_ROOT" \
      KIOSK_USER="${KIOSK_USER:-}" ENV_FILE="${ENV_FILE:-/etc/autodarts-runner.env}" \
      bash "$mig"; then
      migration_mark_done "$name"
    else
      warn "Migration ${name} failed"
      rc=1
    fi
  done
  shopt -u nullglob
  return "$rc"
}

# Compat name used by older docs / callers.
run_migrations() {
  run_pending_migrations "$@"
}

# After pull: if update.sh changed, re-exec so apply uses the new migration logic.
# how=boot → setup.sh boot; how=cli → autodarts-update. Returns 1 when no re-exec.
reexec_updater_if_stale() {
  local from="$1" to="$2" how="$3"
  local now
  now="$(updater_fingerprint)"
  if [[ "${AUTODARTS_UPDATER_REEXEC:-0}" == 1 ]]; then
    return 1
  fi
  if [[ -z "${AUTODARTS_UPDATER_FP:-}" || "${AUTODARTS_UPDATER_FP}" == "$now" ]]; then
    return 1
  fi
  log "Updater changed; re-running apply with new update.sh (${from} -> ${to})"
  export AUTODARTS_UPDATER_REEXEC=1
  export AUTODARTS_UPDATE_FROM="$from"
  export AUTODARTS_UPDATE_TO="$to"
  case "$how" in
    cli)
      exec "${INSTALL_ROOT}/bin/autodarts-update"
      ;;
    boot)
      export RUNNER_UPDATED=1
      exec "${INSTALL_ROOT}/setup.sh" boot
      ;;
    *)
      warn "reexec_updater_if_stale: unknown how=${how}"
      return 1
      ;;
  esac
}

finish_repo_update_apply() {
  local from="${1:-${AUTODARTS_UPDATE_FROM:-}}"
  local to="${2:-${AUTODARTS_UPDATE_TO:-}}"
  to="${to:-$(installed_version)}"
  from="${from:-$to}"
  run_pending_migrations "$from" "$to" || warn "Pending migrations reported errors"
  apply_kiosk_update_soft
}

apply_kiosk_update_soft() {
  relink_runner
  # Idempotent desktop/session refresh (e.g. autodarts-xsession for AnyDesk/X11).
  if [[ -n "${KIOSK_USER:-}" && -f "${INSTALL_ROOT}/modules/kiosk.sh" ]]; then
    # shellcheck source=/dev/null
    source "${INSTALL_ROOT}/modules/common.sh"
    # shellcheck source=/dev/null
    source "${INSTALL_ROOT}/modules/kiosk.sh"
    # Tools / Editor (mousepad) and yad prompts — soft path must refresh these too.
    if declare -F apt_install >/dev/null 2>&1; then
      if [[ ! -x /usr/bin/mousepad ]] && package_available mousepad; then
        apt_install mousepad || warn "mousepad install failed"
      fi
      if [[ ! -x /usr/bin/yad ]] && package_available yad; then
        apt_install yad || warn "yad install failed"
      fi
    fi
    if declare -F install_kiosk_session >/dev/null 2>&1; then
      ROOT="$INSTALL_ROOT" install_kiosk_session || warn "install_kiosk_session during soft update failed"
    fi
    if [[ -f "${INSTALL_ROOT}/modules/desktop.sh" ]]; then
      # shellcheck source=/dev/null
      source "${INSTALL_ROOT}/modules/desktop.sh"
      if declare -F install_desktop >/dev/null 2>&1; then
        ROOT="$INSTALL_ROOT" install_desktop || warn "install_desktop during soft update failed"
      fi
    fi
  fi
}

apply_kiosk_update_major() {
  local from="$1"
  local to="$2"
  run_pending_migrations "$from" "$to"
  # Re-enter setup idempotently with current env flags (quirks registry + core).
  if [[ -x "${INSTALL_ROOT}/setup.sh" ]]; then
    local args=(setup --user "$KIOSK_USER")
    [[ -n "${REPO_URL:-}" ]] && args+=(--repo-url "$REPO_URL")
    [[ -n "${PLAY_URL:-}" ]] && args+=(--play-url "$PLAY_URL")
    [[ "${TRACK:-}" == "beta" ]] && args+=(--beta)
    [[ "${UVC:-0}" == 1 ]] && args+=(--uvc)
    [[ "${DARTS_HUB:-0}" == 1 ]] && args+=(--darts-hub)
    # Enabled quirks are re-applied via registry after setup, not CLI flags.
    "${INSTALL_ROOT}/setup.sh" "${args[@]}"
  else
    apply_kiosk_update_soft
  fi
  # shellcheck source=modules/quirks.sh
  source "${INSTALL_ROOT}/modules/quirks.sh" 2>/dev/null || true
  if declare -F apply_enabled_quirks >/dev/null 2>&1; then
    apply_enabled_quirks || warn "Enabled quirks could not all be applied"
  fi
}

sync_tree() {
  mkdir -p "$(dirname "$INSTALL_ROOT")"
  if [[ -z "${REPO_URL:-}" ]]; then
    REPO_URL="$DEFAULT_REPO_URL"
  fi
  # Setup from a checkout always installs *this* tree. Bootstrap ISOs clone
  # into INSTALL_ROOT on firstboot; ensure_repo still repairs remotes on boot.
  copy_local_tree
  if [[ -n "$REPO_URL" && -d "${INSTALL_ROOT}/.git" ]]; then
    if git -C "$INSTALL_ROOT" remote get-url origin >/dev/null 2>&1; then
      git -C "$INSTALL_ROOT" remote set-url origin "$REPO_URL"
    else
      git -C "$INSTALL_ROOT" remote add origin "$REPO_URL"
    fi
  fi
  relink_runner
}

copy_local_tree() {
  if [[ "$ROOT" == "$INSTALL_ROOT" ]]; then
    return 0
  fi
  mkdir -p "$INSTALL_ROOT"
  rm -rf "${INSTALL_ROOT:?}/modules" "${INSTALL_ROOT:?}/bin" "${INSTALL_ROOT:?}/share" \
    "${INSTALL_ROOT:?}/quirks" "${INSTALL_ROOT:?}/migrations" "${INSTALL_ROOT:?}/python"
  cp -a "${ROOT}/setup.sh" "${ROOT}/README.md" "${ROOT}/modules" "${ROOT}/bin" "${ROOT}/share" "$INSTALL_ROOT/"
  [[ -f "${ROOT}/VERSION" ]] && cp -a "${ROOT}/VERSION" "${INSTALL_ROOT}/VERSION"
  [[ -d "${ROOT}/migrations" ]] && cp -a "${ROOT}/migrations" "${INSTALL_ROOT}/migrations"
  [[ -d "${ROOT}/quirks" ]] && cp -a "${ROOT}/quirks" "${INSTALL_ROOT}/quirks"
  [[ -d "${ROOT}/python" ]] && cp -a "${ROOT}/python" "${INSTALL_ROOT}/python"
  if [[ -f "${ROOT}/.gitattributes" ]]; then
    cp -a "${ROOT}/.gitattributes" "${INSTALL_ROOT}/.gitattributes"
  fi
}

install_boot_service() {
  cat >/etc/systemd/system/autodarts-runner.service <<EOF
[Unit]
Description=Update Autodarts runner and the board
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=${INSTALL_ROOT}/setup.sh boot
TimeoutStartSec=600

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable autodarts-runner.service
}

git_head() {
  if [[ -d "${INSTALL_ROOT}/.git" ]]; then
    git -C "$INSTALL_ROOT" rev-parse HEAD 2>/dev/null || printf 'none'
  else
    printf 'none'
  fi
}

tracking_branch() {
  local branch
  # Developer override for test installs (Settings → Versions / Config).
  if [[ -n "${REPO_BRANCH:-}" ]]; then
    printf '%s' "$REPO_BRANCH"
    return 0
  fi
  branch="$(git -C "$INSTALL_ROOT" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's@^origin/@@' || true)"
  if [[ -z "$branch" ]]; then
    if git -C "$INSTALL_ROOT" show-ref --verify --quiet refs/remotes/origin/main; then
      branch="main"
    elif git -C "$INSTALL_ROOT" show-ref --verify --quiet refs/remotes/origin/master; then
      branch="master"
    else
      return 1
    fi
  fi
  printf '%s' "$branch"
}

# Ensure INSTALL_ROOT is a git checkout of REPO_URL when possible.
ensure_repo() {
  if [[ -z "${REPO_URL:-}" ]]; then
    REPO_URL="$DEFAULT_REPO_URL"
  fi
  [[ -n "$REPO_URL" ]] || return 1

  # Git refuses operations when the tree is not owned by the caller (e.g. after
  # a non-root unpack). Always normalize before fetch/clone work.
  chown -R root:root "$INSTALL_ROOT" 2>/dev/null || true
  git config --global --add safe.directory "$INSTALL_ROOT" 2>/dev/null || true

  if [[ ! -d "${INSTALL_ROOT}/.git" ]]; then
    local staging
    staging="$(mktemp -d)"
    log "Converting snapshot to git clone from ${REPO_URL}"
    if ! git clone --depth 1 -- "$REPO_URL" "${staging}/tree"; then
      rm -rf "$staging"
      warn "Could not clone ${REPO_URL}"
      return 1
    fi
    # Preserve local-only state dirs if any under INSTALL_ROOT — state lives in /var/lib.
    rm -rf "$INSTALL_ROOT"
    mv "${staging}/tree" "$INSTALL_ROOT"
    rm -rf "$staging"
    relink_runner
    return 0
  fi

  if git -C "$INSTALL_ROOT" remote get-url origin >/dev/null 2>&1; then
    git -C "$INSTALL_ROOT" remote set-url origin "$REPO_URL"
  else
    git -C "$INSTALL_ROOT" remote add origin "$REPO_URL"
  fi
  return 0
}

pull_repo() {
  ensure_repo || return 1
  [[ -d "${INSTALL_ROOT}/.git" ]] || return 1
  git -C "$INSTALL_ROOT" fetch --prune origin || return 1
  local branch
  branch="$(tracking_branch)" || {
    warn "No main or master branch on ${REPO_URL}"
    return 1
  }
  git -C "$INSTALL_ROOT" checkout "$branch" || return 1
  git -C "$INSTALL_ROOT" pull --ff-only origin "$branch" || return 1
  relink_runner
}

remote_version_preview() {
  # After fetch, read VERSION from origin/branch without checking out.
  local branch blob
  branch="$(tracking_branch)" || return 1
  blob="$(git -C "$INSTALL_ROOT" show "origin/${branch}:VERSION" 2>/dev/null | tr -d '[:space:]' || true)"
  if [[ -n "$blob" ]]; then
    printf '%s' "$blob"
  else
    printf '0.0.0'
  fi
}

notify_major_pending() {
  local from="$1"
  local to="$2"
  local eta="${MAJOR_ETA_MINUTES}"
  local title text
  local lang="${LANG:-}"
  if [[ -f /etc/default/locale ]]; then
    lang="$(sed -n 's/^LANG=//p' /etc/default/locale | tail -n 1 | tr -d '"' || true)"
  fi
  case "$lang" in
    de_* | de.*)
      title="Kiosk-Update"
      text="Ein Major-Update ist bereit: ${from} → ${to}

Geschätzte Dauer: etwa ${eta} Minuten.
Nach Bestätigung wird es beim nächsten Neustart angewendet.

Jetzt für den nächsten Neustart vormerken?"
      ;;
    *)
      title="Kiosk update"
      text="A major update is ready: ${from} → ${to}

Approximate time: about ${eta} minutes.
After you confirm, it applies on the next reboot.

Stage it for the next reboot now?"
      ;;
  esac
  if [[ -n "${DISPLAY:-}" ]] && command -v autodarts-dialog >/dev/null 2>&1 && [[ -n "${KIOSK_USER:-}" ]]; then
    if runuser -u "$KIOSK_USER" -- env DISPLAY="${DISPLAY:-:0}" \
      autodarts-dialog question --title="$title" --text="$text" --width=480 2>/dev/null; then
      confirm_pending_major
      return 0
    fi
  fi
  # Non-interactive boot: leave unconfirmed pending for Tools/Update.
  return 0
}

# Shared post-pull apply for boot. Re-execs when update.sh changed so pending
# migrations run under the new updater (avoids stale in-memory migration logic).
apply_after_repo_pull() {
  local before_ver="$1" after_ver="$2" how="${3:-boot}"
  export AUTODARTS_UPDATE_FROM="$before_ver"
  export AUTODARTS_UPDATE_TO="$after_ver"
  reexec_updater_if_stale "$before_ver" "$after_ver" "$how" || true
  finish_repo_update_apply "$before_ver" "$after_ver"
}

process_repo_update() {
  local before_ver after_ver bump
  before_ver="$(installed_version)"
  : "${AUTODARTS_UPDATER_FP:=$(updater_fingerprint)}"
  export AUTODARTS_UPDATER_FP

  if [[ -f "$PENDING_MAJOR_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$PENDING_MAJOR_FILE"
    if [[ "${CONFIRMED:-0}" == 1 ]]; then
      log "Applying confirmed major update ${FROM_VERSION} -> ${TARGET_VERSION}"
      if pull_repo; then
        after_ver="$(installed_version)"
        reexec_updater_if_stale "${FROM_VERSION:-$before_ver}" "$after_ver" boot || true
        apply_kiosk_update_major "${FROM_VERSION:-$before_ver}" "$after_ver"
        clear_pending_major
      else
        warn "Major update pull failed; will retry later"
      fi
      return 0
    fi
  fi

  if ! ensure_repo; then
    return 1
  fi
  if ! git -C "$INSTALL_ROOT" fetch --prune origin; then
    return 1
  fi

  after_ver="$(remote_version_preview || true)"
  [[ -n "$after_ver" ]] || after_ver="$(installed_version)"
  bump="$(classify_bump "$before_ver" "$after_ver")"

  case "$bump" in
    same | older)
      # Still ff-only pull in case of docs-only commits without VERSION bump.
      pull_repo || true
      apply_after_repo_pull "$before_ver" "$(installed_version)" boot
      ;;
    patch | minor)
      log "Update ${before_ver} -> ${after_ver} (${bump}; pending migrations + soft apply)"
      pull_repo || return 1
      apply_after_repo_pull "$before_ver" "$after_ver" boot
      ;;
    major)
      log "Major update available ${before_ver} -> ${after_ver}"
      write_pending_major "$before_ver" "$after_ver"
      notify_major_pending "$before_ver" "$after_ver"
      ;;
  esac
}

# Interactive/CLI kiosk tree update. confirm_cb(from, to) returns 0 to stage major.
# Prints a short status line on stdout for UIs. Returns 0 on success paths.
process_repo_update_interactive() {
  local confirm_cb="${1:-}"
  local before_ver after_ver bump
  before_ver="$(installed_version)"
  : "${AUTODARTS_UPDATER_FP:=$(updater_fingerprint)}"
  export AUTODARTS_UPDATER_FP

  if [[ -f "$PENDING_MAJOR_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$PENDING_MAJOR_FILE"
    if [[ "${CONFIRMED:-0}" == 1 ]]; then
      printf 'major_staged %s %s\n' "${FROM_VERSION}" "${TARGET_VERSION}"
      return 0
    fi
    if [[ -n "$confirm_cb" ]] && "$confirm_cb" "${FROM_VERSION}" "${TARGET_VERSION}"; then
      confirm_pending_major
      printf 'major_confirmed %s %s\n' "${FROM_VERSION}" "${TARGET_VERSION}"
      return 0
    fi
    printf 'major_pending %s %s\n' "${FROM_VERSION}" "${TARGET_VERSION}"
    return 0
  fi

  if ! ensure_repo; then
    printf 'repo_unreachable\n'
    return 1
  fi
  if ! git -C "$INSTALL_ROOT" fetch --prune origin; then
    printf 'fetch_failed\n'
    return 1
  fi

  after_ver="$(remote_version_preview || true)"
  after_ver="${after_ver:-$before_ver}"
  bump="$(classify_bump "$before_ver" "$after_ver")"

  case "$bump" in
    same | older)
      pull_repo >/dev/null 2>&1 || true
      apply_after_repo_pull "$before_ver" "$(installed_version)" cli || true
      printf 'current %s\n' "$before_ver"
      ;;
    patch | minor)
      if ! pull_repo; then
        printf 'apply_failed %s %s %s\n' "$bump" "$before_ver" "$after_ver"
        return 1
      fi
      # Re-exec replaces this process; on return we apply with current (new) code.
      apply_after_repo_pull "$before_ver" "$after_ver" cli
      printf 'applied %s %s %s\n' "$bump" "$before_ver" "$after_ver"
      ;;
    major)
      write_pending_major "$before_ver" "$after_ver"
      if [[ -n "$confirm_cb" ]] && "$confirm_cb" "$before_ver" "$after_ver"; then
        confirm_pending_major
        printf 'major_confirmed %s %s\n' "$before_ver" "$after_ver"
      else
        printf 'major_pending %s %s\n' "$before_ver" "$after_ver"
      fi
      ;;
  esac
  return 0
}

run_apt_updates() {
  apt-get update || return 1
  DEBIAN_FRONTEND=noninteractive apt-get \
    -o Dpkg::Options::=--force-confdef \
    -o Dpkg::Options::=--force-confold \
    upgrade -y || return 1
  apt-get clean || true
  DEBIAN_FRONTEND=noninteractive apt-get autoremove -y || return 1
  if [[ -x /usr/local/sbin/autodarts-aic8800-dkms ]]; then
    /usr/local/sbin/autodarts-aic8800-dkms --pending || return 1
  fi
  return 0
}

board_file_snapshot() {
  local home="$1"
  {
    if [[ -f "${home}/.local/bin/autodarts" ]]; then
      sha256sum "${home}/.local/bin/autodarts"
    fi
    find "${home}/.local/share/autodarts" -type f \
      \( -name 'autodarts' -o -name 'VERSION' -o -name 'version' -o -name 'version.txt' \) \
      -print0 2>/dev/null | sort -z | xargs -0 sha256sum 2>/dev/null
  } | sha256sum | awk '{print $1}'
}

board_version_string() {
  local home="$1"
  local bin="${home}/.local/bin/autodarts"
  local out=""
  if [[ -x "$bin" && -n "${KIOSK_USER:-}" ]]; then
    out="$(runuser -u "$KIOSK_USER" -- timeout 5 "$bin" --version 2>/dev/null | head -n 1 || true)"
    if [[ ! "$out" =~ [0-9] ]]; then
      out=""
    fi
  fi
  if [[ -z "$out" ]]; then
    out="$(curl -fsS --max-time 2 http://127.0.0.1:3180/api/version 2>/dev/null || true)"
    out="${out//$'\n'/ }"
  fi
  printf '%s\n' "${out:-unknown}"
}

restart_board_service() {
  local uid
  [[ -n "${KIOSK_USER:-}" ]] || return 1
  uid="$(id -u "$KIOSK_USER")"
  systemctl start "user@${uid}.service" || true
  runuser -u "$KIOSK_USER" -- env \
    XDG_RUNTIME_DIR="/run/user/${uid}" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${uid}/bus" \
    systemctl --user restart autodarts.service
}

# Returns: unchanged | updated | missing | failed
run_board_release_update() {
  local home bin before_version before_files after_version after_files
  if [[ -z "${KIOSK_USER:-}" ]] || ! id "$KIOSK_USER" >/dev/null 2>&1; then
    printf 'missing\n'
    return 1
  fi
  home="$(getent passwd "$KIOSK_USER" | cut -d: -f6)"
  bin="${home}/.local/bin/autodarts"
  if [[ ! -x "$bin" ]]; then
    printf 'missing\n'
    return 1
  fi
  before_version="$(board_version_string "$home")"
  before_files="$(board_file_snapshot "$home")"
  # Board CLI chatter must not mix into the status line captured by callers.
  if ! runuser -u "$KIOSK_USER" -- "$bin" update >&2; then
    printf 'failed\n'
    return 1
  fi
  after_version="$(board_version_string "$home")"
  after_files="$(board_file_snapshot "$home")"
  if [[ "$before_files" == "$after_files" ]]; then
    printf 'unchanged %s\n' "$before_version"
    return 0
  fi
  if ! restart_board_service; then
    printf 'updated_no_restart %s %s\n' "$before_version" "$after_version"
    return 1
  fi
  printf 'updated %s %s\n' "$before_version" "$after_version"
  return 0
}

boot_main() {
  if [[ ! -f "$ENV_FILE" ]]; then
    die "Missing ${ENV_FILE}. Run setup before boot."
  fi
  resolve_kiosk_user
  # shellcheck source=modules/quirks.sh
  source "${ROOT}/modules/quirks.sh" 2>/dev/null || true

  local before after
  before="$(git_head)"
  export AUTODARTS_UPDATER_FP="${AUTODARTS_UPDATER_FP:-$(updater_fingerprint)}"
  if [[ "${RUNNER_UPDATED:-0}" != 1 ]]; then
    if process_repo_update; then
      after="$(git_head)"
      if [[ "$before" != "$after" && "$before" != "none" ]]; then
        log "Repo updated (${before} -> ${after}); running the new boot once"
        export RUNNER_UPDATED=1
        export AUTODARTS_UPDATER_REEXEC=1
        export AUTODARTS_UPDATE_FROM="${AUTODARTS_UPDATE_FROM:-}"
        export AUTODARTS_UPDATE_TO="${AUTODARTS_UPDATE_TO:-$(installed_version)}"
        if [[ -z "${AUTODARTS_UPDATE_FROM}" ]]; then
          AUTODARTS_UPDATE_FROM="$(
            git -C "$INSTALL_ROOT" show 'HEAD@{1}:VERSION' 2>/dev/null | tr -d '[:space:]' || true
          )"
          export AUTODARTS_UPDATE_FROM
        fi
        exec "${INSTALL_ROOT}/setup.sh" boot
      fi
    else
      log "No repo update. Continuing with the installed copy."
      run_pending_migrations || warn "Pending migrations reported errors"
      apply_kiosk_update_soft || true
    fi
  else
    # Second pass with the pulled tree / new update.sh: pending ledger + soft apply.
    log "Finishing update apply with new updater"
    finish_repo_update_apply
  fi
  if declare -F migrate_legacy_flags_to_quirks >/dev/null 2>&1; then
    migrate_legacy_flags_to_quirks || warn "Legacy quirk flag migration failed"
  fi
  if declare -F update_enabled_quirks >/dev/null 2>&1; then
    update_enabled_quirks || warn "Quirk updates failed"
  fi
  update_board
}
