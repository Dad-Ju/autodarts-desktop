# Desktop

[Home](Home) · [Settings](Settings) · [Quirks](Quirks)

Closing Chrome leaves a small desktop: Play, Board, power actions, Tools, and any quirk-owned icons (for example Darts-Hub). A status bar sits along the bottom.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| Play | Play site once the board is set up; otherwise local board page. Reuses an open window |
| Board | Local board page `http://127.0.0.1:3180` |
| Tools | Folder: Terminal, AnyDesk, Settings, Editor, Chrome Restart, Diagnostics |
| Chrome Restart | Close Chromium if open, then open Play |
| Restart / Shutdown | Power actions, no password |

Quirk launchers may appear on the desktop via owned drop-ins — not in the short Openbox menu. That menu stays: Play, Settings, Chrome Restart, Restart, Shutdown.

German installs use Einstellungen, Chrome Neustarten, Diagnose, Neustarten, Herunterfahren for the localized names. Play, Board, and Tools keep those English names.

## Tools

- **Settings** — localhost Chromium app ([Settings](Settings))
- **Diagnostics** — redacted support zip; optional upload to [logs.juu.run](https://logs.juu.run/) (third-party PrivateBin; link shown once). Kept separate so you can still collect logs if Settings is broken. CLI: `autodarts-diagnostics`
- **AnyDesk** — also starts in the tray
- **Editor** — Mousepad (small GUI text editor; open exports under `Tools/export/`)
- **Terminal**, **Chrome Restart**

Display rotation and system update live in Settings, not as separate Tools entries. Config exports land in `~/Tools/export/` with an `exported_at` timestamp.

## Status bar

Board light (red stopped / purple calibrating / green running — click opens the board page), CPU, temperature, memory, hostname, IP. Tray: Wi-Fi, volume, Bluetooth.

## Session (X11)

The desktop is **X11 / Openbox**, not Wayland. It runs as `autodarts-xsession.service` so logind reports `Type=x11` (needed for **AnyDesk** incoming sessions). Legacy getty autologin + `startx` from `.profile` left `Type=tty`, which AnyDesk mislabels as an unsupported display server.

GUI prompts use **yad** through `autodarts-dialog` (opens centered). Diagnostics in Tools/Settings uses the terminal TUI when possible.

## Boot and updates

`/etc/autodarts-runner.env` holds `KIOSK_USER`, `PLAY_URL`, `REPO_URL`, `TRACK`, plus legacy flags that boot may promote into quirks once.

Root [`VERSION`](https://github.com/dartflight-labs/ad-kiosk/blob/main/VERSION) is `MAJOR.MINOR.PATCH`. On boot, `setup.sh boot`:

- Session unit: `autodarts-xsession.service` (logind `Type=x11`). Soft apply **masks** `getty@tty1` (ISO drop-ins removed) and starts the X session so tty1 is not left on a text login.
- **PATCH / MINOR** — checkout; run any [`migrations/`](https://github.com/dartflight-labs/ad-kiosk/tree/main/migrations) **missing** from `/var/lib/autodarts-runner/migrations.done`; soft apply. Fresh setup **seeds** the ledger so shipped scripts are skipped on new boards. If `update.sh` changed in the pull, apply re-execs once under the new updater.
- **MAJOR (2.x+)** — pending flag; confirm in Settings (or boot dialog); next reboot runs pending migrations then full setup
- Then update enabled quirks and the Autodarts board

Default `REPO_URL` is `https://github.com/dartflight-labs/ad-kiosk.git` (legacy `…/autodarts-desktop.git` is rewritten on update). Forks: `--repo-url` at setup/ISO or Settings → Config.

Maintenance each boot: journal cap, log rotation, temp/crash cleanup, Chromium cache trim past 200 MB. Sign-in and calibration stay.

## Related

- [Install](Install) · [ISO-Builder](ISO-Builder) · [Layout](Layout)
