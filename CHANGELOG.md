# Changelog

All notable changes to this project are documented here.

Format: `MAJOR.MINOR.PATCH / codename` — the codename is a short label for what the release is about.

## 1.0.1 / swiftshader

### Added

- Builtin quirk `chromium-swiftshader` — Chromium flags for software WebGL2 on VMs / blocklisted GPUs (`--ignore-gpu-blocklist`, SwiftShader via ANGLE); `autodarts-chrome` reads `CHROMIUM_SWIFTSHADER=1` from conf.d

## 1.0.0 / quirks

First feature-complete quirks + Settings release (`VERSION` = 1.0.0).

### Added

- Quirks as first-class packages under `quirks/` (catalog pins + builtin packages for `uvc`, `darts-hub`, `ax900`, `mt7601u`)
- CLI `autodarts-quirks` (list, enable/disable/remove/update, import, set-branch, advanced/dev modes)
- Settings Chromium app on a localhost-only API (`127.0.0.1:3190`): Versions, Quirks, Config, Display
- Jobs with live log polling for update and quirk enable/disable/remove/import
- Settings Advanced toggle (quirk-dev mode, import / git branch, `REPO_BRANCH`)
- Config export/import via the API
- Console first-setup quirk wizard (`autodarts-first-setup-wizard`); ISO firstboot and `setup.sh --wizard`
- Default ISO embeds no quirks — picker runs on first boot; optional bake flags remain for preseeded images
- Versioned kiosk updates (`VERSION`); major updates use `migrations/` then idempotent setup
- Windows ISO GUI path validated (Tiny11 test VM)

### Changed

- UVC, Darts-Hub, and USB Wi-Fi helpers moved out of core toggles into quirks
- Display rotation lives in Settings (removed from Tools / Openbox menu)
- Tools folder: Terminal, AnyDesk, Settings, Chrome Restart, Diagnostics
- Openbox short menu: Play, Settings, Chrome Restart, power (no Display, no quirk injects)
- Default `iso/build-iso.sh` / Windows builder write primarily a vanilla image (`--repo-url` in `kiosk.flags`)

### Notes

- Legacy setup env flags `UVC=` / `DARTS_HUB=` are still accepted and migrated into quirk state once on boot
- Setup aliases `--uvc`, `--darts-hub`, `--ax900`, `--mt7601u`, and `--quirk <id>` still work for non-interactive installs
- Contributor tooling (does not change kiosk runtime): `quality` CI (ShellCheck, shfmt, Ruff, Prettier), `wiki-sync` Action, [`wiki/CHANGELOG.md`](wiki/CHANGELOG.md)
