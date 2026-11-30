# Quirks

Hardware and community extras that are not core kiosk features.

**Catalog and packages live in** [dartflight-labs/kiosk-quirks](https://github.com/dartflight-labs/kiosk-quirks). Boards sync that channel via `QUIRKS_URL` + pinned `QUIRKS_REF` (cache: `/var/lib/autodarts-runner/kiosk-quirks/`).

This tree may still hold a transitional in-tree catalog/builtin + `recommended.json` for older checkouts; new work goes to **kiosk-quirks**. Declare `ARCHES=` on each package; first-desktop checklist is `recommended.json`.

Narrative docs: [Quirks (users)](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks) · [Quirks for developers](https://github.com/dartflight-labs/ad-kiosk/wiki/Quirks-Dev) · [kiosk-quirks CONTRIBUTING](https://github.com/dartflight-labs/kiosk-quirks/blob/main/docs/CONTRIBUTING.md).

**Community project** — not Autodarts GmbH. Official software: [autodarts.io](https://autodarts.io).
