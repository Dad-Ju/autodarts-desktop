#!/bin/bash
# Graphical session: tty1 autologin, Openbox, and a desktop under Chromium.

install_packages() {
  apt-get update
  local packages=()
  local optional
  packages=(
    curl
    ca-certificates
    git
    python3
    sudo
    libglib2.0-bin
    xserver-xorg
    xinit
    x11-xserver-utils
    openbox
    pcmanfm
    xterm
    dbus-x11
    fonts-dejavu-core
    network-manager
    pipewire
    pipewire-pulse
    wireplumber
  )
  if package_available conky-all; then
    packages+=(conky-all)
  elif package_available conky-std; then
    packages+=(conky-std)
  elif package_available conky; then
    packages+=(conky)
  else
    die "No Conky package is available."
  fi
  if package_available xserver-xorg-legacy; then
    packages+=(xserver-xorg-legacy)
  fi
  if package_available unclutter; then
    packages+=(unclutter)
  elif package_available unclutter-xfixes; then
    packages+=(unclutter-xfixes)
  fi
  if package_available polkitd; then
    packages+=(polkitd)
  elif package_available policykit-1; then
    packages+=(policykit-1)
  fi
  if package_available chromium; then
    packages+=(chromium)
  elif package_available chromium-browser; then
    packages+=(chromium-browser)
  else
    die "Neither the chromium nor the chromium-browser package is available."
  fi
  apt_install "${packages[@]}"
}

install_kiosk_session() {
  local home begin end snippet dm
  home="$(kiosk_home)"

  for dm in lightdm gdm3 gdm greetd; do
    if systemctl list-unit-files "${dm}.service" >/dev/null 2>&1; then
      systemctl disable --now "${dm}.service" >/dev/null 2>&1 || true
    fi
  done
  systemctl set-default multi-user.target

  install -d /etc/systemd/system/getty@tty1.service.d
  cat >/etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-$(command -v agetty) --autologin ${KIOSK_USER} --noclear %I \$TERM
EOF
  systemctl daemon-reload

  if [[ -f /etc/X11/Xwrapper.config ]]; then
    if grep -q '^allowed_users=' /etc/X11/Xwrapper.config; then
      sed -i 's/^allowed_users=.*/allowed_users=anybody/' /etc/X11/Xwrapper.config
    else
      printf '\nallowed_users=anybody\n' >>/etc/X11/Xwrapper.config
    fi
    if grep -q '^needs_root_rights=' /etc/X11/Xwrapper.config; then
      sed -i 's/^needs_root_rights=.*/needs_root_rights=yes/' /etc/X11/Xwrapper.config
    else
      printf 'needs_root_rights=yes\n' >>/etc/X11/Xwrapper.config
    fi
  fi

  install -d /etc/systemd/logind.conf.d
  cat >/etc/systemd/logind.conf.d/autodarts-kiosk.conf <<'EOF'
[Login]
IdleAction=ignore
EOF

  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${home}/.config/openbox" \
    "${home}/.config/pcmanfm/default" \
    "${home}/Desktop"

  install -m 0755 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/xinitrc" "${home}/.xinitrc"
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/openbox-rc.xml" "${home}/.config/openbox/rc.xml"
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/openbox-menu.xml" "${home}/.config/openbox/menu.xml"
  install -m 0755 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/openbox-autostart" "${home}/.config/openbox/autostart"
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/pcmanfm-desktop.conf" "${home}/.config/pcmanfm/default/desktop-items-0.conf"

  cat >"${home}/.config/user-dirs.dirs" <<'EOF'
XDG_DESKTOP_DIR="$HOME/Desktop"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
EOF
  chown "$KIOSK_USER:$(kiosk_group)" "${home}/.config/user-dirs.dirs"

  begin="# BEGIN autodarts-runner"
  end="# END autodarts-runner"
  snippet="$(cat <<'EOF'
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "/run/user/$(id -u)" ]; then
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
fi
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
  export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
fi
if [ -z "${DISPLAY:-}" ] && [ "${XDG_VTNR:-0}" = 1 ]; then
  setterm -blank 0 -powerdown 0 2>/dev/null || true
  startx
  sleep 2
fi
EOF
)"
  touch "${home}/.profile"
  chown "$KIOSK_USER:$(kiosk_group)" "${home}/.profile"
  upsert_block "${home}/.profile" "$begin" "$end" "$snippet" "$KIOSK_USER"
  if [[ -f "${home}/.bash_profile" ]]; then
    upsert_block "${home}/.bash_profile" "$begin" "$end" "$snippet" "$KIOSK_USER"
  fi
}
