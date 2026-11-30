# Settings

[Home](Home) · [Desktop](Desktop) · [Quirks](Quirks) · [Quirks-Dev](Quirks-Dev)

Tools → **Settings** opens a Chromium app against a **localhost-only** API on `127.0.0.1:3190` (bearer token, no CORS). Non-loopback peers are rejected. Chromium uses `--password-store=basic` so the kiosk does not prompt for a keyring.

Fixed **left nav** stays visible while panels scroll.

![Settings Versions](https://raw.githubusercontent.com/dartflight-labs/ad-kiosk/main/share/screenshots/settings-versions.png)

![Settings Quirks](https://raw.githubusercontent.com/dartflight-labs/ad-kiosk/main/share/screenshots/settings-quirks.png)

![Settings Display](https://raw.githubusercontent.com/dartflight-labs/ad-kiosk/main/share/screenshots/settings-display.png)

## Tabs

| Tab | Purpose |
| --- | --- |
| **Versions** | Kiosk / board / OS versions, repo, disk. **Run update**, **Run diagnostics** |
| **Quirks** | Catalog search, enable/disable/remove, **Update enabled**, **Update catalog** |
| **Config** | Core JSON (Play URL, track, repo) + quirk schema fields; **Export** / **Import** |
| **Display** | Orientation icons (landscape / portrait / upside down) — click applies immediately |

Sidebar: **Advanced** toggle and connection status (`Connected (localhost)`).

## Quirks tab

- **Update catalog** is always available (pulls the active quirks channel tip for new packages).
- **Advanced on:** Channel dropdown + **Manage** (add/remove saved channels), **Import quirk** (git/zip).
- Official boards stay on the default channel; forks set `QUIRKS_URL` or add a channel under Manage.

## Config export / import

**Export** writes a timestamped file under `~/Tools/export/` (no browser download UI), including:

- `exported_at` (UTC)
- `core` settings
- `quirks` — per-quirk config JSON (when a quirk has saved options)
- `enabled_quirks` — active quirk ids

**Import** restores configs and enables/disables quirks to match `enabled_quirks`. Open exports with Tools → **Editor** (Mousepad).

## Advanced

When Advanced is on:

- Quirks channel switcher / Manage / Import
- `REPO_BRANCH` on Config (test installs)
- Imported-quirk git branch controls on the Quirks table

Normal mode hides those so friends are not offered foot-guns. Advanced toggles refresh Config immediately.

## API sketch

Implementation: `bin/autodarts-api`, `python/autodarts_runner/`, docs in [`share/config/README.md`](https://github.com/dartflight-labs/ad-kiosk/blob/main/share/config/README.md).

- Token file: `/run/autodarts-runner/api.token`
- Config store: `/var/lib/autodarts-runner/config/`
- Jobs: enable/disable/remove/import/update with log polling
- Export/import: `GET /api/config/export`, `POST /api/config/export` (file under `~/Tools/export/`), `POST /api/config/import`

## Diagnostics

**Versions → Run diagnostics** opens the same interactive collector as **Tools → Diagnostics** (terminal TUI when possible). The Tools entry stays so you can still gather a support zip if Settings itself is broken.

## Related

- [Quirks](Quirks) — what to enable
- [Desktop](Desktop) — Tools folder / session
- [Developing](Developing) — test checklist for Settings
