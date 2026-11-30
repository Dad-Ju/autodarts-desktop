# Kiosk migrations

Ordered, **idempotent** one-shot hooks. Naming: `NNN-short-description.sh`.

## When they run

| Bump | User confirm? | Migrations |
| --- | --- | --- |
| **PATCH** | No | No |
| **MINOR** (1.x → 1.y) | No | Yes — backend / infra one-shots (e.g. URL rewrite) |
| **MAJOR** (→ 2.x+) | Yes (Settings / boot) | Yes — after confirm + reboot into staged apply |

**Policy:** `2.x` / major = user-facing or breaking behaviour. Backend-only renames and similar stay on **1.y** minors with a migration script.

## Contract

- Executable bash; exit `0` on success (non-zero aborts major apply; minor logs a warning and continues soft apply).
- Idempotent: safe if re-run.
- Env from applicator: `INSTALL_ROOT`, `KIOSK_USER`, `FROM_VERSION`, `TO_VERSION`.
- Do not prompt.
