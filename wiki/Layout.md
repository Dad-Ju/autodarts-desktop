# Repository layout

[Home](Home) · [Developing](Developing) · [Quirks-Dev](Quirks-Dev)

| Path | Role |
| --- | --- |
| `setup.sh` | Args, setup / boot / wizard orchestration |
| `VERSION` | Kiosk semver `MAJOR.MINOR.PATCH` |
| `modules/` | Sourced installers (board, kiosk, desktop, quirks, update, …) |
| `modules/quirks.sh` | Catalog, state, enable/update |
| `bin/` | Runtime helpers linked into `/usr/local/bin` |
| `bin/autodarts-settings` / `autodarts-api` | Settings UI + localhost API |
| `bin/autodarts-quirks` | Quirk CLI |
| `bin/autodarts-first-setup-wizard` | Console quirk picker |
| `python/autodarts_runner/` | Config store + API |
| `share/` | Openbox, tint2, icons, policies, UI, config schemas |
| `share/ui/` | Settings pages + shared CSS |
| `share/config/` | Core schema + API docs |
| `quirks/` | Catalog + builtin packages |
| [ad-kiosk-quirks](https://github.com/Dad-Ju/ad-kiosk-quirks) | External GitHub template for new quirks |
| `migrations/` | Ordered one-shots; ledger `migrations.done` (seed on setup, run when missing) |
| `iso/` | Netinst rebuild, preseed, firstboot, Linux + Windows builders |
| `wiki/` | GitHub Wiki source (`wiki-sync` Action on `main`; local `scripts/sync-wiki.sh`) |
| `.github/workflows/` | `quality` CI + `wiki-sync` |
| `AGENTS.md` / `CONTRIBUTING.md` | Agent and human contributor rules |

On the machine: `setup.sh` → `/usr/local/sbin/autodarts-runner`; `bin/*` → `/usr/local/bin`.

## External sources (summary)

| Source | When |
| --- | --- |
| Autodarts headless installer (`autodarts.sh`) | Every setup |
| play.autodarts.com / `127.0.0.1:3180` | Chromium start pages |
| Community wallpapers / Play mark | Setup; personal non-commercial use |
| UVC helper (`get.autodarts.com/uvc`) | Quirk `uvc` |
| Darts-Hub installer | Quirk `darts-hub` |
| AIC8800D80 pin | Quirk `ax900` |
| `firmware-misc-nonfree` | Quirk `mt7601u` |
| Windows xorriso pin | First Windows ISO build |
| logs.juu.run | Optional diagnostics upload |

Full URLs and caveats stay in the modules/quirk packages; this table is orientation only.
