# Developing

[Home](Home) · [Layout](Layout) · [Quirks-Dev](Quirks-Dev) · [CHANGELOG](CHANGELOG) · [CONTRIBUTING](https://github.com/dartflight-labs/ad-kiosk/blob/main/CONTRIBUTING.md) · [AGENTS](https://github.com/dartflight-labs/ad-kiosk/blob/main/AGENTS.md)

Hobby project — keep changes scoped, test on throwaway hardware/VMs, prefer quirks over core sprawl.

## Get started

1. Read the [README](https://github.com/dartflight-labs/ad-kiosk#readme) (why + quickstart) and [Layout](Layout)
2. Clone the repo; for ISO work see [ISO-Builder](ISO-Builder)
3. For extras, read [Quirks](Quirks) then [Quirks-Dev](Quirks-Dev); new packages: [ad-kiosk-quirks](https://github.com/Dad-Ju/ad-kiosk-quirks) template
4. Agents: follow [AGENTS.md](https://github.com/dartflight-labs/ad-kiosk/blob/main/AGENTS.md)

## Repo name

GitHub slug: **`dartflight-labs/ad-kiosk`** (was `autodarts-desktop`). Quirk template: **`ad-kiosk-quirks`**. Product name: Autodarts Kiosk. On-disk paths stay `/opt/autodarts-runner` and `autodarts-*` CLIs.

**Semver:** patch / minor pull then soft apply; **migrations** run only when missing from `migrations.done` (fresh setup seeds the ledger). **major (2.x+)** = user-facing / breaking with confirm. Repo rename is `migrations/001-rename-github-repo-urls.sh`. Custom `--repo-url` forks are not rewritten. GitHub redirects the old repo names as a safety net. If `modules/update.sh` changes in a pull, apply re-execs once with the new file.

## Branch / PR / release

Kiosks pull **`main`** with `git pull --ff-only`. Treat `main` as always shippable.

```text
feature/*  →  PR (+ quality CI)  →  squash into main  →  (VERSION bump)  gh release create vX.Y.Z
```

- Do **not** push straight to `main` (ruleset requires a PR)
- Squash-merge only; feature branches are deleted on merge
- Bump `VERSION` + root `CHANGELOG.md` in the same PR that ships the change
- After merge of a version bump: publish a GitHub Release matching `v$(cat VERSION)`
- Lab / mid-work testing: feature branch + Advanced `REPO_BRANCH`, never half-baked `main`

## Quality checks

Before opening a PR (or rely on CI):

```bash
./scripts/quality.sh
```

CI job **`quality`** runs ShellCheck, shfmt, Ruff, and Prettier on every PR. Formatters are **dev/CI only** — not installed on the kiosk.

| Surface | Tools |
| --- | --- |
| Bash | ShellCheck + shfmt |
| Python | Ruff |
| Settings UI / JSON | Prettier |

## Change loops

### Soft change on an existing kiosk / VM

1. Edit `modules/`, `bin/`, `share/`, or a quirk package
2. `sudo ./setup.sh --user …` with any needed flags (or enable quirks afterward)
3. Reboot if drivers/session files changed
4. Check board page → play handoff, desktop icons, status bar, Settings

### ISO / Pi image path

1. `./iso/build-iso.sh` (amd64) or `--arm64` / `--both` — default = no quirks baked
2. Flash a **spare** USB / SD / use a VM disk you can wipe
3. Confirm firstboot → setup → `/var/log/autodarts-firstboot.log`
4. First desktop Recommended Quirks (or Settings); confirm Secure Boot / Ethernet expectations
5. Test matrix: **amd64 VM** and **arm64** (Pi or cloud runner) when touching quirks or installers

### When to rebuild installers

See [ISO-Builder](ISO-Builder). PR template checkbox **Installer rebuild required** is for maintainers; users always use **current** Release assets. Test with **Actions → installer** (artifacts), then publish a Release so CI attaches files automatically.

### Quirk-only change

Follow the checklist on [Quirks-Dev](Quirks-Dev). Prefer catalog + package over new ISO defaults. Set `ARCHES=` in `quirk.env`.

## Manual test matrix

- [ ] Fresh ISO → firstboot → Recommended Quirks → enable `uvc` + optional `darts-hub`
- [ ] On arm64, `ax900` / `chromium-swiftshader` are absent / enable fails
- [ ] Settings Advanced off vs on (import / branch controls hidden when off)
- [ ] Config export / import
- [ ] Display apply + survives login
- [ ] Diagnostics still works if Settings is broken
- [ ] Update from Settings (Versions → Run update) and `autodarts-update` CLI
- [ ] Patch/minor = pull + pending `migrations.done` entries + soft; major (2.x) prompts then pending migrations; updater re-exec when `update.sh` changes

## Safety

- Never flash a production or unknown disk
- AX900 / MT7601U: Ethernet for install and first setup when that stick is the only NIC
- Secure Boot off for out-of-tree modules
- No secrets, private keys, or credentials in the repo or wiki
- ISO artifacts (`iso/out`, `iso/cache`, `iso/work`) stay gitignored

## Docs habit

- User-facing kiosk change → wiki page + root [CHANGELOG.md](https://github.com/dartflight-labs/ad-kiosk/blob/main/CHANGELOG.md) under current `VERSION / codename`
- Wiki / docs-only change → update the page **and** [wiki CHANGELOG](CHANGELOG)
- README only for why / quickstart / version

Wiki publish: merges to `main` that touch `wiki/**` run the **`wiki-sync`** Action. Local fallback: `./scripts/sync-wiki.sh`.

### Wiki token (`WIKI_TOKEN`) for the Action

Default `GITHUB_TOKEN` cannot push to `*.wiki.git`. Maintainers need a personal access token stored as repo secret **`WIKI_TOKEN`**:

1. GitHub → **Settings** (your profile) → **Developer settings** → **Personal access tokens**
2. Prefer a **classic** token with the **`repo`** scope (most reliable for Wiki pushes). Fine-grained alternative: grant this repository **Contents: Read and Write**
3. Create the token; copy it once
4. Repo → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**
5. Name: `WIKI_TOKEN` · Value: paste the token
6. Optional check: **Actions** → **wiki-sync** → **Run workflow**

CLI equivalent after you have the token value:

```bash
gh secret set WIKI_TOKEN -R dartflight-labs/ad-kiosk
# paste token, then Ctrl-D
```

## PRs

Short description, what you tested (link this checklist), flags/quirks touched, docs updated. Prefer PRs to `main`; do not force-push shared branches.
