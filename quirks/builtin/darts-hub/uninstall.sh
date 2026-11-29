#!/bin/bash
set -euo pipefail
ROOT="${ROOT:-${INSTALL_ROOT:-/opt/autodarts-runner}}"
QUIRK_ID="${QUIRK_ID:-darts-hub}"
ENV_FILE=/etc/autodarts-runner.env
# shellcheck source=/dev/null
source "${ROOT}/modules/quirks.sh"
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ENV_FILE"
fi
quirk_purge_owned "$QUIRK_ID"
# Leave ~/darts-hub tree (user extensions); only drop-ins are removed.
echo "Darts-Hub desktop/conf.d integration removed."
