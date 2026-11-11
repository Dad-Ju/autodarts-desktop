#!/bin/bash
# Chromium profile, password store, and the no-restore policy.

chrome_binary_name() {
  local candidate
  for candidate in chromium chromium-browser chromium-browser-stable; do
    if command -v "$candidate" >/dev/null 2>&1; then
      command -v "$candidate"
      return 0
    fi
  done
  return 1
}

install_browser() {
  local home policy_dir name
  home="$(kiosk_home)"
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${home}/.config/autodarts-kiosk-chromium"

  for policy_dir in /etc/chromium/policies/managed /etc/chromium-browser/policies/managed; do
    install -d "$policy_dir"
    python3 - "$PLAY_URL" "${ROOT}/share/chromium-policy.json" "${policy_dir}/autodarts-kiosk.json" <<'PY'
import json
import sys

url, source, dest = sys.argv[1:]
with open(source, encoding="utf-8") as handle:
    policy = json.loads(handle.read().replace("__PLAY_URL__", url))
with open(dest, "w", encoding="utf-8") as handle:
    json.dump(policy, handle, indent=2)
    handle.write("\n")
PY
  done

  if ! name="$(chrome_binary_name)"; then
    die "Chromium is installed but not on PATH."
  fi
  log "Chromium binary: ${name}"
}
