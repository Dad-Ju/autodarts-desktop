# Quirks (users)

[Home](Home) · [Settings](Settings) · [Quirks-Dev](Quirks-Dev) · [ISO-Builder](ISO-Builder)

Quirks are **optional extras** — hardware helpers and community tools that are not part of the core kiosk. Core stays small: Play URL, board track (stable/beta), and the kiosk git remote.

## Builtin catalog

| Id | What | Notes |
| --- | --- | --- |
| `uvc` | Camera bandwidth helper (Autodarts UVC patch) | Secure Boot must be off |
| `darts-hub` | Darts-Hub extension manager + desktop icon | Downloads installer at enable time |
| `ax900` | UGREEN AX900 / AIC8800D80 Wi-Fi driver | Secure Boot off; use Ethernet for install/first setup if this is the only NIC |
| `mt7601u` | MT7601U Wi-Fi firmware (`firmware-misc-nonfree`) | Same Ethernet caveat if it is the only NIC |
| `chromium-swiftshader` | Software WebGL2 (SwiftShader) for VMs / bad GPUs | Restart Chrome after enable; slower than real GPU |

## How to enable

1. **First boot / ISO** — console wizard (default image has no quirks baked in)
2. **Existing install** — `sudo ./setup.sh --wizard`, or Tools → **Settings → Quirks**, or CLI:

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
