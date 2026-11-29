# Contributing

Thanks for helping with this hobby Autodarts kiosk. Keep changes small and testable.

## Before you code

- [Developing](https://github.com/Dad-Ju/autodarts-desktop/wiki/Developing) — get started and test matrix
- [Quirks-Dev](https://github.com/Dad-Ju/autodarts-desktop/wiki/Quirks-Dev) — adding hardware/community extras
- [AGENTS.md](AGENTS.md) — project habits (also for AI agents)

## Issues

Use the GitHub issue templates (bug / feature). Say which OS, which quirks, and what you expected.

## Pull requests

1. Branch from `main`
2. Prefer a quirk or a focused module change over drive-by refactors
3. Update wiki/`README`/`CHANGELOG` when behaviour is user-visible
4. Note how you tested (VM, ISO, Settings checklist)
5. Open a PR against `main` — no force-push to shared branches

## Wiki

Sources live in [`wiki/`](wiki/). Publish with:

```bash
./scripts/sync-wiki.sh
```

(Requires the GitHub Wiki enabled on the repo and push access.)

## License

Contributions are under GPL-3.0-or-later (see [LICENSE](LICENSE)).
