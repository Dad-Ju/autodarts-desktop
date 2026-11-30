## What / why

<!-- Short description -->

## Quirks / flags touched

<!-- e.g. none / uvc / new quirk id -->

## Installer

- [ ] Installer rebuild required (`iso/` / firstboot / bootstrap that ships on the image)

When checked: after merge, run `./iso/build-iso.sh` or `--both`, upload artifacts so **current** installer links stay valid, refresh `SHA256SUMS`. Users always download the current assets — not “the ISO from tag X”.

## Tested

<!-- VM / ISO / Settings checklist from wiki Developing -->

- [ ] Manual checks relevant to this change
- [ ] Docs / wiki / CHANGELOG updated if user-visible
