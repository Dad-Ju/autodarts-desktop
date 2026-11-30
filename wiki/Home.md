# Autodarts desktop wiki

Lean Autodarts board kiosk for Debian, Ubuntu, and Raspberry Pi OS. Friends power it on and play — no Linux course required.

**Current release:** [1.0.1 / swiftshader](https://github.com/Dad-Ju/autodarts-desktop/blob/main/CHANGELOG.md) — see the [README](https://github.com/Dad-Ju/autodarts-desktop#readme) for why, screenshots, and quickstart.

## Pages

| Page | For |
| --- | --- |
| [Install](Install) | Setup on an existing system, wizard, SSH board CLI |
| [ISO-Builder](ISO-Builder) | Linux + Windows ISO (vanilla by default; quirks on first boot) |
| [Desktop](Desktop) | Icons, Tools, status bar, boot and updates |
| [Settings](Settings) | Localhost Settings app (Versions, Quirks, Config, Display) |
| [Quirks](Quirks) | User guide for hardware / community extras |
| [Quirks-Dev](Quirks-Dev) | Package shape, catalog, API — for authors ([template](https://github.com/Dad-Ju/ad-desktop-quirks)) |
| [Layout](Layout) | Repository map and external sources |
| [Developing](Developing) | Contributor start + how to test |
| [CHANGELOG](CHANGELOG) | Wiki / docs-only history |

## Also in the repo

- Product [CHANGELOG.md](https://github.com/Dad-Ju/autodarts-desktop/blob/main/CHANGELOG.md)
- [CONTRIBUTING.md](https://github.com/Dad-Ju/autodarts-desktop/blob/main/CONTRIBUTING.md)
- [AGENTS.md](https://github.com/Dad-Ju/autodarts-desktop/blob/main/AGENTS.md)
- In-tree quirk contract: [`quirks/README.md`](https://github.com/Dad-Ju/autodarts-desktop/blob/main/quirks/README.md)

Wiki markdown is versioned under [`wiki/`](https://github.com/Dad-Ju/autodarts-desktop/tree/main/wiki). Pushes to `main` that touch `wiki/**` are published by the `wiki-sync` GitHub Action (local fallback: `./scripts/sync-wiki.sh`).
