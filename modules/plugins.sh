#!/bin/bash
# Optional pieces. Off unless setup is passed --uvc or --darts-hub.

UVC_URL="https://get.autodarts.com/uvc"
DARTS_HUB_URL="https://get-add.arnes-design.de"

install_optional_plugins() {
  local home
  home="$(kiosk_home)"
  if [[ "$UVC" == 1 ]]; then
    log "Installing the UVC camera helper"
    if ! bash -c "curl -fsSL '${UVC_URL}' | bash"; then
      warn "UVC helper failed. The board install is still in place."
    fi
  fi
  if [[ "$DARTS_HUB" == 1 ]]; then
    log "Installing Darts-Hub"
    if run_as "$KIOSK_USER" bash -c "curl -fsSL '${DARTS_HUB_URL}' | bash"; then
      if [[ -x "${home}/darts-hub/darts-hub" ]]; then
        write_desktop_entry "07-darts-hub.desktop" "Darts-Hub" \
          "${home}/darts-hub/darts-hub" "applications-games"
      fi
    else
      warn "Darts-Hub installer failed."
    fi
  fi
}
