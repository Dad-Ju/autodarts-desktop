#!/bin/bash
# Desktop icons and the Openbox menu entries that match them.

write_desktop_entry() {
  local file="$1"
  local name_en="$2"
  local name_de="$3"
  local exec_line="$4"
  local icon="$5"
  local dest="${6:-}"
  local home
  home="$(kiosk_home)"
  if [[ -z "$dest" ]]; then
    dest="${home}/Desktop"
  fi
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "$dest"
  cat >"${dest}/${file}" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=${name_en}
Name[de]=${name_de}
Exec=${exec_line}
Icon=${icon}
Terminal=false
StartupNotify=false
Categories=Utility;
EOF
  chown "$KIOSK_USER:$(kiosk_group)" "${dest}/${file}"
  chmod 0755 "${dest}/${file}"
}

# The installer language. German labels when that locale was chosen, otherwise English.
desktop_language() {
  local lang="${LANG:-}"
  if [[ -f /etc/default/locale ]]; then
    lang="$(sed -n 's/^LANG=//p' /etc/default/locale | tail -n 1 | tr -d '"')"
  fi
  case "$lang" in
    de_*) printf 'de' ;;
    *) printf 'en' ;;
  esac
}

install_anydesk() {
  local keyring list
  keyring=/etc/apt/keyrings/anydesk.gpg
  list=/etc/apt/sources.list.d/anydesk.list
  install -d /etc/apt/keyrings
  rm -f "${keyring}.new"
  if ! curl -fsSL https://keys.anydesk.com/repos/DEB-GPG-KEY | gpg --batch --yes --dearmor -o "${keyring}.new"; then
    warn "AnyDesk signing key could not be downloaded."
    rm -f "${keyring}.new"
    return 0
  fi
  mv "${keyring}.new" "$keyring"
  chmod 0644 "$keyring"
  printf 'deb [signed-by=%s] http://deb.anydesk.com/ all main\n' "$keyring" >"$list"
  if ! apt-get update -o Dir::Etc::sourcelist="$list" -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0; then
    warn "AnyDesk repository could not be read."
    return 0
  fi
  if ! DEBIAN_FRONTEND=noninteractive apt-get install -y anydesk; then
    warn "AnyDesk package did not install."
    return 0
  fi
  systemctl enable --now anydesk.service >/dev/null 2>&1 || true
}

# Drop pinned coordinates so pcmanfm lays the icons out on its own grid.
# Order is the file time: oldest at the top.
place_desktop_icons() {
  local home="$1"
  local conf="${home}/.config/pcmanfm/default/desktop-items-0.conf"
  local tmp
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/.config/pcmanfm/default"
  tmp="$(mktemp)"
  if [[ -f "$conf" ]]; then
    awk 'BEGIN {keep=1} /^\[/ {keep=($0=="[*]")} keep' "$conf" >"$tmp"
  else
    cat >"$tmp" <<'EOF'
[*]
desktop_bg=#1c1c1c
desktop_fg=#f2f2f2
desktop_shadow=#000000
show_wm_menu=1
show_trash=0
sort=mtime;ascending;
wallpaper_mode=crop
wallpaper_common=1
EOF
  fi
  if grep -q '^show_trash=' "$tmp"; then
    sed -i 's/^show_trash=.*/show_trash=0/' "$tmp"
  else
    printf 'show_trash=0\n' >>"$tmp"
  fi
  if grep -q '^sort=' "$tmp"; then
    sed -i 's/^sort=.*/sort=mtime;ascending;/' "$tmp"
  else
    printf 'sort=mtime;ascending;\n' >>"$tmp"
  fi
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" "$tmp" "$conf"
  rm -f "$tmp"
}

stamp_desktop_order() {
  local home="$1"
  local tools="$2"
  local n=1
  local path
  shopt -s nullglob
  for path in \
    "${home}/Desktop/01-play.desktop" \
    "${home}/Desktop/02-board.desktop" \
    "${home}/Desktop/03-tools.desktop" \
    "${home}/Desktop"/quirk-*-launcher.desktop \
    "${home}/Desktop/04-reboot.desktop" \
    "${home}/Desktop/05-shutdown.desktop"; do
    [[ -e "$path" ]] || continue
    touch -d "2020-01-01 00:00:0${n}" "$path"
    n=$((n + 1))
  done
  shopt -u nullglob
}

install_desktop() {
  local home
  home="$(kiosk_home)"
  local tools="${home}/Tools"
  rm -rf "${home}/Desktop/Tools" "${home}/Desktop/Werkzeuge" \
    "${home}/Desktop/03-restart-chrome.desktop" \
    "${home}/Desktop/04-restart-chrome.desktop"
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/Desktop" "$tools"
  install_anydesk
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-update" /usr/local/bin/autodarts-update
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-settings" /usr/local/bin/autodarts-settings
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-quirks" /usr/local/bin/autodarts-quirks
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-api" /usr/local/bin/autodarts-api
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-diagnostics" /usr/local/bin/autodarts-diagnostics
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-diagnostics-ui" /usr/local/bin/autodarts-diagnostics-ui
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-dialog" /usr/local/bin/autodarts-dialog
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-display" /usr/local/bin/autodarts-display
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-first-setup-wizard" /usr/local/bin/autodarts-first-setup-wizard
  install -m 0755 -o root -g root \
    "${ROOT}/bin/autodarts-recommended-quirks" /usr/local/bin/autodarts-recommended-quirks
  cat >/etc/sudoers.d/autodarts-update <<EOF
${KIOSK_USER} ALL=(root) NOPASSWD: /usr/local/bin/autodarts-update
EOF
  chmod 0440 /etc/sudoers.d/autodarts-update
  visudo -cf /etc/sudoers.d/autodarts-update >/dev/null
  cat >/etc/sudoers.d/autodarts-settings <<EOF
Defaults!/usr/local/bin/autodarts-settings env_keep += "DISPLAY XAUTHORITY XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS LANG LANGUAGE LC_ALL"
${KIOSK_USER} ALL=(root) NOPASSWD: /usr/local/bin/autodarts-settings
EOF
  chmod 0440 /etc/sudoers.d/autodarts-settings
  visudo -cf /etc/sudoers.d/autodarts-settings >/dev/null
  cat >/etc/sudoers.d/autodarts-quirks <<EOF
${KIOSK_USER} ALL=(root) NOPASSWD: /usr/local/bin/autodarts-quirks
EOF
  chmod 0440 /etc/sudoers.d/autodarts-quirks
  visudo -cf /etc/sudoers.d/autodarts-quirks >/dev/null
  cat >/etc/sudoers.d/autodarts-recommended-quirks <<EOF
Defaults!/usr/local/bin/autodarts-recommended-quirks env_keep += "DISPLAY XAUTHORITY XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS LANG LANGUAGE LC_ALL"
${KIOSK_USER} ALL=(root) NOPASSWD: /usr/local/bin/autodarts-recommended-quirks
EOF
  chmod 0440 /etc/sudoers.d/autodarts-recommended-quirks
  visudo -cf /etc/sudoers.d/autodarts-recommended-quirks >/dev/null
  cat >/etc/sudoers.d/autodarts-diagnostics <<EOF
${KIOSK_USER} ALL=(root) NOPASSWD: /usr/local/bin/autodarts-diagnostics
EOF
  chmod 0440 /etc/sudoers.d/autodarts-diagnostics
  visudo -cf /etc/sudoers.d/autodarts-diagnostics >/dev/null
  cat >"${tools}/.directory" <<'EOF'
[Desktop Entry]
Icon=folder
Name=Tools
Name[de]=Tools
EOF
  chown "$KIOSK_USER:$(kiosk_group)" "${tools}/.directory"
  local icons
  icons=/usr/local/share/autodarts-runner/icons
  install -d "$icons"
  install -m 0644 "${ROOT}/share/icons/"*.png "${ROOT}/share/icons/play.svg" "$icons/"
  write_desktop_entry "01-play.desktop" "Play" "Play" "/usr/local/bin/autodarts-chrome" "${icons}/play.png"
  write_desktop_entry "02-board.desktop" "Board" "Board" "/usr/local/bin/autodarts-chrome --url http://127.0.0.1:3180" "${icons}/board.png"
  write_desktop_entry "03-tools.desktop" "Tools" "Tools" "pcmanfm ${tools}" "folder"
  write_desktop_entry "04-reboot.desktop" "Restart" "Neustarten" "/usr/local/bin/autodarts-power reboot" "${icons}/reboot.png"
  write_desktop_entry "05-shutdown.desktop" "Shutdown" "Herunterfahren" "/usr/local/bin/autodarts-power shutdown" "${icons}/shutdown.png"
  place_desktop_icons "$home"
  write_desktop_entry "01-terminal.desktop" "Terminal" "Terminal" "/usr/bin/xfce4-terminal" "utilities-terminal" "$tools"
  write_desktop_entry "02-anydesk.desktop" "AnyDesk" "AnyDesk" "/usr/bin/anydesk" "anydesk" "$tools"
  write_desktop_entry "03-settings.desktop" "Settings" "Einstellungen" "/usr/local/bin/autodarts-settings" "preferences-system" "$tools"
  write_desktop_entry "04-editor.desktop" "Editor" "Texteditor" "/usr/bin/mousepad" "accessories-text-editor" "$tools"
  write_desktop_entry "05-restart-chrome.desktop" "Chrome Restart" "Chrome Neustarten" "/usr/local/bin/autodarts-chrome --restart" "${icons}/restart.png" "$tools"
  write_desktop_entry "06-diagnostics.desktop" "Diagnostics" "Diagnose" "/usr/bin/xfce4-terminal --geometry=100x30 --disable-server -e /usr/local/bin/autodarts-diagnostics-ui" "text-x-generic" "$tools"
  # Display lives in Settings now; Diagnostics stays as its own Tools entry.
  rm -f "${tools}/03-update.desktop" \
    "${tools}/04-display.desktop" \
    "${tools}/04-restart-chrome.desktop" \
    "${tools}/05-diagnostics.desktop" \
    "${home}/Desktop/04-restart-chrome.desktop" \
    "${home}/Desktop/05-reboot.desktop" \
    "${home}/Desktop/06-shutdown.desktop" \
    "${home}/Desktop/04-network.desktop" \
    "${home}/Desktop/04-terminal.desktop" \
    "${home}/Desktop/07-anydesk.desktop"
  if [[ ! -x /usr/bin/anydesk ]]; then
    rm -f "${tools}/02-anydesk.desktop"
  fi
  local lang play settings restart reboot shutdown
  lang="$(desktop_language)"
  if [[ "$lang" == de ]]; then
    play="Play"
    settings="Einstellungen"
    restart="Chrome Neustarten"
    reboot="Neustarten"
    shutdown="Herunterfahren"
  else
    play="Play"
    settings="Settings"
    restart="Chrome Restart"
    reboot="Restart"
    shutdown="Shutdown"
  fi
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/.config/openbox"
  # Keep the right-click menu short: Play, Settings, Chrome Restart, power.
  cat >"${home}/.config/openbox/menu.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="Autodarts">
    <item label="${play}">
      <action name="Execute">
        <command>/usr/local/bin/autodarts-chrome</command>
      </action>
    </item>
    <item label="${settings}">
      <action name="Execute">
        <command>/usr/local/bin/autodarts-settings</command>
      </action>
    </item>
    <item label="${restart}">
      <action name="Execute">
        <command>/usr/local/bin/autodarts-chrome --restart</command>
      </action>
    </item>
    <separator/>
    <item label="${reboot}">
      <action name="Execute">
        <command>/usr/local/bin/autodarts-power reboot</command>
      </action>
    </item>
    <item label="${shutdown}">
      <action name="Execute">
        <command>/usr/local/bin/autodarts-power shutdown</command>
      </action>
    </item>
  </menu>
</openbox_menu>
EOF
  chown "$KIOSK_USER:$(kiosk_group)" "${home}/.config/openbox/menu.xml"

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

  # reboot and shutdown live in /usr/sbin. A normal user shell does not search there.
  local power_cmd power_bin
  for power_cmd in reboot shutdown poweroff halt; do
    power_bin="$(command -v "$power_cmd" || true)"
    if [[ -n "$power_bin" ]]; then
      ln -sfn "$power_bin" "/usr/local/bin/${power_cmd}"
    fi
  done

  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${home}/.config/libfm" \
    "${home}/.config/pcmanfm/default"
  # single_click=1: one tap/click opens desktop icons (needed for touchscreens).
  cat >"${home}/.config/libfm/libfm.conf" <<'EOF'
[config]
quick_exec=1
single_click=1

[ui]
big_icon_size=88
EOF
  cat >"${home}/.config/pcmanfm/default/pcmanfm.conf" <<'EOF'
[config]
quick_exec=1
single_click=1
EOF
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/.config/gtk-3.0"
  cat >"${home}/.config/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-application-prefer-dark-theme=1
EOF
  chown -R "$KIOSK_USER:$(kiosk_group)" \
    "${home}/.config/libfm" \
    "${home}/.config/pcmanfm" \
    "${home}/.config/gtk-3.0"
  local entry
  shopt -s nullglob
  for entry in "${home}/Desktop/"*.desktop "${tools}/"*.desktop; do
    [[ -f "$entry" ]] || continue
    run_as "$KIOSK_USER" gio set "$entry" metadata::trusted true || true
  done
  shopt -u nullglob
  stamp_desktop_order "$home" "$tools"
}
