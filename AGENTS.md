# Agent rules

Guidance for AI agents (and humans) working on **autodarts-desktop**. Hobby project — stay scoped.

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
- `migrations/` — **major** updates only
- `iso/` — Linux + Windows ISO builders
- `wiki/` — GitHub Wiki source
- `VERSION` — `MAJOR.MINOR.PATCH`

See [wiki Layout](wiki/Layout.md).

## Habits

- Bash: `set -euo pipefail`; match existing `log` / `warn` style
- Out-of-tree kernel modules: skip cleanly when Secure Boot is on
- No secrets in the repo
- User-facing change → wiki (README only for why / quickstart / version) + [`CHANGELOG.md`](CHANGELOG.md) under current `VERSION / codename`
- Soft (minor/patch) updates must not require migrations; majors add `migrations/NNN-….sh` when needed
- Do not expand into unrelated refactors or “while I’m here” cleanups unless asked
- Test expectations: [wiki Developing](wiki/Developing.md) — never flash unknown disks

## Docs / wiki sync

```bash
./scripts/sync-wiki.sh
```

## Cursor

Project rule `.cursor/rules/project.mdc` points here. Prefer this file over inventing parallel agent docs.
