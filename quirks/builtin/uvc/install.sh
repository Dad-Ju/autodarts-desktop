#!/bin/bash
set -euo pipefail
ROOT="${ROOT:-${INSTALL_ROOT:-/opt/autodarts-runner}}"
QUIRK_ID="${QUIRK_ID:-uvc}"
# shellcheck source=/dev/null
source "${ROOT}/modules/common.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/wifi.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/quirks.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/plugins.sh"

install_uvc_helper

# conf.d ownership for easy removal
quirk_write_conf_d "$QUIRK_ID" "UVC_HELPER=1"
quirk_track_path "$QUIRK_ID" /usr/local/sbin/autodarts-uvc
quirk_track_path "$QUIRK_ID" /etc/kernel/header_postinst.d/autodarts-uvc
quirk_track_path "$QUIRK_ID" /etc/kernel/postinst.d/autodarts-uvc
