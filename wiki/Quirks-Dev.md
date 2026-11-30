# Quirks for developers

[Home](Home) · [Quirks](Quirks) · [Settings](Settings) · [Developing](Developing) · [Layout](Layout)

Canonical package contract: [`quirks/README.md`](https://github.com/dartflight-labs/ad-kiosk/blob/main/quirks/README.md). Config/API: [`share/config/README.md`](https://github.com/dartflight-labs/ad-kiosk/blob/main/share/config/README.md).

**Start here for a new package:** GitHub template [Dad-Ju/ad-kiosk-quirks](https://github.com/dartflight-labs/kiosk-quirks) → [Use this template](https://github.com/dartflight-labs/kiosk-quirks/generate). It ships `quirk.env`, `VERSION`, `install.sh` / `uninstall.sh` / `detect.sh`, and a sample `config.schema.json`.

## Core vs quirks

| Layer | Lives in | Examples |
| --- | --- | --- |
| Core | `modules/`, Settings → Config | Play URL, `TRACK` (beta), `REPO_URL` |
| Quirks | `quirks/catalog/`, `quirks/builtin/` | `uvc`, `darts-hub`, `ax900`, `mt7601u` |

Do **not** re-add UVC/Hub/Wi-Fi as core toggles. New hardware or community extras → new quirk.

## Layout

```text
quirks/
  catalog/<id>.env     # overview + trust pins (reviewed in this repo)
  builtin/<id>/        # first-party packages
```

### Package shape

```text
quirk.env       # ID, NAME_EN/DE, SUMMARY_*, REBOOT_REQUIRED, ETA_MINUTES, ARCHES (e.g. amd64 arm64)
VERSION         # MAJOR.MINOR.PATCH
install.sh      # idempotent install/upgrade (root)
detect.sh       # optional; exit 0 if hardware looks present
uninstall.sh    # optional; clean disable/remove
config.schema.json  # optional; Settings Config fields
```

### Catalog

Builtin: `SOURCE=builtin` plus metadata. Remote: `SOURCE_URL` + pinned `GIT_COMMIT` + `VERSION`. Clients only install quirks listed in the catalog shipped by this repo. Quote values with spaces when `source`d as shell.

## Drop-ins

Prefer owned paths so disable/remove is clean:

- `/etc/autodarts-runner.conf.d/<id>.conf` via `quirk_write_conf_d`
- Desktop / Tools / autostart via `quirk_install_desktop_entry` (`quirk-<id>-*.desktop`)
- Track other paths with `quirk_track_path`

`disable` / `remove` run `uninstall.sh` (if present) then purge owned paths. **Do not** inject into the Openbox root menu.

## JSON settings + API

- Store: `/var/lib/autodarts-runner/config/quirks/<id>.json`
- Optional `config.schema.json` → Settings Config tab
- Localhost API `127.0.0.1:3190` with bearer token — see `share/config/README.md`

## Developer mode (follow latest)

Default stays pinned. For authors/testers: Advanced → developer mode, then mark remote quirks follow-latest. Only then may Update/boot fetch HEAD instead of `GIT_COMMIT`. Builtin quirks ignore follow-latest (they move with the kiosk tree).

## Adding a quirk (checklist)

### Community / remote

1. [Use the template](https://github.com/dartflight-labs/kiosk-quirks/generate); set `ID` and scripts
2. Publish the repo; local test with Advanced → `sudo autodarts-quirks import git <url>` then `enable <id>`
3. Open a PR/issue on autodarts-desktop with a catalog pin (`SOURCE_URL`, `GIT_COMMIT`, `VERSION`, names/summaries)
4. Document user-facing notes in [Quirks](Quirks) when the pin lands

### First-party (this repo)

1. Add `quirks/catalog/<id>.env` and `quirks/builtin/<id>/` (same shape as the template)
2. Idempotent `install.sh` (+ `uninstall.sh` / `detect.sh` as needed)
3. Optional schema for Settings
4. Confirm enable/disable/remove via `autodarts-quirks` and Settings → Quirks
5. Catalog / Recommended Quirks discover entries — no ISO bake required for default images
6. Optional: legacy `--flag` alias in `setup.sh` / ISO writers only if you truly need non-interactive bake
7. Document in [Quirks](Quirks) (users) + CHANGELOG under the current `VERSION / codename`
8. Manual test on **amd64 and arm64** when both are in `ARCHES`; Secure Boot / Ethernet caveats if drivers

ISO **defaults** stay quirk-free. Do not bake new quirks into the default image. For mass first-desktop suggestions, edit kiosk-quirks `recommended.json` (not personal-only quirks).

## Related

- Template: [Dad-Ju/ad-kiosk-quirks](https://github.com/dartflight-labs/kiosk-quirks)
- [Developing](Developing) — full contributor test matrix
- [AGENTS.md](https://github.com/dartflight-labs/ad-kiosk/blob/main/AGENTS.md)
