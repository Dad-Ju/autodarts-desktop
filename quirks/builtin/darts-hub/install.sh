#!/bin/bash
set -euo pipefail
ROOT="${ROOT:-${INSTALL_ROOT:-/opt/autodarts-runner}}"
QUIRK_ID="${QUIRK_ID:-darts-hub}"
# shellcheck source=/dev/null
source "${ROOT}/modules/common.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/quirks.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/desktop.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/plugins.sh"

# Install body (shared helper) then place removable desktop/autostart drop-ins.
export DARTS_HUB=1
install_optional_plugins

home="$(kiosk_home)"
icon="applications-games"
shared_icon=""
if [[ -f "${home}/darts-hub/Assets/darts.png" ]]; then
  shared_icon="$(quirk_install_icon_file "$QUIRK_ID" "${home}/darts-hub/Assets/darts.png")"
elif [[ -f "${ROOT}/share/icons/darts-hub.png" ]]; then
  shared_icon="$(quirk_install_icon_file "$QUIRK_ID" "${ROOT}/share/icons/darts-hub.png")"
fi
[[ -n "$shared_icon" ]] && icon="$shared_icon"

# Replace any legacy hard-coded desktop entries with quirk-owned ones.
rm -f "${home}/Desktop/03-darts-hub.desktop" \
  "${home}/Desktop/07-darts-hub.desktop" \
  "${home}/.config/autostart/darts-hub.desktop"

quirk_install_desktop_entry "$QUIRK_ID" desktop "launcher" "Darts-Hub" "Darts-Hub" \
  "/usr/local/bin/autodarts-darts-hub" "$icon"
quirk_install_desktop_entry "$QUIRK_ID" autostart "autostart" "Darts-Hub" "Darts-Hub" \
  "/usr/local/bin/autodarts-darts-hub" "$icon"
quirk_write_conf_d "$QUIRK_ID" "DARTS_HUB=1"
stamp_desktop_order "$home" "${home}/Tools"
