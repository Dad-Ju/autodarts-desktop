#!/bin/bash
# Graphical session: tty1 autologin, Openbox, and a desktop under Chromium.

install_packages() {
  apt-get update
  local packages=()
  packages=(
    curl
    ca-certificates
    unzip
    git
    rsync
    python3
    python3-cryptography
    zip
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
    fonts-noto-color-emoji
    network-manager
    pipewire
    pipewire-pulse
    wireplumber
    tint2
    network-manager-gnome
    alsa-utils
    volumeicon-alsa
    blueman
    xfce4-terminal
    yad
    mousepad
    xinput
    libfontconfig1
    libice6
    libsm6
    wmctrl
    gnupg
    plymouth
    logrotate
    nftables
  )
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
  prefer_pipewire
}

# Blueman recommends the PulseAudio daemon. That fights pipewire-pulse, so the
# volume icon and Bluetooth audio misbehave. PipeWire stays, and provides the
# PulseAudio socket. Bluetooth audio needs the PipeWire SPA plugin.
prefer_pipewire() {
  if package_available libspa-0.2-bluetooth; then
    apt_install libspa-0.2-bluetooth
  else
    warn "PipeWire Bluetooth support is not available."
  fi
  if dpkg -s pulseaudio >/dev/null 2>&1; then
    log "Removing the PulseAudio daemon so PipeWire can own audio"
    DEBIAN_FRONTEND=noninteractive apt-get purge -y \
      pulseaudio pulseaudio-module-bluetooth pulseaudio-utils || warn "PulseAudio could not be removed."
  fi
  systemctl enable bluetooth.service >/dev/null 2>&1 || true
  systemctl start bluetooth.service >/dev/null 2>&1 || true
  local unit
  for unit in pipewire.socket pipewire-pulse.socket wireplumber.service; do
    if [[ -f "/usr/lib/systemd/user/${unit}" || -f "/lib/systemd/user/${unit}" ]]; then
      systemctl --global enable "$unit" >/dev/null 2>&1 || true
    fi
  done
}

install_kiosk_session() {
  local home begin end snippet dm group unit_src unit_dst
  home="$(kiosk_home)"
  group="$(kiosk_group)"

  for dm in lightdm gdm3 gdm greetd; do
    if systemctl list-unit-files "${dm}.service" >/dev/null 2>&1; then
      systemctl disable --now "${dm}.service" >/dev/null 2>&1 || true
    fi
  done

  # Drop ISO/legacy getty on tty1 (ConditionPathExists iso-setup.done kept a
  # console login that Conflicts with autodarts-xsession → black/text boot).
  rm -f /etc/systemd/system/getty@tty1.service.d/autologin.conf \
    /etc/systemd/system/getty@tty1.service.d/autodarts-setup.conf
  rmdir /etc/systemd/system/getty@tty1.service.d 2>/dev/null || true
  systemctl set-default graphical.target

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

  install -d -o "$KIOSK_USER" -g "$group" \
    "${home}/.config/openbox" \
    "${home}/.config/pcmanfm/default" \
    "${home}/.config/autostart" \
    "${home}/Desktop"
  # Openbox also launches XDG autostart. A second PipeWire leaves the tray empty.
  local hidden
  for hidden in pipewire pipewire-pulse wireplumber pulseaudio; do
    cat >"${home}/.config/autostart/${hidden}.desktop" <<'EOF'
[Desktop Entry]
Hidden=true
EOF
    chown "$KIOSK_USER:$group" "${home}/.config/autostart/${hidden}.desktop"
  done

  install -m 0755 -o "$KIOSK_USER" -g "$group" \
    "${ROOT}/share/xinitrc" "${home}/.xinitrc"
  install -m 0644 -o "$KIOSK_USER" -g "$group" \
    "${ROOT}/share/openbox-rc.xml" "${home}/.config/openbox/rc.xml"
  install -m 0644 -o "$KIOSK_USER" -g "$group" \
    "${ROOT}/share/openbox-menu.xml" "${home}/.config/openbox/menu.xml"
  install -m 0755 -o "$KIOSK_USER" -g "$group" \
    "${ROOT}/share/openbox-autostart" "${home}/.config/openbox/autostart"
  install -m 0644 -o "$KIOSK_USER" -g "$group" \
    "${ROOT}/share/pcmanfm-desktop.conf" "${home}/.config/pcmanfm/default/desktop-items-0.conf"

  cat >"${home}/.config/user-dirs.dirs" <<'EOF'
XDG_DESKTOP_DIR="$HOME/Desktop"
XDG_DOWNLOAD_DIR="$HOME/Downloads"
EOF
  chown "$KIOSK_USER:$group" "${home}/.config/user-dirs.dirs"

  # Runtime/bus only — graphical session is autodarts-xsession.service (Type=x11).
  begin="# BEGIN autodarts-runner"
  end="# END autodarts-runner"
  snippet="$(
    cat <<'EOF'
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "/run/user/$(id -u)" ]; then
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
fi
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
  export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
fi
EOF
  )"
  touch "${home}/.profile"
  chown "$KIOSK_USER:$group" "${home}/.profile"
  upsert_block "${home}/.profile" "$begin" "$end" "$snippet" "$KIOSK_USER"
  if [[ -f "${home}/.bash_profile" ]]; then
    upsert_block "${home}/.bash_profile" "$begin" "$end" "$snippet" "$KIOSK_USER"
  fi

  unit_src="${ROOT}/share/autodarts-xsession.service.in"
  unit_dst=/etc/systemd/system/autodarts-xsession.service
  [[ -f "$unit_src" ]] || die "missing ${unit_src}"
  sed -e "s/@KIOSK_USER@/${KIOSK_USER}/g" -e "s/@KIOSK_GROUP@/${group}/g" \
    "$unit_src" >"$unit_dst"
  chmod 0644 "$unit_dst"
  systemctl daemon-reload
  # Prefer our X11 unit over getty on tty1 (AnyDesk needs Type=x11). Mask so the
  # getty generator cannot respawn tty1; stop any live getty and start X now so a
  # soft apply mid-boot does not leave the next/current session on a text login.
  systemctl disable getty@tty1.service >/dev/null 2>&1 || true
  systemctl mask getty@tty1.service >/dev/null 2>&1 || true
  systemctl stop getty@tty1.service >/dev/null 2>&1 || true
  systemctl enable autodarts-xsession.service >/dev/null 2>&1 || warn "autodarts-xsession was not enabled"
  if systemctl start autodarts-xsession.service >/dev/null 2>&1; then
    :
  else
    warn "autodarts-xsession could not start yet (will retry on next graphical boot)"
  fi

  # Bridge for older in-memory updaters that soft-apply this new kiosk.sh after a
  # pull but never re-exec: run any migrations missing from migrations.done.
  if [[ "${AUTODARTS_IN_MIGRATE:-0}" != 1 && -f "${ROOT}/modules/update.sh" ]]; then
    AUTODARTS_IN_MIGRATE=1
    # shellcheck source=/dev/null
    source "${ROOT}/modules/common.sh"
    # shellcheck source=/dev/null
    source "${ROOT}/modules/update.sh"
    if declare -F run_pending_migrations >/dev/null 2>&1; then
      run_pending_migrations || warn "Pending migrations reported errors"
    fi
  fi
}

# The machine is usually off, so cleanup runs at boot instead of on a weekly timer.
install_maintenance() {
  install -m 0755 "${ROOT}/bin/autodarts-maintain" /usr/local/sbin/autodarts-maintain
  install -d /etc/systemd/journald.conf.d /etc/systemd/coredump.conf.d
  install -m 0644 "${ROOT}/share/journald-autodarts.conf" /etc/systemd/journald.conf.d/autodarts.conf
  install -m 0644 "${ROOT}/share/coredump-autodarts.conf" /etc/systemd/coredump.conf.d/autodarts.conf
  install -m 0644 "${ROOT}/share/logrotate-autodarts" /etc/logrotate.d/autodarts
  install -m 0644 "${ROOT}/share/autodarts-maintain.service" /etc/systemd/system/autodarts-maintain.service
  systemctl daemon-reload
  systemctl enable autodarts-maintain.service >/dev/null 2>&1 || warn "Boot cleanup was not enabled."
  systemctl restart systemd-journald >/dev/null 2>&1 || true
}

# GRUB waits 2 seconds. One downloaded wallpaper is the boot splash.
# The adapter and the desktop come up on the reboot after setup.
install_boot_presentation() {
  local src theme
  src=""
  if [[ -f /usr/local/share/autodarts-runner/wallpapers/winmau-autodarts-wallpaper-07-dartboard-lines-landscape.png ]]; then
    src=/usr/local/share/autodarts-runner/wallpapers/winmau-autodarts-wallpaper-07-dartboard-lines-landscape.png
  else
    src="$(find /usr/local/share/autodarts-runner/wallpapers -name '*-landscape.png' -print -quit 2>/dev/null || true)"
  fi

  install -d /etc/default/grub.d
  if [[ -n "$src" && -f "$src" ]] && command -v plymouth-set-default-theme >/dev/null 2>&1; then
    theme=/usr/share/plymouth/themes/autodarts
    install -d "$theme"
    install -m 0644 "$src" "${theme}/splash.png"
    cat >"${theme}/autodarts.plymouth" <<'EOF'
[Plymouth Theme]
Name=Autodarts
Description=Autodarts wallpaper
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/autodarts
ScriptFile=/usr/share/plymouth/themes/autodarts/autodarts.script
EOF
    cat >"${theme}/autodarts.script" <<'EOF'
wallpaper_image = Image("splash.png");
screen_width = Window.GetWidth();
screen_height = Window.GetHeight();
resized = wallpaper_image.Scale(screen_width, screen_height);
sprite = Sprite(resized);
sprite.SetZ(-100);
EOF
    cat >/etc/default/grub.d/autodarts.cfg <<'EOF'
GRUB_TIMEOUT=2
GRUB_TIMEOUT_STYLE=menu
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
EOF
    if ! plymouth-set-default-theme -R autodarts; then
      warn "The wallpaper splash was not installed. Boot continues without it."
    fi
  else
    cat >/etc/default/grub.d/autodarts.cfg <<'EOF'
GRUB_TIMEOUT=2
GRUB_TIMEOUT_STYLE=menu
EOF
    warn "No wallpaper was available for the boot splash."
  fi
  if command -v update-grub >/dev/null 2>&1; then
    update-grub || warn "GRUB was not updated."
  fi
}
