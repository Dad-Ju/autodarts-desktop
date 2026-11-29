#!/bin/bash
# Best-effort removal of AX900 DKMS bits. Safe to re-enable later.
set -euo pipefail
if command -v dkms >/dev/null 2>&1; then
  dkms remove aic8800/3.0 --all 2>/dev/null || true
fi
rm -f /usr/local/sbin/autodarts-aic8800-dkms
echo "AX900 DKMS package removal attempted."
