## What / why

<!-- Short description -->

## Quirks / flags touched

<!-- e.g. none / uvc / new quirk id -->

## Installer

- [ ] Installer rebuild required (`iso/` / firstboot / bootstrap that ships on the image)

When checked: after merge, test via **Actions → installer** (artifacts only), then publish a Release so CI attaches amd64 ISO + Pi `.img.xz` + `SHA256SUMS` automatically. Users always download the **current** assets — not “the ISO from tag X”.

## Tested

<!-- VM / ISO / Settings checklist from wiki Developing -->

- [ ] Manual checks relevant to this change
- [ ] Docs / wiki / CHANGELOG updated if user-visible
