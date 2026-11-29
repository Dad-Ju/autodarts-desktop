#!/usr/bin/env python3
"""Language-agnostic JSON config store for core + quirks.

Layout:
  /var/lib/autodarts-runner/config/core.json
  /var/lib/autodarts-runner/config/quirks/<id>.json

Schemas:
  share/config/core.schema.json
  quirks/catalog or package: config.schema.json / quirks/builtin/<id>/config.schema.json
"""

from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path
from typing import Any

STATE_ROOT = Path("/var/lib/autodarts-runner")
CONFIG_ROOT = STATE_ROOT / "config"
CORE_PATH = CONFIG_ROOT / "core.json"
QUIRKS_CONFIG_DIR = CONFIG_ROOT / "quirks"
ENV_FILE = Path("/etc/autodarts-runner.env")
INSTALL_ROOT = Path(os.environ.get("INSTALL_ROOT", "/opt/autodarts-runner"))

DEFAULT_CORE = {
    "PLAY_URL": "https://play.autodarts.com",
    "TRACK": "stable",
    "REPO_URL": "https://github.com/Dad-Ju/autodarts-desktop.git",
    "REPO_BRANCH": "",
}

# Legacy setup/update flags still live in the env file; quirks own the real state.
_LEGACY_FLAG_KEYS = ("UVC", "DARTS_HUB")


def ensure_dirs() -> None:
    CONFIG_ROOT.mkdir(parents=True, exist_ok=True)
    QUIRKS_CONFIG_DIR.mkdir(parents=True, exist_ok=True)


def _atomic_write(path: Path, data: Any) -> None:
    ensure_dirs()
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = json.dumps(data, indent=2, sort_keys=True) + "\n"
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".cfg-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(raw)
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            try:
                os.unlink(tmp)
            except OSError:
                pass


def _read_json(path: Path, default: Any) -> Any:
    if not path.is_file():
        return default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return default


def _parse_env_file(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    if not path.is_file():
        return out
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        val = val.strip()
        if (val.startswith("'") and val.endswith("'")) or (
            val.startswith('"') and val.endswith('"')
        ):
            val = val[1:-1]
        out[key.strip()] = val
    return out


def _shell_quote(value: str) -> str:
    return "'" + value.replace("'", "'\"'\"'") + "'"


def _legacy_flag_from_env(env: dict[str, str], key: str) -> str:
    return "1" if env.get(key, "0") in ("1", "true", "yes", "on") else "0"


def sync_core_from_env() -> dict[str, Any]:
    """Merge env file into core.json (env wins for present keys)."""
    ensure_dirs()
    core = dict(DEFAULT_CORE)
    existing = _read_json(CORE_PATH, {})
    if isinstance(existing, dict):
        for key, value in existing.items():
            if key in _LEGACY_FLAG_KEYS:
                continue
            core[key] = value
    env = _parse_env_file(ENV_FILE)
    if "PLAY_URL" in env:
        core["PLAY_URL"] = env["PLAY_URL"]
    if "TRACK" in env:
        core["TRACK"] = env["TRACK"]
    if "REPO_URL" in env and env["REPO_URL"]:
        core["REPO_URL"] = env["REPO_URL"]
    if "REPO_BRANCH" in env:
        core["REPO_BRANCH"] = env["REPO_BRANCH"]
    if "KIOSK_USER" in env:
        core["KIOSK_USER"] = env["KIOSK_USER"]
    if "REPO_BRANCH" not in core or core.get("REPO_BRANCH") is None:
        core["REPO_BRANCH"] = ""
    # Drop legacy toggles from core.json; they are quirks now.
    for key in _LEGACY_FLAG_KEYS:
        core.pop(key, None)
    _atomic_write(CORE_PATH, core)
    return core


def write_env_from_core(core: dict[str, Any]) -> None:
    env = _parse_env_file(ENV_FILE)
    user = core.get("KIOSK_USER") or env.get("KIOSK_USER", "")
    # Preserve setup flags so major updates can still pass --uvc / --darts-hub.
    uvc = _legacy_flag_from_env(env, "UVC")
    hub = _legacy_flag_from_env(env, "DARTS_HUB")
    branch = str(core.get("REPO_BRANCH") or "").strip()
    lines = [
        f"KIOSK_USER={_shell_quote(str(user))}",
        f"PLAY_URL={_shell_quote(str(core.get('PLAY_URL', DEFAULT_CORE['PLAY_URL'])))}",
        f"REPO_URL={_shell_quote(str(core.get('REPO_URL', DEFAULT_CORE['REPO_URL'])))}",
        f"REPO_BRANCH={_shell_quote(branch)}",
        f"TRACK={_shell_quote(str(core.get('TRACK', 'stable')))}",
        f"UVC={_shell_quote(uvc)}",
        f"DARTS_HUB={_shell_quote(hub)}",
        "",
    ]
    fd, tmp = tempfile.mkstemp(dir="/etc", prefix=".autodarts-env-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines))
        os.chmod(tmp, 0o644)
        os.replace(tmp, ENV_FILE)
    finally:
        if os.path.exists(tmp):
            try:
                os.unlink(tmp)
            except OSError:
                pass


def get_core() -> dict[str, Any]:
    return sync_core_from_env()


def set_core(values: dict[str, Any]) -> dict[str, Any]:
    core = get_core()
    for key in ("PLAY_URL", "TRACK", "REPO_URL", "REPO_BRANCH", "KIOSK_USER"):
        if key in values:
            core[key] = values[key]
    if core.get("TRACK") not in ("stable", "beta"):
        core["TRACK"] = "stable"
    core["REPO_BRANCH"] = str(core.get("REPO_BRANCH") or "").strip()
    for key in _LEGACY_FLAG_KEYS:
        core.pop(key, None)
    _atomic_write(CORE_PATH, core)
    write_env_from_core(core)
    return core


def get_quirk_config(quirk_id: str) -> dict[str, Any]:
    ensure_dirs()
    return _read_json(QUIRKS_CONFIG_DIR / f"{quirk_id}.json", {})


def set_quirk_config(quirk_id: str, values: dict[str, Any]) -> dict[str, Any]:
    if not quirk_id or "/" in quirk_id or ".." in quirk_id:
        raise ValueError("invalid quirk id")
    ensure_dirs()
    current = get_quirk_config(quirk_id)
    if not isinstance(values, dict):
        raise ValueError("config must be an object")
    current.update(values)
    _atomic_write(QUIRKS_CONFIG_DIR / f"{quirk_id}.json", current)
    return current


def list_quirk_configs() -> dict[str, dict[str, Any]]:
    ensure_dirs()
    out: dict[str, dict[str, Any]] = {}
    for path in sorted(QUIRKS_CONFIG_DIR.glob("*.json")):
        out[path.stem] = _read_json(path, {})
    return out


def load_schema(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def list_schemas() -> list[dict[str, Any]]:
    """Return schema metadata for core + quirks that ship config.schema.json."""
    schemas: list[dict[str, Any]] = []
    core_schema = load_schema(INSTALL_ROOT / "share" / "config" / "core.schema.json")
    if core_schema:
        schemas.append(
            {
                "id": "core",
                "namespace": "core",
                "path": str(INSTALL_ROOT / "share" / "config" / "core.schema.json"),
                "schema": core_schema,
            }
        )

    catalog = INSTALL_ROOT / "quirks" / "catalog"
    builtin = INSTALL_ROOT / "quirks" / "builtin"
    local_catalog = Path("/var/lib/autodarts-runner/quirks-catalog-local")
    seen: set[str] = set()
    env_paths: list[Path] = []
    if catalog.is_dir():
        env_paths.extend(sorted(catalog.glob("*.env")))
    if local_catalog.is_dir():
        env_paths.extend(sorted(local_catalog.glob("*.env")))
    for env_path in env_paths:
        qid = env_path.stem
        if qid in seen:
            continue
        seen.add(qid)
        candidates = [
            builtin / qid / "config.schema.json",
            INSTALL_ROOT / "quirks" / "packages" / qid / "config.schema.json",
            Path(f"/var/lib/autodarts-runner/quirks-imported/{qid}/config.schema.json"),
            Path(f"/var/lib/autodarts-runner/quirks/{qid}/config.schema.json"),
        ]
        for cand in candidates:
            schema = load_schema(cand)
            if schema:
                schemas.append(
                    {
                        "id": qid,
                        "namespace": f"quirks/{qid}",
                        "path": str(cand),
                        "schema": schema,
                    }
                )
                break
    return schemas


def export_settings() -> dict[str, Any]:
    """Export core + quirk JSON configs (no tokens/secrets beyond env settings)."""
    return {
        "format": "autodarts-settings-v1",
        "core": get_core(),
        "quirks": list_quirk_configs(),
    }


def import_settings(payload: dict[str, Any]) -> dict[str, Any]:
    if not isinstance(payload, dict):
        raise ValueError("object required")
    fmt = payload.get("format", "autodarts-settings-v1")
    if fmt != "autodarts-settings-v1":
        raise ValueError(f"unsupported format: {fmt}")
    core_in = payload.get("core")
    quirks_in = payload.get("quirks")
    if core_in is not None:
        if not isinstance(core_in, dict):
            raise ValueError("core must be an object")
        set_core(core_in)
    imported: list[str] = []
    if quirks_in is not None:
        if not isinstance(quirks_in, dict):
            raise ValueError("quirks must be an object")
        for qid, values in quirks_in.items():
            if not isinstance(values, dict):
                continue
            set_quirk_config(str(qid), values)
            imported.append(str(qid))
    return {"ok": True, "core": get_core(), "quirks_imported": imported}
