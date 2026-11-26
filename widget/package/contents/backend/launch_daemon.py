#!/usr/bin/env python3
"""Detached daemon launcher for ws-lyrics QML DataSource."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path


def _is_healthy(port: int) -> bool:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/health", timeout=0.6) as r:
            return r.status == 200
    except (urllib.error.URLError, TimeoutError, ValueError):
        return False


def main() -> int:
    port = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else 47321
    cache_dir = Path(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))) / "ws-lyrics"
    meta_path = cache_dir / "daemon.json"

    if meta_path.is_file():
        try:
            meta = json.loads(meta_path.read_text(encoding="utf-8"))
            existing_port = int(meta.get("port", 0))
            if existing_port and _is_healthy(existing_port):
                print(json.dumps({"port": existing_port, "running": True}))
                return 0
        except (OSError, ValueError, json.JSONDecodeError):
            pass

    if _is_healthy(port):
        print(json.dumps({"port": port, "running": True}))
        return 0

    daemon_py = Path(__file__).resolve().parent / "ws_lyrics_daemon.py"
    subprocess.Popen(
        [sys.executable, str(daemon_py), "--port", str(port)],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
        close_fds=True,
    )
    deadline = time.monotonic() + 1.5
    actual_port = port
    while time.monotonic() < deadline:
        if meta_path.is_file():
            try:
                meta = json.loads(meta_path.read_text(encoding="utf-8"))
                p = int(meta.get("port", 0))
                if p and _is_healthy(p):
                    actual_port = p
                    break
            except (OSError, ValueError, json.JSONDecodeError):
                pass
        time.sleep(0.08)
    print(json.dumps({"port": actual_port, "launched": True}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
