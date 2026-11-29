# Autodarts board kiosk

Installer for a Debian, Ubuntu, or Raspberry Pi OS machine that runs the Autodarts board. Chromium opens the local board page at `http://127.0.0.1:3180` until the board has an id, an API key, and reports itself connected. After that it opens [play.autodarts.com](https://play.autodarts.com), including on later boots.

Closing Chrome leaves a small desktop. The desktop has shortcuts and a bottom bar with the board state, CPU, temperature, memory, Wi-Fi, volume, and Bluetooth. Boot updates the board. When `REPO_URL` is set, boot also fast-forwards this tree from GitHub.

## Install

Run as root, or with sudo, from a checkout of this directory:

```bash
sudo ./setup.sh
sudo ./setup.sh --user pi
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
```

The image is written to `iso/out/`. Write it to a USB disk, after checking the device with `lsblk`:

```bash
sudo dd if=iso/out/autodarts-13.8.0-amd64-netinst.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

### Before you boot it

- Turn Secure Boot off in the firmware. This image does not enroll a machine-owner key. Debian's own bootloader is signed, but a kiosk that later loads a driver from outside Debian will not start that driver while Secure Boot is on.
- Plug in ethernet. The Debian installer does not set up Wi-Fi. The first boot downloads Debian packages, the Autodarts board program, Darts-Hub, the wallpapers, AnyDesk, the UGREEN AX900 driver, the MT7601U firmware, and the camera driver sources.
- Boot the USB in UEFI mode. The disk you select is erased. The installer does not ask for another confirmation.
- You set the root password. That is the administrator login, on the console and over SSH.
- `dartsuser` has no password and is not in the `sudo` group. The screen logs that account in on tty1. After setup it may run only the network text interface and the update command as root, plus power and Wi-Fi actions through polkit. `reboot` and `shutdown` work in that user's shell. It cannot SSH in.

The first boot takes the screen and shows the setup progress. It does not wait at a login prompt. That setup installs the UGREEN AX900 (AIC8800D80) driver from the `legacy-mcu1` revision `3e9b91be1da35cb4d11556288b44c1b4d04f0670`, and `firmware-misc-nonfree` for an MT7601U stick. The adapter is often still its virtual CD during setup, so the driver is not loaded or probed then. The build also covers the newest installed kernel, because the header packages can pull a newer one than the kernel that is running. The reboot loads it. Later kernel updates build the driver only for the new kernel and leave the running one alone, so Wi-Fi stays up while the update installs. If that build fails, the next boot stays on the kernel that already has the driver. Audio is PipeWire. The PulseAudio daemon is removed so it does not fight the volume control, and Bluetooth audio uses PipeWire's BlueZ plugin. The AX900 firmware file has to be 327037 bytes. A different revision is refused, because the main-branch firmware leaves that adapter dead until it is unplugged. Secure Boot has to be off or that driver is skipped. The same boot builds the camera bandwidth helper, the patch Autodarts publishes for several Motion-JPEG cameras on one USB 2.0 bus. Secure Boot skips that too. A later kernel update builds it for the new kernel and leaves the running driver loaded. The helper reserves 768 bytes for a compressed stream. It does not change the frame rate the camera itself produces. Chrome opens the local board page until the board is signed in and connected. A failed setup stays on that screen and is logged in `/var/log/autodarts-firstboot.log`. Reboot retries it. Ctrl+Alt+F2 is a root login if the screen needs a shell.

To install onto a Debian system you already have, copy this directory there and run `sudo ./setup.sh --user NAME` instead of using this ISO.

The headless installer this uses puts the program in `~/.local/share/autodarts/` and links `~/.local/bin/autodarts` and `~/.local/bin/ad` to it. It does not write the board's sign-in, and it does not install a service or update the board by itself. This kiosk keeps that layout. It adds a user service that runs `autodarts run`, so the local page is available at boot, and it stops that service before `autodarts update` replaces the program. The installed board checked against that installer is 2.1.1, with both links in place, and it is already signed in and connected, so this desktop opens the play site.

## Desktop

The desktop after Chrome is closed. Play, Board, Darts-Hub, and Tools stay in that order, with the status bar along the bottom.

![Desktop](share/screenshots/desktop.png)

Chrome on the local board page. The status bar stays visible under the window.

![Board](share/screenshots/board.png)

Tools holds Terminal, AnyDesk, Update, and Display.

![Tools](share/screenshots/tools.png)

The title-bar buttons close, minimize, and maximize a window. Alt+F4 or Ctrl+Alt+W also closes the focused window. Chrome stays closed. Ctrl+Alt+F2 is a text login.

| Shortcut | Action |
| --- | --- |
| Play | Play site once the board is set up. Before that, the local board page. An open window is reused |
| Board | Local board page at http://127.0.0.1:3180, in the Chrome window that is already open |
| Darts-Hub | Extension manager, directly under Board, on the default profile. The setup assistant stays closed. Open it later from the menu inside Darts-Hub to add other tools. Once the board has an id, darts-caller receives that id (`-B`) and `~/autodarts/darts-caller-speaker` as its media path (`-M`). A value already filled in is left as it is. The icon is the one Darts-Hub ships |
| Tools | Folder with Terminal, AnyDesk, Update, and Display |
| Display / Bildschirm | Turns the monitor. Landscape, portrait left, portrait right, or upside down. The choice is kept |
| Chrome Restart / Chrome Neustarten | Close Chromium if it is open, then open the play page |
| Restart / Neustarten, Shutdown / Herunterfahren | Power actions, no password |

Update installs available apt packages, drops the package cache, and removes packages that are no longer needed. Debian keeps the running kernel and the newest one. It replaces the board only when that check downloads a newer release, then restarts the board. Each boot also caps the system journal, rotates the kiosk logs, clears temporary files and crash dumps, and trims Chromium's cache when it grows past 200 MB. Saved sign-in and the board calibration stay.

The firewall drops new connections from the network. SSH and ping still answer. DHCP and the machine's own outbound traffic, including the board service, AnyDesk, and updates, are allowed. The local board page is only reachable on the machine itself. Terminal, AnyDesk, Update, and Display are in that folder. Display keeps the monitor rotation, including a vertical mount, and applies it again at the next login. AnyDesk also starts in the tray with the desktop.

Play, Board, Darts-Hub, and Tools keep those names in every language. On a German install the other names are Chrome Neustarten, Neustarten, and Herunterfahren. Any other language uses Chrome Restart, Restart, and Shutdown. The icons sit in that order. There is no wastebasket on the desktop. Play uses the Autodarts mark from the aqua logo, without the wordmark. The right-click menu uses the same names.

The bottom bar shows a board light, CPU load, CPU temperature, memory load, the hostname, and the IP address. The light is red when the board is stopped, purple while it is calibrating, and green while it is running. Click the light to open the local board page. Wi-Fi, volume, and Bluetooth are the tray icons on the right. The volume icon is a slider for the analog jack. Right-click it and choose Einstellungen to see the sound cards. The kiosk user can join a network from the Wi-Fi icon without a password.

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
| `--beta` | Install the Autodarts beta track |
| `--uvc` | Accepted for older commands. Setup always installs the camera bandwidth helper unless Secure Boot is on |
| `--darts-hub` | Darts-Hub, the Autodarts extension manager, plus a desktop icon. The ISO passes this. A manual setup leaves it off unless you pass the flag |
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
| `modules/wifi.sh` | MT7601U firmware and the UGREEN AX900 driver, downloaded during setup |
| `modules/update.sh` | Copies the tree to `/opt/autodarts-runner` and the boot service |
| `modules/plugins.sh` | Camera bandwidth helper and optional Darts-Hub |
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
| `bin/autodarts-wallpaper` | Next community wallpaper |
| `bin/autodarts-display` | Turns the monitor and keeps the choice |
| `bin/autodarts-maintain` | Journal cap, log rotation, and boot cleanup |
| `bin/autodarts-aic8800-dkms` | Builds the AX900 driver for a new kernel |
| `iso/build-iso.sh` | Rebuilds the Debian netinst with this tree embedded |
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
| UVC helper | https://get.autodarts.com/uvc | The same patch Autodarts publishes. Setup builds it, and a kernel update builds it again. Secure Boot skips it |
| Darts-Hub | https://github.com/lbormann/darts-hub | The ISO installs it. A manual setup only with `--darts-hub`. The installer fetched is https://get-add.arnes-design.de. A refused download is retried |
| This repo | `REPO_URL` in `/etc/autodarts-runner.env` | Boot, and only after you set it |
| UGREEN AX900 driver | https://github.com/shenmintao/aic8800d80 | Setup, commit `3e9b91be1da35cb4d11556288b44c1b4d04f0670` on `legacy-mcu1`. Needs ethernet and Secure Boot off |
| MT7601U firmware | Debian package `firmware-misc-nonfree` | Setup, from the `non-free-firmware` component |

Packages come from the machine's apt repositories: Chromium (`chromium`, or `chromium-browser` when that is the real package), Openbox, pcmanfm, xterm, tint2, NetworkManager, nm-applet, Volume Icon, Blueman, xfce4-terminal, and PipeWire. AnyDesk comes from AnyDesk's own apt repository.
