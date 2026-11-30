#!/bin/bash
# Enable software WebGL2 flags for kiosk Chromium (VM / blocklisted GPU).
set -euo pipefail
ROOT="${ROOT:-${INSTALL_ROOT:-/opt/autodarts-runner}}"
QUIRK_ID="${QUIRK_ID:-chromium-swiftshader}"

# shellcheck source=/dev/null
source "${ROOT}/modules/common.sh"
# shellcheck source=/dev/null
source "${ROOT}/modules/quirks.sh"

# autodarts-chrome sources conf.d and appends SwiftShader flags when this is set.
quirk_write_conf_d "$QUIRK_ID" "CHROMIUM_SWIFTSHADER=1"

log "Chromium SwiftShader quirk enabled (restart Chrome from Tools to apply)"
