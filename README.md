# Autodarts board kiosk

A lean Debian/Ubuntu/Raspberry Pi OS installer that turns a machine into an Autodarts board kiosk. Chromium opens the local board page at `http://127.0.0.1:3180` until the board is signed in and connected, then switches to [play.autodarts.com](https://play.autodarts.com).

**Community project** under [dartflight-labs](https://github.com/dartflight-labs) — not affiliated with Autodarts GmbH. The official Autodarts software and board live at [autodarts.io](https://autodarts.io) and [play.autodarts.com](https://play.autodarts.com); this kiosk only wraps a Linux desktop around them.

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

Desktop:

![Desktop](share/screenshots/desktop.png)

Tools (Terminal, AnyDesk, Settings, Editor, Chrome Restart, Diagnostics):

![Tools](share/screenshots/tools.png)

Settings → Versions (left nav, diagnostics):

![Settings Versions](share/screenshots/settings-versions.png)

Settings → Quirks (catalog channel, Advanced):

![Settings Quirks](share/screenshots/settings-quirks.png)

Settings → Display (click to rotate):

![Settings Display](share/screenshots/settings-display.png)

Board page with status bar:

![Board](share/screenshots/board.png)

## Version

**1.1.1 / updater-reexec** — migration ledger + updater re-exec, Tools/Editor soft refresh, mask ISO `getty@tty1` for X session; see [CHANGELOG](CHANGELOG.md). Prior **1.1.0** org [`dartflight-labs`](https://github.com/dartflight-labs) remotes.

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

On a new board, Chrome stays on the local page until setup is saved and the board is connected. More detail: [Install](https://github.com/dartflight-labs/ad-kiosk/wiki/Install).

## Installer

Always use the **current** installer downloads from [Releases](https://github.com/dartflight-labs/ad-kiosk/releases) (`ad-kiosk-*-amd64-netinst.iso`, Pi Lite `.img.xz`, `SHA256SUMS`). You do not need to match a particular app tag. CI rebuilds installers only when `iso/` changes (or via **Actions → installer**); other Releases reuse the same files.

Build locally:

```bash
./iso/build-iso.sh              # amd64 Debian netinst (default)
./iso/build-iso.sh --arm64      # Raspberry Pi OS Lite 64-bit image (root)
./iso/build-iso.sh --both       # both + iso/out/SHA256SUMS
```

Windows still builds the amd64 ISO via `build-iso-windows.cmd` / `iso/windows/Build-AutodartsIso.ps1`.

**Bootstrap installers** only ship firstboot + flags (not the full tree). Firstboot clones `--repo-url` (default `dartflight-labs/ad-kiosk`) and runs setup. No quirks baked in; first desktop shows **Recommended Quirks**. Optional bake flags remain for lab images.

Full flash, CI, and pin docs: [ISO Builder](https://github.com/dartflight-labs/ad-kiosk/wiki/ISO-Builder).

## Quirks

Extras that are not core kiosk config — USB Wi-Fi helpers, the camera bandwidth helper (UVC), Darts-Hub, and similar. Packages live in the **[kiosk-quirks](https://github.com/dartflight-labs/kiosk-quirks)** channel (`QUIRKS_URL` / `QUIRKS_REF`); pick them on first desktop (Recommended), under **Tools → Settings → Quirks**, or with `autodarts-quirks`. Each quirk declares CPU arches; incompatible ones are hidden and cannot be enabled.

Core Settings keep Play URL, board track (stable/beta), and the kiosk repo URL. Config **Export** / **Import** round-trip core settings, quirk configs, and the active quirk set (`~/Tools/export/`).

User guide: [Quirks](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks). Authors: [Quirks for developers](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks-Dev).

## Docs

| Doc | What |
| --- | --- |
| [Wiki Home](https://github.com/dartflight-labs/ad-kiosk/wiki) | Index |
| [Install](https://github.com/dartflight-labs/ad-kiosk/wiki/Install) | Setup details, SSH board CLI, tested device |
| [ISO Builder](https://github.com/dartflight-labs/ad-kiosk/wiki/ISO-Builder) | Linux + Windows ISO |
| [Desktop](https://github.com/dartflight-labs/ad-kiosk/wiki/Desktop) | Icons, Tools, status bar, boot/updates |
| [Settings](https://github.com/dartflight-labs/ad-kiosk/wiki/Settings) | Localhost Settings app |
| [Quirks](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks) | User-facing quirks |
| [Quirks-Dev](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks-Dev) | Writing / packaging quirks |
| [Layout](https://github.com/dartflight-labs/ad-kiosk/wiki/Layout) | Repo map |
| [Developing](https://github.com/dartflight-labs/ad-kiosk/wiki/Developing) | Contributor getting started + testing |
| [CHANGELOG.md](CHANGELOG.md) | Release history |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Issues and PRs |
| [AGENTS.md](AGENTS.md) | Rules for AI agents |

Wiki sources live in [`wiki/`](wiki/) in this repo.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE). Downloaded programs (Autodarts, Darts-Hub, camera/Wi-Fi drivers, …) keep their own licenses.
