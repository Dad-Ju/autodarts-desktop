# Install

[Home](Home) · [ISO-Builder](ISO-Builder) · [Quirks](Quirks) · [Developing](Developing)

Install onto a Debian, Ubuntu, or Raspberry Pi OS machine you already have. Prefer the [ISO](ISO-Builder) for a wiped disk and first-boot quirk wizard.

## Run setup

From a checkout, as root or with sudo:

```bash
sudo ./setup.sh
sudo ./setup.sh --wizard
sudo ./setup.sh --user pi
sudo ./setup.sh --beta
sudo ./setup.sh --quirk uvc --quirk darts-hub
sudo ./setup.sh --repo-url https://github.com/YOUR/fork.git
```

`--user` owns the board and the screen. If omitted, the account that invoked sudo is used. Root is never the kiosk user.

Then:

```bash
sudo reboot
```

## Wizard

`sudo ./setup.sh --wizard` runs the same console quirk picker the ISO uses on first boot. Pick catalog quirks (UVC, Darts-Hub, Wi-Fi helpers, …), then setup continues.

Legacy aliases still work for non-interactive installs: `--uvc`, `--darts-hub`, `--ax900`, `--mt7601u`. Prefer `--quirk <id>` or the wizard for new work.

## After install

Chromium opens `http://127.0.0.1:3180` until the board has an id, API key, and connected state, then opens [play.autodarts.com](https://play.autodarts.com).

Official-style terminal board UI over SSH (stop the user service first so cameras are not contested):

```bash
sudo -u KIOSK_USER -- /home/KIOSK_USER/.local/bin/autodarts
```

Start the service again when done:

```bash
sudo -u KIOSK_USER -- env XDG_RUNTIME_DIR=/run/user/$(id -u KIOSK_USER) systemctl --user start autodarts
```

## Tested device

Screenshots and the 30 fps camera check came from:

| | |
| --- | --- |
| Computer | Fujitsu ESPRIMO Q520, board D3223-A1 |
| CPU | Intel Core i5-4590T |
| Memory | 8 GB |
| Graphics | Intel HD Graphics 4600 |
| Display | 1920×1080 HDMI |
| Disk | 128 GB SATA SSD |
| System | Debian 13 (trixie), UEFI, Secure Boot off |
| Wi-Fi | UGREEN AX900 (AIC8800D80) |
| Cameras | Three OV9732 / Realtek `0bda:5844`, MJPEG 1280×720 |

Typical quirk set on that box: `ax900`, `mt7601u`, `uvc`, `darts-hub` (chosen at wizard or Settings, not required in the ISO bake).
