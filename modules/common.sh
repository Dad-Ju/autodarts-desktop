#!/bin/bash
# Shared helpers. Sourced by setup.sh, never executed on its own.

log() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

kiosk_home() {
  getent passwd "$KIOSK_USER" | cut -d: -f6
}

kiosk_group() {
  id -gn "$KIOSK_USER"
}

run_as() {
  local user="$1"
  shift
  local home
  home="$(getent passwd "$user" | cut -d: -f6)"
  [[ -n "$home" ]] || die "no home directory for ${user}"
  runuser -u "$user" -- env \
    HOME="$home" \
    USER="$user" \
    LOGNAME="$user" \
    PATH="${home}/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    "$@"
}

run_user_systemd() {
  local uid
  uid="$(id -u "$KIOSK_USER")"
  run_as "$KIOSK_USER" \
    env XDG_RUNTIME_DIR="/run/user/${uid}" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${uid}/bus" \
    "$@"
}

ensure_user_manager() {
  local uid
  uid="$(id -u "$KIOSK_USER")"
  loginctl enable-linger "$KIOSK_USER"
  systemctl start "user@${uid}.service" || true
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    if [[ -S "/run/user/${uid}/bus" ]]; then
      return 0
    fi
    sleep 0.25
  done
  warn "user manager for ${KIOSK_USER} has no bus yet; user services start on next login"
  return 0
}

require_debian() {
  [[ -f /etc/debian_version ]] || die "This installer supports Debian, Ubuntu, and Raspberry Pi OS."
  command -v apt-get >/dev/null 2>&1 || die "apt-get is required."
  command -v systemctl >/dev/null 2>&1 || die "systemd is required."
}

require_root() {
  if [[ "$(id -u)" -ne 0 ]]; then
    if command -v sudo >/dev/null 2>&1; then
      exec sudo -- "$0" "$@"
    fi
    die "Run this as root, or install sudo and run it again."
  fi
}

write_env() {
  local tmp
  tmp="$(mktemp)"
  {
    printf 'KIOSK_USER=%q\n' "$KIOSK_USER"
    printf 'PLAY_URL=%q\n' "$PLAY_URL"
    printf 'REPO_URL=%q\n' "$REPO_URL"
    printf 'REPO_BRANCH=%q\n' "${REPO_BRANCH:-}"
    printf 'TRACK=%q\n' "$TRACK"
    printf 'UVC=%q\n' "${UVC:-0}"
    printf 'DARTS_HUB=%q\n' "${DARTS_HUB:-0}"
    if [[ -n "${QUIRKS_URL:-}" ]]; then
      printf 'QUIRKS_URL=%q\n' "$QUIRKS_URL"
    fi
    if [[ -n "${QUIRKS_REF:-}" ]]; then
      printf 'QUIRKS_REF=%q\n' "$QUIRKS_REF"
    fi
  } >"$tmp"
  install -m 0644 "$tmp" "$ENV_FILE"
  rm -f "$tmp"
}

resolve_kiosk_user() {
  if [[ -z "${KIOSK_USER:-}" ]]; then
    KIOSK_USER="${SUDO_USER:-}"
  fi
  if [[ -z "$KIOSK_USER" || "$KIOSK_USER" == "root" ]]; then
    die "Pass --user <account>. The kiosk user cannot be root."
  fi
  id "$KIOSK_USER" >/dev/null 2>&1 || die "User ${KIOSK_USER} does not exist."
}

# Replace a marked block in a file, appending it when the file is new.
upsert_block() {
  local file="$1"
  local begin="$2"
  local end="$3"
  local content="$4"
  local owner="${5:-}"
  local tmp
  tmp="$(mktemp)"
  if [[ -f "$file" ]]; then
    awk -v b="$begin" -v e="$end" '
      $0 == b { skip = 1; next }
      $0 == e { skip = 0; next }
      !skip { print }
    ' "$file" >"$tmp"
  else
    : >"$tmp"
  fi
  {
    if [[ -s "$tmp" ]]; then
      cat "$tmp"
      printf '\n'
    fi
    printf '%s\n' "$begin"
    printf '%s\n' "$content"
    printf '%s\n' "$end"
  } >"$file"
  rm -f "$tmp"
  if [[ -n "$owner" ]]; then
    chown "${owner}:$(id -gn "$owner")" "$file"
  fi
}

apt_install() {
  DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

package_available() {
  apt-cache show "$1" >/dev/null 2>&1
}
