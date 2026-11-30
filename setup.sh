#!/bin/bash
# Autodarts board kiosk installer.
# See README.md for what each file does and which external URLs it calls.
set -euo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [[ -L "$SOURCE" ]]; do
  _dir="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ "$SOURCE" != /* ]] && SOURCE="${_dir}/${SOURCE}"
done
ROOT="$(cd -P "$(dirname "$SOURCE")" && pwd)"

ENV_FILE=/etc/autodarts-runner.env
INSTALL_ROOT=/opt/autodarts-runner
PLAY_URL="https://play.autodarts.com"
REPO_URL="https://github.com/dartflight-labs/ad-kiosk.git"
QUIRKS_URL="${QUIRKS_URL:-https://github.com/dartflight-labs/kiosk-quirks.git}"
TRACK="stable"
KIOSK_USER=""
UVC=0
DARTS_HUB=0
AX900=0
MT7601U=0
SETUP_QUIRKS=()
RUN_WIZARD=0
COMMAND="setup"
ORIGINAL_ARGS=("$@")

# shellcheck source=modules/common.sh
source "${ROOT}/modules/common.sh"
# shellcheck source=modules/update.sh
source "${ROOT}/modules/update.sh"
# shellcheck source=modules/quirks.sh
source "${ROOT}/modules/quirks.sh"
# shellcheck source=modules/board.sh
source "${ROOT}/modules/board.sh"
# shellcheck source=modules/kiosk.sh
source "${ROOT}/modules/kiosk.sh"
# shellcheck source=modules/browser.sh
source "${ROOT}/modules/browser.sh"
# shellcheck source=modules/desktop.sh
source "${ROOT}/modules/desktop.sh"
# shellcheck source=modules/status.sh
source "${ROOT}/modules/status.sh"
# shellcheck source=modules/network.sh
source "${ROOT}/modules/network.sh"
# shellcheck source=modules/wifi.sh
source "${ROOT}/modules/wifi.sh"
# shellcheck source=modules/plugins.sh
source "${ROOT}/modules/plugins.sh"
# shellcheck source=modules/harden.sh
source "${ROOT}/modules/harden.sh"

usage() {
  cat <<'EOF'
Usage: sudo ./setup.sh [setup|boot] [options]

  setup                  Install the board, kiosk, desktop, and boot service (default)
  boot                   Fetch this repo when REPO_URL is set, apply updates, then update the board

Options for setup:
  --user NAME            Account that owns the board and the kiosk session
  --repo-url URL         Git URL for kiosk updates (default: dartflight-labs/ad-kiosk)
  --play-url URL         Page Chromium opens (default https://play.autodarts.com)
  --beta                 Install the Autodarts beta track
  --uvc                  Enable builtin UVC camera-bandwidth quirk (Secure Boot must be off)
  --darts-hub            Enable builtin Darts-Hub quirk (extension manager + desktop icon)
  --ax900                Enable builtin AX900 Wi-Fi quirk (Secure Boot must be off)
  --mt7601u              Enable builtin MT7601U Wi-Fi firmware quirk
  --quirk ID             Enable catalog quirk ID (repeatable)
  --wizard               Interactive quirk picker before install (TTY)
  -h, --help             Show this help

Settings are stored in /etc/autodarts-runner.env.
Hardware quirks are tracked under /var/lib/autodarts-runner/quirks-state/.
ISO / Pi firstboot runs core setup; Recommended Quirks appear on first desktop when the image has no quirk flags.
EOF
}

load_env() {
  if [[ -f "$ENV_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$ENV_FILE"
  fi
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      setup | boot)
        COMMAND="$1"
        shift
        ;;
      --user)
        [[ $# -ge 2 ]] || die "--user needs an account name"
        KIOSK_USER="$2"
        shift 2
        ;;
      --repo-url)
        [[ $# -ge 2 ]] || die "--repo-url needs a URL"
        REPO_URL="$2"
        shift 2
        ;;
      --play-url)
        [[ $# -ge 2 ]] || die "--play-url needs a URL"
        PLAY_URL="$2"
        shift 2
        ;;
      --beta)
        TRACK="beta"
        shift
        ;;
      --uvc)
        UVC=1
        shift
        ;;
      --darts-hub)
        DARTS_HUB=1
        shift
        ;;
      --ax900)
        AX900=1
        shift
        ;;
      --mt7601u)
        MT7601U=1
        shift
        ;;
      --quirk)
        [[ $# -ge 2 ]] || die "--quirk needs an id"
        case "$2" in
          ax900) AX900=1 ;;
          mt7601u) MT7601U=1 ;;
          uvc) UVC=1 ;;
          darts-hub) DARTS_HUB=1 ;;
          *)
            SETUP_QUIRKS+=("$2")
            ;;
        esac
        shift 2
        ;;
      --wizard)
        RUN_WIZARD=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        die "Unknown argument: $1 (try --help)"
        ;;
    esac
  done
}

apply_wizard_selection() {
  local wizard flags_tmp flag next
  wizard="${ROOT}/bin/autodarts-first-setup-wizard"
  [[ -x "$wizard" ]] || wizard="${INSTALL_ROOT}/bin/autodarts-first-setup-wizard"
  [[ -x "$wizard" ]] || {
    warn "First-setup wizard missing; continuing without quirk selection"
    return 0
  }
  flags_tmp="$(mktemp)"
  if ! "$wizard" >"$flags_tmp"; then
    rm -f "$flags_tmp"
    warn "Quirk wizard exited with errors; continuing without extra quirks"
    return 0
  fi
  while IFS= read -r flag || [[ -n "$flag" ]]; do
    [[ -z "$flag" ]] && continue
    if [[ "$flag" == "--quirk" ]]; then
      IFS= read -r next || next=""
      [[ -n "$next" ]] || continue
      case "$next" in
        ax900) AX900=1 ;;
        mt7601u) MT7601U=1 ;;
        uvc) UVC=1 ;;
        darts-hub) DARTS_HUB=1 ;;
        *) SETUP_QUIRKS+=("$next") ;;
      esac
    fi
  done <"$flags_tmp"
  rm -f "$flags_tmp"
}

setup_main() {
  require_debian
  resolve_kiosk_user
  [[ -n "${REPO_URL:-}" ]] || REPO_URL="$DEFAULT_REPO_URL"
  [[ -n "${QUIRKS_URL:-}" ]] || QUIRKS_URL="https://github.com/dartflight-labs/kiosk-quirks.git"
  write_env
  sync_tree
  if [[ "$ROOT" != "$INSTALL_ROOT" ]]; then
    exec "${INSTALL_ROOT}/setup.sh" "${ORIGINAL_ARGS[@]}"
  fi
  if declare -F sync_quirks_channel >/dev/null 2>&1; then
    log "Syncing quirks channel"
    sync_quirks_channel update || warn "quirks channel sync failed"
    quirks_channels_ensure || true
  fi
  if [[ "$RUN_WIZARD" == 1 ]]; then
    log "Running first-setup quirk wizard"
    apply_wizard_selection
  fi
  # Fresh boards: record every migration shipped in this tree as already applied
  # so upgrade one-shots are not re-run. Existing ledgers are left alone.
  # Not set during major re-setup — pending migrations must run first.
  if declare -F seed_migrations_done >/dev/null 2>&1; then
    AUTODARTS_ALLOW_MIG_SEED=1 seed_migrations_done
  fi
  log "Installing packages"
  install_packages
  if [[ "$AX900" == 1 || "$MT7601U" == 1 || "$UVC" == 1 || "$DARTS_HUB" == 1 || ${#SETUP_QUIRKS[@]} -gt 0 ]]; then
    log "Installing selected quirks"
    enable_setup_quirks
    local qid
    for qid in "${SETUP_QUIRKS[@]:-}"; do
      [[ -n "$qid" ]] || continue
      enable_quirk "$qid" || warn "Quirk ${qid} failed"
    done
  fi
  log "Installing the Autodarts board for ${KIOSK_USER}"
  install_board
  log "Installing the kiosk session"
  install_kiosk_session
  log "Installing the Chromium profile and launcher"
  install_browser
  log "Installing desktop shortcuts"
  install_desktop
  log "Installing the status readout"
  install_status
  log "Installing the boot splash"
  install_boot_presentation
  log "Installing network setup"
  install_network
  log "Installing the boot service"
  install_boot_service
  log "Installing log rotation and disk cleanup"
  install_maintenance
  log "Installing the firewall"
  install_hardening
  print_next_steps
}

print_next_steps() {
  local home
  home="$(kiosk_home)"
  cat <<EOF

Installed for ${KIOSK_USER}.
Reboot when you want the kiosk: sudo reboot

After reboot, Chrome opens the local board page until the board is signed in and connected, then switches to the play site.
The terminal setup screen is also available:

  sudo systemctl stop user@$(id -u "$KIOSK_USER") 2>/dev/null || true
  sudo -u ${KIOSK_USER} -- ${home}/.local/bin/autodarts

Then start the background service again:

  sudo -u ${KIOSK_USER} -- env XDG_RUNTIME_DIR=/run/user/$(id -u "$KIOSK_USER") systemctl --user start autodarts

On the desktop, Alt+F4 or Ctrl+Alt+W closes Chrome.
Ctrl+Alt+F2 is a text login if the screen needs a shell.
Play, Board, Tools, Restart, and Shutdown are on the desktop.
The Tools folder has Terminal, AnyDesk, Settings, Editor, Chrome Restart, and Diagnostics.
Display rotation is inside Settings. The right-click menu stays short: Play, Settings, Chrome Restart, Restart, Shutdown.
Wi-Fi, volume, and Bluetooth are on the bottom bar.
EOF
}

load_env
parse_args "$@"

if [[ "$(id -u)" -ne 0 ]]; then
  if command -v sudo >/dev/null 2>&1; then
    exec sudo -- "$0" "${ORIGINAL_ARGS[@]}"
  fi
  die "Run this as root, or install sudo and run it again."
fi

case "$COMMAND" in
  boot) boot_main ;;
  setup) setup_main ;;
  *) die "Unknown command: ${COMMAND}" ;;
esac
