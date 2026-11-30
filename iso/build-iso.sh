#!/bin/bash
# Rebuild installer artifacts: Debian amd64 netinst ISO and/or Pi OS Lite arm64 image.
# Pins: debian-netinst-amd64.pin (and legacy debian-netinst.pin), raspios-lite-arm64.pin.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "${here}/.." && pwd)"
# Prefer arch-named pin; fall back to legacy name for older trees / Windows docs.
if [[ -f "${here}/debian-netinst-amd64.pin" ]]; then
  pin="${here}/debian-netinst-amd64.pin"
else
  pin="${here}/debian-netinst.pin"
fi
cache="${here}/cache"
work="${here}/work"
out_dir="${here}/out"
AX900=0
MT7601U=0
BETA=0
UVC=0
DARTS_HUB=0
REPO_URL="https://github.com/dartflight-labs/ad-kiosk.git"
BUILD_AMD64=1
BUILD_ARM64=0

usage() {
  cat <<'EOF'
Usage: ./iso/build-iso.sh [options]

Rebuild installer artifacts with this tree embedded.
Default: amd64 Debian netinst only. First boot runs setup without the TTY quirk
wizard; Recommended Quirks appear on first graphical session.

  (default)      Build amd64 Debian netinst ISO
  --arm64        Build Raspberry Pi OS Lite arm64 image only (needs root)
  --both         Build amd64 ISO + Pi arm64 image + combined SHA256SUMS
  --ax900        AX900 (AIC8800D80) driver quirk (bake)
  --mt7601u      MT7601U firmware quirk (bake)
  --beta         Autodarts beta track
  --uvc          Camera bandwidth helper
  --darts-hub    Darts-Hub
  --repo-url URL Kiosk git remote
  -h, --help     Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arm64)
      BUILD_AMD64=0
      BUILD_ARM64=1
      ;;
    --both)
      BUILD_AMD64=1
      BUILD_ARM64=1
      ;;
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

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing command: $1" >&2
    exit 1
  }
}

pin_value() {
  local key="$1"
  local file="$2"
  awk -F= -v k="$key" '$1 == k { print substr($0, index($0, "=") + 1); exit }' "$file"
}

bake_flags() {
  local flags="$1"
  : >"$flags"
  echo "--repo-url" >>"$flags"
  echo "$REPO_URL" >>"$flags"
  [[ "$AX900" == 1 ]] && echo "--ax900" >>"$flags"
  [[ "$MT7601U" == 1 ]] && echo "--mt7601u" >>"$flags"
  [[ "$BETA" == 1 ]] && echo "--beta" >>"$flags"
  [[ "$UVC" == 1 ]] && echo "--uvc" >>"$flags"
  [[ "$DARTS_HUB" == 1 ]] && echo "--darts-hub" >>"$flags"
  # Last [[…]]&& would return 1 under set -e when the flag is off.
  return 0
}

build_amd64() {
  need curl
  need xorriso
  need gzip
  need cpio
  need sha256sum
  need python3

  local file sha base sums iso_src tree flags mbr volid out ver
  file="$(pin_value file "$pin")"
  sha="$(pin_value sha256 "$pin")"
  base="$(pin_value url "$pin")"
  [[ -n "$file" && -n "$sha" && -n "$base" ]] || {
    echo "debian netinst pin is incomplete" >&2
    exit 1
  }

  mkdir -p "$cache" "$work" "$out_dir"
  sums="${cache}/SHA256SUMS-debian-amd64"
  iso_src="${cache}/${file}"

  echo "checking published checksums (amd64)"
  curl -fsSL -A autodarts-runner -o "$sums" "${base}/SHA256SUMS"
  if ! grep -qx "${sha}  ${file}" "$sums"; then
    echo "published SHA256SUMS does not contain the pinned ${file}" >&2
    echo "update iso/debian-netinst-amd64.pin on purpose if Debian published a new image" >&2
    exit 1
  fi

  if [[ ! -f "$iso_src" ]] || ! echo "${sha}  ${iso_src}" | sha256sum -c -; then
    echo "downloading ${file}"
    curl -fL --retry 3 -A autodarts-runner -o "${iso_src}.partial" "${base}/${file}"
    mv "${iso_src}.partial" "$iso_src"
    echo "${sha}  ${iso_src}" | sha256sum -c -
  fi

  tree="${work}/iso"
  # A prior sudo build can leave root-owned files; amd64 does not need root.
  if [[ -e "$tree" ]] && ! rm -rf "$tree" 2>/dev/null; then
    echo "cannot clear ${tree} (permission denied)." >&2
    echo "A previous sudo run left root-owned files. Fix with:" >&2
    echo "  sudo rm -rf ${work}" >&2
    echo "Then re-run without sudo: ./iso/build-iso.sh" >&2
    exit 1
  fi
  mkdir -p "$tree"
  echo "extracting netinst"
  xorriso -osirrox on -indev "$iso_src" -extract / "$tree"
  chmod -R u+w "$tree"

  echo "embedding the kiosk"
  rm -rf "${tree}/autodarts-runner"
  mkdir -p "${tree}/autodarts-runner"
  tar -C "$repo" \
    --exclude .git \
    --exclude node_modules \
    --exclude iso/cache \
    --exclude iso/work \
    --exclude iso/out \
    --exclude iso/windows/tools \
    -cf - . | tar -C "${tree}/autodarts-runner" -xf -
  install -m 0644 "${here}/preseed.cfg" "${tree}/preseed.cfg"
  flags="${tree}/autodarts-runner/iso/kiosk.flags"
  bake_flags "$flags"
  echo "first boot will run setup.sh with: $(tr '\n' ' ' <"$flags")"
  chmod 0755 "${tree}/autodarts-runner/iso/"*.sh "${tree}/autodarts-runner/setup.sh" "${tree}/autodarts-runner/bin/"*

  python3 "${here}/patch-boot.py" "$tree"

  mbr="${work}/isohdpfx.bin"
  dd if="$iso_src" bs=1 count=432 of="$mbr" status=none
  if [[ ! -f "${tree}/isolinux/isolinux.bin" || ! -f "${tree}/boot/grub/efi.img" ]]; then
    echo "boot images missing from the extracted netinst" >&2
    exit 1
  fi

  ver="$(tr -d '[:space:]' <"${repo}/VERSION" 2>/dev/null || echo unknown)"
  volid="ADKIOSK${ver//./}"
  out="${out_dir}/ad-kiosk-${ver}-amd64-netinst.iso"
  # Keep a legacy-named copy for older docs/scripts.
  local legacy_out="${out_dir}/autodarts-${file#debian-}"
  rm -f "$out" "$legacy_out"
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

  ln -f "$out" "$legacy_out" 2>/dev/null || cp -f "$out" "$legacy_out"
  echo "built ${out}"
  sha256sum "$out"
  ls -lh "$out"
}

build_arm64() {
  local args=()
  [[ "$AX900" == 1 ]] && args+=(--ax900)
  [[ "$MT7601U" == 1 ]] && args+=(--mt7601u)
  [[ "$BETA" == 1 ]] && args+=(--beta)
  [[ "$UVC" == 1 ]] && args+=(--uvc)
  [[ "$DARTS_HUB" == 1 ]] && args+=(--darts-hub)
  args+=(--repo-url "$REPO_URL")
  if [[ "$(id -u)" -eq 0 ]]; then
    bash "${here}/build-pi-img.sh" "${args[@]}"
  else
    echo "Pi image bake needs root; re-running build-pi-img.sh via sudo"
    sudo -- bash "${here}/build-pi-img.sh" "${args[@]}"
  fi
}

write_sha256sums() {
  local ver sums
  ver="$(tr -d '[:space:]' <"${repo}/VERSION" 2>/dev/null || echo unknown)"
  sums="${out_dir}/SHA256SUMS"
  mkdir -p "$out_dir"
  (
    cd "$out_dir"
    : >SHA256SUMS
    shopt -s nullglob
    for f in "ad-kiosk-${ver}-amd64-netinst.iso" \
      "ad-kiosk-${ver}-pi-arm64-lite.img" \
      "ad-kiosk-${ver}-pi-arm64-lite.img.xz"; do
      [[ -f "$f" ]] || continue
      sha256sum "$f" >>SHA256SUMS
    done
  )
  if [[ -s "$sums" ]]; then
    echo "wrote ${sums}"
    cat "$sums"
  fi
}

[[ "$BUILD_AMD64" == 1 ]] && build_amd64
[[ "$BUILD_ARM64" == 1 ]] && build_arm64
write_sha256sums
