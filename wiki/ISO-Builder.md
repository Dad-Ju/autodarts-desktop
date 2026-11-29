# ISO Builder

[Home](Home) · [Install](Install) · [Quirks](Quirks)

One page for Linux and Windows. Both builders **produce an ISO** with this tree embedded. By default they do **not** bake quirk flags — first boot runs the quirk wizard, then `setup.sh`.

## What you get

- Debian 13 netinst (pinned in `iso/debian-netinst.pin`), hybrid ISO under `iso/out/`
- Installer asks language, keyboard, disk to erase, root password
- Creates locked `dartsuser` for the screen; time zone Europe/Berlin
- Default `iso/kiosk.flags` mainly carries `--repo-url` (public Dad-Ju remote unless you override)
- Optional bake flags (`--ax900`, `--mt7601u`, `--uvc`, `--darts-hub`, `--beta`, `--repo-url`) for preseeded lab images only

`iso/cache/`, `iso/work/`, and `iso/out/` stay out of git.

## Linux

Needs `curl`, `xorriso` (Debian `xorriso` / Arch `libisoburn`), `gzip`, `cpio`, `sha256sum`, `python3`.

```bash
./iso/build-iso.sh
./iso/build-iso.sh --repo-url https://github.com/YOUR/fork.git
# Preseed quirks only when you intentionally want them baked in:
./iso/build-iso.sh --uvc --darts-hub --ax900
```

Flash (check the device with `lsblk` first):

```bash
sudo dd if=iso/out/autodarts-13.8.0-amd64-netinst.iso of=/dev/sdX bs=4M conv=fsync status=progress
```

Exact ISO name follows the Debian pin (example above for `debian-13.8.0-amd64-netinst.iso`).

## Windows

No WSL required. Double-click `build-iso-windows.cmd`, or:

```powershell
powershell -ExecutionPolicy Bypass -File .\iso\windows\Build-AutodartsIso.ps1 -Gui
```

Pinned `xorriso` tools land in `iso/windows/tools/` on first run (`iso/windows/tools.pin`). The GUI can build and optionally flash USB (admin once; removable disks by default). CLI examples:

```powershell
.\Build-AutodartsIso.ps1
.\Build-AutodartsIso.ps1 -ListDrives
.\Build-AutodartsIso.ps1 -SkipBuild -FlashDrive 1
```

Same output path: `iso/out/`.

## First boot

1. UEFI boot; Secure Boot off if you will load out-of-tree drivers (UVC, AX900).
2. Internet required (Ethernet recommended if AX900/MT7601U will be the only Wi-Fi).
3. Disk you select is erased.
4. Console **quirk wizard** runs when the image has no quirk flags, then setup.
5. Progress / failures: `/var/log/autodarts-firstboot.log`. Reboot retries. Ctrl+Alt+F2 for a root shell.

Existing Debian without the ISO: `sudo ./setup.sh --wizard` — see [Install](Install).

## Newer Debian netinst

Edit only `iso/debian-netinst.pin` (`file`, `sha256` from Debian’s published `SHA256SUMS`, `url`). A new major suite also needs `d-i mirror/suite` in `iso/preseed.cfg`. Rebuild with the same command as before.

## Related

- [Settings](Settings) — manage quirks after install
- [Quirks](Quirks) — what each builtin does
- [Developing](Developing) — how to test an ISO safely
