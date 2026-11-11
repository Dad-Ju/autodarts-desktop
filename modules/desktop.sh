#!/bin/bash
# Desktop icons and the Openbox menu entries that match them.

write_desktop_entry() {
  local file="$1"
  local name="$2"
  local exec_line="$3"
  local icon="$4"
  local home
  home="$(kiosk_home)"
  cat >"${home}/Desktop/${file}" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=${name}
Exec=${exec_line}
Icon=${icon}
Terminal=false
StartupNotify=false
Categories=Utility;
EOF
  chown "$KIOSK_USER:$(kiosk_group)" "${home}/Desktop/${file}"
  chmod 0755 "${home}/Desktop/${file}"
}

install_desktop() {
  local home
  home="$(kiosk_home)"
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/Desktop"
  write_desktop_entry "01-play.desktop" "Play" "/usr/local/bin/autodarts-chrome" "web-browser"
  write_desktop_entry "02-board.desktop" "Board" "/usr/local/bin/autodarts-chrome --url http://127.0.0.1:3180" "utilities-system-monitor"
  write_desktop_entry "03-restart-chrome.desktop" "Restart Chrome" "/usr/local/bin/autodarts-chrome --restart" "view-refresh"
  write_desktop_entry "04-network.desktop" "Network" "/usr/local/bin/autodarts-network" "network-wireless"
  write_desktop_entry "05-reboot.desktop" "Reboot" "/usr/local/bin/autodarts-power reboot" "system-reboot"
  write_desktop_entry "06-shutdown.desktop" "Shutdown" "/usr/local/bin/autodarts-power shutdown" "system-shutdown"

  install -d /etc/polkit-1/rules.d
  cat >/etc/polkit-1/rules.d/40-autodarts-kiosk.rules <<EOF
polkit.addRule(function(action, subject) {
  if (subject.user !== "${KIOSK_USER}") {
    return null;
  }
  if (action.id.indexOf("org.freedesktop.login1.power-off") === 0 ||
      action.id.indexOf("org.freedesktop.login1.reboot") === 0 ||
      action.id.indexOf("org.freedesktop.NetworkManager.") === 0) {
    return polkit.Result.YES;
  }
});
EOF
  if [[ -d /etc/polkit-1/localauthority/50-local.d ]]; then
    cat >/etc/polkit-1/localauthority/50-local.d/40-autodarts-kiosk.pkla <<EOF
[Autodarts kiosk power]
Identity=unix-user:${KIOSK_USER}
Action=org.freedesktop.login1.power-off;org.freedesktop.login1.power-off-multiple-sessions;org.freedesktop.login1.reboot;org.freedesktop.login1.reboot-multiple-sessions;org.freedesktop.NetworkManager.*
ResultActive=yes
ResultAny=yes
EOF
  fi

  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${home}/.config/libfm" \
    "${home}/.config/pcmanfm/default"
  cat >"${home}/.config/libfm/libfm.conf" <<'EOF'
[config]
quick_exec=1
EOF
  cat >"${home}/.config/pcmanfm/default/pcmanfm.conf" <<'EOF'
[config]
quick_exec=1
EOF
  chown -R "$KIOSK_USER:$(kiosk_group)" \
    "${home}/.config/libfm" \
    "${home}/.config/pcmanfm"
  local entry
  for entry in "${home}/Desktop/"*.desktop; do
    [[ -f "$entry" ]] || continue
    run_as "$KIOSK_USER" gio set "$entry" metadata::trusted true || true
  done
}
