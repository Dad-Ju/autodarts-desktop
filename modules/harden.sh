#!/bin/bash
# Inbound traffic is dropped except SSH, ping, and what a client needs to
# stay on the network. Programs on this machine may still connect out.

install_hardening() {
  install -m 0644 "${ROOT}/share/nftables.conf" /etc/nftables.conf
  install -d /etc/sysctl.d /etc/ssh/sshd_config.d
  install -m 0644 "${ROOT}/share/sysctl-autodarts.conf" /etc/sysctl.d/autodarts.conf
  install -m 0644 "${ROOT}/share/sshd-harden.conf" /etc/ssh/sshd_config.d/autodarts-harden.conf

  sysctl --system >/dev/null 2>&1 || warn "Network sysctl settings were not applied."

  local svc
  for svc in avahi-daemon cups cups-browsed rpcbind; do
    if systemctl list-unit-files "${svc}.service" >/dev/null 2>&1; then
      systemctl disable --now "${svc}.service" >/dev/null 2>&1 || true
    fi
  done

  if ! nft -c -f /etc/nftables.conf; then
    die "The firewall rules are not valid."
  fi
  systemctl enable nftables.service >/dev/null
  systemctl restart nftables.service
  if systemctl is-active --quiet ssh.service || systemctl is-active --quiet sshd.service; then
    systemctl reload ssh.service >/dev/null 2>&1 || systemctl reload sshd.service >/dev/null 2>&1 || true
  fi
  log "Firewall is up. SSH is the only open port."
}
