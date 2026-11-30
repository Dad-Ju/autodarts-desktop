# Kiosk migrations

Ordered, **idempotent** one-shot hooks. Naming: `NNN-short-description.sh`.

## Ledger (`migrations.done`)

Applied basenames are recorded in `/var/lib/autodarts-runner/migrations.done` (one per line).

| Situation | Behaviour |
| --- | --- |
| **Fresh setup** | `seed_migrations_done` (only with `AUTODARTS_ALLOW_MIG_SEED=1`) writes every `migrations/[0-9]*.sh` into the ledger **without running** them (tree already matches current defaults) |
| **Update** | `run_pending_migrations` runs only scripts **missing** from the ledger, then appends each on success |
| **Failed script** | Left off the ledger → retried on the next apply |

This avoids re-running the whole suite on every boot or soft apply.

## When pending migrations run

After a repo pull (patch / minor / same-tree refresh), and on major apply after confirm. If `modules/update.sh` changed in that pull, the updater **re-execs** once so apply uses the new logic (stale in-memory code cannot skip the ledger).

| Bump | User confirm? |
| --- | --- |
| **PATCH** | No |
| **MINOR** (1.x → 1.y) | No |
| **MAJOR** (→ 2.x+) | Yes (Settings / boot), then reboot apply |

**Policy:** `2.x` / major = user-facing or breaking behaviour. Backend-only renames and similar ship as numbered scripts (often with a **1.y** minor) and run when missing from the ledger.

## Contract

- Executable bash; exit `0` on success (non-zero leaves the entry pending; minor/patch warn and continue soft apply; major apply should not ignore failures lightly).
- Idempotent: safe if re-run before the ledger marks them done.
- Env from applicator: `INSTALL_ROOT`, `KIOSK_USER`, `FROM_VERSION`, `TO_VERSION`, `ENV_FILE`.
- Do not prompt.
