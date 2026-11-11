# Autodarts board kiosk

Installer for a Debian, Ubuntu, or Raspberry Pi OS machine that runs the Autodarts board and opens [play.autodarts.com](https://play.autodarts.com) in a Chromium window.

Closing Chrome leaves a small desktop. The desktop has shortcuts, a live status readout, and a network screen. Boot updates the board. When `REPO_URL` is set, boot also fast-forwards this tree from GitHub.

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

Sign in and calibrate once. Current Autodarts has no browser Board Manager on port 3180. Use the **Board** icon, or from SSH:

```bash
sudo -u KIOSK_USER -- /home/KIOSK_USER/.local/bin/autodarts
```

Stop the background service first if it is already running, or the screen and the service will both try to use the cameras. The Board icon does that for you and starts the service again when the terminal closes.

## Desktop

Alt+F4 or Ctrl+Alt+W closes Chrome. It stays closed. Ctrl+Alt+F2 is a text login.

| Shortcut | Action |
| --- | --- |
| Play | Open https://play.autodarts.com |
| Board | Local board page at http://127.0.0.1:3180 |
| Restart Chrome | Close Chromium if it is open, then open the play page |
| Network | `nmtui` for Wi-Fi and Ethernet, no password |
| Reboot / Shutdown | Power actions, no password |

The same entries are on the right-click menu.

Chromium keeps one profile at `~/.config/autodarts-kiosk-chromium`. Passwords, cookies, and history stay there across reboots. A forced stop does not ask to restore the session: managed policy opens the play page, and the launcher marks the profile as a clean exit before every start.

The top-right readout shows hostname, IP address, CPU use, CPU temperature, RAM, and the installed board version. Fullscreen Chrome covers it.

NetworkManager is enabled for the next reboot when it is not already running. The connection used for the install is left up.

## Boot

`/etc/autodarts-runner.env` holds `KIOSK_USER`, `PLAY_URL`, `REPO_URL`, and `TRACK`.

On boot, `autodarts-runner.service` runs `setup.sh boot`. That fast-forwards `/opt/autodarts-runner` when `REPO_URL` is set and the pull is a fast-forward, then runs `autodarts update`. A failed pull or a failed board update still starts the board. Package installs happen only when you run `setup.sh` again by hand.

`REPO_URL` stays empty until this project has a GitHub remote. SSH hosts, users, and keys are not stored in this repo.

## Flags

| Flag | Effect |
| --- | --- |
| `--beta` | Install the Autodarts beta track |
| `--uvc` | Official USB camera bandwidth helper. Builds a kernel module. Does not work with Secure Boot |
| `--darts-hub` | Darts-Hub, the Autodarts extension manager, plus a desktop icon. Off unless you pass this |
| `--play-url URL` | Page the kiosk opens |
| `--repo-url URL` | Git URL used on later boots |

## Files in this repo

| Path | Role |
| --- | --- |
| `setup.sh` | Argument parsing, then setup or boot |
| `modules/common.sh` | Logging, root check, user switching, env file |
| `modules/board.sh` | Headless Autodarts install and user services |
| `modules/kiosk.sh` | Packages, tty1 autologin, Openbox session |
| `modules/browser.sh` | Chromium policy and profile directory |
| `modules/desktop.sh` | Desktop icons, menu actions, reboot and shutdown permission |
| `modules/status.sh` | Installs the Conky config |
| `modules/network.sh` | NetworkManager and passwordless `nmtui` |
| `modules/update.sh` | Copies the tree to `/opt/autodarts-runner` and the boot service |
| `modules/plugins.sh` | Optional UVC helper and Darts-Hub |
| `bin/autodarts-chrome` | One-shot Chromium launcher |
| `bin/autodarts-board` | Board screen, with the service stopped while it is open |
| `bin/autodarts-network` | `nmtui` |
| `bin/autodarts-power` | Reboot or shutdown |
| `bin/autodarts-status` | Text for the desktop readout |
| `share/` | Openbox, Conky, pcmanfm, xinit, and the Chromium policy template |

On the machine, `setup.sh` is also linked from `/usr/local/sbin/autodarts-runner`, and `bin/*` is linked from `/usr/local/bin`.

## External sources

| Source | URL | When |
| --- | --- | --- |
| Autodarts headless installer | https://autodarts.sh/sh/install.sh | Every setup, with `--headless`. `--beta` is added on that track. The board does not update itself; boot runs `autodarts update` |
| Autodarts install docs | https://autodarts.diy/getting-started/installation/ | Reference only. Not downloaded |
| Play page | https://play.autodarts.com | Chromium start page, unless `--play-url` overrides it |
| UVC helper | https://get.autodarts.com/uvc | Only with `--uvc` |
| Darts-Hub | https://github.com/lbormann/darts-hub | Only with `--darts-hub`. The installer fetched is https://get-add.arnes-design.de |
| This repo | `REPO_URL` in `/etc/autodarts-runner.env` | Boot, and only after you set it |

Packages come from the machine's apt repositories: Chromium (`chromium`, or `chromium-browser` when that is the real package), Openbox, pcmanfm, xterm, Conky, NetworkManager, and PipeWire.
