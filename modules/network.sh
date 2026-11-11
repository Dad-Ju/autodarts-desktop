#!/bin/bash
# NetworkManager and a passwordless nmtui shortcut.

install_network() {
  local nmtui
  nmtui="$(command -v nmtui || true)"
  [[ -n "$nmtui" ]] || die "nmtui was not installed with network-manager."

  if systemctl is-active --quiet NetworkManager; then
    log "NetworkManager is already running"
  else
    systemctl enable NetworkManager >/dev/null 2>&1 || true
    systemctl disable dhcpcd >/dev/null 2>&1 || true
    warn "NetworkManager is enabled for the next reboot. The current connection is left up."
  fi

  cat >/etc/sudoers.d/autodarts-kiosk <<EOF
${KIOSK_USER} ALL=(root) NOPASSWD: ${nmtui}
EOF
  chmod 0440 /etc/sudoers.d/autodarts-kiosk
  visudo -cf /etc/sudoers.d/autodarts-kiosk >/dev/null

  if [[ -f /etc/NetworkManager/NetworkManager.conf ]] && grep -q '^managed=' /etc/NetworkManager/NetworkManager.conf; then
    sed -i 's/^managed=.*/managed=true/' /etc/NetworkManager/NetworkManager.conf
  fi

  local iface key
  iface="$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')"
  if [[ -n "$iface" && -f /etc/network/interfaces ]]; then
    sed -i -E \
      "s/^(allow-hotplug ${iface})\$/# \\1/; s/^(iface ${iface} inet .*)\$/# \\1/" \
      /etc/network/interfaces
    key="/etc/NetworkManager/system-connections/${iface}.nmconnection"
    if [[ ! -f "$key" ]]; then
      cat >"$key" <<EOF
[connection]
id=${iface}
type=ethernet
interface-name=${iface}
autoconnect=true

[ipv4]
method=auto

[ipv6]
method=auto
EOF
      chmod 0600 "$key"
    fi
    systemctl restart NetworkManager || warn "NetworkManager did not restart."
  fi
}
