#!/bin/bash
# Exit 0 if an AIC8800-family stick looks present.
set -euo pipefail
if lsusb 2>/dev/null | grep -qiE 'a69c:|AIC|8800'; then
  exit 0
fi
exit 1
