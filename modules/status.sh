#!/bin/bash
# Conky readout on the desktop background.

install_status() {
  local home
  home="$(kiosk_home)"
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/.config/conky"
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/conky.conf" "${home}/.config/conky/autodarts.conf"
}
