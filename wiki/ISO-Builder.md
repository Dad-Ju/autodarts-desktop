# ISO Builder

[Home](Home) · [Install](Install) · [Quirks](Quirks) · [Developing](Developing)

One page for Linux (amd64 ISO + Pi image) and Windows (amd64 ISO). Builders produce **slim bootstrap** installers: firstboot + `kiosk.flags` + preseed — **not** the full kiosk tree. Firstboot clones `--repo-url` and runs `setup.sh`. **Recommended Quirks** appear on the first graphical session.

## What you get

| Artifact | Base | Output |
| --- | --- | --- |
| amd64 PC | Debian netinst (pinned in `iso/debian-netinst-amd64.pin`) | `iso/out/ad-kiosk-<ver>-amd64-netinst.iso` |
| Raspberry Pi 4/5 | Raspberry Pi OS Lite 64-bit (`iso/raspios-lite-arm64.pin`) | `iso/out/ad-kiosk-<ver>-pi-arm64-lite.img[.xz]` |
| Checksums | — | `iso/out/SHA256SUMS` |

**On the medium:** `preseed.cfg`, `late.sh`, `firstboot.sh`, service unit, `kiosk.flags` (default `--repo-url` → `dartflight-labs/ad-kiosk`).

- Optional bake flags (`--ax900`, `--mt7601u`, `--uvc`, `--darts-hub`, `--beta`, `--repo-url`) for lab images
- `iso/cache/`, `iso/work/`, and `iso/out/` stay out of git
- Rebuild installers when `iso/` bootstrap changes — not for ordinary app commits (firstboot always pulls current repo)

**Users:** always download the **current** installer assets from Releases (or build locally). You do not need to know which git tag first shipped an ISO.

## CI (test, then release)

GitHub Action **`installer`**:

| Trigger | What happens |
| --- | --- |
| **Actions → installer → Run workflow** | **Always builds** (for testing or forced rebuild). Empty **attach_tag** → Actions artifacts (14 days). Set `attach_tag` to upload onto that Release (**drafts OK**). |
| **GitHub Release create / publish / prerelease** | Compares `iso/` to the last Release that already has an installer. **Unchanged → re-attach those same files** (no rebuild). **Changed (or first installer ever) → build `--both` and attach.** |

So small app tags (`v1.2.1`) without `iso/` edits do **not** spend CI rebuilding ISOs; they just carry the current installer bits. Rebuild only when the image content actually changes (or you force via Actions).

**Draft vs published:** a Release is **draft** (maintainers only) or **published** (public). Drafts can hold assets. Preferred loop when `iso/` changed: dispatch build → test artifacts → `attach_tag` onto a draft → Publish.

## When maintainers rebuild

Rebuild and publish when a PR checks **Installer rebuild required** (see PR template), typically:

- Changes under `iso/` (preseed, firstboot, pins, Pi bake, late.sh)
- Session/bootstrap that ships on the installer (firstboot contract, getty↔xsession on the image)
- Pin bumps (new Debian / Pi OS Lite point release)

**Do not** rebuild for Settings-only, quirks-catalog, soft migrations, or docs-only. Publishing a Release (or dispatch + `attach_tag`) refreshes the **current** installer assets via CI.

Verify:

```bash
cd iso/out && sha256sum -c SHA256SUMS
```

## Linux

Needs `curl`, `xorriso` (Debian `xorriso` / Arch `libisoburn`), `gzip`, `cpio`, `sha256sum`, `python3`. Pi bake also needs `xz`, `losetup`, and **root**.

```bash
./iso/build-iso.sh              # amd64 only
./iso/build-iso.sh --arm64      # Pi Lite image only
./iso/build-iso.sh --both       # both + SHA256SUMS
./iso/build-iso.sh --repo-url https://github.com/YOUR/fork.git
# Preseed quirks only when you intentionally want them baked in:
./iso/build-iso.sh --uvc --darts-hub
```

Flash amd64 (check the device with `lsblk` first):

```bash
sudo dd if=iso/out/ad-kiosk-*-amd64-netinst.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

Flash Pi with [Raspberry Pi Imager](https://www.raspberrypi.com/software/) (custom image) or `dd` the `.img` / `.img.xz`.

## Windows

No WSL required. Double-click `build-iso-windows.cmd`, or:

```powershell
powershell -ExecutionPolicy Bypass -File .\iso\windows\Build-AutodartsIso.ps1 -Gui
```

Pinned `xorriso` tools land in `iso/windows/tools/` on first run (`iso/windows/tools.pin`). Produces the **amd64** ISO under `iso/out/`. Pi images are Linux-only for now.

## First boot

1. UEFI (PC) or SD boot (Pi). Secure Boot off if you will load out-of-tree drivers (UVC, AX900).
2. Internet required (Ethernet recommended if a USB Wi-Fi quirk will be the only NIC).
3. Disk / card you select is erased (Debian installer) or already the flashed Pi image.
4. Console firstboot: network → apt → **git clone `--repo-url`** → `setup.sh` → reboot.
5. First desktop: **Recommended Quirks** (yad) → then Chrome board page (`3180`).
6. Progress / failures: `/var/log/autodarts-firstboot.log`. Reboot retries. Ctrl+Alt+F2 for a root shell.

Existing Debian / Pi OS without the installer: `sudo ./setup.sh` — see [Install](Install). Optional `--wizard` remains for TTY quirk pick on existing installs.

## Newer base images

- amd64: edit `iso/debian-netinst-amd64.pin` (`file`, `sha256` from Debian’s `SHA256SUMS`, `url`). Keep `iso/debian-netinst.pin` in sync for Windows. A new major suite also needs `d-i mirror/suite` in `iso/preseed.cfg`.
- Pi: edit `iso/raspios-lite-arm64.pin` from the published `.sha256` on downloads.raspberrypi.com. Prefer a Lite release on the same Debian major as the amd64 pin when practical.

## Related

- [Settings](Settings) — manage quirks after install
- [Quirks](Quirks) — what each builtin does
- [Developing](Developing) — how to test an installer safely
