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
REPO_URL=""
TRACK="stable"
KIOSK_USER=""
UVC=0
DARTS_HUB=0
AX900=0
MT7601U=0
COMMAND="setup"
ORIGINAL_ARGS=("$@")

# shellcheck source=modules/common.sh
source "${ROOT}/modules/common.sh"
# shellcheck source=modules/update.sh
source "${ROOT}/modules/update.sh"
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
  boot                   Pull this repo when REPO_URL is set, then update the board

Options for setup:
  --user NAME            Account that owns the board and the kiosk session
  --repo-url URL         Git clone URL used by boot to git pull
  --play-url URL         Page Chromium opens (default https://play.autodarts.com)
  --beta                 Install the Autodarts beta track
  --uvc                  Camera bandwidth helper. Builds a kernel module. Skipped when Secure Boot is on
  --darts-hub            Darts-Hub, the Autodarts extension manager, plus a desktop icon
  --ax900                AX900 (AIC8800D80) driver. Skipped when Secure Boot is on
  --mt7601u              MT7601U firmware from firmware-misc-nonfree
  -h, --help             Show this help

Settings are stored in /etc/autodarts-runner.env.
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

setup_main() {
  require_debian
  resolve_kiosk_user
  write_env
  sync_tree
  if [[ "$ROOT" != "$INSTALL_ROOT" ]]; then
    exec "${INSTALL_ROOT}/setup.sh" "${ORIGINAL_ARGS[@]}"
  fi
  log "Installing packages"
  install_packages
  if [[ "$AX900" == 1 || "$MT7601U" == 1 ]]; then
    log "Installing USB Wi-Fi support"
    install_usb_wifi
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
  if [[ "$UVC" == 1 ]]; then
    log "Installing the camera bandwidth helper"
    install_uvc_helper
  fi
  install_optional_plugins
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
Play, Board, Tools, Chrome Restart, Restart, and Shutdown are on the desktop.
The Tools folder has Terminal, AnyDesk, Update, and Display.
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
