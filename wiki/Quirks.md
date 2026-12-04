# Quirks (users)

[Home](Home) · [Settings](Settings) · [Quirks-Dev](Quirks-Dev) · [ISO-Builder](ISO-Builder)

Quirks are **optional extras** — hardware helpers and community tools that are not part of the core kiosk. Core stays small: Play URL, board track (stable/beta), and the kiosk git remote.

## Builtin catalog

| Id | What | Arches | Notes |
| --- | --- | --- | --- |
| `uvc` | Camera bandwidth helper (Autodarts UVC patch) | amd64, arm64 | Secure Boot must be off |
| `darts-hub` | Darts-Hub 1.x extension manager + desktop icon | amd64, arm64 | Downloads installer at enable time |
| `darts-hub-2` | Darts-Hub 2.0 beta (GUI) + desktop icon | amd64, arm64 | Separate from `darts-hub`; don’t enable both |
| `ax900` | UGREEN AX900 / AIC8800D80 Wi-Fi driver | amd64 | Secure Boot off; Ethernet for install if this is the only NIC |
| `mt7601u` | MT7601U Wi-Fi firmware (`firmware-misc-nonfree`) | amd64, arm64 | Ethernet caveat if it is the only NIC |
| `chromium-swiftshader` | Software WebGL2 (SwiftShader) for VMs / bad GPUs | amd64 | Restart Chrome after enable; not for Pi |
| `board-lan` | Open board TCP 3180 on the LAN firewall | amd64, arm64 | For phones/PCs reaching the board page |
| `touch-osk` | Touchscreens + Onboard OSK (tint2 **OSK** button) | amd64, arm64 | Reboot after enable; skips unclutter |

Incompatible quirks are hidden in Settings / CLI list and **cannot** be enabled on the wrong CPU.

## How to enable

1. **First desktop** — Recommended Quirks checklist (from kiosk-quirks `recommended.json`; default image has no quirks baked in)
2. **Existing install** — Tools → **Settings → Quirks**, `sudo ./setup.sh --wizard`, or CLI:

```bash
sudo autodarts-quirks list
sudo autodarts-quirks enable uvc
sudo autodarts-quirks disable ax900
```

Legacy setup flags (`--uvc`, `--darts-hub`, `--ax900`, `--mt7601u`) still map onto these quirks for scripts and older docs.

You can enable, disable, and remove quirks later without reinstalling the whole kiosk. Some need a reboot (Wi-Fi drivers especially).

## After enable

- Enabled quirks are version-checked on Update / boot
- Darts-Hub may add a desktop icon; keep the Openbox menu short — quirks use owned drop-ins
- Settings → Quirks shows catalog vs installed version and Enable/Disable/Remove

## Related

Authors and package layout: [Quirks-Dev](Quirks-Dev). Start a new package from the [quirk template](https://github.com/dartflight-labs/kiosk-quirks). Contract file in the tree: [`quirks/README.md`](https://github.com/dartflight-labs/ad-kiosk/blob/main/quirks/README.md).
