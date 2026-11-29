#!/usr/bin/env python3
"""Background jobs with live log files for Settings progress feedback."""

from __future__ import annotations

import json
import os
import subprocess
import threading
import time
import uuid
from collections.abc import Callable
from pathlib import Path
from typing import Any

JOBS_DIR = Path("/run/autodarts-runner/jobs")
INSTALL_ROOT = Path(os.environ.get("INSTALL_ROOT", "/opt/autodarts-runner"))


def ensure_jobs_dir() -> None:
    JOBS_DIR.mkdir(parents=True, exist_ok=True)


def _job_paths(job_id: str) -> tuple[Path, Path]:
    return JOBS_DIR / f"{job_id}.json", JOBS_DIR / f"{job_id}.log"


def _write_meta(meta_path: Path, data: dict[str, Any]) -> None:
    meta_path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def get_job(job_id: str, log_offset: int = 0) -> dict[str, Any]:
    ensure_jobs_dir()
    meta_path, log_path = _job_paths(job_id)
    if not meta_path.is_file():
        return {"ok": False, "error": "unknown job"}
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    log_text = ""
    next_offset = log_offset
    if log_path.is_file():
        raw = log_path.read_bytes()
        if log_offset < 0:
            log_offset = 0
        chunk = raw[log_offset:]
        log_text = chunk.decode("utf-8", errors="replace")
        next_offset = log_offset + len(chunk)
    meta["log"] = log_text
    meta["log_offset"] = next_offset
    return meta


def start_command_job(label: str, cmd: list[str], timeout: int = 1800) -> str:
    ensure_jobs_dir()
    job_id = uuid.uuid4().hex[:12]
    meta_path, log_path = _job_paths(job_id)
    meta = {
        "id": job_id,
        "label": label,
        "status": "running",
        "ok": None,
        "started_at": time.time(),
        "finished_at": None,
        "code": None,
    }
    _write_meta(meta_path, meta)
    log_path.write_text("", encoding="utf-8")

    def worker() -> None:
        try:
            with log_path.open("a", encoding="utf-8") as logf:
                logf.write(f"$ {' '.join(cmd)}\n")
                logf.flush()
                proc = subprocess.Popen(
                    cmd,
                    stdout=logf,
                    stderr=subprocess.STDOUT,
                    text=True,
                    env={
                        **os.environ,
                        "INSTALL_ROOT": str(INSTALL_ROOT),
                        "ROOT": str(INSTALL_ROOT),
                        "PYTHONUNBUFFERED": "1",
                    },
                )
                try:
                    code = proc.wait(timeout=timeout)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    code = -1
                    logf.write("\n[timeout]\n")
                meta["code"] = code
                meta["ok"] = code == 0
                meta["status"] = "done" if code == 0 else "failed"
                if code != 0:
                    logf.write(f"\n[exit {code}]\n")
                    logf.flush()
        except Exception as exc:  # noqa: BLE001
            meta["ok"] = False
            meta["status"] = "failed"
            meta["code"] = -1
            with log_path.open("a", encoding="utf-8") as logf:
                logf.write(f"\n[error] {exc}\n")
        meta["finished_at"] = time.time()
        _write_meta(meta_path, meta)

    threading.Thread(target=worker, daemon=True).start()
    return job_id


def start_callable_job(label: str, fn: Callable[[], dict[str, Any]]) -> str:
    ensure_jobs_dir()
    job_id = uuid.uuid4().hex[:12]
    meta_path, log_path = _job_paths(job_id)
    meta = {
        "id": job_id,
        "label": label,
        "status": "running",
        "ok": None,
        "started_at": time.time(),
        "finished_at": None,
        "code": None,
    }
    _write_meta(meta_path, meta)
    log_path.write_text(f"[{label}]\n", encoding="utf-8")

    def worker() -> None:
        try:
            result = fn()
            with log_path.open("a", encoding="utf-8") as logf:
                if result.get("stdout"):
                    logf.write(str(result["stdout"]))
                    if not str(result["stdout"]).endswith("\n"):
                        logf.write("\n")
                if result.get("stderr"):
                    logf.write(str(result["stderr"]))
                    if not str(result["stderr"]).endswith("\n"):
                        logf.write("\n")
            meta["code"] = result.get("code", 0 if result.get("ok") else 1)
            meta["ok"] = bool(result.get("ok"))
            meta["status"] = "done" if meta["ok"] else "failed"
            meta["result"] = {k: v for k, v in result.items() if k not in ("stdout", "stderr")}
        except Exception as exc:  # noqa: BLE001
            meta["ok"] = False
            meta["status"] = "failed"
            meta["code"] = -1
            with log_path.open("a", encoding="utf-8") as logf:
                logf.write(f"[error] {exc}\n")
        meta["finished_at"] = time.time()
        _write_meta(meta_path, meta)

    threading.Thread(target=worker, daemon=True).start()
    return job_id
