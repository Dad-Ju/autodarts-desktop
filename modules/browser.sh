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
    install -m 0644 "${ROOT}/share/chromium-policy.json" "${policy_dir}/autodarts-kiosk.json"
  done

  if ! name="$(chrome_binary_name)"; then
    die "Chromium is installed but not on PATH."
  fi
  log "Chromium binary: ${name}"
}
