#!/bin/bash
# Darts-Hub and the camera bandwidth helper run only when setup is passed their flags.

DARTS_HUB_URL="https://get-add.arnes-design.de"

install_uvc_helper() {
  if secure_boot_enabled; then
    warn "Secure Boot is on, so the camera bandwidth helper was not installed."
    return 0
  fi
  install -m 0755 "${ROOT}/bin/autodarts-uvc" /usr/local/sbin/autodarts-uvc
  install -d /etc/kernel/header_postinst.d /etc/kernel/postinst.d
  ln -sfn /usr/local/sbin/autodarts-uvc /etc/kernel/header_postinst.d/autodarts-uvc
  ln -sfn /usr/local/sbin/autodarts-uvc /etc/kernel/postinst.d/autodarts-uvc
  if ! /usr/local/sbin/autodarts-uvc --apply; then
    warn "Camera bandwidth helper did not build. The cameras keep the Debian driver."
  fi
}

install_optional_plugins() {
  local home
  home="$(kiosk_home)"
  if [[ "$DARTS_HUB" == 1 ]]; then
    log "Installing Darts-Hub"
    # The installer writes its zip in the working directory, so start in the home directory.
    local hub_installer attempt hub_ok
    hub_installer="$(mktemp -p "$home")"
    chown "$KIOSK_USER:$(kiosk_group)" "$hub_installer"
    chmod 0644 "$hub_installer"
    hub_ok=0
    attempt=1
    while [[ "$attempt" -le 6 ]]; do
      if curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 --retry-max-time 90 \
          --connect-timeout 20 --max-time 180 \
          -o "$hub_installer" "$DARTS_HUB_URL" \
        && run_as "$KIOSK_USER" bash -c "cd '${home}' && bash '${hub_installer}'"; then
        hub_ok=1
        break
      fi
      log "Darts-Hub download failed (attempt ${attempt}). Waiting, then trying again."
      sleep $((attempt * 10))
      attempt=$((attempt + 1))
    done
    rm -f "$hub_installer"
    if [[ "$hub_ok" -eq 1 && -x "${home}/darts-hub/darts-hub" ]]; then
      # The upstream installer opens the setup assistant and keeps the process running.
      pkill -u "$KIOSK_USER" -f "${home}/darts-hub/darts-hub" >/dev/null 2>&1 || true
      install_darts_hub_icon "$home"
    else
      warn "Darts-Hub installer failed."
    fi
  fi
}

# Place the shared icon only. Desktop/autostart launchers are quirk-owned
# (see quirks/builtin/darts-hub/install.sh) so disable/remove stays clean.
install_darts_hub_icon() {
  local home="$1"
  local shared=/usr/local/share/autodarts-runner/icons/darts-hub.png
  rm -f "${home}/Desktop/07-darts-hub.desktop" \
    "${home}/Desktop/03-darts-hub.desktop" \
    "${home}/.config/autostart/darts-hub.desktop"
  install -d "$(dirname "$shared")"
  if [[ -f "${home}/darts-hub/Assets/darts.png" ]]; then
    install -m 0644 "${home}/darts-hub/Assets/darts.png" "$shared"
  elif [[ -f "${ROOT}/share/icons/darts-hub.png" ]]; then
    install -m 0644 "${ROOT}/share/icons/darts-hub.png" "$shared"
  fi
}
