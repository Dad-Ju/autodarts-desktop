#!/bin/sh
# Runs in the Debian installer, after the base system is unpacked.
set -eu

cdrom=/cdrom/autodarts-runner
target=/target/opt/autodarts-runner

cp -a "$cdrom" "$target"
rm -rf "$target/iso/cache" "$target/iso/work" "$target/iso/out"
chmod 0755 "$target/setup.sh" "$target/iso/"*.sh "$target/bin/"*

install -m 0755 "$cdrom/iso/firstboot.sh" /target/usr/local/sbin/autodarts-firstboot
install -m 0644 "$cdrom/iso/autodarts-firstboot.service" /target/etc/systemd/system/autodarts-firstboot.service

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
