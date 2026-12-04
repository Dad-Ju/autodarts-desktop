#!/bin/bash
# Bottom panel: board state, CPU, temperature, memory, and the host address.

write_status_icon() {
  local path="$1"
  local red="$2"
  local green="$3"
  local blue="$4"
  python3 - "$path" "$red" "$green" "$blue" <<'PY'
import struct
import sys
import zlib

path, red, green, blue = sys.argv[1:]
red, green, blue = int(red), int(green), int(blue)
size = 16
raw = bytearray()
for y in range(size):
    raw.append(0)
    for x in range(size):
        dx = x - 7.5
        dy = y - 7.5
        dist = (dx * dx + dy * dy) ** 0.5
        if dist <= 6.2:
            raw.extend((red, green, blue, 255))
        else:
            raw.extend((0, 0, 0, 0))

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
with open(path, "wb") as handle:
    handle.write(png)
PY
}

install_status() {
  local home icon_dir
  home="$(kiosk_home)"
  icon_dir=/usr/local/share/autodarts-runner
  install -d "$icon_dir"
  write_status_icon "${icon_dir}/board-stopped.png" 224 74 74
  write_status_icon "${icon_dir}/board-calibrating.png" 176 112 232
  write_status_icon "${icon_dir}/board-running.png" 61 196 106
  chmod 0644 "${icon_dir}"/board-*.png

  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "${home}/.config/tint2"
  install -m 0644 -o "$KIOSK_USER" -g "$(kiosk_group)" \
    "${ROOT}/share/tint2rc" "${home}/.config/tint2/tint2rc"
  # Quirk hook (touch-osk): re-inject OSK tint2 button after soft-apply rewrite.
  if [[ -x /usr/local/bin/autodarts-touch-osk-apply ]]; then
    run_as "$KIOSK_USER" env HOME="$home" /usr/local/bin/autodarts-touch-osk-apply || true
  fi
  install_wallpapers
}

install_wallpapers() {
  local dest name url tmp
  dest=/usr/local/share/autodarts-runner/wallpapers
  install -d "$dest"
  while IFS= read -r name || [[ -n "$name" ]]; do
    [[ -n "$name" && "$name" != \#* ]] || continue
    url="https://docs.autodarts.com/downloads/community-assets/wallpapers/${name}"
    tmp="${dest}/${name}.partial"
    if curl -fsSL --retry 3 -A autodarts-runner -o "$tmp" "$url"; then
      mv "$tmp" "${dest}/${name}"
      chmod 0644 "${dest}/${name}"
    else
      rm -f "$tmp"
      warn "Wallpaper ${name} was not downloaded."
    fi
  done <"${ROOT}/share/wallpapers.txt"
}
