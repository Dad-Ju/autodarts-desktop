# Kiosk migrations

Ordered hooks for **major** kiosk updates. Soft (minor/patch) updates do not run these.

## Naming

```text
NNN-short-description.sh
```

Examples: `001-rename-desktop-icons.sh`, `010-switch-desktop-manager.sh`

## Contract

- Executable bash script.
- Idempotent: safe to run again if a previous attempt failed mid-way.
- Receives environment from the kiosk applicator:
  - `INSTALL_ROOT` — `/opt/autodarts-runner`
  - `KIOSK_USER` — kiosk account
  - `FROM_VERSION` — version before this major apply
  - `TO_VERSION` — target `VERSION` file
- Exit `0` on success. Non-zero aborts the major apply (pending flag stays for retry).
- Do not prompt. Major apply runs on reboot in a predictable state.

## When they run

After the user confirms a major update and the machine reboots into the staged apply path: checkout the new tree, run migrations in sorted order, then full idempotent `setup.sh` / soft apply as configured by the boot applicator.
