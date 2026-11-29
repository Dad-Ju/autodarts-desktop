#!/bin/bash
# USB Wi-Fi for the kiosk. Downloaded during setup, which the ISO runs on
# first boot once the machine has internet. The Debian installer itself
# does not do this. An AX900 or MT7601U cannot be that connection.
#
# The AX900 uses an AIC8800D80 with chip_mcu_id 1. UGREEN is one vendor
# of that stick. Only the legacy-mcu1 firmware works. The main-branch
# firmware (a larger fmac file) fails to
# upload and leaves the adapter dead until it is physically unplugged.
# This refuses to install any other revision.

AIC_REPO="https://github.com/shenmintao/aic8800d80.git"
AIC_REV="3e9b91be1da35cb4d11556288b44c1b4d04f0670"
AIC_FMAC="fw/aic8800D80/fmacfw_8800d80_u02.bin"
AIC_FMAC_BYTES=327037
AIC_SRC="/usr/local/src/aic8800d80"
AIC_STAMP="/var/lib/autodarts-aic8800.rev"

enable_nonfree_firmware() {
  local file tmp changed=0
  shopt -s nullglob
  for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [[ -f "$file" ]] || continue
    tmp="$(mktemp)"
    if [[ "$file" == *.sources ]]; then
      sed -E '/^Components:/ { /[[:space:]]non-free-firmware([[:space:]]|$)/! s/$/ non-free-firmware/ }' "$file" >"$tmp"
    else
      sed -E '/^deb[[:space:]]/ { /[[:space:]]non-free-firmware([[:space:]]|$)/! s/$/ non-free-firmware/ }' "$file" >"$tmp"
    fi
    if ! cmp -s "$file" "$tmp"; then
      cat "$tmp" >"$file"
      changed=1
    fi
    rm -f "$tmp"
  done
  shopt -u nullglob
  if [[ "$changed" -eq 1 ]]; then
    log "Enabled the non-free-firmware apt component"
    apt-get update
  fi
}

install_mt7601u_firmware() {
  if ! package_available firmware-misc-nonfree; then
    enable_nonfree_firmware
  fi
  if ! package_available firmware-misc-nonfree; then
    die "firmware-misc-nonfree is not available. The non-free-firmware apt component has to be enabled."
  fi
  log "Installing MT7601U firmware"
  apt_install firmware-misc-nonfree
}

secure_boot_enabled() {
  local state f value
  if command -v mokutil >/dev/null 2>&1; then
    state="$(mokutil --sb-state 2>/dev/null || true)"
    if grep -qi "SecureBoot enabled" <<<"$state"; then
      return 0
    fi
  fi
  shopt -s nullglob
  for f in /sys/firmware/efi/efivars/SecureBoot-*; do
    value="$(od -An -t u1 "$f" 2>/dev/null | awk '{print $NF}')"
    if [[ "$value" == "1" ]]; then
      shopt -u nullglob
      return 0
    fi
  done
  shopt -u nullglob
  return 1
}

ax900_current() {
  local installed
  [[ -f "$AIC_STAMP" ]] || return 1
  installed="$(tr -d '[:space:]' <"$AIC_STAMP")"
  [[ "$installed" == "$AIC_REV" ]] || return 1
  dkms status aic8800/1.0.0 2>/dev/null | grep -q installed
}

install_ax900() {
  local got bytes
  if secure_boot_enabled; then
    warn "Secure Boot is on, so the AX900 driver was not installed. Turn Secure Boot off and run setup again."
    return 0
  fi
  if ax900_current; then
    log "AX900 driver ${AIC_REV} is already installed"
    return 0
  fi
  log "Downloading the AX900 driver ${AIC_REV}"
  rm -rf "$AIC_SRC"
  install -d /usr/local/src
  git init "$AIC_SRC"
  git -C "$AIC_SRC" remote add origin "$AIC_REPO"
  if ! git -C "$AIC_SRC" fetch --depth 1 origin "$AIC_REV"; then
    die "Could not download the AX900 driver. The machine needs internet."
  fi
  git -C "$AIC_SRC" checkout --detach FETCH_HEAD
  got="$(git -C "$AIC_SRC" rev-parse HEAD)"
  [[ "$got" == "$AIC_REV" ]] || die "AX900 checkout is ${got}, expected ${AIC_REV}."
  [[ -f "${AIC_SRC}/${AIC_FMAC}" ]] || die "AX900 firmware file is missing. Nothing was installed."
  bytes="$(wc -c <"${AIC_SRC}/${AIC_FMAC}" | tr -d '[:space:]')"
  if [[ "$bytes" != "$AIC_FMAC_BYTES" ]]; then
    die "AX900 firmware is ${bytes} bytes, not ${AIC_FMAC_BYTES}. Refusing to install it."
  fi
  # The adapter is often still its virtual CD here. Loading the module and
  # asking bluetoothctl about interfaces does not switch it, and bluetoothctl
  # does not return. The reboot after setup loads the driver.
  sed -i -E \
    -e 's/^([[:space:]]*)load_module$/\1true # skipped; the next boot loads the driver/' \
    -e 's/^([[:space:]]*)verify_installation$/\1true # skipped; no wireless or Bluetooth probe/' \
    "${AIC_SRC}/install.sh"
  log "Building the AX900 driver"
  if ! bash "${AIC_SRC}/install.sh"; then
    die "AX900 driver install failed. Details are in /var/log/aic8800-install.log."
  fi
  # The header packages can pull a newer kernel than the one running now.
  # DKMS only builds for the running kernel, so the next boot has no driver.
  install_ax900_kernel_hook
  apt_install linux-headers-amd64 || warn "linux-headers-amd64 was not installed. A later kernel may boot without Wi-Fi."
  install_ax900_for_boot_kernels
  install -d /var/lib
  printf '%s\n' "$AIC_REV" >"$AIC_STAMP"
  log "AX900 driver installed. It loads on the next boot."
}

install_ax900_kernel_hook() {
  install -m 0755 "${ROOT}/bin/autodarts-aic8800-dkms" /usr/local/sbin/autodarts-aic8800-dkms
  install -d /etc/kernel/header_postinst.d /etc/kernel/postinst.d
  ln -sfn /usr/local/sbin/autodarts-aic8800-dkms /etc/kernel/header_postinst.d/autodarts-aic8800
  ln -sfn /usr/local/sbin/autodarts-aic8800-dkms /etc/kernel/postinst.d/autodarts-aic8800
}

install_ax900_for_boot_kernels() {
  local ver newest
  newest="$(find /boot -maxdepth 1 -name 'vmlinuz-*' -printf '%f\n' | sed 's/^vmlinuz-//' | sort -V | tail -n 1)"
  for ver in "$(uname -r)" "$newest"; do
    [[ -n "$ver" ]] || continue
    if find "/lib/modules/${ver}" -name 'aic8800_fdrv.ko*' -print -quit | grep -q .; then
      log "AX900 driver is already built for ${ver}"
      continue
    fi
    log "Building the AX900 driver for ${ver}"
    apt_install "linux-headers-${ver}"
    if ! dkms install -m aic8800 -v 1.0.0 -k "$ver"; then
      die "AX900 driver did not build for kernel ${ver}."
    fi
  done
}

install_usb_wifi() {
  if [[ "$MT7601U" == 1 ]]; then
    install_mt7601u_firmware
  fi
  if [[ "$AX900" == 1 ]]; then
    install_ax900
  fi
}
