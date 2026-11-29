#!/bin/bash
# First boot of a machine installed from the Autodarts ISO.
# Draws the progress on tty1. No login. Needs internet.
# Leaves dartsuser locked and out of the sudo group.
set -u

log=/var/log/autodarts-firstboot.log
tty=/dev/tty1
touch "$log"
exec >>"$log" 2>&1
exec 3<>"$tty"
exec </dev/null

if [[ -f /etc/default/locale ]]; then
  # shellcheck disable=SC1091
  source /etc/default/locale
fi

de=0
case "${LANG:-}" in
  de_*) de=1 ;;
esac

if [[ "$de" -eq 1 ]]; then
  title="Autodarts Einrichtung"
  hint="Die Einrichtung läuft. Eine Anmeldung ist nicht nötig."
  s_net="Netzwerk"
  s_apt="Paketquellen"
  s_setup="Einrichtung"
  s_reboot="Neustart"
  p_net="Warte auf eine Internetverbindung."
  p_apt="Aktualisiere die Paketquellen."
  p_sudo="Installiere sudo."
  p_setup="Installiere den Kiosk. Das kann eine Weile dauern."
  p_reboot="Fertig. Neustart in den Kiosk."
  p_done="Die Einrichtung ist bereits abgeschlossen."
  e_user="Das Konto dartsuser fehlt."
  e_net="Kein Internet. Netzwerk verbinden und neu starten."
  e_apt="Die Paketquellen konnten nicht gelesen werden. Neu starten zum Wiederholen."
  e_sudo="sudo konnte nicht installiert werden. Neu starten zum Wiederholen."
  e_setup="Die Einrichtung ist fehlgeschlagen. Neu starten zum Wiederholen."
  fail_hint="Strg+Alt+F2 ist eine Anmeldung als root."
else
  title="Autodarts setup"
  hint="Setup is running. No login is needed."
  s_net="Network"
  s_apt="Package lists"
  s_setup="Setup"
  s_reboot="Reboot"
  p_net="Waiting for an internet connection."
  p_apt="Updating package lists."
  p_sudo="Installing sudo."
  p_setup="Installing the kiosk. This can take a while."
  p_reboot="Finished. Rebooting into the kiosk."
  p_done="Setup has already finished."
  e_user="The dartsuser account is missing."
  e_net="No internet. Connect a network and reboot to retry."
  e_apt="Package lists could not be read. Reboot to retry."
  e_sudo="Could not install sudo. Reboot to retry."
  e_setup="Setup failed. Reboot to retry."
  fail_hint="Ctrl+Alt+F2 is a root login."
fi

phase="$p_net"
st_net="*"
st_apt=" "
st_setup=" "
st_reboot=" "
footer=""

draw() {
  {
    printf '\033[2J\033[H\033[?25l'
    printf '\n  \033[1;36m%s\033[0m\n\n' "$title"
    printf '  %s\n\n' "$hint"
    printf '  [%s]  %s\n' "$st_net" "$s_net"
    printf '  [%s]  %s\n' "$st_apt" "$s_apt"
    printf '  [%s]  %s\n' "$st_setup" "$s_setup"
    printf '  [%s]  %s\n\n' "$st_reboot" "$s_reboot"
    printf '  %s\n\n' "$phase"
    tail -n 12 "$log" | sed -E 's/\x1B\[[0-9;?]*[A-Za-z]//g; s/\r//g' | while IFS= read -r line; do
      printf '  %.96s\n' "$line"
    done
    if [[ -n "$footer" ]]; then
      printf '\n  \033[1;31m%s\033[0m\n  %s\n' "$footer" "$fail_hint"
    fi
  } >&3
}

hold() {
  while true; do
    draw
    sleep 2
  done
}

run_logged() {
  local pid now size rc
  echo "=== $* ==="
  "$@" >>"$log" 2>&1 </dev/null &
  pid=$!
  size=-1
  while kill -0 "$pid" 2>/dev/null; do
    now=$(wc -c <"$log" 2>/dev/null || echo 0)
    if [[ "$now" != "$size" ]]; then
      size=$now
      draw
    fi
    sleep 0.3
  done
  wait "$pid"
  rc=$?
  draw
  return "$rc"
}

echo "=== $(date -Is) autodarts first boot ==="
dmesg -n 1 || true
if command -v setterm >/dev/null 2>&1; then
  setterm --blank 0 --powerdown 0 >&3 || true
fi
if command -v chvt >/dev/null 2>&1; then
  chvt 1 || true
fi
printf '\033[9;0]' >&3 || true

if [[ -f /var/lib/autodarts-iso-setup.done ]]; then
  phase="$p_done"
  st_net="+"
  st_apt="+"
  st_setup="+"
  st_reboot="+"
  draw
  sleep 2
  exit 0
fi

if ! id dartsuser >/dev/null 2>&1; then
  echo "$e_user"
  st_net="!"
  phase="$e_user"
  footer="$e_user"
  hold
fi

passwd -l dartsuser || true
if getent group sudo >/dev/null 2>&1; then
  gpasswd -d dartsuser sudo || true
fi

echo "waiting for a network route"
ready=0
for _ in $(seq 1 60); do
  if ip route show default 2>/dev/null | grep -q .; then
    ready=1
    break
  fi
  draw
  sleep 2
done
if [[ "$ready" -ne 1 ]]; then
  echo "$e_net"
  st_net="!"
  phase="$e_net"
  footer="$e_net"
  hold
fi
st_net="+"
st_apt="*"
phase="$p_apt"
draw

export DEBIAN_FRONTEND=noninteractive
if ! run_logged apt-get update; then
  echo "$e_apt"
  st_apt="!"
  phase="$e_apt"
  footer="$e_apt"
  hold
fi

phase="$p_sudo"
draw
if ! run_logged apt-get install -y sudo; then
  echo "$e_sudo"
  st_apt="!"
  phase="$e_sudo"
  footer="$e_sudo"
  hold
fi
st_apt="+"
gpasswd -d dartsuser sudo || true

st_setup="*"
phase="$p_setup"
draw
setup_args=(--user dartsuser)
flags_file=/opt/autodarts-runner/iso/kiosk.flags
if [[ -f "$flags_file" ]]; then
  while IFS= read -r flag || [[ -n "$flag" ]]; do
    [[ -z "$flag" || "$flag" == \#* ]] && continue
    setup_args+=("$flag")
  done <"$flags_file"
fi
# First-setup quirk wizard on the console (ISO ships without quirk flags by default).
wizard=/opt/autodarts-runner/bin/autodarts-first-setup-wizard
if [[ -x "$wizard" ]]; then
  if [[ "$de" -eq 1 ]]; then
    phase="Quirk-Auswahl"
  else
    phase="Quirk selection"
  fi
  draw
  wizard_flags="$(mktemp)"
  if AUTODARTS_WIZARD_TTY="$tty" "$wizard" >"$wizard_flags"; then
    while IFS= read -r flag || [[ -n "$flag" ]]; do
      [[ -z "$flag" ]] && continue
      setup_args+=("$flag")
    done <"$wizard_flags"
  fi
  rm -f "$wizard_flags"
  phase="$p_setup"
  draw
fi
echo "setup args: ${setup_args[*]}"
if ! run_logged /opt/autodarts-runner/setup.sh "${setup_args[@]}"; then
  echo "$e_setup"
  st_setup="!"
  phase="$e_setup"
  footer="$e_setup"
  hold
fi
gpasswd -d dartsuser sudo || true
st_setup="+"
st_reboot="*"
phase="$p_reboot"
draw

install -d /var/lib
date -Is >/var/lib/autodarts-iso-setup.done
echo "setup finished, rebooting into the kiosk"
systemctl reboot
sleep infinity
