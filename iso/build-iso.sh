#!/bin/bash
# Rebuild a Debian netinst ISO that installs the Autodarts kiosk.
# The Debian image and its checksum are pinned in debian-netinst.pin.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "${here}/.." && pwd)"
pin="${here}/debian-netinst.pin"
cache="${here}/cache"
work="${here}/work"
out_dir="${here}/out"
AX900=0
MT7601U=0
BETA=0
UVC=0
DARTS_HUB=0

usage() {
  cat <<'EOF'
Usage: ./iso/build-iso.sh [options]

Rebuild a Debian netinst ISO with this tree embedded.
Options are written into the image. First boot passes them to setup.sh.
Leaving an option out means that installer does not run.

  --ax900        AX900 (AIC8800D80) driver
  --mt7601u      MT7601U firmware
  --beta         Autodarts beta track
  --uvc          Camera bandwidth helper
  --darts-hub    Darts-Hub
  -h, --help     Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ax900) AX900=1 ;;
    --mt7601u) MT7601U=1 ;;
    --beta) BETA=1 ;;
    --uvc) UVC=1 ;;
    --darts-hub) DARTS_HUB=1 ;;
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

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing command: $1" >&2
    exit 1
  }
}
need curl
need xorriso
need gzip
need cpio
need sha256sum
need python3

pin_value() {
  local key="$1"
  awk -F= -v k="$key" '$1 == k { print substr($0, index($0, "=") + 1); exit }' "$pin"
}

file="$(pin_value file)"
sha="$(pin_value sha256)"
base="$(pin_value url)"
[[ -n "$file" && -n "$sha" && -n "$base" ]] || {
  echo "debian-netinst.pin is incomplete" >&2
  exit 1
}

mkdir -p "$cache" "$work" "$out_dir"
sums="${cache}/SHA256SUMS"
iso_src="${cache}/${file}"

echo "checking published checksums"
curl -fsSL -A autodarts-runner -o "$sums" "${base}/SHA256SUMS"
if ! grep -qx "${sha}  ${file}" "$sums"; then
  echo "published SHA256SUMS does not contain the pinned ${file}" >&2
  echo "update iso/debian-netinst.pin on purpose if Debian published a new image" >&2
  exit 1
fi

if [[ ! -f "$iso_src" ]] || ! echo "${sha}  ${iso_src}" | sha256sum -c -; then
  echo "downloading ${file}"
  curl -fL --retry 3 -A autodarts-runner -o "${iso_src}.partial" "${base}/${file}"
  mv "${iso_src}.partial" "$iso_src"
  echo "${sha}  ${iso_src}" | sha256sum -c -
fi

tree="${work}/iso"
rm -rf "$tree"
mkdir -p "$tree"
echo "extracting netinst"
xorriso -osirrox on -indev "$iso_src" -extract / "$tree"
chmod -R u+w "$tree"

echo "embedding the kiosk"
rm -rf "${tree}/autodarts-runner"
mkdir -p "${tree}/autodarts-runner"
tar -C "$repo" \
  --exclude .git \
  --exclude iso/cache \
  --exclude iso/work \
  --exclude iso/out \
  -cf - . | tar -C "${tree}/autodarts-runner" -xf -
install -m 0644 "${here}/preseed.cfg" "${tree}/preseed.cfg"
flags="${tree}/autodarts-runner/iso/kiosk.flags"
: >"$flags"
[[ "$AX900" == 1 ]] && echo "--ax900" >>"$flags"
[[ "$MT7601U" == 1 ]] && echo "--mt7601u" >>"$flags"
[[ "$BETA" == 1 ]] && echo "--beta" >>"$flags"
[[ "$UVC" == 1 ]] && echo "--uvc" >>"$flags"
[[ "$DARTS_HUB" == 1 ]] && echo "--darts-hub" >>"$flags"
if [[ -s "$flags" ]]; then
  echo "first boot will run setup.sh with: $(tr '\n' ' ' <"$flags")"
else
  echo "first boot will run setup.sh with no optional installers"
fi
chmod 0755 "${tree}/autodarts-runner/iso/"*.sh "${tree}/autodarts-runner/setup.sh" "${tree}/autodarts-runner/bin/"*

python3 - "$tree" <<'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1])
append = (
    "priority=high "
    "preseed/file=/cdrom/preseed.cfg vga=788 "
    "initrd=/install.amd/initrd.gz --- quiet"
)
label = f"""label autodarts
    menu label ^Autodarts install
    menu default
    kernel /install.amd/vmlinuz
    append {append}

"""
txt = root / "isolinux" / "txt.cfg"
if not txt.is_file():
    raise SystemExit("isolinux/txt.cfg is missing; this is not the expected netinst layout")
for cfg in (root / "isolinux").glob("*.cfg"):
    cfg.write_text(cfg.read_text().replace("menu default\n", ""))
body = txt.read_text()
if "label autodarts" not in body:
    body = label + body
txt.write_text(body)

for cfg in (root / "isolinux").glob("*.cfg"):
    text = cfg.read_text()
    new = text.replace("timeout 0", "timeout 20")
    if new != text:
        cfg.write_text(new)

grub = root / "boot" / "grub" / "grub.cfg"
if not grub.is_file():
    raise SystemExit("boot/grub/grub.cfg is missing; this is not the expected netinst layout")
text = grub.read_text()
entry = """menuentry 'Autodarts install' {
    linux    /install.amd/vmlinuz priority=high preseed/file=/cdrom/preseed.cfg vga=788 --- quiet
    initrd   /install.amd/initrd.gz
}

"""
if "Autodarts install" not in text:
    marker = "menuentry "
    at = text.find(marker)
    if at < 0:
        raise SystemExit("grub.cfg has no menuentry")
    text = text[:at] + entry + text[at:]
text = text.replace("set timeout=0", "set timeout=2")
text = text.replace("set timeout=5", "set timeout=2")
if "set timeout=" not in text:
    text = "set timeout=2\n" + text
if "set default=" not in text:
    text = "set default=0\n" + text
grub.write_text(text)

vmlinuz = root / "install.amd" / "vmlinuz"
initrd = root / "install.amd" / "initrd.gz"
if not vmlinuz.is_file() or not initrd.is_file():
    raise SystemExit("install.amd kernel or initrd is missing")
PY

mbr="${work}/isohdpfx.bin"
dd if="$iso_src" bs=1 count=432 of="$mbr" status=none
if [[ ! -f "${tree}/isolinux/isolinux.bin" || ! -f "${tree}/boot/grub/efi.img" ]]; then
  echo "boot images missing from the extracted netinst" >&2
  exit 1
fi

volid="AUTODARTS138"
out="${out_dir}/autodarts-${file#debian-}"
rm -f "$out"
echo "writing ${out}"
xorriso -as mkisofs \
  -r -V "$volid" \
  -o "$out" \
  -J -joliet-long \
  -isohybrid-mbr "$mbr" \
  -c isolinux/boot.cat \
  -b isolinux/isolinux.bin \
  -no-emul-boot -boot-load-size 4 -boot-info-table \
  -eltorito-alt-boot \
  -e boot/grub/efi.img \
  -no-emul-boot \
  -isohybrid-gpt-basdat \
  "$tree"

echo "built ${out}"
sha256sum "$out"
ls -lh "$out"
