# Developing

[Home](Home) · [Layout](Layout) · [Quirks-Dev](Quirks-Dev) · [CONTRIBUTING](https://github.com/Dad-Ju/autodarts-desktop/blob/main/CONTRIBUTING.md) · [AGENTS](https://github.com/Dad-Ju/autodarts-desktop/blob/main/AGENTS.md)

Hobby project — keep changes scoped, test on throwaway hardware/VMs, prefer quirks over core sprawl.

## Get started

1. Read the [README](https://github.com/Dad-Ju/autodarts-desktop#readme) (why + quickstart) and [Layout](Layout)
2. Clone the repo; for ISO work see [ISO-Builder](ISO-Builder)
3. For extras, read [Quirks](Quirks) then [Quirks-Dev](Quirks-Dev); new packages: [ad-desktop-quirks](https://github.com/Dad-Ju/ad-desktop-quirks) template
4. Agents: follow [AGENTS.md](https://github.com/Dad-Ju/autodarts-desktop/blob/main/AGENTS.md)

## Change loops

### Soft change on an existing kiosk / VM

1. Edit `modules/`, `bin/`, `share/`, or a quirk package
2. `sudo ./setup.sh --user …` with any needed flags (or enable quirks afterward)
3. Reboot if drivers/session files changed
4. Check board page → play handoff, desktop icons, status bar, Settings

### ISO path

1. `./iso/build-iso.sh` (or Windows GUI) — default = no quirks baked
2. Flash a **spare** USB / use a VM disk you can wipe
3. Confirm wizard → setup → `/var/log/autodarts-firstboot.log`
4. Enable quirks in wizard or Settings; confirm Secure Boot / Ethernet expectations

### Quirk-only change

Follow the checklist on [Quirks-Dev](Quirks-Dev). Prefer catalog + package over new ISO defaults.

## Manual test matrix (v1.0.0)

- [ ] Fresh ISO → quirk wizard → enable `uvc` + `darts-hub`
- [ ] Settings Advanced off vs on (import / branch controls hidden when off)
- [ ] Config export / import
- [ ] Display apply + survives login
- [ ] Diagnostics still works if Settings is broken
- [ ] Update from Settings (Versions → Run update) and `autodarts-update` CLI
- [ ] Soft update (patch/minor) does not require migrations; major path prompts and uses `migrations/` when present

## Safety

- Never flash a production or unknown disk
- AX900 / MT7601U: Ethernet for install and first setup when that stick is the only NIC
- Secure Boot off for out-of-tree modules
- No secrets, private keys, or credentials in the repo or wiki
- ISO artifacts (`iso/out`, `iso/cache`, `iso/work`) stay gitignored

## Docs habit

User-facing change → update the relevant wiki page (and README only if quickstart/why/version). Append [CHANGELOG.md](https://github.com/Dad-Ju/autodarts-desktop/blob/main/CHANGELOG.md) under the current `VERSION / codename`. Sync wiki with `scripts/sync-wiki.sh` when publishing.

## PRs

Short description, what you tested (link this checklist), flags/quirks touched, docs updated. Prefer PRs to `main`; do not force-push shared branches.
