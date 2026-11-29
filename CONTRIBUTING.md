# Contributing

Thanks for helping with this hobby Autodarts kiosk. Keep changes small and testable.

## Before you code

- [Developing](https://github.com/Dad-Ju/autodarts-desktop/wiki/Developing) — get started, PR/release, quality, test matrix
- [Quirks-Dev](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks-Dev) — adding hardware/community extras
- [AGENTS.md](AGENTS.md) — project habits (also for AI agents)

## Issues

Use the GitHub issue templates (bug / feature). Say which OS, which quirks, and what you expected.

## Pull requests

1. Branch from `main` (do not push commits straight to `main`)
2. Prefer a quirk or a focused module change over drive-by refactors
3. Run `./scripts/quality.sh` (or wait for the `quality` CI job)
4. Update wiki / README / root `CHANGELOG` when behaviour is user-visible; wiki-only edits also append [wiki/CHANGELOG.md](wiki/CHANGELOG.md)
5. Note how you tested (VM, ISO, Settings checklist)
6. Open a PR against `main` — squash-merge; no force-push to shared branches

Kiosks track `main` with fast-forward pulls. After a `VERSION` bump merges, publish a GitHub Release `vX.Y.Z`.

## Wiki

Sources live in [`wiki/`](wiki/). Publishing to the GitHub Wiki is automatic on `main` via the `wiki-sync` Action (needs repo secret `WIKI_TOKEN` — see [Developing](https://github.com/Dad-Ju/autodarts-desktop/wiki/Developing)). Local fallback:

```bash
./scripts/sync-wiki.sh
```

## License

Contributions are under GPL-3.0-or-later (see [LICENSE](LICENSE)).
