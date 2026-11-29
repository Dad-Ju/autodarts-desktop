#!/bin/bash
# Exit 0 if an MT7601U stick looks present.
set -euo pipefail
if lsusb 2>/dev/null | grep -qiE '148f:7601|MT7601'; then
  exit 0
fi
exit 1
