# Wiki changelog

Documentation-only history for pages under [`wiki/`](https://github.com/dartflight-labs/ad-kiosk/tree/main/wiki). Product releases stay in the repo [CHANGELOG.md](https://github.com/dartflight-labs/ad-kiosk/blob/main/CHANGELOG.md).

When you change a wiki page, append a short entry here in the same PR. Merges to `main` that touch `wiki/**` are published to the GitHub Wiki by the `wiki-sync` Action.

## 2026-12-04 — touch-osk + board-lan catalog rows

- [Quirks](Quirks): document `touch-osk` and `board-lan`

## 2026-12-04 — darts-hub-2 catalog row

- [Quirks](Quirks): document optional `darts-hub-2` (Darts-Hub 2.0 beta) beside classic `darts-hub`

## 2026-11-30 — 1.2.0 multi-arch installers + Recommended Quirks

- [ISO-Builder](ISO-Builder): bootstrap ISO (clone `--repo-url` on firstboot), amd64 + Pi `--arm64`/`--both`, `SHA256SUMS`, CI rebuild only when `iso/` changes
- [Quirks](Quirks) / [Developing](Developing): arch gates, first-desktop Recommended Quirks, slim firstboot

## 2026-11-30 — 1.1.1 updater re-exec / migrations.done

- [Desktop](Desktop) / [Developing](Developing) / [Layout](Layout): ledger `migrations.done` (seed on setup, run when missing); re-exec apply when `update.sh` changes; soft apply masks `getty@tty1` / starts `autodarts-xsession`

## 2026-11-30 — 1.1.0 Settings / quirks channel

- Rewrite [Settings](Settings) for left nav, Display icons, export/`enabled_quirks`, yad dialogs, screenshots under `dartflight-labs/ad-kiosk`
- Document `autodarts-xsession.service` (logind `Type=x11`), Editor (Mousepad), `Tools/export/` on [Desktop](Desktop)
- Org remotes `ad-kiosk` + `kiosk-quirks`; **1.1.0** minor migrations vs **2.x** confirm on [Developing](Developing)

## 2026-11-30 — chromium-swiftshader quirk

- Document builtin `chromium-swiftshader` on [Quirks](Quirks) (VM / software WebGL2)

## 2026-11-29 — release hygiene + quirks template

- Document PR → squash → `main`, quality checks, and wiki sync in [Developing](Developing)
- Link [ad-kiosk-quirks](https://github.com/Dad-Ju/ad-kiosk-quirks) template from [Quirks-Dev](Quirks-Dev), [Quirks](Quirks), [Home](Home), [Layout](Layout)
- Note `wiki-sync` / `quality` workflows on [Layout](Layout)
- Add this wiki CHANGELOG page
