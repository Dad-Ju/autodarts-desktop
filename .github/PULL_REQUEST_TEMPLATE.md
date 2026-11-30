## What / why

<!-- Short description -->

## Quirks / flags touched

<!-- e.g. none / uvc / new quirk id -->

## Installer

- [ ] Installer rebuild required (`iso/` / firstboot / bootstrap that ships on the image)

When checked: after merge, **Actions → installer** (build + test artifacts), then attach with `attach_tag` or publish a Release. Releases **without** `iso/` changes reuse prior installer files (no rebuild). Users always download the **current** assets.

## Tested

<!-- VM / ISO / Settings checklist from wiki Developing -->

- [ ] Manual checks relevant to this change
- [ ] Docs / wiki / CHANGELOG updated if user-visible
