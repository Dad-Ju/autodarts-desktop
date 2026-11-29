# Shared config (JSON) + localhost API

Language-agnostic settings for the kiosk and quirks.

## Files (any language)

```text
/var/lib/autodarts-runner/config/core.json
/var/lib/autodarts-runner/config/quirks/<id>.json
```

`core.json` mirrors the editable core keys in `/etc/autodarts-runner.env` (`PLAY_URL`, `TRACK`, `REPO_URL`). Writing via the API updates both. `UVC` / `DARTS_HUB` remain as legacy setup flags in the env file but are managed as quirks (not core schema fields).

Quirk authors may read/write their JSON from `install.sh` (bash), Python, Go, etc. Prefer the API when the daemon is running so validation/UI stay in sync.

## Schema (optional, for Settings UI)

Ship `config.schema.json` next to your quirk package (`quirks/builtin/<id>/` or the pinned checkout). JSON Schema draft 2020-12 subset:

- `title` / `title_de`, `description` / `description_de`
- `properties` with `type` `string` | `boolean`, or `enum`

Settings renders those fields automatically under Config.

## HTTP API (localhost only)

- Bind: `127.0.0.1:3190` only
- Token: `/run/autodarts-runner/api.token` (mode `0640`)
- Header: `Authorization: Bearer <token>` or `X-Autodarts-Token: <token>`
- Non-loopback peers are rejected. No CORS.

### Endpoints

| Method | Path | Notes |
| --- | --- | --- |
| GET | `/api/health` | Local only, no token |
| GET | `/api/config` | `{ core, quirks }` |
| GET/PUT | `/api/config/core` | Core object |
| GET/PUT | `/api/config/quirks/<id>` | Quirk object |
| GET | `/api/schemas` | Discovered schemas |
| GET | `/api/system` | Versions, disk, orientation |
| GET | `/api/quirks` | `{ items, dev_mode }` |
| POST | `/api/quirks/enable` | `{ "id": "…" }` → `{ job_id }` |
| POST | `/api/quirks/disable` | `{ "id": "…" }` → `{ job_id }` |
| POST | `/api/quirks/remove` | `{ "id": "…" }` → `{ job_id }` |
| POST | `/api/quirks/import` | `{ "kind", "src" }` → `{ job_id }` |
| POST | `/api/quirks/update` | Update enabled → `{ job_id }` |
| POST | `/api/quirks/dev-mode` | `{ "enabled": true }` |
| GET/POST | `/api/display` | Orientation get / set |
| GET | `/api/jobs/<id>` | Job status + log tail |
| POST | `/api/update/run` | Background full update → `{ job_id }` |

### curl example

```bash
TOKEN=$(sudo cat /run/autodarts-runner/api.token)
curl -fsS -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:3190/api/config/core

curl -fsS -X PUT -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"theme":"dark"}' \
  http://127.0.0.1:3190/api/config/quirks/example
```

## UI design

All Autodarts Tools web UIs must use [`share/ui/design.css`](../ui/design.css) so Settings, future Diagnostics, and quirk admin pages share one look.
