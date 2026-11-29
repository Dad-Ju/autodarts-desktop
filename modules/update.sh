#!/bin/bash
# Copy this tree into place and refresh it from Git on boot.

sync_tree() {
  mkdir -p "$(dirname "$INSTALL_ROOT")"
  if [[ -n "$REPO_URL" && ! -d "${INSTALL_ROOT}/.git" ]]; then
    local staging
    staging="$(mktemp -d)"
    if git clone -- "$REPO_URL" "${staging}/tree"; then
      rm -rf "$INSTALL_ROOT"
      mv "${staging}/tree" "$INSTALL_ROOT"
      rm -rf "$staging"
    else
      rm -rf "$staging"
      warn "Could not clone ${REPO_URL}. Keeping a local copy."
      copy_local_tree
    fi
  else
    copy_local_tree
    if [[ -n "$REPO_URL" && -d "${INSTALL_ROOT}/.git" ]]; then
      if git -C "$INSTALL_ROOT" remote get-url origin >/dev/null 2>&1; then
        git -C "$INSTALL_ROOT" remote set-url origin "$REPO_URL"
      else
        git -C "$INSTALL_ROOT" remote add origin "$REPO_URL"
      fi
    fi
  fi
  chown -R root:root "$INSTALL_ROOT"
  chmod 0755 "${INSTALL_ROOT}/setup.sh" "${INSTALL_ROOT}/bin/"*
  chmod 0755 "$INSTALL_ROOT" "${INSTALL_ROOT}/bin" "${INSTALL_ROOT}/modules" "${INSTALL_ROOT}/share"
  chmod -R a+rX "$INSTALL_ROOT"
  find "$INSTALL_ROOT" -type f \( -name '*.sh' -o -path '*/bin/*' -o -name 'xinitrc' -o -name 'openbox-autostart' \) -exec sed -i 's/\r$//' {} +
  ln -sfn "${INSTALL_ROOT}/setup.sh" /usr/local/sbin/autodarts-runner
  local cmd
  for cmd in "${INSTALL_ROOT}/bin/"*; do
    [[ -f "$cmd" ]] || continue
    ln -sfn "$cmd" "/usr/local/bin/$(basename "$cmd")"
  done
}

copy_local_tree() {
  if [[ "$ROOT" == "$INSTALL_ROOT" ]]; then
    return 0
  fi
  mkdir -p "$INSTALL_ROOT"
  rm -rf "${INSTALL_ROOT}/modules" "${INSTALL_ROOT}/bin" "${INSTALL_ROOT}/share"
  cp -a "${ROOT}/setup.sh" "${ROOT}/README.md" "${ROOT}/modules" "${ROOT}/bin" "${ROOT}/share" "$INSTALL_ROOT/"
  if [[ -f "${ROOT}/.gitattributes" ]]; then
    cp -a "${ROOT}/.gitattributes" "${INSTALL_ROOT}/.gitattributes"
  fi
}

install_boot_service() {
  cat >/etc/systemd/system/autodarts-runner.service <<EOF
[Unit]
Description=Update Autodarts runner and the board
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=${INSTALL_ROOT}/setup.sh boot
TimeoutStartSec=300

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable autodarts-runner.service
}

git_head() {
  if [[ -d "${INSTALL_ROOT}/.git" ]]; then
    git -C "$INSTALL_ROOT" rev-parse HEAD 2>/dev/null || printf 'none'
  else
    printf 'none'
  fi
}

pull_repo() {
  [[ -n "${REPO_URL:-}" ]] || return 1
  [[ -d "${INSTALL_ROOT}/.git" ]] || return 1
  if git -C "$INSTALL_ROOT" remote get-url origin >/dev/null 2>&1; then
    git -C "$INSTALL_ROOT" remote set-url origin "$REPO_URL"
  else
    git -C "$INSTALL_ROOT" remote add origin "$REPO_URL"
  fi
  git -C "$INSTALL_ROOT" fetch --prune origin || return 1
  local branch
  branch="$(git -C "$INSTALL_ROOT" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's@^origin/@@' || true)"
  if [[ -z "$branch" ]]; then
    if git -C "$INSTALL_ROOT" show-ref --verify --quiet refs/remotes/origin/main; then
      branch="main"
    elif git -C "$INSTALL_ROOT" show-ref --verify --quiet refs/remotes/origin/master; then
      branch="master"
    else
      warn "No main or master branch on ${REPO_URL}"
      return 1
    fi
  fi
  git -C "$INSTALL_ROOT" checkout "$branch" || return 1
  git -C "$INSTALL_ROOT" pull --ff-only origin "$branch" || return 1
}

boot_main() {
  if [[ ! -f "$ENV_FILE" ]]; then
    die "Missing ${ENV_FILE}. Run setup before boot."
  fi
  resolve_kiosk_user
  local before after
  before="$(git_head)"
  if [[ "${RUNNER_UPDATED:-0}" != 1 ]]; then
    if pull_repo; then
      after="$(git_head)"
      if [[ "$before" != "$after" ]]; then
        log "Repo updated (${before} -> ${after}); running the new boot once"
        export RUNNER_UPDATED=1
        exec "${INSTALL_ROOT}/setup.sh" boot
      fi
    else
      log "No repo update. Continuing with the installed copy."
    fi
  fi
  update_board
}
