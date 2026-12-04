# Changelog

All notable changes to this project are documented here.

Format: `MAJOR.MINOR.PATCH / codename` — the codename is a short label for what the release is about.

## 1.2.2 / touch-osk-hooks

### Added

- Desktop `single_click=1` (one tap/click opens icons — needed for touchscreens)
- Soft hooks for the **touch-osk** quirk: skip `unclutter` when `TOUCH_OSK=1`, Chromium `--touch-events=enabled`, re-apply tint2 OSK button after `install_status`

## 1.2.1 / quirk-arches

### Fixed

- Quirk `ARCHES` values with quotes (e.g. `ARCHES="amd64 arm64"`) no longer fail the arch gate on amd64/arm64

## 1.2.0 / multi-arch-installers

### Added

- Arch-gated quirks (`ARCHES` in catalog / `quirk.env`); enable refused on mismatch (e.g. ax900 / swiftshader = amd64 only)
- First-desktop **Recommended Quirks** (`autodarts-recommended-quirks` + `recommended.json` from kiosk-quirks); no TTY quirk wizard on ISO firstboot
- Installer builder: default amd64 Debian netinst; `--arm64` Raspberry Pi OS Lite 64-bit image; `--both` + `iso/out/SHA256SUMS`
- CI **`installer`** workflow: manual build for testing; on Release, rebuild only if `iso/` changed, otherwise reuse prior installer assets
- PR template checkbox when an installer rebuild must be published; wiki criteria; Releases/README always link **current** installer assets

### Changed

- **Bootstrap ISO/Pi image:** embeds only firstboot + late + preseed + `kiosk.flags`; firstboot **clones `--repo-url`** then runs `setup.sh` (no full tree bake)
- Slim firstboot: quirk pick deferred to first X session (Recommended Quirks)
- Output names: `ad-kiosk-<ver>-amd64-netinst.iso`, `ad-kiosk-<ver>-pi-arm64-lite.img[.xz]`

## 1.1.1 / updater-reexec

### Fixed

- After pull, if `modules/update.sh` changed, re-exec apply once so new migration logic runs (fixes 1.0.x→1.1.0 soft-only path that left `REPO_URL` / Editor behind)
- Migration **ledger** `/var/lib/autodarts-runner/migrations.done`: fresh setup seeds all current scripts as done; updates run only missing entries
- Soft apply refreshes Tools (Editor / mousepad) and ensures `yad`
- Soft apply / boot: remove ISO `getty@tty1` drop-ins (`autodarts-setup.conf`), **mask** getty, stop it, and start `autodarts-xsession` (no text-login / blank seat after update)

## 1.1.0 / kiosk-rename

Backend / infra minor (not a user-facing 2.x break). Migrations use the **ledger** (seed on setup, run when missing); **major** (2.x+) stays for user-facing breaking changes with confirm.

### Changed

- Org / remotes: **`dartflight-labs/ad-kiosk`** + **`dartflight-labs/kiosk-quirks`** (paths stay `/opt/autodarts-runner`, CLIs `autodarts-*`)
- Community positioning: README/wiki link official Autodarts ([autodarts.io](https://autodarts.io)); not affiliated with Autodarts GmbH
- Quirks catalog externalized to **[kiosk-quirks](https://github.com/dartflight-labs/kiosk-quirks)** (`QUIRKS_URL` / `QUIRKS_REF`); install `SOURCE=package`; Advanced **Channel** + Manage; **Update catalog** always on Quirks tab
- Settings: fixed left nav; Versions **Run diagnostics**; Display orientation icons apply on click; Config export/import includes `enabled_quirks` + timestamped `~/Tools/export/…`
- Tools: **Editor** (Mousepad); prompts via **yad** (`autodarts-dialog`, centered); Diagnostics prefers TUI in a terminal
- One-shot [`migrations/001-rename-github-repo-urls.sh`](migrations/001-rename-github-repo-urls.sh): legacy `REPO_URL` → `dartflight-labs/ad-kiosk`, seed quirks channel, `builtin` → `package`

### Fixed

- Graphical session via `autodarts-xsession.service` with logind `Type=x11` (AnyDesk no longer sees a false “Wayland” / unsupported display from getty+`startx`)
- Openbox centers Tools / yad / terminal / Mousepad / pcmanfm windows
- Diagnostics Tools launcher keeps the shell only when exit ≠ 0
- Settings Chromium uses `--password-store=basic` (no keyring prompt); Advanced toggle refreshes Config immediately (`REPO_BRANCH`)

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
- Tools folder: Terminal, AnyDesk, Settings, Editor, Chrome Restart, Diagnostics
- Openbox short menu: Play, Settings, Chrome Restart, power (no Display, no quirk injects)
- Default `iso/build-iso.sh` / Windows builder write primarily a vanilla image (`--repo-url` in `kiosk.flags`)

### Notes

- Legacy setup env flags `UVC=` / `DARTS_HUB=` are still accepted and migrated into quirk state once on boot
- Setup aliases `--uvc`, `--darts-hub`, `--ax900`, `--mt7601u`, and `--quirk <id>` still work for non-interactive installs
- Contributor tooling (does not change kiosk runtime): `quality` CI (ShellCheck, shfmt, Ruff, Prettier), `wiki-sync` Action, [`wiki/CHANGELOG.md`](wiki/CHANGELOG.md)
