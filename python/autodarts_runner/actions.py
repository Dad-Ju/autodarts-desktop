#!/usr/bin/env python3
"""Bridge Settings API actions to shell helpers + system info."""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path
from typing import Any

INSTALL_ROOT = Path(os.environ.get("INSTALL_ROOT", "/opt/autodarts-runner"))
ENV_FILE = Path("/etc/autodarts-runner.env")
QUIRKS_BIN = INSTALL_ROOT / "bin" / "autodarts-quirks"
DISPLAY_BIN = INSTALL_ROOT / "bin" / "autodarts-display"


def _run(cmd: list[str], timeout: int = 600, env: dict[str, str] | None = None) -> dict[str, Any]:
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
            env={
                **os.environ,
                "INSTALL_ROOT": str(INSTALL_ROOT),
                "ROOT": str(INSTALL_ROOT),
                **(env or {}),
            },
        )
        return {
            "ok": proc.returncode == 0,
            "code": proc.returncode,
            "stdout": (proc.stdout or "")[-12000:],
            "stderr": (proc.stderr or "")[-4000:],
        }
    except subprocess.TimeoutExpired:
        return {"ok": False, "code": -1, "stdout": "", "stderr": "timeout"}
    except OSError as exc:
        return {"ok": False, "code": -1, "stdout": "", "stderr": str(exc)}


def _parse_env() -> dict[str, str]:
    out: dict[str, str] = {}
    if not ENV_FILE.is_file():
        return out
    for line in ENV_FILE.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        v = v.strip().strip("'").strip('"')
        out[k.strip()] = v
    return out


def quirks_list() -> dict[str, Any]:
    if not QUIRKS_BIN.is_file():
        return {
            "ok": False,
            "stderr": "autodarts-quirks missing",
            "lines": [],
            "items": [],
            "dev_mode": False,
        }
    result = _run([str(QUIRKS_BIN), "list", "--json"], timeout=60)
    items: list[dict[str, Any]] = []
    dev_mode = False
    advanced_mode_flag = _advanced_mode_on()
    raw = (result.get("stdout") or "").strip()
    if result.get("ok") and raw:
        try:
            import json

            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                items = list(parsed.get("items") or [])
                dev_mode = bool(parsed.get("dev_mode"))
                if "advanced_mode" in parsed:
                    advanced_mode_flag = bool(parsed.get("advanced_mode"))
        except (json.JSONDecodeError, TypeError, ValueError):
            pass
    if not items:
        # Fallback to legacy text table if --json is unavailable on older installs.
        text = _run([str(QUIRKS_BIN), "list"], timeout=60)
        result = text
        lines = [ln for ln in (text.get("stdout") or "").splitlines() if ln.strip()]
        result["lines"] = lines
        for line in lines:
            if line.startswith("Developer mode:"):
                dev_mode = line.split(":", 1)[1].strip() == "1"
            if line.startswith("Advanced mode:"):
                advanced_mode_flag = line.split(":", 1)[1].strip() == "1"
        result["items"] = items
        result["dev_mode"] = dev_mode
        result["advanced_mode"] = advanced_mode_flag
        return result
    result["items"] = items
    result["dev_mode"] = dev_mode
    result["advanced_mode"] = advanced_mode_flag
    result["lines"] = []
    return result


def quirk_enable(quirk_id: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "enable", quirk_id], timeout=1800)


def quirk_disable(quirk_id: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "disable", quirk_id], timeout=600)


def quirk_remove(quirk_id: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "remove", quirk_id], timeout=600)


def quirks_update() -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "update"], timeout=1800)


def advanced_mode_get() -> dict[str, Any]:
    return {"enabled": _advanced_mode_on()}


def advanced_mode(on: bool) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "advanced-on" if on else "advanced-off"])


def quirk_dev_mode(on: bool) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "dev-on" if on else "dev-off"])


def quirk_follow(quirk_id: str, follow: bool) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "follow", quirk_id, "1" if follow else "0"])


def quirk_import(kind: str, src: str, branch: str = "") -> dict[str, Any]:
    cmd = [str(QUIRKS_BIN), "import", kind, src]
    if branch:
        cmd.append(branch)
    return _run(cmd, timeout=600)


def quirk_set_branch(quirk_id: str, branch: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "set-branch", quirk_id, branch], timeout=600)


def quirks_channels() -> dict[str, Any]:
    result = _run([str(QUIRKS_BIN), "channels"], timeout=60)
    raw = (result.get("stdout") or "").strip()
    if result.get("ok") and raw:
        try:
            import json

            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                result["channels"] = parsed.get("channels") or []
                result["active"] = parsed.get("active")
                result["quirks_url"] = parsed.get("quirks_url")
                result["quirks_ref"] = parsed.get("quirks_ref")
                return result
        except (json.JSONDecodeError, TypeError, ValueError):
            pass
    result["channels"] = []
    return result


def quirks_channel_use(channel_id: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "channel-use", channel_id], timeout=600)


def quirks_channel_add(channel_id: str, name: str, url: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "channel-add", channel_id, name, url], timeout=60)


def quirks_channel_remove(channel_id: str) -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "channel-remove", channel_id], timeout=60)


def quirks_catalog_update() -> dict[str, Any]:
    return _run([str(QUIRKS_BIN), "catalog-update"], timeout=1800)


def run_update() -> dict[str, Any]:
    return _run([str(INSTALL_ROOT / "bin" / "autodarts-update")], timeout=1800)


def version_info() -> dict[str, Any]:
    ver_path = INSTALL_ROOT / "VERSION"
    version = "0.0.0"
    if ver_path.is_file():
        version = ver_path.read_text(encoding="utf-8").strip() or "0.0.0"
    return {"installed": version, "install_root": str(INSTALL_ROOT)}


def _flag_file_on(path: Path, needle: str) -> bool:
    if not path.is_file():
        return False
    try:
        return needle in path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False


def _advanced_mode_on() -> bool:
    return _flag_file_on(Path("/var/lib/autodarts-runner/advanced.env"), "ADVANCED_MODE=1")


def _quirk_dev_mode_on() -> bool:
    return _flag_file_on(Path("/var/lib/autodarts-runner/quirks-dev.env"), "QUIRK_DEV_MODE=1")


def _cmd_out(cmd: list[str], timeout: int = 5) -> str:
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return (proc.stdout or proc.stderr or "").strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def system_info() -> dict[str, Any]:
    env = _parse_env()
    kiosk_user = env.get("KIOSK_USER", "")
    home = ""
    if kiosk_user:
        try:
            import pwd

            home = pwd.getpwnam(kiosk_user).pw_dir
        except KeyError:
            home = f"/home/{kiosk_user}"

    board = "unknown"
    if home:
        board_bin = Path(home) / ".local/bin/autodarts"
        if board_bin.is_file():
            out = _cmd_out(
                ["runuser", "-u", kiosk_user, "--", str(board_bin), "--version"], timeout=8
            )
            if out:
                board = out.splitlines()[0][:120]
        api = _cmd_out(["curl", "-fsS", "--max-time", "2", "http://127.0.0.1:3180/api/version"])
        if api and board == "unknown":
            board = api[:120]

    hub = "—"
    if home and Path(home, "darts-hub/darts-hub").is_file():
        hub = "unknown"
        hub_ver = Path(home) / "darts-hub/version.txt"
        if hub_ver.is_file():
            hub = hub_ver.read_text(encoding="utf-8", errors="replace").strip()[:80] or hub
        if hub in ("", "unknown"):
            out = _cmd_out(
                ["runuser", "-u", kiosk_user, "--", str(Path(home) / "darts-hub/darts-hub"), "-v"],
                timeout=8,
            )
            for line in out.splitlines():
                line = line.strip()
                if line.lower().startswith("version:"):
                    hub = line.split(":", 1)[1].strip().lstrip("vV")[:80]
                    break
                if line.lower().startswith("darts-hub v"):
                    hub = line.split("v", 1)[1].strip().split()[0][:80]
                    break

    os_pretty = ""
    try:
        for line in Path("/etc/os-release").read_text(encoding="utf-8").splitlines():
            if line.startswith("PRETTY_NAME="):
                os_pretty = line.split("=", 1)[1].strip().strip('"')
                break
    except OSError:
        os_pretty = "Linux"

    kernel = _cmd_out(["uname", "-r"]) or "unknown"
    hostname = _cmd_out(["hostname"]) or "unknown"

    disk = shutil.disk_usage("/")
    mem_total = mem_avail = None
    try:
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if line.startswith("MemTotal:"):
                mem_total = int(line.split()[1]) * 1024
            elif line.startswith("MemAvailable:"):
                mem_avail = int(line.split()[1]) * 1024
    except (OSError, ValueError):
        pass

    orientation = "normal"
    orient_file = Path(home or "/root") / ".config/autodarts/orientation"
    if orient_file.is_file():
        orientation = orient_file.read_text(encoding="utf-8").strip() or "normal"

    repo_branch_cfg = (env.get("REPO_BRANCH") or "").strip()
    repo_branch_active = repo_branch_cfg
    if not repo_branch_active and (INSTALL_ROOT / ".git").is_dir():
        head = _cmd_out(["git", "-C", str(INSTALL_ROOT), "rev-parse", "--abbrev-ref", "HEAD"])
        if head and head != "HEAD":
            repo_branch_active = head
        else:
            tracked = _cmd_out(
                [
                    "git",
                    "-C",
                    str(INSTALL_ROOT),
                    "symbolic-ref",
                    "--short",
                    "refs/remotes/origin/HEAD",
                ]
            )
            if tracked.startswith("origin/"):
                repo_branch_active = tracked.split("/", 1)[1]

    kiosk = version_info()
    return {
        "kiosk_version": kiosk.get("installed"),
        "board_version": board,
        "darts_hub": hub,
        "os": os_pretty,
        "kernel": kernel,
        "hostname": hostname,
        "disk_total": disk.total,
        "disk_used": disk.used,
        "disk_free": disk.free,
        "mem_total": mem_total,
        "mem_available": mem_avail,
        "orientation": orientation,
        "repo_url": env.get("REPO_URL", ""),
        "repo_branch": repo_branch_cfg,
        "repo_branch_active": repo_branch_active or "main",
        "track": env.get("TRACK", "stable"),
        "play_url": env.get("PLAY_URL", ""),
        "advanced_mode": _advanced_mode_on(),
        "quirk_dev_mode": _quirk_dev_mode_on(),
    }


def display_get() -> dict[str, Any]:
    info = system_info()
    return {"orientation": info.get("orientation", "normal")}


def _kiosk_display_env() -> tuple[str, str, Path, Path] | dict[str, Any]:
    """Resolve KIOSK_USER + DISPLAY + XAUTHORITY for GUI launches. On error returns a result dict."""
    env = _parse_env()
    user = env.get("KIOSK_USER", "")
    if not user:
        return {"ok": False, "stderr": "KIOSK_USER missing"}
    display = os.environ.get("DISPLAY", ":0")
    auth = ""
    for cand in sorted(
        Path("/tmp").glob("serverauth.*"), key=lambda p: p.stat().st_mtime, reverse=True
    ):
        auth = str(cand)
        break
    home = Path(f"/home/{user}")
    try:
        import pwd

        home = Path(pwd.getpwnam(user).pw_dir)
    except KeyError:
        pass
    if not auth:
        auth = str(home / ".Xauthority")
    return user, display, Path(auth), home


def display_set(mode: str) -> dict[str, Any]:
    mode = (mode or "").strip()
    if mode not in ("normal", "left", "right", "inverted"):
        return {"ok": False, "stderr": "invalid orientation"}
    if not DISPLAY_BIN.is_file():
        return {"ok": False, "stderr": "autodarts-display missing"}
    resolved = _kiosk_display_env()
    if isinstance(resolved, dict):
        return resolved
    user, display, auth, home = resolved
    return _run(
        [
            "runuser",
            "-u",
            user,
            "--",
            "env",
            f"DISPLAY={display}",
            f"XAUTHORITY={auth}",
            f"HOME={home}",
            str(DISPLAY_BIN),
            mode,
        ],
        timeout=30,
    )


def diagnostics_launch() -> dict[str, Any]:
    """Open the interactive Diagnostics Tools UI in a terminal (same as Desktop → Tools)."""
    diag_ui = Path("/usr/local/bin/autodarts-diagnostics-ui")
    if not diag_ui.is_file():
        diag_ui = INSTALL_ROOT / "bin" / "autodarts-diagnostics-ui"
    if not diag_ui.is_file():
        return {"ok": False, "stderr": "autodarts-diagnostics-ui missing"}
    term = shutil.which("xfce4-terminal")
    if not term:
        return {"ok": False, "stderr": "xfce4-terminal missing"}
    resolved = _kiosk_display_env()
    if isinstance(resolved, dict):
        return resolved
    user, display, auth, home = resolved
    try:
        subprocess.Popen(
            [
                "runuser",
                "-u",
                user,
                "--",
                "env",
                f"DISPLAY={display}",
                f"XAUTHORITY={auth}",
                f"HOME={home}",
                term,
                "--geometry=100x30",
                "--disable-server",
                "-e",
                str(diag_ui),
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError as exc:
        return {"ok": False, "stderr": str(exc)}
    return {"ok": True}
