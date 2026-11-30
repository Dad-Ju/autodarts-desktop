# Agent rules

Guidance for AI agents (and humans) working on **ad-kiosk** ([dartflight-labs/ad-kiosk](https://github.com/dartflight-labs/ad-kiosk)). Community / hobby project — stay scoped. On-disk tree remains `/opt/autodarts-runner`.

**Not** Autodarts GmbH. User-facing copy should stay clear this is a community kiosk and should link the official Autodarts software ([autodarts.io](https://autodarts.io), [play.autodarts.com](https://play.autodarts.com)) when introducing the product.

## Purpose

Zero-touch Autodarts board kiosk on Debian-family systems. Keep the install lean. Friends should power on and play without learning Linux.

## Quirks-first

| Layer | Examples | Rule |
| --- | --- | --- |
| **Core** | Play URL, board track (`--beta`), `REPO_URL` | Keep small |
| **Quirks** | `uvc`, `darts-hub`, `ax900`, `mt7601u` | Hardware / community extras |

- Prefer a new **quirk** over hard-wiring extras into core modules
- Do **not** re-add UVC / Darts-Hub / Wi-Fi as core Settings toggles
- Default ISO stays **quirk-free**; selection is wizard / Settings / `--quirk`
- New quirk checklist: [wiki Quirks-Dev](wiki/Quirks-Dev.md) and [`quirks/README.md`](quirks/README.md)

## Layout (short)

- `setup.sh` — orchestration
- `modules/` — sourced installers; `modules/quirks.sh` for catalog/state
- `bin/` — runtime CLIs (`autodarts-quirks`, `autodarts-settings`, `autodarts-api`, …)
- `python/autodarts_runner/` — Settings API + config store
- `share/ui`, `share/config` — Settings UI and schemas
- `quirks/` — catalog + builtin packages
- `migrations/` — numbered one-shots; `/var/lib/autodarts-runner/migrations.done` ledger (seed on fresh setup)
- `iso/` — Linux + Windows ISO builders
- `wiki/` — GitHub Wiki source
- `VERSION` — `MAJOR.MINOR.PATCH`

See [wiki Layout](wiki/Layout.md).

## Habits

- Work on a feature branch; open a PR to `main` (squash-merge). Do **not** push straight to `main` — kiosks pull it
- Bash: `set -euo pipefail`; match existing `log` / `warn` style; keep `./scripts/quality.sh` / CI green
- Out-of-tree kernel modules: skip cleanly when Secure Boot is on
- No secrets in the repo
- User-facing change → wiki (README only for why / quickstart / version) + [`CHANGELOG.md`](CHANGELOG.md) under current `VERSION / codename`
- Wiki/docs-only change → update the page + [`wiki/CHANGELOG.md`](wiki/CHANGELOG.md)
- **PATCH / MINOR** — pull, run migrations **missing** from `migrations.done`, soft apply; re-exec apply if `update.sh` changed. **MAJOR (2.x+)** — user-facing / breaking; confirm UX + pending migrations. Fresh setup seeds the ledger so shipped scripts are not re-run
- Do not expand into unrelated refactors or “while I’m here” cleanups unless asked
- Test expectations: [wiki Developing](wiki/Developing.md) — never flash unknown disks

## Docs / wiki sync

Publishing: `wiki-sync` Action on `main` when `wiki/**` changes (secret `WIKI_TOKEN`). Local fallback:

```bash
./scripts/sync-wiki.sh
```

Local quality gate:

```bash
./scripts/quality.sh
```

## Cursor

Project rule `.cursor/rules/project.mdc` points here. Prefer this file over inventing parallel agent docs.
