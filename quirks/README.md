# Quirks

Hardware and community extras that are not core kiosk features.

Narrative docs: [Quirks (users)](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks) · [Quirks for developers](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks-Dev) · sources in [`wiki/`](../wiki/).

**New package scaffold:** [Dad-Ju/ad-desktop-quirks](https://github.com/Dad-Ju/ad-desktop-quirks) ([Use this template](https://github.com/Dad-Ju/ad-desktop-quirks/generate)).

## Core vs quirks

**Core** (stay in `modules/` / Settings → Config): Autodarts beta track, Play URL, repo URL.

**Quirks** (this tree): USB Wi-Fi drivers, UVC camera-bandwidth helper, Darts-Hub, and similar extras.

## Layout

```text
quirks/
  catalog/<id>.env     # overview + trust pins (reviewed in this repo)
  builtin/<id>/        # first-party full packages (same shape as the template)
```

### Package shape (template)

Same files as [ad-desktop-quirks](https://github.com/Dad-Ju/ad-desktop-quirks):

```text
quirk.env            # ID, NAME_EN/DE, SUMMARY_*, REBOOT_REQUIRED, ETA_MINUTES
VERSION              # MAJOR.MINOR.PATCH
install.sh           # idempotent install/upgrade (runs as root)
uninstall.sh         # optional; clean disable/remove hooks
detect.sh            # optional; exit 0 if hardware looks present
config.schema.json   # optional; Settings → Config fields
```

### Catalog entry

Builtin:

```bash
ID=ax900
SOURCE=builtin
VERSION=1.0.0
NAME_EN='UGREEN AX900 Wi-Fi (AIC8800D80)'
NAME_DE='...'
SUMMARY_EN='...'
SUMMARY_DE='...'
REBOOT_REQUIRED=1
ETA_MINUTES=10
```

Quote values that contain spaces or parentheses — catalog files are `source`d as shell.

Remote (community) — maintainer-reviewed pin only:

```bash
ID=example
SOURCE_URL=https://github.com/example/autodarts-quirk-example.git
GIT_COMMIT=0123456789abcdef0123456789abcdef01234567
VERSION=1.2.3
NAME_EN='Example quirk'
# ...
```

Clients fetch the **pinned commit only** by default. Compromising the author’s default branch does nothing until a new catalog pin is merged here.

## Enabling without reinstall

Installed state lives under `/var/lib/autodarts-runner/quirks-state/`. Use Tools → Settings → Quirks (or `autodarts-quirks` / `autodarts-settings`) to enable catalog quirks. Enabled quirks are version-checked on Update/boot.

## Drop-ins (conf.d) and desktop icons

Prefer **owned drop-ins** so disable/remove is clean:

- `/etc/autodarts-runner.conf.d/<id>.conf` via `quirk_write_conf_d`
- Desktop / Tools / autostart via `quirk_install_desktop_entry` (`quirk-<id>-*.desktop`)
- Track any other paths with `quirk_track_path` (hooks, icons, sudoers)

`disable_quirk` / `remove_quirk` run `uninstall.sh` (if present) then `quirk_purge_owned`. Do **not** inject items into the Openbox root menu; keep that menu short.

## Quirk settings (JSON + API)

Settings and quirks share a **JSON** store (not Python-only):

- `/var/lib/autodarts-runner/config/quirks/<id>.json`
- Optional `config.schema.json` in the quirk package → Settings Config tab renders fields
- Localhost API: `http://127.0.0.1:3190` with bearer token from `/run/autodarts-runner/api.token`

Full contract: [`share/config/README.md`](../share/config/README.md). UI styling: [`share/ui/design.css`](../share/ui/design.css).

## Developer mode (follow latest)

Default stays pinned. For quirk authors and testers:

1. Turn on **Developer mode** in Settings → Quirks (global `QUIRK_DEV_MODE` in `/var/lib/autodarts-runner/quirks-dev.env`).
2. Mark remote catalog quirks on the **Follow-latest** checklist (`FOLLOW_LATEST=1` per id in state).

Only when **both** are set does Update/boot fetch that quirk’s default-branch HEAD instead of `GIT_COMMIT`. Builtin quirks ignore follow-latest (they update with the main kiosk tree). Turning developer mode off stops HEAD fetches immediately; quirks stay installed.
