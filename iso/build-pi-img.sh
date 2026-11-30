#!/bin/bash
# Customize a pinned Raspberry Pi OS Lite arm64 image with the kiosk tree + firstboot.
# Invoked by build-iso.sh --arm64 / --both. Needs root for loop mount.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "${here}/.." && pwd)"
pin="${here}/raspios-lite-arm64.pin"
cache="${here}/cache"
work="${here}/work/pi"
out_dir="${here}/out"
AX900=0
MT7601U=0
BETA=0
UVC=0
DARTS_HUB=0
REPO_URL="https://github.com/dartflight-labs/ad-kiosk.git"

usage() {
  cat <<'EOF'
Usage: ./iso/build-pi-img.sh [options]

Bake a Raspberry Pi OS Lite 64-bit image with this tree and firstboot embedded.
Requires root (loop mount). Default image has no quirk flags baked in.

  --ax900 / --mt7601u / --beta / --uvc / --darts-hub
  --repo-url URL
  -h, --help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ax900) AX900=1 ;;
    --mt7601u) MT7601U=1 ;;
    --beta) BETA=1 ;;
    --uvc) UVC=1 ;;
    --darts-hub) DARTS_HUB=1 ;;
    --repo-url)
      [[ $# -ge 2 ]] || {
        echo "--repo-url needs a URL" >&2
        exit 1
      }
      REPO_URL="$2"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
  shift
done

if [[ "$(id -u)" -ne 0 ]]; then
  echo "build-pi-img.sh must run as root (loop mount)" >&2
  exit 1
fi

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing command: $1" >&2
    exit 1
  }
}
need curl
need xz
need sha256sum
need losetup
need mount
need tar

pin_value() {
  local key="$1"
  awk -F= -v k="$key" '$1 == k { print substr($0, index($0, "=") + 1); exit }' "$pin"
}

file="$(pin_value file)"
sha="$(pin_value sha256)"
base="$(pin_value url)"
[[ -n "$file" && -n "$sha" && -n "$base" ]] || {
  echo "raspios-lite-arm64.pin is incomplete" >&2
  exit 1
}

mkdir -p "$cache" "$work" "$out_dir"
xz_src="${cache}/${file}"
img_name="${file%.xz}"
img_src="${cache}/${img_name}"
pub_sum="${cache}/${file}.sha256"

echo "checking published checksum"
curl -fsSL -A autodarts-runner -o "$pub_sum" "${base}/${file}.sha256"
if ! grep -Eq "^${sha}[[:space:]]+${file}$" "$pub_sum"; then
  echo "published .sha256 does not match pin for ${file}" >&2
  echo "update iso/raspios-lite-arm64.pin on purpose if a new Lite image was published" >&2
  exit 1
fi

if [[ ! -f "$xz_src" ]] || ! echo "${sha}  ${xz_src}" | sha256sum -c -; then
  echo "downloading ${file}"
  curl -fL --retry 3 -A autodarts-runner -o "${xz_src}.partial" "${base}/${file}"
  mv "${xz_src}.partial" "$xz_src"
  echo "${sha}  ${xz_src}" | sha256sum -c -
fi

echo "decompressing image"
rm -f "$img_src"
xz -T0 -dk -c "$xz_src" >"$img_src"

loop="$(losetup -Pf --show "$img_src")"
cleanup() {
  sync || true
  umount "${work}/boot" 2>/dev/null || true
  umount "${work}/root" 2>/dev/null || true
  losetup -d "$loop" 2>/dev/null || true
}
trap cleanup EXIT

mkdir -p "${work}/root" "${work}/boot"
# Typical layout: p1 boot (FAT), p2 root (ext4)
mount "${loop}p2" "${work}/root"
mount "${loop}p1" "${work}/boot"

rootfs="${work}/root"
echo "embedding the kiosk"
rm -rf "${rootfs}/opt/autodarts-runner"
mkdir -p "${rootfs}/opt/autodarts-runner"
tar -C "$repo" \
  --exclude .git \
  --exclude node_modules \
  --exclude iso/cache \
  --exclude iso/work \
  --exclude iso/out \
  --exclude iso/windows/tools \
  -cf - . | tar -C "${rootfs}/opt/autodarts-runner" -xf -

flags="${rootfs}/opt/autodarts-runner/iso/kiosk.flags"
: >"$flags"
echo "--repo-url" >>"$flags"
echo "$REPO_URL" >>"$flags"
[[ "$AX900" == 1 ]] && echo "--ax900" >>"$flags"
[[ "$MT7601U" == 1 ]] && echo "--mt7601u" >>"$flags"
[[ "$BETA" == 1 ]] && echo "--beta" >>"$flags"
[[ "$UVC" == 1 ]] && echo "--uvc" >>"$flags"
[[ "$DARTS_HUB" == 1 ]] && echo "--darts-hub" >>"$flags"
chmod 0755 "${rootfs}/opt/autodarts-runner/iso/"*.sh \
  "${rootfs}/opt/autodarts-runner/setup.sh" \
  "${rootfs}/opt/autodarts-runner/bin/"* || true

install -m 0755 "${here}/firstboot.sh" "${rootfs}/usr/local/sbin/autodarts-firstboot"
install -m 0644 "${here}/autodarts-firstboot.service" \
  "${rootfs}/etc/systemd/system/autodarts-firstboot.service"

mkdir -p "${rootfs}/etc/systemd/system/getty@tty1.service.d"
cat >"${rootfs}/etc/systemd/system/getty@tty1.service.d/autodarts-setup.conf" <<'EOF'
[Unit]
ConditionPathExists=/var/lib/autodarts-iso-setup.done
EOF

# Create locked dartsuser in the image so firstboot can proceed offline for account setup.
if ! chroot "$rootfs" id dartsuser >/dev/null 2>&1; then
  chroot "$rootfs" useradd -m -s /bin/bash dartsuser || true
fi
chroot "$rootfs" passwd -l dartsuser || true
chroot "$rootfs" systemctl enable autodarts-firstboot.service

# Quiet Raspberry Pi first-run wizard when present (kiosk firstboot owns tty1).
if [[ -d "${work}/boot" ]]; then
  touch "${work}/boot/ssh" 2>/dev/null || true
fi

ver="$(tr -d '[:space:]' <"${repo}/VERSION" 2>/dev/null || echo unknown)"
out="${out_dir}/ad-kiosk-${ver}-pi-arm64-lite.img"
rm -f "$out" "${out}.xz"
echo "writing ${out}"
sync
umount "${work}/boot"
umount "${rootfs}"
losetup -d "$loop"
trap - EXIT
mv "$img_src" "$out"
echo "compressing ${out}.xz"
xz -T0 -f -k "$out"
echo "built ${out} and ${out}.xz"
sha256sum "$out" "${out}.xz"
ls -lh "$out" "${out}.xz"
