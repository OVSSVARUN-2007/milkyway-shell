#!/usr/bin/env python3
"""bus_client.py — Ultra-lightweight synchronous client for milkywayd Unix socket event bus."""

import json
import os
import socket
from pathlib import Path

DEFAULT_SOCK = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "milkyway-shell.sock"


def _request(payload: dict, timeout: float = 0.08, sock_path: Path = DEFAULT_SOCK) -> dict | None:
    if not sock_path.exists():
        return None
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.connect(str(sock_path))
        s.sendall((json.dumps(payload, separators=(",", ":"), ensure_ascii=False) + "\n").encode("utf-8"))
        buf = bytearray()
        while True:
            chunk = s.recv(4096)
            if not chunk:
                break
            nl = chunk.find(b"\n")
            if nl != -1:
                buf.extend(chunk[:nl])
                break
            buf.extend(chunk)
        if not buf:
            return None
        return json.loads(buf.decode("utf-8"))
    except Exception:
        return None
    finally:
        try:
            s.close()
        except Exception:
            pass


def ping(sock_path: Path = DEFAULT_SOCK) -> dict | None:
    return _request({"op": "ping"}, timeout=0.25, sock_path=sock_path)


def publish(topic: str, data: dict, merge: bool = True, waybar_signal: int | None = None, sock_path: Path = DEFAULT_SOCK) -> bool:
    req = {"op": "publish", "topic": topic, "data": data, "merge": merge}
    if waybar_signal is not None:
        req["waybar_signal"] = int(waybar_signal)
    res = _request(req, timeout=0.10, sock_path=sock_path)
    return bool(res and res.get("ok"))


def get_state(topic: str | None = None, sock_path: Path = DEFAULT_SOCK) -> dict | None:
    req = {"op": "get"}
    if topic:
        req["topic"] = topic
    res = _request(req, timeout=0.20, sock_path=sock_path)
    if res and res.get("ok"):
        return res.get("state")
    return None


def health(sock_path: Path = DEFAULT_SOCK) -> dict | None:
    res = _request({"op": "health", "protocol": 2}, timeout=0.25, sock_path=sock_path)
    return res.get("health") if res and res.get("ok") else None


def telemetry(history: bool = False, sock_path: Path = DEFAULT_SOCK) -> dict | None:
    res = _request({"op": "telemetry", "protocol": 2, "history": bool(history)}, timeout=0.25, sock_path=sock_path)
    return res.get("telemetry") if res and res.get("ok") else None


def config_stage(patch: dict, sock_path: Path = DEFAULT_SOCK) -> dict | None:
    return _request({"op": "config_stage", "protocol": 2, "patch": patch}, timeout=0.35, sock_path=sock_path)


def config_apply(sock_path: Path = DEFAULT_SOCK) -> dict | None:
    return _request({"op": "config_apply", "protocol": 2}, timeout=0.35, sock_path=sock_path)


def config_cancel(sock_path: Path = DEFAULT_SOCK) -> dict | None:
    return _request({"op": "config_cancel", "protocol": 2}, timeout=0.25, sock_path=sock_path)


def config_rollback(sock_path: Path = DEFAULT_SOCK) -> dict | None:
    return _request({"op": "config_rollback", "protocol": 2}, timeout=0.35, sock_path=sock_path)
