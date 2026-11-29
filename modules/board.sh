#!/bin/bash
# Board binary, systemd user units, and the boot-time update.

HEADLESS_INSTALLER_URL="https://autodarts.sh/sh/install.sh"

add_user_groups() {
  local group
  for group in video render input audio plugdev tty bluetooth; do
    if getent group "$group" >/dev/null; then
      usermod -aG "$group" "$KIOSK_USER"
    fi
  done
}

record_board_version() {
  local home bin out
  home="$(kiosk_home)"
  bin="${home}/.local/bin/autodarts"
  out=""
  if [[ -x "$bin" ]]; then
    out="$(run_as "$KIOSK_USER" timeout 5 "$bin" --version 2>/dev/null | head -n 1 || true)"
    if [[ ! "$out" =~ [0-9] ]]; then
      out=""
    fi
  fi
  if [[ -z "$out" ]]; then
    local candidate
    for candidate in \
      "${home}/.local/share/autodarts/VERSION" \
      "${home}/.local/share/autodarts/version" \
      "${home}/.local/share/autodarts/version.txt"; do
      if [[ -s "$candidate" ]]; then
        out="$(tr -d '\n' <"$candidate")"
        break
      fi
    done
  fi
  if [[ -z "$out" && -x "$bin" ]]; then
    out="installed"
  fi
  if [[ -n "$out" ]]; then
    printf '%s\n' "$out" >"${home}/.config/autodarts-runner-version"
    chown "$KIOSK_USER:$(kiosk_group)" "${home}/.config/autodarts-runner-version" || true
  fi
}

write_board_units() {
  local home unit_dir
  home="$(kiosk_home)"
  unit_dir="${home}/.config/systemd/user"
  install -d -o "$KIOSK_USER" -g "$(kiosk_group)" "$unit_dir"

  cat >"${unit_dir}/autodarts.service" <<'EOF'
[Unit]
Description=Autodarts board
After=network-online.target autodarts-update.service
Wants=network-online.target

[Service]
Type=simple
ExecStart=%h/.local/bin/autodarts run
WorkingDirectory=%h
Restart=on-failure
RestartSec=5
KillSignal=SIGINT
StandardInput=null
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=default.target
EOF

  cat >"${unit_dir}/autodarts-update.service" <<'EOF'
[Unit]
Description=Update Autodarts board
After=network-online.target
Wants=network-online.target
Before=autodarts.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/autodarts-runner-update
TimeoutStartSec=300
RemainAfterExit=yes

[Install]
WantedBy=default.target
EOF

  chown "$KIOSK_USER:$(kiosk_group)" \
    "${unit_dir}/autodarts.service" \
    "${unit_dir}/autodarts-update.service"
}

install_update_helper() {
  # The oneshot calls this so a failed update still lets the board start.
  cat >/usr/local/bin/autodarts-runner-update <<'EOF'
#!/bin/bash
set -u
bin="${HOME}/.local/bin/autodarts"
if [[ ! -x "$bin" ]]; then
  echo "autodarts is not installed" >&2
  exit 0
fi
"$bin" update
exit 0
EOF
  chmod 0755 /usr/local/bin/autodarts-runner-update
}

install_board() {
  local home args
  home="$(kiosk_home)"
  add_user_groups
  install -d "${home}/.config" "${home}/.local"
  chown -R "$KIOSK_USER:$(kiosk_group)" "${home}/.config" "${home}/.local"

  args=(--headless)
  if [[ "$TRACK" == "beta" ]]; then
    args+=(--beta)
  fi

  # autodarts.sh is behind Cloudflare. A 521 means the origin refused the
  # connection. One attempt used to abort the whole first boot.
  local installer attempt
  installer="$(mktemp)"
  chmod 0644 "$installer"
  attempt=1
  while [[ "$attempt" -le 6 ]]; do
    if curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 --retry-max-time 90 \
        --connect-timeout 20 --max-time 180 \
        -o "$installer" "$HEADLESS_INSTALLER_URL" \
      && run_as "$KIOSK_USER" bash "$installer" "${args[@]}"; then
      break
    fi
    if [[ "$attempt" -eq 6 ]]; then
      rm -f "$installer"
      die "Could not download the Autodarts board from ${HEADLESS_INSTALLER_URL}. Reboot to retry."
    fi
    log "Autodarts download failed (attempt ${attempt}). Waiting, then trying again."
    sleep $((attempt * 10))
    attempt=$((attempt + 1))
  done
  rm -f "$installer"

  [[ -x "${home}/.local/bin/autodarts" ]] || die "The Autodarts installer finished without ${home}/.local/bin/autodarts"

  run_as "$KIOSK_USER" timeout 8 "${home}/.local/bin/autodarts" --help >/tmp/autodarts-help.txt 2>&1 || true
  if grep -q "service install" /tmp/autodarts-help.txt 2>/dev/null; then
    log "autodarts still offers service install; using that unit"
    run_as "$KIOSK_USER" "${home}/.local/bin/autodarts" service install || warn "autodarts service install failed; writing our unit"
  fi
  rm -f /tmp/autodarts-help.txt

  install_update_helper
  write_board_units
  record_board_version

  # New groups apply to the user manager only after it is restarted.
  local uid
  uid="$(id -u "$KIOSK_USER")"
  systemctl restart "user@${uid}.service" || true
  ensure_user_manager
  run_user_systemd systemctl --user daemon-reload || true
  run_user_systemd systemctl --user enable autodarts.service autodarts-update.service || \
    warn "Could not enable the user services yet. They enable on the next login."

  if [[ -d "${home}/.config/autodarts" ]]; then
    run_user_systemd systemctl --user start autodarts.service || warn "Board service did not start."
  else
    log "Board service is enabled for boot and left stopped until the board is signed in."
  fi
}

update_board() {
  local home uid
  home="$(kiosk_home)"
  uid="$(id -u "$KIOSK_USER")"
  if [[ ! -x "${home}/.local/bin/autodarts" ]]; then
    warn "autodarts is not installed; skipping board update"
    return 0
  fi
  systemctl start "user@${uid}.service" || true
  ensure_user_manager
  run_user_systemd systemctl --user stop autodarts.service || true
  if ! run_as "$KIOSK_USER" "${home}/.local/bin/autodarts" update; then
    warn "autodarts update failed; keeping the installed version"
  fi
  record_board_version
  run_user_systemd systemctl --user start autodarts.service || warn "Board service did not start after update."
}
