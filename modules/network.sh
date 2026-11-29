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

  local iface key ssid psk wireless=0
  iface="$(ip -4 route show default 2>/dev/null | awk '{print $5; exit}')"
  [[ -n "$iface" && -f /etc/network/interfaces ]] || return 0
  if [[ -d "/sys/class/net/${iface}/wireless" || -e "/sys/class/net/${iface}/phy80211" ]]; then
    wireless=1
  fi
  ssid="$(awk -v iface="$iface" '
    $1 == "iface" && $2 == iface { in_stanza = 1; next }
    in_stanza && $1 ~ /^(iface|auto|allow-hotplug|source|mapping)$/ { exit }
    in_stanza {
      line = $0
      sub(/^[ \t]+/, "", line)
      split(line, a, /[ \t]+/)
      if (a[1] == "wpa-ssid" || a[1] == "wireless-essid") {
        sub(/^[^ \t]+[ \t]+/, "", line)
        gsub(/^"|"$/, "", line)
        print line
        exit
      }
    }
  ' /etc/network/interfaces)"
  psk="$(awk -v iface="$iface" '
    $1 == "iface" && $2 == iface { in_stanza = 1; next }
    in_stanza && $1 ~ /^(iface|auto|allow-hotplug|source|mapping)$/ { exit }
    in_stanza {
      line = $0
      sub(/^[ \t]+/, "", line)
      split(line, a, /[ \t]+/)
      if (a[1] == "wpa-psk") {
        sub(/^[^ \t]+[ \t]+/, "", line)
        gsub(/^"|"$/, "", line)
        print line
        exit
      }
    }
  ' /etc/network/interfaces)"
  if [[ "$wireless" -eq 1 && -z "$ssid" ]]; then
    log "Leaving the current Wi-Fi connection under the existing network setup."
    return 0
  fi
  awk -v iface="$iface" '
    $1 == "allow-hotplug" && $2 == iface { print "# " $0; next }
    $1 == "auto" && $2 == iface { print "# " $0; next }
    $1 == "iface" && $2 == iface { in_stanza = 1; print "# " $0; next }
    in_stanza && $1 ~ /^(iface|auto|allow-hotplug|source|mapping)$/ { in_stanza = 0 }
    in_stanza { print "# " $0; next }
    { print }
  ' /etc/network/interfaces >/etc/network/interfaces.autodarts \
    && mv /etc/network/interfaces.autodarts /etc/network/interfaces
  key="/etc/NetworkManager/system-connections/${iface}.nmconnection"
  if [[ ! -f "$key" ]]; then
    if [[ "$wireless" -eq 1 ]]; then
      cat >"$key" <<EOF
[connection]
id=${iface}
type=wifi
interface-name=${iface}
autoconnect=true

[wifi]
mode=infrastructure
ssid=${ssid}
EOF
      if [[ -n "$psk" ]]; then
        cat >>"$key" <<EOF

[wifi-security]
key-mgmt=wpa-psk
psk=${psk}
EOF
      fi
      cat >>"$key" <<EOF

[ipv4]
method=auto

[ipv6]
method=auto
EOF
    else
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
    fi
    chmod 0600 "$key"
  fi
  systemctl restart NetworkManager || warn "NetworkManager did not restart."
}
