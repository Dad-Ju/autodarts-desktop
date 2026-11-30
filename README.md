# Autodarts board kiosk

A lean Debian/Ubuntu/Raspberry Pi OS installer that turns a machine into an Autodarts board kiosk. Chromium opens the local board page at `http://127.0.0.1:3180` until the board is signed in and connected, then switches to [play.autodarts.com](https://play.autodarts.com).

## Contents

- [Why this exists](#why-this-exists)
- [Screenshots](#screenshots)
- [Version](#version)
- [Quickstart](#quickstart)
- [Installer ISO](#installer-iso)
- [Quirks](#quirks)
- [Docs](#docs)
- [License](#license)

## Why this exists

Friends should be able to power the box on and play Autodarts — without learning Linux first. The machine has one job: the board and the play site.

It is deliberately slim (roughly **4 GB** of disk in use, not a full desktop or a Windows install), so it runs well on older PCs that are not Windows 11–compatible. Boot keeps the system tidy: journals are capped, caches are trimmed, and apt drops what is no longer needed. Chrome starts on the local board page and moves to play by itself once the board is ready. AnyDesk is there for remote help. Built with AI assistance; more zero-touch work (for example Debian release upgrades) is planned later.

## Screenshots

Desktop and Tools (Terminal, AnyDesk, Settings, Chrome Restart, Diagnostics):

![Desktop and Tools](share/screenshots/tools.png)

Settings → Versions:

![Settings Versions](share/screenshots/settings-versions.png)

Settings → Quirks:

![Settings Quirks](share/screenshots/settings-quirks.png)

Board page with status bar:

![Board](share/screenshots/board.png)

## Version

**1.0.1 / swiftshader** — builtin `chromium-swiftshader` quirk for VM / software WebGL2; see [CHANGELOG](CHANGELOG.md).

See [CHANGELOG.md](CHANGELOG.md) for the full notes.

## Quickstart

From a checkout of this directory, as root or with sudo:

```bash
sudo ./setup.sh
sudo ./setup.sh --wizard          # interactive quirk picker
sudo ./setup.sh --user pi
sudo ./setup.sh --beta
sudo ./setup.sh --quirk uvc --quirk darts-hub
```

`--user` is the account that owns the board and the screen (never root). Then reboot:

```bash
sudo reboot
```

On a new board, Chrome stays on the local page until setup is saved and the board is connected. More detail: [Install](https://github.com/Dad-Ju/autodarts-desktop/wiki/Install).

## Installer ISO

`iso/build-iso.sh` (Linux) and `build-iso-windows.cmd` / `iso/windows/Build-AutodartsIso.ps1` (Windows) rebuild a pinned Debian netinst with this tree embedded.

**Default image bakes in no quirks.** First boot runs a console quirk wizard, then setup continues. Optional build flags still exist for preseeded lab images.

```bash
./iso/build-iso.sh
```

Full Linux + Windows build, flash, and pin docs: [ISO Builder](https://github.com/Dad-Ju/autodarts-desktop/wiki/ISO-Builder).

## Quirks

Extras that are not core kiosk config — USB Wi-Fi helpers, the camera bandwidth helper (UVC), Darts-Hub, and similar. Pick them in the first-setup wizard, later under **Tools → Settings → Quirks**, or with `autodarts-quirks`.

Core Settings keep Play URL, board track (stable/beta), and the kiosk repo URL.

User guide: [Quirks](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks). Authors: [Quirks for developers](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks-Dev). New packages: [ad-desktop-quirks](https://github.com/Dad-Ju/ad-desktop-quirks) template.

## Docs

| Doc | What |
| --- | --- |
| [Wiki Home](https://github.com/Dad-Ju/autodarts-desktop/wiki) | Index |
| [Install](https://github.com/Dad-Ju/autodarts-desktop/wiki/Install) | Setup details, SSH board CLI, tested device |
| [ISO Builder](https://github.com/Dad-Ju/autodarts-desktop/wiki/ISO-Builder) | Linux + Windows ISO |
| [Desktop](https://github.com/Dad-Ju/autodarts-desktop/wiki/Desktop) | Icons, Tools, status bar, boot/updates |
| [Settings](https://github.com/Dad-Ju/autodarts-desktop/wiki/Settings) | Localhost Settings app |
| [Quirks](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks) | User-facing quirks |
| [Quirks-Dev](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks-Dev) | Writing / packaging quirks |
| [Layout](https://github.com/Dad-Ju/autodarts-desktop/wiki/Layout) | Repo map |
| [Developing](https://github.com/Dad-Ju/autodarts-desktop/wiki/Developing) | Contributor getting started + testing |
| [CHANGELOG.md](CHANGELOG.md) | Release history |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Issues and PRs |
| [AGENTS.md](AGENTS.md) | Rules for AI agents |

Wiki sources live in [`wiki/`](wiki/) in this repo.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE). Downloaded programs (Autodarts, Darts-Hub, camera/Wi-Fi drivers, …) keep their own licenses.
