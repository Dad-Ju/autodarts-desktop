#!/bin/bash
# Minor one-shot (1.1.0): move public remotes to dartflight-labs and externalize quirks.
# - REPO_URL: Dad-Ju/autodarts-desktop (and interim autodarts-kiosk) → dartflight-labs/ad-kiosk
# - Seed QUIRKS_URL / QUIRKS_REF, clone quirks channel, map SOURCE=builtin → package
# Custom forks are left alone. Idempotent.
set -euo pipefail

NEW_REPO_URL="https://github.com/dartflight-labs/ad-kiosk.git"
NEW_QUIRKS_URL="https://github.com/dartflight-labs/kiosk-quirks.git"
ENV_FILE="${ENV_FILE:-/etc/autodarts-runner.env}"
INSTALL_ROOT="${INSTALL_ROOT:-/opt/autodarts-runner}"
STATE_DIR="${STATE_DIR:-/var/lib/autodarts-runner/quirks-state}"

is_legacy_kiosk_repo_url() {
  local u="${1:-}"
  u="${u%.git}"
  u="${u%/}"
  case "$u" in
    https://github.com/Dad-Ju/autodarts-desktop | http://github.com/Dad-Ju/autodarts-desktop | \
      https://www.github.com/Dad-Ju/autodarts-desktop | git@github.com:Dad-Ju/autodarts-desktop | \
      ssh://git@github.com/Dad-Ju/autodarts-desktop | \
      https://github.com/Dad-Ju/autodarts-kiosk | http://github.com/Dad-Ju/autodarts-kiosk | \
      https://www.github.com/Dad-Ju/autodarts-kiosk | git@github.com:Dad-Ju/autodarts-kiosk | \
      ssh://git@github.com/Dad-Ju/autodarts-kiosk)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

env_get() {
  local key="$1"
  local line=""
  if [[ -f "$ENV_FILE" ]]; then
    line="$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 || true)"
    line="${line#"${key}"=}"
    line="${line#\'}"
    line="${line%\'}"
    line="${line#\"}"
    line="${line%\"}"
  fi
  printf '%s' "$line"
}

env_set() {
  local key="$1"
  local value="$2"
  local tmp
  touch "$ENV_FILE"
  tmp="$(mktemp)"
  if grep -qE "^${key}=" "$ENV_FILE"; then
    sed -E "s|^${key}=.*|${key}=$(printf '%q' "$value")|" "$ENV_FILE" >"$tmp"
  else
    cat "$ENV_FILE" >"$tmp"
    printf '%s=%q\n' "$key" "$value" >>"$tmp"
  fi
  install -m 0644 "$tmp" "$ENV_FILE"
  rm -f "$tmp"
}

current="${REPO_URL:-}"
if [[ -z "$current" ]]; then
  current="$(env_get REPO_URL)"
fi

if is_legacy_kiosk_repo_url "$current"; then
  echo "001: REPO_URL ${current} → ${NEW_REPO_URL}"
  env_set REPO_URL "$NEW_REPO_URL"
  REPO_URL="$NEW_REPO_URL"
  export REPO_URL
else
  echo "001: REPO_URL unchanged (${current:-empty})"
fi

if [[ -d "${INSTALL_ROOT}/.git" ]]; then
  origin="$(git -C "$INSTALL_ROOT" remote get-url origin 2>/dev/null || true)"
  if is_legacy_kiosk_repo_url "$origin"; then
    echo "001: git origin ${origin} → ${NEW_REPO_URL}"
    git -C "$INSTALL_ROOT" remote set-url origin "$NEW_REPO_URL"
  fi
fi

# Quirks channel
qurl="$(env_get QUIRKS_URL)"
if [[ -z "$qurl" ]]; then
  echo "001: set QUIRKS_URL=${NEW_QUIRKS_URL}"
  env_set QUIRKS_URL "$NEW_QUIRKS_URL"
  qurl="$NEW_QUIRKS_URL"
fi
export QUIRKS_URL="$qurl"
export ENV_FILE INSTALL_ROOT

if [[ -f "${INSTALL_ROOT}/modules/common.sh" && -f "${INSTALL_ROOT}/modules/quirks.sh" ]]; then
  # shellcheck source=/dev/null
  source "${INSTALL_ROOT}/modules/common.sh"
  # shellcheck source=/dev/null
  source "${INSTALL_ROOT}/modules/quirks.sh"
  if declare -F sync_quirks_channel >/dev/null 2>&1; then
    echo "001: sync quirks channel"
    sync_quirks_channel update || echo "001: warn: quirks channel sync failed" >&2
    quirks_channels_ensure || true
  fi
fi

# Map enabled state SOURCE=builtin → package
if [[ -d "$STATE_DIR" ]]; then
  shopt -s nullglob
  for f in "${STATE_DIR}"/*.env; do
    [[ -f "$f" ]] || continue
    if grep -qE '^SOURCE=builtin$' "$f"; then
      echo "001: $(basename "$f" .env) SOURCE=builtin → package"
      tmp="$(mktemp)"
      sed -E 's/^SOURCE=builtin$/SOURCE=package/' "$f" >"$tmp"
      install -m 0644 "$tmp" "$f"
      rm -f "$tmp"
    fi
  done
  shopt -u nullglob
fi

exit 0
