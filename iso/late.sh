#!/bin/sh
# Runs in the Debian installer after the base system is unpacked.
# Bootstrap only: firstboot + flags. The kiosk tree is cloned on first boot.
set -eu

cdrom=/cdrom/autodarts-runner/iso

install -m 0755 "$cdrom/firstboot.sh" /target/usr/local/sbin/autodarts-firstboot
install -m 0644 "$cdrom/autodarts-firstboot.service" /target/etc/systemd/system/autodarts-firstboot.service

install -d /target/etc/autodarts-iso
if [ -f "$cdrom/kiosk.flags" ]; then
  install -m 0644 "$cdrom/kiosk.flags" /target/etc/autodarts-iso/kiosk.flags
else
  : >/target/etc/autodarts-iso/kiosk.flags
fi

mkdir -p /target/etc/ssh/sshd_config.d
cat >/target/etc/ssh/sshd_config.d/autodarts-root.conf <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF

in-target passwd -l dartsuser
if in-target getent group sudo >/dev/null 2>&1; then
  in-target gpasswd -d dartsuser sudo || true
fi
mkdir -p /target/etc/systemd/system/getty@tty1.service.d
cat >/target/etc/systemd/system/getty@tty1.service.d/autodarts-setup.conf <<'EOF'
[Unit]
ConditionPathExists=/var/lib/autodarts-iso-setup.done
EOF

in-target systemctl enable autodarts-firstboot.service
