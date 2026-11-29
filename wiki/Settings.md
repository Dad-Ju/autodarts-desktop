# Settings

[Home](Home) · [Desktop](Desktop) · [Quirks](Quirks) · [Quirks-Dev](Quirks-Dev)

Tools → **Settings** opens a Chromium app against a **localhost-only** API on `127.0.0.1:3190` (bearer token, no CORS). Non-loopback peers are rejected.

![Settings Versions](https://raw.githubusercontent.com/Dad-Ju/autodarts-desktop/main/share/screenshots/settings-versions.png)

![Settings Quirks](https://raw.githubusercontent.com/Dad-Ju/autodarts-desktop/main/share/screenshots/settings-quirks.png)

## Tabs

| Tab | Purpose |
| --- | --- |
| **Versions** | Kiosk, board, Darts-Hub, OS, kernel, host, channel, repo, disk/memory. **Run update** |
| **Quirks** | Search, enable/disable/remove, update enabled. Import is behind Advanced |
| **Config** | Core JSON (Play URL, track, repo) + quirk schema fields |
| **Display** | Monitor rotation (landscape / portrait / upside down); kept across login |

Header: **Advanced** toggle and connection status (`Connected (localhost)`).

## Advanced

When Advanced is on:

- Quirk developer mode and follow-latest behaviour (see [Quirks-Dev](Quirks-Dev))
- Quirk import / git branch controls
- `REPO_BRANCH` next to the repo URL

Normal mode hides those so friends are not offered foot-guns.

## API sketch

Implementation: `bin/autodarts-api`, `python/autodarts_runner/`, docs in [`share/config/README.md`](https://github.com/Dad-Ju/autodarts-desktop/blob/main/share/config/README.md).

- Token file: `/run/autodarts-runner/api.token`
- Config store: `/var/lib/autodarts-runner/config/`
- Jobs: enable/disable/remove/import/update with log polling
- Export/import: `/api/config/export`, `/api/config/import`

## Diagnostics

Still a **separate** Tools entry on purpose. If Settings itself is broken, you can still gather a support zip.

## Related

- [Quirks](Quirks) — what to enable
- [Developing](Developing) — test checklist for Settings
