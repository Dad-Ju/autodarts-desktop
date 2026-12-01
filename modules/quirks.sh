#!/bin/bash
# Quirk catalog, versioned install state, developer mode, conf.d ownership, applicator.
# Catalog + packages come from the quirks channel (QUIRKS_URL @ QUIRKS_REF), cached under
# /var/lib/autodarts-runner/kiosk-quirks/. In-tree quirks/ is only a transitional fallback.

QUIRKS_STATE_DIR=/var/lib/autodarts-runner/quirks-state
QUIRKS_PKG_DIR=/var/lib/autodarts-runner/quirks
QUIRKS_IMPORTED_DIR=/var/lib/autodarts-runner/quirks-imported
QUIRKS_LOCAL_CATALOG=/var/lib/autodarts-runner/quirks-catalog-local
QUIRKS_OWNED_DIR=/var/lib/autodarts-runner/quirks-owned
QUIRKS_DEV_FILE=/var/lib/autodarts-runner/quirks-dev.env
ADVANCED_MODE_FILE=/var/lib/autodarts-runner/advanced.env
QUIRKS_CONF_D=/etc/autodarts-runner.conf.d
: "${QUIRKS_CHANNEL_DIR:=/var/lib/autodarts-runner/kiosk-quirks}"
: "${QUIRKS_CHANNELS_FILE:=/var/lib/autodarts-runner/config/quirks-channels.json}"
: "${DEFAULT_QUIRKS_URL:=https://github.com/dartflight-labs/kiosk-quirks.git}"

quirks_refresh_paths() {
  local root="${INSTALL_ROOT:-${ROOT:-/opt/autodarts-runner}}"
  if [[ -d "${QUIRKS_CHANNEL_DIR}/packages" ]]; then
    QUIRKS_PACKAGES_DIR="${QUIRKS_CHANNEL_DIR}/packages"
    if [[ -f "${QUIRKS_CHANNEL_DIR}/catalog.json" ]]; then
      QUIRKS_CATALOG_JSON="${QUIRKS_CHANNEL_DIR}/catalog.json"
    else
      QUIRKS_CATALOG_JSON=""
    fi
    if [[ -d "${QUIRKS_CHANNEL_DIR}/catalog" ]]; then
      QUIRKS_CATALOG_DIR="${QUIRKS_CHANNEL_DIR}/catalog"
    else
      QUIRKS_CATALOG_DIR="${QUIRKS_CHANNEL_DIR}/catalog"
    fi
  elif [[ -d "${root}/quirks/catalog" ]]; then
    # Transitional: older trees / pre-migration boards.
    QUIRKS_CATALOG_DIR="${root}/quirks/catalog"
    QUIRKS_CATALOG_JSON=""
    if [[ -d "${root}/quirks/packages" ]]; then
      QUIRKS_PACKAGES_DIR="${root}/quirks/packages"
    else
      QUIRKS_PACKAGES_DIR="${root}/quirks/builtin"
    fi
  else
    QUIRKS_CATALOG_DIR="${QUIRKS_CHANNEL_DIR}/catalog"
    QUIRKS_CATALOG_JSON="${QUIRKS_CHANNEL_DIR}/catalog.json"
    QUIRKS_PACKAGES_DIR="${QUIRKS_CHANNEL_DIR}/packages"
  fi
  # Legacy alias used by older helpers / state SOURCE=builtin.
  # shellcheck disable=SC2034
  QUIRKS_BUILTIN_DIR="$QUIRKS_PACKAGES_DIR"
}

quirks_refresh_paths

# Host arch as catalog ARCHES tokens (amd64 / arm64).
quirk_host_arch() {
  case "$(uname -m)" in
    x86_64 | amd64) printf '%s' amd64 ;;
    aarch64 | arm64) printf '%s' arm64 ;;
    *) printf '%s' "$(uname -m)" ;;
  esac
}

# Strip wrapping quotes from a catalog .env value (grep/cut keeps them).
quirk_strip_env_quotes() {
  local v="${1:-}"
  v="${v#\'}"
  v="${v%\'}"
  v="${v#\"}"
  v="${v%\"}"
  printf '%s' "$v"
}

# True if ARCHES (space/comma separated) is empty (all) or contains host arch.
quirk_arch_supported() {
  local arches="${1:-}"
  local host want
  host="$(quirk_host_arch)"
  arches="$(quirk_strip_env_quotes "$arches")"
  arches="${arches//,/ }"
  [[ -z "${arches// /}" ]] && return 0
  for want in $arches; do
    want="$(quirk_strip_env_quotes "$want")"
    [[ "$want" == "$host" ]] && return 0
  done
  return 1
}

quirk_catalog_arches() {
  local id="$1"
  local cat arches="" pkg
  cat="$(quirk_catalog_file "$id" 2>/dev/null || true)"
  if [[ -n "$cat" && -f "$cat" ]]; then
    arches="$(grep -E '^ARCHES=' "$cat" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
    arches="$(quirk_strip_env_quotes "$arches")"
  fi
  if [[ -z "${arches// /}" ]]; then
    quirks_refresh_paths
    for pkg in \
      "${QUIRKS_PACKAGES_DIR}/${id}/quirk.env" \
      "${QUIRKS_IMPORTED_DIR}/${id}/quirk.env"; do
      if [[ -f "$pkg" ]]; then
        arches="$(grep -E '^ARCHES=' "$pkg" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
        arches="$(quirk_strip_env_quotes "$arches")"
        [[ -n "${arches// /}" ]] && break
      fi
    done
  fi
  printf '%s' "${arches:-amd64 arm64}"
}

quirk_recommended_file() {
  quirks_refresh_paths
  if [[ -f "${QUIRKS_CHANNEL_DIR}/recommended.json" ]]; then
    printf '%s' "${QUIRKS_CHANNEL_DIR}/recommended.json"
    return 0
  fi
  local root="${INSTALL_ROOT:-${ROOT:-/opt/autodarts-runner}}"
  if [[ -f "${root}/quirks/recommended.json" ]]; then
    printf '%s' "${root}/quirks/recommended.json"
    return 0
  fi
  printf '%s' "${QUIRKS_CHANNEL_DIR}/recommended.json"
}

quirks_ensure_dirs() {
  install -d -m 0755 "$QUIRKS_STATE_DIR" "$QUIRKS_PKG_DIR" \
    "$QUIRKS_IMPORTED_DIR" "$QUIRKS_LOCAL_CATALOG" "$QUIRKS_OWNED_DIR" "$QUIRKS_CONF_D" \
    "$(dirname "$QUIRKS_CHANNELS_FILE")"
  quirks_refresh_paths
}

quirks_env_get() {
  local key="$1"
  local file="${ENV_FILE:-/etc/autodarts-runner.env}"
  local line="" val=""
  # Prefer live shell env when running under bash (kiosk scripts).
  if [[ -n "${BASH_VERSION:-}" ]]; then
    val="${!key-}"
  fi
  if [[ -n "$val" ]]; then
    printf '%s' "$val"
    return 0
  fi
  if [[ -f "$file" ]]; then
    line="$(grep -E "^${key}=" "$file" | tail -n 1 || true)"
    line="${line#"${key}"=}"
    line="${line#\'}"
    line="${line%\'}"
    line="${line#\"}"
    line="${line%\"}"
    printf '%s' "$line"
  fi
}

quirks_env_set() {
  local key="$1"
  local value="$2"
  local file="${ENV_FILE:-/etc/autodarts-runner.env}"
  local tmp
  quirks_ensure_dirs
  touch "$file"
  tmp="$(mktemp)"
  if grep -qE "^${key}=" "$file"; then
    sed -E "s|^${key}=.*|${key}=$(printf '%q' "$value")|" "$file" >"$tmp"
  else
    cat "$file" >"$tmp"
    printf '%s=%q\n' "$key" "$value" >>"$tmp"
  fi
  install -m 0644 "$tmp" "$file"
  rm -f "$tmp"
  export "${key}=${value}"
}

quirks_default_url() {
  local u
  u="$(quirks_env_get QUIRKS_URL)"
  printf '%s' "${u:-$DEFAULT_QUIRKS_URL}"
}

# Ensure quirks-channels.json exists; seed official (+ active custom if any).
quirks_channels_ensure() {
  local url
  quirks_ensure_dirs
  url="$(quirks_default_url)"
  if [[ ! -f "$QUIRKS_CHANNELS_FILE" ]]; then
    if [[ "$url" != "$DEFAULT_QUIRKS_URL" ]]; then
      python3 - "$QUIRKS_CHANNELS_FILE" "$DEFAULT_QUIRKS_URL" "$url" <<'PY'
import json, sys
path, official, custom = sys.argv[1], sys.argv[2], sys.argv[3]
data = {
  "active": "custom",
  "channels": [
    {"id": "official", "name": "Official", "url": official},
    {"id": "custom", "name": "Custom", "url": custom},
  ],
}
with open(path, "w", encoding="utf-8") as f:
  json.dump(data, f, indent=2)
  f.write("\n")
PY
    else
      python3 - "$QUIRKS_CHANNELS_FILE" "$DEFAULT_QUIRKS_URL" <<'PY'
import json, sys
path, official = sys.argv[1], sys.argv[2]
data = {
  "active": "official",
  "channels": [
    {"id": "official", "name": "Official", "url": official},
  ],
}
with open(path, "w", encoding="utf-8") as f:
  json.dump(data, f, indent=2)
  f.write("\n")
PY
    fi
  fi
}

quirks_channels_json() {
  quirks_channels_ensure
  python3 - "$QUIRKS_CHANNELS_FILE" "$(quirks_env_get QUIRKS_REF)" "$(quirks_default_url)" <<'PY'
import json, sys
path, ref, url = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, encoding="utf-8") as f:
  data = json.load(f)
data["quirks_ref"] = ref or ""
data["quirks_url"] = url or ""
print(json.dumps(data, ensure_ascii=False))
PY
}

quirks_channel_add() {
  local id="$1"
  local name="$2"
  local url="$3"
  [[ -n "$id" && -n "$url" && "$id" != *'/'* ]] || {
    warn "channel-add needs <id> <name> <url>"
    return 1
  }
  quirks_channels_ensure
  python3 - "$QUIRKS_CHANNELS_FILE" "$id" "${name:-$id}" "$url" <<'PY'
import json, sys
path, cid, name, url = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
with open(path, encoding="utf-8") as f:
  data = json.load(f)
chans = data.setdefault("channels", [])
for c in chans:
  if c.get("id") == cid:
    c["name"] = name
    c["url"] = url
    break
else:
  chans.append({"id": cid, "name": name, "url": url})
with open(path, "w", encoding="utf-8") as f:
  json.dump(data, f, indent=2)
  f.write("\n")
PY
}

quirks_channel_remove() {
  local id="$1"
  quirks_channels_ensure
  python3 - "$QUIRKS_CHANNELS_FILE" "$id" <<'PY'
import json, sys
path, cid = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as f:
  data = json.load(f)
if data.get("active") == cid:
  raise SystemExit(f"cannot remove active channel {cid}")
data["channels"] = [c for c in data.get("channels", []) if c.get("id") != cid]
with open(path, "w", encoding="utf-8") as f:
  json.dump(data, f, indent=2)
  f.write("\n")
PY
}

# Sync channel cache. mode=pin uses QUIRKS_REF; mode=update advances to tip and rewrites QUIRKS_REF.
sync_quirks_channel() {
  local mode="${1:-pin}"
  local url ref tip
  quirks_ensure_dirs
  quirks_channels_ensure
  url="$(quirks_default_url)"
  ref="$(quirks_env_get QUIRKS_REF)"
  [[ -n "$url" ]] || {
    warn "QUIRKS_URL empty"
    return 1
  }
  if [[ ! -d "${QUIRKS_CHANNEL_DIR}/.git" ]]; then
    rm -rf "$QUIRKS_CHANNEL_DIR"
    log "Cloning quirks channel ${url}"
    if ! git clone -- "$url" "$QUIRKS_CHANNEL_DIR"; then
      warn "Could not clone quirks channel ${url}"
      return 1
    fi
  else
    git -C "$QUIRKS_CHANNEL_DIR" remote set-url origin "$url" 2>/dev/null || true
    git -C "$QUIRKS_CHANNEL_DIR" fetch --prune origin 2>/dev/null || {
      warn "quirks channel fetch failed"
      return 1
    }
  fi
  if [[ "$mode" == "update" || -z "$ref" ]]; then
    tip="$(git -C "$QUIRKS_CHANNEL_DIR" rev-parse origin/HEAD 2>/dev/null || true)"
    if [[ -z "$tip" ]]; then
      tip="$(git -C "$QUIRKS_CHANNEL_DIR" rev-parse origin/main 2>/dev/null \
        || git -C "$QUIRKS_CHANNEL_DIR" rev-parse origin/master 2>/dev/null || true)"
    fi
    [[ -n "$tip" ]] || tip="$(git -C "$QUIRKS_CHANNEL_DIR" rev-parse HEAD)"
    ref="$tip"
    quirks_env_set QUIRKS_URL "$url"
    quirks_env_set QUIRKS_REF "$ref"
    log "Quirks channel pin → ${ref}"
  fi
  if ! git -C "$QUIRKS_CHANNEL_DIR" checkout --detach "$ref" 2>/dev/null; then
    warn "Could not checkout quirks ref ${ref}; trying fetch+checkout"
    git -C "$QUIRKS_CHANNEL_DIR" fetch --prune origin || true
    git -C "$QUIRKS_CHANNEL_DIR" checkout --detach "$ref" || {
      warn "quirks checkout ${ref} failed"
      return 1
    }
  fi
  quirks_refresh_paths
  [[ -d "$QUIRKS_CATALOG_DIR" ]] || {
    warn "quirks channel has no catalog/ at ${ref}"
    return 1
  }
}

quirks_channel_use() {
  local id="$1"
  local url
  quirks_channels_ensure
  url="$(
    python3 - "$QUIRKS_CHANNELS_FILE" "$id" <<'PY'
import json, sys
path, cid = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as f:
  data = json.load(f)
for c in data.get("channels", []):
  if c.get("id") == cid:
    print(c.get("url") or "")
    break
else:
  raise SystemExit(f"unknown channel {cid}")
PY
  )"
  [[ -n "$url" ]] || {
    warn "unknown channel ${id}"
    return 1
  }
  python3 - "$QUIRKS_CHANNELS_FILE" "$id" <<'PY'
import json, sys
path, cid = sys.argv[1], sys.argv[2]
with open(path, encoding="utf-8") as f:
  data = json.load(f)
data["active"] = cid
with open(path, "w", encoding="utf-8") as f:
  json.dump(data, f, indent=2)
  f.write("\n")
PY
  quirks_env_set QUIRKS_URL "$url"
  quirks_env_set QUIRKS_REF ""
  sync_quirks_channel update
}

quirk_owned_root() {
  printf '%s/%s' "$QUIRKS_OWNED_DIR" "$1"
}

quirk_manifest() {
  printf '%s/manifest.txt' "$(quirk_owned_root "$1")"
}

# Record a path owned by a quirk so disable/remove can delete it cleanly.
quirk_track_path() {
  local id="$1"
  local path="$2"
  quirks_ensure_dirs
  install -d -m 0755 "$(quirk_owned_root "$id")"
  touch "$(quirk_manifest "$id")"
  grep -Fxq -- "$path" "$(quirk_manifest "$id")" 2>/dev/null || printf '%s\n' "$path" >>"$(quirk_manifest "$id")"
}

# Write drop-in config under /etc/autodarts-runner.conf.d/<id>.conf (conf.d style).
quirk_write_conf_d() {
  local id="$1"
  local content="$2"
  local path="${QUIRKS_CONF_D}/${id}.conf"
  quirks_ensure_dirs
  printf '%s\n' "$content" >"$path"
  chmod 0644 "$path"
  quirk_track_path "$id" "$path"
}

# Install a desktop/Tools/autostart entry owned by the quirk (easy removal).
# where: desktop | tools | autostart
quirk_install_desktop_entry() {
  local id="$1"
  local where="$2"
  local file_stub="$3"
  local name_en="$4"
  local name_de="$5"
  local exec_line="$6"
  local icon="$7"
  local home dest file
  [[ -n "${KIOSK_USER:-}" ]] || {
    warn "KIOSK_USER unset; cannot install quirk desktop entry"
    return 1
  }
  home="$(getent passwd "$KIOSK_USER" | cut -d: -f6)"
  case "$where" in
    desktop) dest="${home}/Desktop" ;;
    tools) dest="${home}/Tools" ;;
    autostart) dest="${home}/.config/autostart" ;;
    *)
      warn "quirk_install_desktop_entry: bad where=${where}"
      return 1
      ;;
  esac
  file="quirk-${id}-${file_stub}.desktop"
  install -d -o "$KIOSK_USER" -g "$(id -gn "$KIOSK_USER")" "$dest"
  cat >"${dest}/${file}" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=${name_en}
Name[de]=${name_de}
Exec=${exec_line}
Icon=${icon}
Terminal=false
StartupNotify=false
Categories=Utility;
X-Autodarts-Quirk=${id}
EOF
  chown "$KIOSK_USER:$(id -gn "$KIOSK_USER")" "${dest}/${file}"
  chmod 0755 "${dest}/${file}"
  quirk_track_path "$id" "${dest}/${file}"
}

quirk_install_icon_file() {
  local id="$1"
  local src="$2"
  local dest_dir="/usr/local/share/autodarts-runner/quirks-icons/${id}"
  local dest
  dest="${dest_dir}/$(basename "$src")"
  install -d "$dest_dir"
  install -m 0644 "$src" "$dest"
  quirk_track_path "$id" "$dest"
  printf '%s\n' "$dest"
}

# Remove every path tracked for this quirk, plus known conf.d / naming patterns.
quirk_purge_owned() {
  local id="$1"
  local man path
  man="$(quirk_manifest "$id")"
  if [[ -f "$man" ]]; then
    while IFS= read -r path || [[ -n "$path" ]]; do
      [[ -n "$path" ]] || continue
      rm -rf -- "$path"
    done <"$man"
  fi
  rm -f "${QUIRKS_CONF_D}/${id}.conf"
  rm -f "/etc/sudoers.d/autodarts-quirk-${id}"
  if [[ -n "${KIOSK_USER:-}" ]]; then
    local home
    home="$(getent passwd "$KIOSK_USER" | cut -d: -f6 || true)"
    if [[ -n "$home" ]]; then
      rm -f "${home}/Desktop/quirk-${id}-"*.desktop \
        "${home}/Tools/quirk-${id}-"*.desktop \
        "${home}/.config/autostart/quirk-${id}-"*.desktop \
        "${home}/.config/autostart/quirk-${id}.desktop"
    fi
  fi
  rm -rf "/usr/local/share/autodarts-runner/quirks-icons/${id}"
  rm -rf "$(quirk_owned_root "$id")"
}

quirk_catalog_file() {
  local id="$1"
  local generated
  quirks_refresh_paths
  if [[ -f "${QUIRKS_LOCAL_CATALOG}/${id}.env" ]]; then
    printf '%s/%s.env' "$QUIRKS_LOCAL_CATALOG" "$id"
    return 0
  fi
  if [[ -f "${QUIRKS_CATALOG_DIR}/${id}.env" ]]; then
    printf '%s/%s.env' "$QUIRKS_CATALOG_DIR" "$id"
    return 0
  fi
  # Materialize a temp .env from catalog.json when legacy catalog/ is absent.
  if [[ -n "${QUIRKS_CATALOG_JSON:-}" && -f "$QUIRKS_CATALOG_JSON" ]]; then
    quirks_ensure_dirs
    generated="${QUIRKS_LOCAL_CATALOG}/.from-json-${id}.env"
    python3 - "$QUIRKS_CATALOG_JSON" "$id" "$generated" <<'PY'
import json, sys
src, qid, dest = sys.argv[1], sys.argv[2], sys.argv[3]
data = json.load(open(src, encoding="utf-8"))
entry = next((q for q in data.get("quirks") or [] if q.get("id") == qid), None)
if not entry:
    raise SystemExit(1)

def q(s):
    return "'" + str(s).replace("'", "'\"'\"'") + "'"

arches = entry.get("arches") or ["amd64", "arm64"]
if isinstance(arches, str):
    arches = arches.replace(",", " ").split()
arches_s = " ".join(str(a) for a in arches if a) or "amd64 arm64"
lines = [
    f"ID={entry.get('id')}",
    f"SOURCE={entry.get('source') or 'package'}",
    f"VERSION={entry.get('version') or '0.0.0'}",
    f"NAME_EN={q(entry.get('name_en') or qid)}",
    f"NAME_DE={q(entry.get('name_de') or entry.get('name_en') or qid)}",
    f"SUMMARY_EN={q(entry.get('summary_en') or '')}",
    f"SUMMARY_DE={q(entry.get('summary_de') or '')}",
    f"REBOOT_REQUIRED={1 if entry.get('reboot_required') else 0}",
    f"ETA_MINUTES={int(entry.get('eta_minutes') or 5)}",
    f"ARCHES={q(arches_s)}",
    "",
]
open(dest, "w", encoding="utf-8").write("\n".join(lines))
PY
    printf '%s' "$generated"
    return 0
  fi
  printf '%s/%s.env' "$QUIRKS_CATALOG_DIR" "$id"
}

quirk_state_file() {
  local id="$1"
  printf '%s/%s.env' "$QUIRKS_STATE_DIR" "$id"
}

list_catalog_ids() {
  local f id arches
  local -A seen=()
  local filter_arch=1
  # QUIRKS_LIST_ALL=1 emits every catalog id (ignore host arch).
  [[ "${QUIRKS_LIST_ALL:-0}" == 1 ]] && filter_arch=0
  quirks_ensure_dirs
  if [[ ! -d "${QUIRKS_CHANNEL_DIR}/packages" ]]; then
    sync_quirks_channel update >/dev/null 2>&1 || sync_quirks_channel pin >/dev/null 2>&1 || true
  fi
  quirks_refresh_paths
  if [[ -n "${QUIRKS_CATALOG_JSON:-}" && -f "$QUIRKS_CATALOG_JSON" ]]; then
    python3 - "$QUIRKS_CATALOG_JSON" "$(quirk_host_arch)" "$filter_arch" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
host, filt = sys.argv[2], sys.argv[3] == "1"
for q in data.get("quirks") or []:
    qid = q.get("id") or ""
    if not qid:
        continue
    arches = q.get("arches") or ["amd64", "arm64"]
    if isinstance(arches, str):
        arches = arches.replace(",", " ").split()
    if filt and arches and host not in arches:
        continue
    print(qid)
PY
  fi
  shopt -s nullglob
  for f in "${QUIRKS_CATALOG_DIR}"/*.env "${QUIRKS_LOCAL_CATALOG}"/*.env; do
    [[ -f "$f" ]] || continue
    id="$(basename "$f" .env)"
    [[ -n "${seen[$id]:-}" ]] && continue
    seen[$id]=1
    # Skip if already emitted from catalog.json
    if [[ -n "${QUIRKS_CATALOG_JSON:-}" && -f "$QUIRKS_CATALOG_JSON" ]]; then
      continue
    fi
    if [[ "$filter_arch" == 1 ]]; then
      arches="$(grep -E '^ARCHES=' "$f" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
      quirk_arch_supported "${arches:-amd64 arm64}" || continue
    fi
    printf '%s\n' "$id"
  done
  # Always include local/imported catalog overlays
  for f in "${QUIRKS_LOCAL_CATALOG}"/*.env; do
    [[ -f "$f" ]] || continue
    id="$(basename "$f" .env)"
    [[ -n "${seen[$id]:-}" ]] && continue
    seen[$id]=1
    if [[ "$filter_arch" == 1 ]]; then
      arches="$(grep -E '^ARCHES=' "$f" 2>/dev/null | tail -n 1 | cut -d= -f2- || true)"
      quirk_arch_supported "${arches:-amd64 arm64}" || continue
    fi
    printf '%s\n' "$id"
  done
  shopt -u nullglob
}

quirk_pkg_root() {
  local id="$1"
  local source="${2:-package}"
  quirks_refresh_paths
  case "$source" in
    package | builtin) printf '%s/%s' "$QUIRKS_PACKAGES_DIR" "$id" ;;
    imported) printf '%s/%s' "$QUIRKS_IMPORTED_DIR" "$id" ;;
    *) printf '%s/%s' "$QUIRKS_PKG_DIR" "$id" ;;
  esac
}

get_advanced_mode() {
  ADVANCED_MODE=0
  if [[ -f "$ADVANCED_MODE_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$ADVANCED_MODE_FILE"
  fi
  printf '%s' "${ADVANCED_MODE:-0}"
}

set_advanced_mode() {
  local on="${1:-0}"
  quirks_ensure_dirs
  cat >"$ADVANCED_MODE_FILE" <<EOF
ADVANCED_MODE=${on}
EOF
  # Turning advanced off also clears quirk developer follow-latest mode.
  if [[ "$on" != 1 ]]; then
    set_quirk_dev_mode 0
  fi
}

get_quirk_dev_mode() {
  QUIRK_DEV_MODE=0
  if [[ -f "$QUIRKS_DEV_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$QUIRKS_DEV_FILE"
  fi
  printf '%s' "${QUIRK_DEV_MODE:-0}"
}

set_quirk_dev_mode() {
  local on="${1:-0}"
  quirks_ensure_dirs
  cat >"$QUIRKS_DEV_FILE" <<EOF
QUIRK_DEV_MODE=${on}
EOF
}

quirk_follow_latest() {
  local id="$1"
  local f follow=0
  f="$(quirk_state_file "$id")"
  if [[ -f "$f" ]]; then
    follow="$(grep -E '^FOLLOW_LATEST=' "$f" | tail -n 1 | cut -d= -f2- || true)"
  fi
  printf '%s' "${follow:-0}"
}

set_quirk_follow_latest() {
  local id="$1"
  local follow="${2:-0}"
  local f version=0.0.0 source=builtin commit="" enabled=0
  f="$(quirk_state_file "$id")"
  if [[ -f "$f" ]]; then
    # shellcheck disable=SC1090
    source "$f"
    version="${VERSION:-0.0.0}"
    source="${SOURCE:-builtin}"
    commit="${GIT_COMMIT:-}"
    enabled="${ENABLED:-0}"
  else
    [[ -f "$(quirk_catalog_file "$id")" ]] || {
      warn "Unknown quirk: ${id}"
      return 1
    }
    # shellcheck disable=SC1090
    source "$(quirk_catalog_file "$id")"
    version="${VERSION:-0.0.0}"
    source="${SOURCE:-builtin}"
    commit="${GIT_COMMIT:-}"
    enabled=0
  fi
  write_quirk_state "$id" "$version" "$source" "$commit" "$enabled" "$follow"
}

write_quirk_state() {
  local id="$1"
  local version="$2"
  local source="$3"
  local commit="${4:-}"
  local enabled="${5:-1}"
  local follow="${6:-}"
  if [[ -z "$follow" ]]; then
    follow="$(quirk_follow_latest "$id")"
  fi
  quirks_ensure_dirs
  cat >"$(quirk_state_file "$id")" <<EOF
ID=${id}
VERSION=${version}
SOURCE=${source}
GIT_COMMIT=${commit}
ENABLED=${enabled}
FOLLOW_LATEST=${follow:-0}
UPDATED_AT=$(date -Is)
EOF
}

quirk_should_follow_latest() {
  local id="$1"
  local source="${2:-}"
  [[ "$(get_quirk_dev_mode)" == 1 ]] || return 1
  [[ "$(quirk_follow_latest "$id")" == 1 ]] || return 1
  [[ "$source" != "builtin" && "$source" != "package" ]] || return 1
  return 0
}

quirk_fetch_remote() {
  local id="$1"
  local url="$2"
  local commit="$3"
  local follow="$4"
  local expect_ver="${5:-}"
  local pkg got ver_file
  pkg="$(quirk_pkg_root "$id" remote)"
  rm -rf "$pkg"
  install -d "$(dirname "$pkg")"
  if [[ "$follow" == 1 ]]; then
    if ! git clone --depth 1 -- "$url" "$pkg"; then
      warn "Could not clone quirk ${id} from ${url}"
      return 1
    fi
    got="$(git -C "$pkg" rev-parse HEAD)"
    ver_file="$(tr -d '[:space:]' <"${pkg}/VERSION" 2>/dev/null || true)"
    printf '%s %s' "$got" "${ver_file:-$expect_ver}"
    return 0
  fi
  if ! git clone -- "$url" "$pkg"; then
    warn "Could not clone quirk ${id} from ${url}"
    return 1
  fi
  if ! git -C "$pkg" checkout --detach "$commit"; then
    warn "Quirk ${id}: pinned commit ${commit} not found"
    rm -rf "$pkg"
    return 1
  fi
  got="$(git -C "$pkg" rev-parse HEAD)"
  [[ "$got" == "$commit" ]] || {
    warn "Quirk ${id}: got ${got}, expected ${commit}"
    rm -rf "$pkg"
    return 1
  }
  ver_file="$(tr -d '[:space:]' <"${pkg}/VERSION" 2>/dev/null || true)"
  if [[ -n "$expect_ver" && -n "$ver_file" && "$ver_file" != "$expect_ver" ]]; then
    warn "Quirk ${id}: VERSION file is ${ver_file}, catalog expects ${expect_ver}"
    rm -rf "$pkg"
    return 1
  fi
  printf '%s %s' "$got" "${ver_file:-$expect_ver}"
}

enable_quirk() {
  local id="$1"
  local cat version source url commit pkg follow=0 fetch_out got ver_file arches
  quirks_refresh_paths
  cat="$(quirk_catalog_file "$id")"
  [[ -f "$cat" ]] || {
    warn "Unknown quirk: ${id}"
    return 1
  }
  # shellcheck disable=SC1090
  source "$cat"
  arches="$(quirk_catalog_arches "$id")"
  if ! quirk_arch_supported "$arches"; then
    warn "Quirk ${id} is not supported on $(quirk_host_arch) (ARCHES=${arches})"
    return 1
  fi
  source="${SOURCE:-package}"
  [[ "$source" == "builtin" ]] && source="package"
  version="${VERSION:-0.0.0}"
  url="${SOURCE_URL:-}"
  commit="${GIT_COMMIT:-}"
  follow=0
  if quirk_should_follow_latest "$id" "$source"; then
    follow=1
  fi

  quirks_ensure_dirs
  # Channel packages need a synced cache (imported/local catalog can skip).
  if [[ "$source" == "package" ]]; then
    sync_quirks_channel pin || warn "quirks channel sync failed (using existing cache if any)"
  fi
  case "$source" in
    package | builtin)
      pkg="$(quirk_pkg_root "$id" package)"
      ;;
    imported)
      pkg="$(quirk_pkg_root "$id" imported)"
      ;;
    *)
      pkg="$(quirk_pkg_root "$id" remote)"
      ;;
  esac

  if [[ "$source" == "package" || "$source" == "builtin" || "$source" == "imported" ]]; then
    [[ -f "${pkg}/install.sh" ]] || {
      warn "Quirk ${id} has no install.sh at ${pkg}"
      return 1
    }
    version="$(tr -d '[:space:]' <"${pkg}/VERSION" 2>/dev/null || true)"
    version="${version:-${VERSION:-0.0.0}}"
  else
    [[ -n "$url" ]] || {
      warn "Catalog entry ${id} missing SOURCE_URL (use SOURCE=package or import)"
      return 1
    }
    if [[ "$follow" != 1 && -z "$commit" ]]; then
      warn "Catalog entry ${id} missing GIT_COMMIT"
      return 1
    fi
    fetch_out="$(quirk_fetch_remote "$id" "$url" "$commit" "$follow" "$version")" || return 1
    read -r got ver_file <<<"$fetch_out"
    commit="$got"
    version="${ver_file:-$version}"
    pkg="$(quirk_pkg_root "$id" remote)"
  fi

  if [[ "$follow" == 1 ]]; then
    log "Installing quirk ${id} (${version}, follow-latest)"
  else
    log "Installing quirk ${id} (${version})"
  fi
  # Fresh ownership set for this install; uninstall/re-enable replaces drop-ins.
  quirk_purge_owned "$id"
  INSTALL_ROOT="${INSTALL_ROOT:-$ROOT}" \
    KIOSK_USER="${KIOSK_USER:-}" \
    ROOT="${INSTALL_ROOT:-$ROOT}" \
    QUIRK_ID="$id" \
    bash "${pkg}/install.sh"
  write_quirk_state "$id" "$version" "$source" "$commit" 1 "$(quirk_follow_latest "$id")"
}

disable_quirk() {
  local id="$1"
  local cat pkg source version commit
  quirks_refresh_paths
  cat="$(quirk_catalog_file "$id")"
  source=builtin
  version=0.0.0
  commit=""
  if [[ -f "$(quirk_state_file "$id")" ]]; then
    # shellcheck disable=SC1090
    source "$(quirk_state_file "$id")"
    source="${SOURCE:-builtin}"
    version="${VERSION:-0.0.0}"
    commit="${GIT_COMMIT:-}"
  fi
  pkg="$(quirk_pkg_root "$id" "$source")"
  if [[ -f "${pkg}/uninstall.sh" ]]; then
    log "Running uninstall for quirk ${id}"
    INSTALL_ROOT="${INSTALL_ROOT:-$ROOT}" \
      KIOSK_USER="${KIOSK_USER:-}" \
      ROOT="${INSTALL_ROOT:-$ROOT}" \
      QUIRK_ID="$id" \
      bash "${pkg}/uninstall.sh" || warn "uninstall.sh for ${id} reported errors"
  fi
  quirk_purge_owned "$id"
  write_quirk_state "$id" "$version" "$source" "$commit" 0 "$(quirk_follow_latest "$id")"
  log "Quirk ${id} disabled"
}

remove_quirk() {
  local id="$1"
  disable_quirk "$id" || true
  if [[ -f "${QUIRKS_LOCAL_CATALOG}/${id}.env" ]]; then
    rm -f "${QUIRKS_LOCAL_CATALOG}/${id}.env"
  fi
  rm -rf "${QUIRKS_IMPORTED_DIR:?}/${id}" "${QUIRKS_PKG_DIR:?}/${id}"
  rm -f "$(quirk_state_file "$id")"
  log "Quirk ${id} removed from this machine"
}

# Import a quirk for developer testing (zip path or git URL). Requires advanced mode.
# Optional third arg: git branch (default repo HEAD / default branch).
import_quirk() {
  local kind="$1"
  local src="$2"
  local branch="${3:-}"
  local staging id ver name_en name_de commit="" clone_args=()
  [[ "$(get_advanced_mode)" == 1 ]] || {
    warn "Advanced mode required to import quirks"
    return 1
  }
  [[ -n "$src" ]] || {
    warn "import needs a zip path or git URL"
    return 1
  }
  quirks_ensure_dirs
  staging="$(mktemp -d)"
  if [[ "$kind" == "zip" ]]; then
    [[ -f "$src" ]] || {
      warn "zip not found: ${src}"
      rm -rf "$staging"
      return 1
    }
    if ! unzip -q -d "$staging" "$src"; then
      warn "unzip failed"
      rm -rf "$staging"
      return 1
    fi
    # Prefer a single top-level directory.
    if [[ "$(find "$staging" -mindepth 1 -maxdepth 1 -type d | wc -l)" -eq 1 && ! -f "${staging}/install.sh" ]]; then
      staging="$(find "$staging" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
    fi
  elif [[ "$kind" == "git" ]]; then
    clone_args=(clone --depth 1)
    if [[ -n "$branch" ]]; then
      clone_args+=(--branch "$branch")
    fi
    if ! git "${clone_args[@]}" -- "$src" "${staging}/tree"; then
      warn "git clone failed"
      rm -rf "$staging"
      return 1
    fi
    staging="${staging}/tree"
    commit="$(git -C "$staging" rev-parse HEAD 2>/dev/null || true)"
    if [[ -z "$branch" ]]; then
      branch="$(git -C "$staging" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
      [[ "$branch" == "HEAD" ]] && branch=""
    fi
  else
    warn "import kind must be zip or git"
    rm -rf "$staging"
    return 1
  fi
  [[ -f "${staging}/install.sh" && -f "${staging}/quirk.env" ]] || {
    warn "imported tree needs install.sh and quirk.env"
    rm -rf "$staging"
    return 1
  }
  # shellcheck disable=SC1090
  source "${staging}/quirk.env"
  id="${ID:-}"
  [[ -n "$id" && "$id" != *'/'* ]] || {
    warn "quirk.env missing valid ID"
    rm -rf "$staging"
    return 1
  }
  ver="$(tr -d '[:space:]' <"${staging}/VERSION" 2>/dev/null || true)"
  ver="${ver:-${VERSION:-0.0.0}}"
  name_en="${NAME_EN:-$id}"
  name_de="${NAME_DE:-$name_en}"
  rm -rf "${QUIRKS_IMPORTED_DIR:?}/${id}"
  mkdir -p "${QUIRKS_IMPORTED_DIR}"
  cp -a "$staging" "${QUIRKS_IMPORTED_DIR}/${id}"
  chmod 0755 "${QUIRKS_IMPORTED_DIR}/${id}/install.sh" "${QUIRKS_IMPORTED_DIR}/${id}/uninstall.sh" 2>/dev/null || true
  {
    printf 'ID=%s\n' "$id"
    printf 'SOURCE=imported\n'
    printf 'VERSION=%s\n' "$ver"
    printf 'NAME_EN=%q\n' "$name_en"
    printf 'NAME_DE=%q\n' "$name_de"
    printf 'SUMMARY_EN=%q\n' 'Imported developer quirk'
    printf 'SUMMARY_DE=%q\n' 'Importiertes Entwickler-Quirk'
    printf 'REBOOT_REQUIRED=0\n'
    printf 'ETA_MINUTES=5\n'
    if [[ "$kind" == "git" ]]; then
      printf 'SOURCE_URL=%q\n' "$src"
      printf 'GIT_BRANCH=%q\n' "$branch"
      printf 'GIT_COMMIT=%q\n' "$commit"
    fi
  } >"${QUIRKS_LOCAL_CATALOG}/${id}.env"
  write_quirk_state "$id" "$ver" "imported" "$commit" 0 0
  log "Imported quirk ${id} (${ver}${branch:+, branch ${branch}}). Enable it from Settings when ready."
  printf '%s\n' "$id"
}

# Change git branch for an imported quirk and refresh the package tree.
set_imported_branch() {
  local id="$1"
  local branch="$2"
  local cat url staging ver commit name_en name_de
  [[ "$(get_advanced_mode)" == 1 ]] || {
    warn "Advanced mode required"
    return 1
  }
  [[ -n "$id" && -n "$branch" ]] || {
    warn "Usage: set-branch <id> <branch>"
    return 1
  }
  cat="$(quirk_catalog_file "$id")"
  [[ -f "$cat" ]] || {
    warn "Unknown quirk: ${id}"
    return 1
  }
  # shellcheck disable=SC1090
  source "$cat"
  [[ "${SOURCE:-}" == "imported" ]] || {
    warn "Only imported quirks support set-branch"
    return 1
  }
  url="${SOURCE_URL:-}"
  [[ -n "$url" ]] || {
    warn "Imported quirk ${id} has no SOURCE_URL (zip import?)"
    return 1
  }
  quirks_ensure_dirs
  staging="$(mktemp -d)"
  if ! git clone --depth 1 --branch "$branch" -- "$url" "${staging}/tree"; then
    warn "git clone of ${branch} failed"
    rm -rf "$staging"
    return 1
  fi
  staging="${staging}/tree"
  [[ -f "${staging}/install.sh" && -f "${staging}/quirk.env" ]] || {
    warn "branch tree missing install.sh/quirk.env"
    rm -rf "$staging"
    return 1
  }
  ver="$(tr -d '[:space:]' <"${staging}/VERSION" 2>/dev/null || true)"
  ver="${ver:-${VERSION:-0.0.0}}"
  commit="$(git -C "$staging" rev-parse HEAD 2>/dev/null || true)"
  name_en="${NAME_EN:-$id}"
  name_de="${NAME_DE:-$name_en}"
  rm -rf "${QUIRKS_IMPORTED_DIR:?}/${id}"
  cp -a "$staging" "${QUIRKS_IMPORTED_DIR}/${id}"
  chmod 0755 "${QUIRKS_IMPORTED_DIR}/${id}/install.sh" "${QUIRKS_IMPORTED_DIR}/${id}/uninstall.sh" 2>/dev/null || true
  {
    printf 'ID=%s\n' "$id"
    printf 'SOURCE=imported\n'
    printf 'VERSION=%s\n' "$ver"
    printf 'NAME_EN=%q\n' "$name_en"
    printf 'NAME_DE=%q\n' "$name_de"
    printf 'SUMMARY_EN=%q\n' 'Imported developer quirk'
    printf 'SUMMARY_DE=%q\n' 'Importiertes Entwickler-Quirk'
    printf 'REBOOT_REQUIRED=0\n'
    printf 'ETA_MINUTES=5\n'
    printf 'SOURCE_URL=%q\n' "$url"
    printf 'GIT_BRANCH=%q\n' "$branch"
    printf 'GIT_COMMIT=%q\n' "$commit"
  } >"${QUIRKS_LOCAL_CATALOG}/${id}.env"
  local enabled=0
  if [[ -f "$(quirk_state_file "$id")" ]]; then
    # shellcheck disable=SC1090
    source "$(quirk_state_file "$id")"
    enabled="${ENABLED:-0}"
  fi
  write_quirk_state "$id" "$ver" "imported" "$commit" "$enabled" "$(quirk_follow_latest "$id")"
  if [[ "$enabled" == 1 ]]; then
    enable_quirk "$id" || warn "Re-enable after branch change failed"
  fi
  log "Quirk ${id} now on branch ${branch} (${ver})"
}

apply_enabled_quirks() {
  local f id
  quirks_ensure_dirs
  shopt -s nullglob
  for f in "${QUIRKS_STATE_DIR}"/*.env; do
    ID=""
    ENABLED=""
    # shellcheck disable=SC1090
    source "$f"
    id="${ID:-}"
    [[ -n "$id" ]] || continue
    [[ "${ENABLED:-0}" == 1 ]] || continue
    enable_quirk "$id" || warn "Failed to apply quirk ${id}"
  done
  shopt -u nullglob
}

update_enabled_quirks() {
  local f id state_version state_source state_commit cat_version want_commit want_ver
  quirks_ensure_dirs
  shopt -s nullglob
  for f in "${QUIRKS_STATE_DIR}"/*.env; do
    ID=""
    VERSION=""
    SOURCE=""
    GIT_COMMIT=""
    ENABLED=""
    # Cleared before source; FOLLOW_LATEST may be set by the state file.
    # shellcheck disable=SC2034
    FOLLOW_LATEST=""
    # shellcheck disable=SC1090
    source "$f"
    id="${ID:-}"
    [[ -n "$id" && "${ENABLED:-0}" == 1 ]] || continue
    state_version="${VERSION:-0.0.0}"
    state_source="${SOURCE:-builtin}"
    state_commit="${GIT_COMMIT:-}"

    [[ "$state_source" == "builtin" ]] && state_source="package"
    if [[ "$state_source" == "package" || "$state_source" == "imported" ]]; then
      if [[ "$state_source" == "package" ]]; then
        sync_quirks_channel pin || true
      fi
      cat_version="$(tr -d '[:space:]' <"$(quirk_pkg_root "$id" "$state_source")/VERSION" 2>/dev/null || true)"
      cat_version="${cat_version:-$state_version}"
      if [[ "$cat_version" != "$state_version" ]]; then
        log "Updating quirk ${id}: ${state_version} -> ${cat_version}"
        enable_quirk "$id" || warn "Quirk update failed: ${id}"
      fi
      continue
    fi

    if quirk_should_follow_latest "$id" "$state_source"; then
      log "Updating remote quirk ${id} (developer follow-latest)"
      enable_quirk "$id" || warn "Quirk update failed: ${id}"
      continue
    fi

    if [[ -f "$(quirk_catalog_file "$id")" ]]; then
      ID=""
      VERSION=""
      SOURCE=""
      GIT_COMMIT=""
      SOURCE_URL=""
      # shellcheck disable=SC1090
      source "$(quirk_catalog_file "$id")"
      want_commit="${GIT_COMMIT:-}"
      want_ver="${VERSION:-}"
      if [[ -n "$want_commit" && "$want_commit" != "$state_commit" ]] \
        || [[ -n "$want_ver" && "$want_ver" != "$state_version" ]]; then
        log "Updating remote quirk ${id} to catalog pin"
        enable_quirk "$id" || warn "Quirk update failed: ${id}"
      fi
    fi
  done
  shopt -u nullglob
}

enable_setup_quirks() {
  if [[ "${AX900:-0}" == 1 ]]; then
    enable_quirk ax900 || warn "AX900 quirk failed"
  fi
  if [[ "${MT7601U:-0}" == 1 ]]; then
    enable_quirk mt7601u || warn "MT7601U quirk failed"
  fi
  if [[ "${UVC:-0}" == 1 ]]; then
    enable_quirk uvc || warn "UVC quirk failed"
  fi
  if [[ "${DARTS_HUB:-0}" == 1 ]]; then
    enable_quirk darts-hub || warn "Darts-Hub quirk failed"
  fi
}

# Older installs kept UVC/DARTS_HUB only as env flags. Promote them into quirk state
# once so Settings can manage enable/disable/remove like other quirks.
# Only runs when no state file exists yet — never re-enables after an intentional disable.
migrate_legacy_flags_to_quirks() {
  local env_file="${ENV_FILE:-/etc/autodarts-runner.env}"
  local uvc=0 hub=0
  if [[ -f "$env_file" ]]; then
    # shellcheck disable=SC1090
    source "$env_file"
    uvc="${UVC:-0}"
    hub="${DARTS_HUB:-0}"
  fi
  if [[ "$uvc" == 1 && ! -f "$(quirk_state_file uvc)" ]]; then
    log "Migrating legacy UVC=1 into uvc quirk"
    enable_quirk uvc || warn "Legacy UVC quirk migration failed"
  fi
  if [[ "$hub" == 1 && ! -f "$(quirk_state_file darts-hub)" ]]; then
    log "Migrating legacy DARTS_HUB=1 into darts-hub quirk"
    enable_quirk darts-hub || warn "Legacy Darts-Hub quirk migration failed"
  fi
}
