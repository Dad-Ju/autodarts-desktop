#!/bin/bash
set -euo pipefail
ROOT="${ROOT:-${INSTALL_ROOT:-/opt/autodarts-runner}}"
QUIRK_ID="${QUIRK_ID:-uvc}"
# shellcheck source=/dev/null
source "${ROOT}/modules/quirks.sh"
rm -f /etc/kernel/header_postinst.d/autodarts-uvc /etc/kernel/postinst.d/autodarts-uvc
rm -f /usr/local/sbin/autodarts-uvc
quirk_purge_owned "$QUIRK_ID"
echo "UVC helper removed (conf.d + hooks)."
