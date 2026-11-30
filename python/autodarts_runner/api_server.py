#!/usr/bin/env python3
"""Localhost-only Autodarts config/settings API.

Security:
  - Bind 127.0.0.1 only (never 0.0.0.0)
  - Reject requests whose peer is not loopback
  - Require Bearer token for /api/* (token file mode 0640)
  - No CORS reflection
  - Static UI is same-origin only
"""

from __future__ import annotations

import argparse
import hmac
import json
import os
import secrets
import sys
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

# Allow running from /opt/autodarts-runner/python
_ROOT = Path(__file__).resolve().parents[2]
if str(_ROOT / "python") not in sys.path:
    sys.path.insert(0, str(_ROOT / "python"))

from autodarts_runner import actions, config_store, jobs  # noqa: E402

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 3190
RUN_DIR = Path("/run/autodarts-runner")
TOKEN_PATH = RUN_DIR / "api.token"
PID_PATH = RUN_DIR / "api.pid"
INSTALL_ROOT = Path(os.environ.get("INSTALL_ROOT", "/opt/autodarts-runner"))
UI_ROOT = INSTALL_ROOT / "share" / "ui"


class SecurityError(Exception):
    pass


def ensure_token() -> str:
    RUN_DIR.mkdir(parents=True, exist_ok=True)
    if TOKEN_PATH.is_file():
        token = TOKEN_PATH.read_text(encoding="utf-8").strip()
        if len(token) >= 32:
            return token
    token = secrets.token_urlsafe(32)
    TOKEN_PATH.write_text(token + "\n", encoding="utf-8")
    os.chmod(TOKEN_PATH, 0o640)
    return token


def read_token() -> str:
    if not TOKEN_PATH.is_file():
        return ensure_token()
    return TOKEN_PATH.read_text(encoding="utf-8").strip()


def _is_loopback(addr: str | None) -> bool:
    if not addr:
        return False
    return addr in ("127.0.0.1", "::1", "localhost")


class Handler(BaseHTTPRequestHandler):
    server_version = "AutodartsAPI/1.0"
    token: str = ""

    def log_message(self, fmt: str, *args: Any) -> None:
        sys.stderr.write(f"{self.address_string()} - {fmt % args}\n")

    def _peer_ok(self) -> bool:
        host = self.client_address[0]
        return _is_loopback(host)

    def _send(self, code: int, body: bytes, content_type: str) -> None:
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        # Explicitly no Access-Control-Allow-Origin
        self.end_headers()
        self.wfile.write(body)

    def _json(self, code: int, payload: Any) -> None:
        raw = json.dumps(payload, indent=2, sort_keys=True).encode("utf-8") + b"\n"
        self._send(code, raw, "application/json; charset=utf-8")

    def _read_json(self) -> Any:
        length = int(self.headers.get("Content-Length") or "0")
        if length <= 0:
            return {}
        if length > 1_000_000:
            raise SecurityError("body too large")
        raw = self.rfile.read(length)
        return json.loads(raw.decode("utf-8"))

    def _require_auth(self) -> None:
        if not self._peer_ok():
            raise SecurityError("non-local peer")
        auth = self.headers.get("Authorization", "")
        token = ""
        if auth.lower().startswith("bearer "):
            token = auth[7:].strip()
        if not token:
            # Also accept X-Autodarts-Token for simple curl from quirks
            token = self.headers.get("X-Autodarts-Token", "").strip()
        if not token or not hmac.compare_digest(token, self.token):
            raise SecurityError("unauthorized")

    def _safe_ui_path(self, rel: str) -> Path | None:
        base = (UI_ROOT).resolve()
        target = (base / rel).resolve()
        if not str(target).startswith(str(base) + os.sep) and target != base:
            return None
        if not target.is_file():
            return None
        return target

    def do_OPTIONS(self) -> None:  # noqa: N802
        # Do not enable CORS.
        self._send(HTTPStatus.METHOD_NOT_ALLOWED, b"", "text/plain")

    def do_GET(self) -> None:  # noqa: N802
        try:
            if not self._peer_ok():
                self._json(HTTPStatus.FORBIDDEN, {"error": "localhost only"})
                return
            parsed = urlparse(self.path)
            path = parsed.path

            if path in ("/", "/ui", "/ui/"):
                path = "/ui/settings/index.html"

            if path.startswith("/ui/"):
                rel = path[len("/ui/") :]
                if ".." in rel or rel.startswith("/"):
                    self._json(HTTPStatus.FORBIDDEN, {"error": "bad path"})
                    return
                file_path = self._safe_ui_path(rel)
                if not file_path:
                    self._json(HTTPStatus.NOT_FOUND, {"error": "not found"})
                    return
                data = file_path.read_bytes()
                ctype = "application/octet-stream"
                if file_path.suffix == ".html":
                    ctype = "text/html; charset=utf-8"
                elif file_path.suffix == ".js":
                    ctype = "application/javascript; charset=utf-8"
                elif file_path.suffix == ".css":
                    ctype = "text/css; charset=utf-8"
                elif file_path.suffix == ".svg":
                    ctype = "image/svg+xml"
                self._send(HTTPStatus.OK, data, ctype)
                return

            if path == "/api/health":
                # Unauthenticated but local-only and non-sensitive.
                self._json(HTTPStatus.OK, {"ok": True, "service": "autodarts-api"})
                return

            self._require_auth()

            if path == "/api/version":
                self._json(HTTPStatus.OK, actions.version_info())
                return
            if path == "/api/system":
                self._json(HTTPStatus.OK, actions.system_info())
                return
            if path == "/api/display":
                self._json(HTTPStatus.OK, actions.display_get())
                return
            if path.startswith("/api/jobs/"):
                jid = path[len("/api/jobs/") :].strip("/")
                qs = parse_qs(parsed.query)
                offset = int((qs.get("offset") or ["0"])[0])
                self._json(HTTPStatus.OK, jobs.get_job(jid, offset))
                return
            if path == "/api/config":
                self._json(
                    HTTPStatus.OK,
                    {
                        "core": config_store.get_core(),
                        "quirks": config_store.list_quirk_configs(),
                    },
                )
                return
            if path == "/api/config/export":
                self._json(HTTPStatus.OK, config_store.export_settings())
                return
            if path == "/api/config/core":
                self._json(HTTPStatus.OK, config_store.get_core())
                return
            if path.startswith("/api/config/quirks/"):
                qid = path[len("/api/config/quirks/") :].strip("/")
                self._json(HTTPStatus.OK, config_store.get_quirk_config(qid))
                return
            if path == "/api/schemas":
                self._json(HTTPStatus.OK, {"schemas": config_store.list_schemas()})
                return
            if path == "/api/advanced":
                self._json(HTTPStatus.OK, actions.advanced_mode_get())
                return
            if path == "/api/quirks":
                self._json(HTTPStatus.OK, actions.quirks_list())
                return
            if path == "/api/quirks/channels":
                self._json(HTTPStatus.OK, actions.quirks_channels())
                return

            self._json(HTTPStatus.NOT_FOUND, {"error": "not found"})
        except SecurityError as exc:
            code = HTTPStatus.UNAUTHORIZED if str(exc) == "unauthorized" else HTTPStatus.FORBIDDEN
            self._json(code, {"error": str(exc)})
        except Exception as exc:  # noqa: BLE001
            self._json(HTTPStatus.INTERNAL_SERVER_ERROR, {"error": str(exc)})

    def do_PUT(self) -> None:  # noqa: N802
        try:
            self._require_auth()
            parsed = urlparse(self.path)
            path = parsed.path
            body = self._read_json()
            if path == "/api/config/core":
                if not isinstance(body, dict):
                    raise ValueError("object required")
                self._json(HTTPStatus.OK, config_store.set_core(body))
                return
            if path.startswith("/api/config/quirks/"):
                qid = path[len("/api/config/quirks/") :].strip("/")
                if not isinstance(body, dict):
                    raise ValueError("object required")
                self._json(HTTPStatus.OK, config_store.set_quirk_config(qid, body))
                return
            self._json(HTTPStatus.NOT_FOUND, {"error": "not found"})
        except SecurityError as exc:
            code = HTTPStatus.UNAUTHORIZED if str(exc) == "unauthorized" else HTTPStatus.FORBIDDEN
            self._json(code, {"error": str(exc)})
        except Exception as exc:  # noqa: BLE001
            self._json(HTTPStatus.BAD_REQUEST, {"error": str(exc)})

    def do_POST(self) -> None:  # noqa: N802
        try:
            self._require_auth()
            parsed = urlparse(self.path)
            path = parsed.path
            body = {}
            if int(self.headers.get("Content-Length") or "0") > 0:
                body = self._read_json()

            if path == "/api/quirks/enable":
                qid = str((body or {}).get("id", ""))
                job_id = jobs.start_command_job(
                    f"enable {qid}",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "enable", qid],
                    timeout=1800,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/disable":
                qid = str((body or {}).get("id", ""))
                job_id = jobs.start_command_job(
                    f"disable {qid}",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "disable", qid],
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/remove":
                qid = str((body or {}).get("id", ""))
                job_id = jobs.start_command_job(
                    f"remove {qid}",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "remove", qid],
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/update":
                job_id = jobs.start_command_job(
                    "quirks update",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "update"],
                    timeout=1800,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/advanced":
                on = bool((body or {}).get("enabled"))
                self._json(HTTPStatus.OK, actions.advanced_mode(on))
                return
            if path == "/api/quirks/dev-mode":
                on = bool((body or {}).get("enabled"))
                self._json(HTTPStatus.OK, actions.quirk_dev_mode(on))
                return
            if path == "/api/quirks/follow":
                qid = str((body or {}).get("id", ""))
                follow = bool((body or {}).get("follow"))
                self._json(HTTPStatus.OK, actions.quirk_follow(qid, follow))
                return
            if path == "/api/quirks/import":
                kind = str((body or {}).get("kind", ""))
                src = str((body or {}).get("src", ""))
                branch = str((body or {}).get("branch", "") or "")
                cmd = [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "import", kind, src]
                if branch:
                    cmd.append(branch)
                job_id = jobs.start_command_job(f"import {kind}", cmd, timeout=600)
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/set-branch":
                qid = str((body or {}).get("id", ""))
                branch = str((body or {}).get("branch", ""))
                job_id = jobs.start_command_job(
                    f"set-branch {qid}",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "set-branch", qid, branch],
                    timeout=600,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/catalog-update":
                job_id = jobs.start_command_job(
                    "catalog-update",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "catalog-update"],
                    timeout=1800,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/channel-use":
                cid = str((body or {}).get("id", ""))
                job_id = jobs.start_command_job(
                    f"channel-use {cid}",
                    [str(INSTALL_ROOT / "bin" / "autodarts-quirks"), "channel-use", cid],
                    timeout=600,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/quirks/channel-add":
                cid = str((body or {}).get("id", ""))
                name = str((body or {}).get("name", "") or cid)
                url = str((body or {}).get("url", ""))
                self._json(HTTPStatus.OK, actions.quirks_channel_add(cid, name, url))
                return
            if path == "/api/quirks/channel-remove":
                cid = str((body or {}).get("id", ""))
                self._json(HTTPStatus.OK, actions.quirks_channel_remove(cid))
                return
            if path == "/api/config/export":
                # Write to ~/Tools (avoids Chromium download UI in kiosk mode).
                name = str((body or {}).get("filename") or "autodarts-settings.json")
                self._json(HTTPStatus.OK, config_store.export_settings_file(name))
                return
            if path == "/api/config/import":
                if not isinstance(body, dict):
                    raise ValueError("object required")
                self._json(HTTPStatus.OK, config_store.import_settings(body))
                return
            if path == "/api/display":
                mode = str((body or {}).get("orientation", ""))
                self._json(HTTPStatus.OK, actions.display_set(mode))
                return
            if path == "/api/update/run":
                job_id = jobs.start_command_job(
                    "system update",
                    [str(INSTALL_ROOT / "bin" / "autodarts-update")],
                    timeout=1800,
                )
                self._json(HTTPStatus.ACCEPTED, {"job_id": job_id})
                return
            if path == "/api/diagnostics/run":
                self._json(HTTPStatus.OK, actions.diagnostics_launch())
                return

            self._json(HTTPStatus.NOT_FOUND, {"error": "not found"})
        except SecurityError as exc:
            code = HTTPStatus.UNAUTHORIZED if str(exc) == "unauthorized" else HTTPStatus.FORBIDDEN
            self._json(code, {"error": str(exc)})
        except Exception as exc:  # noqa: BLE001
            self._json(HTTPStatus.BAD_REQUEST, {"error": str(exc)})


def serve(host: str = DEFAULT_HOST, port: int = DEFAULT_PORT) -> None:
    if host not in ("127.0.0.1", "::1", "localhost"):
        raise SystemExit("refusing to bind non-loopback address")
    token = ensure_token()
    Handler.token = token
    config_store.ensure_dirs()
    config_store.sync_core_from_env()
    httpd = ThreadingHTTPServer((host, port), Handler)
    PID_PATH.write_text(str(os.getpid()) + "\n", encoding="utf-8")
    print(f"autodarts-api on http://{host}:{port}/ui/ (token in {TOKEN_PATH})", flush=True)
    try:
        httpd.serve_forever()
    finally:
        try:
            PID_PATH.unlink(missing_ok=True)
        except OSError:
            pass


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Autodarts localhost settings API")
    parser.add_argument("--host", default=DEFAULT_HOST)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--print-token", action="store_true")
    args = parser.parse_args(argv)
    if args.print_token:
        print(ensure_token())
        return 0
    serve(args.host, args.port)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
