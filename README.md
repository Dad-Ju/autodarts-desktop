# Autodarts board kiosk

Installer for a Debian, Ubuntu, or Raspberry Pi OS machine that runs the Autodarts board. Chromium opens the local board page at `http://127.0.0.1:3180` until the board has an id, an API key, and reports itself connected. After that it opens [play.autodarts.com](https://play.autodarts.com), including on later boots.

Closing Chrome leaves a small desktop. The desktop has shortcuts and a bottom bar with the board state, CPU, temperature, memory, Wi-Fi, volume, and Bluetooth. Boot updates the board. When `REPO_URL` is set, boot also fast-forwards this tree from GitHub.

## Install

Run as root, or with sudo, from a checkout of this directory:

```bash
sudo ./setup.sh
sudo ./setup.sh --user pi
sudo ./setup.sh --ax900 --mt7601u --uvc --darts-hub
sudo ./setup.sh --beta
sudo ./setup.sh --repo-url git@github.com:OWNER/autodarts-runner.git
```

`--user` is the account that owns the board and the screen. If you omit it, the account that invoked sudo is used. Root is never the kiosk user.

Then reboot:

```bash
sudo reboot
```

On a new board, Chrome stays on the local page until setup is saved and the board is connected, then switches to the play site by itself. The same terminal screen the official installer describes is also available over SSH:

```bash
sudo -u KIOSK_USER -- /home/KIOSK_USER/.local/bin/autodarts
```

Stop the background service first if it is already running, or the screen and the service will both try to use the cameras. Start it again when the terminal closes:

```bash
sudo -u KIOSK_USER -- env XDG_RUNTIME_DIR=/run/user/$(id -u KIOSK_USER) systemctl --user start autodarts
```

## Installer ISO

`iso/build-iso.sh` rebuilds a Debian 13 netinst with this tree embedded. The Debian image and its checksum are pinned in `iso/debian-netinst.pin`. The installer asks for the language, the keyboard layout, the disk to erase, and the root password. It creates `dartsuser` with that password thrown away and the account locked. The time zone stays Europe/Berlin.

Build it on a machine with `xorriso` (Debian package `xorriso`, Arch package `libisoburn`):

```bash
./iso/build-iso.sh
./iso/build-iso.sh --ax900 --mt7601u --uvc --darts-hub
```

`--ax900`, `--mt7601u`, `--beta`, `--uvc`, and `--darts-hub` are written into the image. First boot passes those flags to `setup.sh`. A flag you leave out is not installed. The same flags work on `setup.sh` when you install onto a Debian system you already have.

The image is written to `iso/out/`. Its name follows the Debian file, so the pin below produces `autodarts-13.8.0-amd64-netinst.iso`. Write it to a USB disk, after checking the device with `lsblk`:

```bash
sudo dd if=iso/out/autodarts-13.8.0-amd64-netinst.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

The build needs `curl`, `xorriso`, `gzip`, `cpio`, `sha256sum`, and `python3`. `iso/cache/` keeps the downloaded netinst. `iso/work/` and `iso/out/` are rebuild products. All three stay out of git.

### Build on Windows

`iso/windows/Build-AutodartsIso.ps1` does the same rebuild on Windows without WSL. It downloads the pinned netinst, applies the same boot patch rules, and writes the hybrid ISO with pinned tools fetched on first run into `iso/windows/tools/` (see `iso/windows/tools.pin`). No extra runtime is required for the default path.

From a Git clone or a GitHub ZIP download, extract/open the repo and start from the root:

- Double-click `build-iso-windows.cmd`, or
- run this in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\iso\windows\Build-AutodartsIso.ps1 -Gui
```

On startup, the app checks whether `iso/out/autodarts-<pinned-netinst>.iso` already exists:

- if it exists, it asks whether to write that ISO to USB
- if it does not exist, it starts a new ISO build

USB media is optional. Building an ISO does not require a USB stick.

The window has checkboxes for `--ax900`, `--mt7601u`, `--uvc`, `--darts-hub`, and `--beta`, plus **Build ISO**, **Flash USB**, and **Build and flash**. CLI works too:

```powershell
.\Build-AutodartsIso.ps1 -Ax900 -Mt7601u -Uvc -DartsHub
.\Build-AutodartsIso.ps1 -ListDrives
.\Build-AutodartsIso.ps1 -ListDrives -IncludeFixedDisks
.\Build-AutodartsIso.ps1 -SkipBuild -FlashDrive 1
```

Flashing erases the chosen disk and needs administrator rights once. By default only USB/SD disks are offered. The GUI has an advanced toggle to include non-removable disks (for labs/VMs), and those selections require an extra confirmation. System and boot disks are always refused. The finished ISO is still under `iso/out/`, same name as on Linux.

### A newer Debian netinst

`iso/debian-netinst.pin` is the only place that names the Debian image. `iso/build-iso.sh` reads it, downloads `SHA256SUMS` from that directory, and refuses to continue unless the published file contains the pinned checksum. A newer point release is a new pin. The rest of the build stays the same.

Debian publishes each image under `https://cdimage.debian.org/debian-cd/VERSION/amd64/iso-cd/`. For 13.9.0 that directory contains `debian-13.9.0-amd64-netinst.iso` and `SHA256SUMS`. Take the checksum from the published list, not from a file you hashed yourself:

```bash
ver=13.9.0
base="https://cdimage.debian.org/debian-cd/${ver}/amd64/iso-cd"
curl -fsSL -o /tmp/SHA256SUMS "${base}/SHA256SUMS"
grep "debian-${ver}-amd64-netinst.iso$" /tmp/SHA256SUMS
```

The matching line has the checksum, two spaces, then the filename. Write those three fields into `iso/debian-netinst.pin`. Lines starting with `#` are ignored.

```
file=debian-13.9.0-amd64-netinst.iso
sha256=the checksum from SHA256SUMS
url=https://cdimage.debian.org/debian-cd/13.9.0/amd64/iso-cd
```

Then run `./iso/build-iso.sh` again, with the same flags as before. The script downloads the new netinst into `iso/cache/` and writes `iso/out/autodarts-13.9.0-amd64-netinst.iso`. A checksum that is not in the published `SHA256SUMS` stops the build. The previous cached image is left in place because its filename is different.

A new Debian release, rather than a new 13.x point release, also needs `d-i mirror/suite` in `iso/preseed.cfg` changed to that release's suite name. The build expects the usual netinst layout (`install.amd/`, `isolinux/txt.cfg`, `boot/grub/grub.cfg`) and stops if those paths are gone.

### Before you boot it

- Turn Secure Boot off in the firmware. This image does not enroll a machine-owner key. Debian's own bootloader is signed, but a kiosk that later loads a driver from outside Debian will not start that driver while Secure Boot is on.
- Internet is required for the install and the first setup. Ethernet is fine. A Wi-Fi card Debian already supports is fine too, and the installer asks for the network name and password when it finds one. An AX900 (AIC8800D80) or an MT7601U cannot be that connection: the driver and firmware are installed during the first setup, so use Ethernet for the install and the first setup when one of those is the only network card. The first boot downloads Debian packages, the Autodarts board program, the wallpapers, and AnyDesk. Darts-Hub, the AX900 driver, the MT7601U firmware, and the camera driver sources are downloaded only when the image was built with that flag.
- Boot the USB in UEFI mode. The disk you select is erased. The installer does not ask for another confirmation.
- You set the root password. That is the administrator login, on the console and over SSH.
- `dartsuser` has no password and is not in the `sudo` group. The screen logs that account in on tty1. After setup it may run only the network text interface and the update command as root, plus power and Wi-Fi actions through polkit. `reboot` and `shutdown` work in that user's shell. It cannot SSH in.

The first boot takes the screen and shows the setup progress. It does not wait at a login prompt. Audio is PipeWire. The PulseAudio daemon is removed so it does not fight the volume control, and Bluetooth audio uses PipeWire's BlueZ plugin. Chrome opens the local board page until the board is signed in and connected. A failed setup stays on that screen and is logged in `/var/log/autodarts-firstboot.log`. Reboot retries it. Ctrl+Alt+F2 is a root login if the screen needs a shell.

`--ax900` installs the AX900 (AIC8800D80) driver from the `legacy-mcu1` revision `3e9b91be1da35cb4d11556288b44c1b4d04f0670`. The stick cannot carry the install or the first setup, because this driver does not exist until the step finishes. Use Ethernet for both when an AX900 is the only network card. The adapter is often still its virtual CD during setup, so the driver is not loaded or probed then. The build also covers the newest installed kernel, because the header packages can pull a newer one than the kernel that is running. The reboot loads it. Later kernel updates build the driver only for the new kernel and leave the running one alone, so Wi-Fi stays up while the update installs. If that build fails, the next boot stays on the kernel that already has the driver. The firmware file has to be 327037 bytes. A different revision is refused, because the main-branch firmware leaves that adapter dead until it is unplugged. Secure Boot has to be off or the driver is skipped.

`--mt7601u` installs `firmware-misc-nonfree` for an MT7601U stick. That firmware is not available until this step finishes, so use Ethernet for the install and the first setup when an MT7601U is the only network card.

`--uvc` builds the camera bandwidth helper, the patch Autodarts publishes for several Motion-JPEG cameras on one USB 2.0 bus. Secure Boot skips it. A later kernel update builds it for the new kernel and leaves the running driver loaded. The helper reserves 768 bytes for a compressed stream. It does not change the frame rate the camera itself produces.

`--darts-hub` installs Darts-Hub. `--beta` selects the Autodarts beta track.

To install onto a Debian system you already have, copy this directory there and run `sudo ./setup.sh --user NAME` instead of using this ISO.

The headless installer this uses puts the program in `~/.local/share/autodarts/` and links `~/.local/bin/autodarts` and `~/.local/bin/ad` to it. It does not write the board's sign-in, and it does not install a service or update the board by itself. This kiosk keeps that layout. It adds a user service that runs `autodarts run`, so the local page is available at boot, and it stops that service before `autodarts update` replaces the program. The installed board checked against that installer is 2.1.1, with both links in place, and it is already signed in and connected, so this desktop opens the play site.

## Tested device

The screenshots and the 30 fps camera check are from this machine. The image that matches it is built with `--ax900 --mt7601u --uvc --darts-hub`.

| | |
| --- | --- |
| Computer | Fujitsu ESPRIMO Q520, board D3223-A1 |
| CPU | Intel Core i5-4590T, 4 cores, 2.00 GHz, up to 3.0 GHz |
| Memory | 8 GB |
| Graphics | Intel HD Graphics 4600 |
| Display | 1920×1080 over HDMI |
| Disk | Samsung MZ7TE128HMGR, 128 GB SATA SSD |
| System | Debian 13 (trixie), kernel 6.12.118+deb13-amd64, UEFI, Secure Boot off |
| Wi-Fi | UGREEN AX900 stick, AIC8800D80 (`a69c:8d81`), on the USB 2.0 bus |
| Cameras | Three OV9732 modules on Realtek `0bda:5844`, Motion-JPEG 1280×720. 30 fps with the LED ring on |
| Also on that USB bus | Rapoo 2.4 GHz receiver, Realtek RTS5129 card reader |

## Desktop

The desktop after Chrome is closed. Play, Board, Darts-Hub, and Tools stay in that order, with the status bar along the bottom.

![Desktop](share/screenshots/desktop.png)

Chrome on the local board page. The status bar stays visible under the window.

![Board](share/screenshots/board.png)

Tools holds Terminal, AnyDesk, Diagnostics, Update, and Display.

![Tools](share/screenshots/tools.png)

The title-bar buttons close, minimize, and maximize a window. Alt+F4 or Ctrl+Alt+W also closes the focused window. Chrome stays closed. Ctrl+Alt+F2 is a text login.

| Shortcut | Action |
| --- | --- |
| Play | Play site once the board is set up. Before that, the local board page. An open window is reused |
| Board | Local board page at http://127.0.0.1:3180, in the Chrome window that is already open |
| Darts-Hub | Extension manager, directly under Board, on the default profile. The setup assistant stays closed. Open it later from the menu inside Darts-Hub to add other tools. Once the board has an id, darts-caller receives that id (`-B`) and `~/autodarts/darts-caller-speaker` as its media path (`-M`). A value already filled in is left as it is. The icon is the one Darts-Hub ships |
| Tools | Folder with Terminal, AnyDesk, Diagnostics, Update, and Display |
| Diagnostics / Diagnose | Builds a redacted support zip. Asks what to collect, then whether to upload |
| Display / Bildschirm | Turns the monitor. Landscape, portrait left, portrait right, or upside down. The choice is kept |
| Chrome Restart / Chrome Neustarten | Close Chromium if it is open, then open the play page |
| Restart / Neustarten, Shutdown / Herunterfahren | Power actions, no password |

Diagnostics lives in Tools as Diagnostics / Diagnose. It asks what to collect (`all`, `autodarts`, or `dartshub`; `darthub` is accepted as an alias) and the prompts follow the system language (German when `LANG` starts with `de_`). Before any upload it warns that [logs.juu.run](https://logs.juu.run/) is a third-party PrivateBin server. Data is encrypted on the machine first. If you upload, the local copy is deleted and you get a short Shlink URL on `logs.juu.run`; that link is case-sensitive and will not be shown again, so copy it immediately. If you skip, a `.zip` stays in `~/Tools/diagnostics/` for SSH/SFTP or your own upload. CLI: `autodarts-diagnostics`, with `--mode` and `--upload` / `--no-upload`. Public IPs, obvious token/password fields, and email addresses are redacted; private/local IPs stay.

Update installs available apt packages, drops the package cache, and removes packages that are no longer needed. Debian keeps the running kernel and the newest one. It replaces the board only when that check downloads a newer release, then restarts the board. Each boot also caps the system journal, rotates the kiosk logs, clears temporary files and crash dumps, and trims Chromium's cache when it grows past 200 MB. Saved sign-in and the board calibration stay.

The firewall drops new connections from the network. SSH and ping still answer. DHCP and the machine's own outbound traffic, including the board service, AnyDesk, and updates, are allowed. The local board page is only reachable on the machine itself. Terminal, AnyDesk, Diagnostics, Update, and Display are in that folder. Display keeps the monitor rotation, including a vertical mount, and applies it again at the next login. AnyDesk also starts in the tray with the desktop.

Play, Board, Darts-Hub, and Tools keep those names in every language. On a German install the other names are Diagnose, Chrome Neustarten, Neustarten, and Herunterfahren. Any other language uses Diagnostics, Chrome Restart, Restart, and Shutdown. The icons sit in that order. There is no wastebasket on the desktop. Play uses the Autodarts mark from the aqua logo, without the wordmark. The right-click menu uses the same names.

The bottom bar shows a board light, CPU load, CPU temperature, memory load, the hostname, and the IP address. The light is red when the board is stopped, purple while it is calibrating, and green while it is running. Click the light to open the local board page. Wi-Fi, volume, and Bluetooth are the tray icons on the right. The volume icon is a slider for the analog jack. Right-click it and choose Settings to see the sound cards. The Wi-Fi icon joins a network.

Each boot picks the next official landscape wallpaper from the Autodarts community assets and keeps it until the next boot. The boot menu waits 2 seconds. The dartboard wallpaper is the splash until the desktop starts. Chrome opens maximized, and its window is at least 960 by 640, which Autodarts needs.

Chromium keeps one profile at `~/.config/autodarts-kiosk-chromium`. Passwords, cookies, and history stay there across reboots. A forced stop does not ask to restore the session: the launcher marks the profile as a clean exit and chooses the page itself.

Fullscreen Chrome covers the bar. Closing Chrome brings it back.

NetworkManager is enabled for the next reboot when it is not already running. The connection used for the install is left up.

## Boot

`/etc/autodarts-runner.env` holds `KIOSK_USER`, `PLAY_URL`, `REPO_URL`, and `TRACK`.

On boot, `autodarts-runner.service` runs `setup.sh boot`. That fast-forwards `/opt/autodarts-runner` when `REPO_URL` is set and the pull is a fast-forward, then runs `autodarts update`. A failed pull or a failed board update still starts the board. Package installs happen only when you run `setup.sh` again by hand.

`REPO_URL` stays empty until this project has a GitHub remote. SSH hosts, users, and keys are not stored in this repo.

## Flags

| Flag | Effect |
| --- | --- |
| `--beta` | Install the Autodarts beta track. `iso/build-iso.sh` accepts the same flag |
| `--uvc` | Camera bandwidth helper. Builds a kernel module. Secure Boot skips it |
| `--darts-hub` | Darts-Hub, the Autodarts extension manager, plus a desktop icon |
| `--ax900` | AX900 (AIC8800D80) driver. Secure Boot skips it |
| `--mt7601u` | MT7601U firmware |
| `--play-url URL` | Page the kiosk opens |
| `--repo-url URL` | Git URL used on later boots |

## Files in this repo

| Path | Role |
| --- | --- |
| `setup.sh` | Argument parsing, then setup or boot |
| `modules/common.sh` | Logging, root check, user switching, env file |
| `modules/board.sh` | Headless Autodarts install and user services |
| `modules/kiosk.sh` | Packages, tty1 autologin, Openbox session, log rotation, and boot cleanup |
| `modules/harden.sh` | Firewall, network sysctl, and SSH limits |
| `modules/browser.sh` | Chromium policy and profile directory |
| `modules/desktop.sh` | Desktop icons, menu actions, reboot and shutdown permission |
| `modules/status.sh` | Installs the bottom bar and the board-state icons |
| `modules/network.sh` | NetworkManager and passwordless `nmtui` |
| `modules/wifi.sh` | MT7601U firmware with `--mt7601u`, and the AX900 driver with `--ax900` |
| `modules/update.sh` | Copies the tree to `/opt/autodarts-runner` and the boot service |
| `modules/plugins.sh` | Camera bandwidth helper with `--uvc`, and Darts-Hub with `--darts-hub` |
| `bin/autodarts-uvc` | Builds the patched camera driver and rebuilds it for a new kernel |
| `bin/autodarts-chrome` | Opens Chromium, or the given page in the window that is already running |
| `bin/autodarts-board` | Board screen, with the service stopped while it is open |
| `bin/autodarts-network` | `nmtui`, kept for a text console |
| `bin/autodarts-power` | Reboot or shutdown |
| `bin/autodarts-status` | Older text readout, no longer started |
| `bin/autodarts-panel-board` | Board light for the bar |
| `bin/autodarts-panel-stats` | CPU, temperature, and memory for the bar |
| `bin/autodarts-panel-host` | Hostname and IP address for the bar |
| `bin/autodarts-anydesk` | Starts AnyDesk in the tray |
| `bin/autodarts-update` | Apt upgrade, then the board when a newer release is available |
| `bin/autodarts-diagnostics` | Tools diagnostics: redacted zip, optional PrivateBin upload to logs.juu.run |
| `bin/autodarts-wallpaper` | Next community wallpaper |
| `bin/autodarts-display` | Turns the monitor and keeps the choice |
| `bin/autodarts-maintain` | Journal cap, log rotation, and boot cleanup |
| `bin/autodarts-aic8800-dkms` | Builds the AX900 driver for a new kernel |
| `iso/build-iso.sh` | Rebuilds the Debian netinst with this tree embedded |
| `iso/patch-boot.py` | Rewrites isolinux and grub for the Autodarts install entry |
| `iso/windows/Build-AutodartsIso.ps1` | Same rebuild on Windows, with an optional USB flash UI |
| `build-iso-windows.cmd` | Double-click launcher from repo root for the Windows ISO builder |
| `share/` | Openbox, pcmanfm, tint2, xinit, icons, and the Chromium policy template |
| `share/screenshots/` | Desktop, board page, and Tools, from a running kiosk |

On the machine, `setup.sh` is also linked from `/usr/local/sbin/autodarts-runner`, and `bin/*` is linked from `/usr/local/bin`.

## External sources

| Source | URL | When |
| --- | --- | --- |
| Autodarts headless installer | https://autodarts.sh/sh/install.sh | Every setup, with `--headless`. `--beta` is added on that track. A refused download, including HTTP 521, is retried. The board does not update itself; boot and the Update shortcut run `autodarts update` |
| Autodarts install docs | https://autodarts.diy/getting-started/installation/ | Reference only. Not downloaded |
| Play page | https://play.autodarts.com | Chromium start page after the board is connected. `--play-url` overrides it |
| Local board page | http://127.0.0.1:3180 | Chromium start page until the board id, API key, and a connected state are present |
| Community wallpapers | https://docs.autodarts.com/community-assets/ | Setup downloads the nine landscape images. Personal, non-commercial use |
| Play icon | https://docs.autodarts.com/downloads/community-assets/logos/winmau-autodarts-logo-aqua.svg | The mark only, with the wordmark removed. Personal, non-commercial use |
| UVC helper | https://get.autodarts.com/uvc | Only with `--uvc`. The same patch Autodarts publishes. A kernel update builds it again. Secure Boot skips it |
| Darts-Hub | https://github.com/lbormann/darts-hub | Only with `--darts-hub`. The installer fetched is https://get-add.arnes-design.de. A refused download is retried |
| This repo | `REPO_URL` in `/etc/autodarts-runner.env` | Boot, and only after you set it |
| AX900 driver | https://github.com/shenmintao/aic8800d80 | Only with `--ax900`. AIC8800D80, commit `3e9b91be1da35cb4d11556288b44c1b4d04f0670` on `legacy-mcu1`. Needs internet during setup, and Secure Boot off. The stick itself cannot provide that connection yet |
| MT7601U firmware | Debian package `firmware-misc-nonfree` | Only with `--mt7601u`, from the `non-free-firmware` component |
| Windows xorriso bundle | https://github.com/PeyTy/xorriso-exe-for-windows | First Windows ISO build. Pinned in `iso/windows/tools.pin`, unpacked into `iso/windows/tools/` |
| Diagnostics paste host | https://logs.juu.run/ | Optional upload from Tools → Diagnostics. PrivateBin under `/past/`, short links via Shlink. Third-party server; link is case-sensitive and shown once |

Packages come from the machine's apt repositories: Chromium (`chromium`, or `chromium-browser` when that is the real package), Openbox, pcmanfm, xterm, tint2, NetworkManager, nm-applet, Volume Icon, Blueman, xfce4-terminal, and PipeWire. AnyDesk comes from AnyDesk's own apt repository.

## License

This project is free software under the GNU General Public License, version 3 or any later version (`GPL-3.0-or-later`). The terms are in `LICENSE`.

Programs the setup downloads keep their own licenses. That includes the Linux camera driver sources, the AX900 driver, Autodarts, and Darts-Hub.
