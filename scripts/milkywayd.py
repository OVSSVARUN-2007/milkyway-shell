#!/usr/bin/env python3
"""milkywayd.py — Unified lightweight Unix-socket event bus & centralized state daemon for Milkyway Shell v7."""

import asyncio
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parents[1]
CFG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_SNAPSHOT = CACHE_DIR / "bus-state.json"
SOCK_PATH = Path(os.environ.get("MILKYWAY_BUS_SOCK") or (Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "milkyway-shell.sock"))


def atomic_write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


class EventBusServer:
    def __init__(self, sock_path: Path = SOCK_PATH):
        self.sock_path = sock_path
        self.start_ts = time.time()
        self.state: dict[str, dict] = {
            "meta": {"version": self._read_version(), "started_at": self.start_ts},
            "clock": {},
            "media": {},
            "audio": {},
            "connectivity": {},
            "power": {},
            "telemetry": {},
            "notifications": {},
            "hypr": {},
            "privacy": {},
            "weather": {},
            "style": {},
            "appearance": {},
            "config": {},
            "dock": {},
            "osd": {},
            "health": {"daemon": {"status": "ok", "detail": "python fallback bus"}},
        }
        self._seed_initial_state()
        self.subscribers: list[tuple[asyncio.StreamWriter, set[str]]] = []
        self._dirty = False
        self._stop_evt = asyncio.Event()

    def _read_version(self) -> str:
        vf = REPO_DIR / "VERSION"
        try:
            return vf.read_text(encoding="utf-8").strip()
        except Exception:
            return "7.0.0"

    def _seed_initial_state(self) -> None:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        for topic, path in (
            ("media", Path("/tmp/waybar-shell-media.json")),
            ("weather", CACHE_DIR / "weather.json"),
            ("clock", CACHE_DIR / "clock-state.json"),
        ):
            if path.exists():
                try:
                    obj = json.loads(path.read_text(encoding="utf-8"))
                    if isinstance(obj, dict):
                        self.state[topic] = obj
                except Exception:
                    pass
        if CFG_FILE.exists():
            try:
                cfg = json.loads(CFG_FILE.read_text(encoding="utf-8"))
                self.state["config"] = {
                    "schema_version": cfg.get("schema_version", 700),
                    "appearance": cfg.get("appearance", {}),
                    "dock": cfg.get("dock", {}),
                    "osd": cfg.get("osd", {}),
                }
                self.state["style"] = cfg.get("appearance", {})
            except Exception:
                pass

    async def flush_loop(self) -> None:
        while not self._stop_evt.is_set():
            await asyncio.sleep(0.45)
            if self._dirty:
                self._dirty = False
                try:
                    atomic_write_json(STATE_SNAPSHOT, self.state)
                except Exception:
                    pass

    async def broadcast(self, topic: str, payload: dict) -> None:
        if not self.subscribers:
            return
        frame = (json.dumps({"event": topic, "ts": time.time(), "data": payload}, separators=(",", ":"), ensure_ascii=False) + "\n").encode("utf-8")
        dead = []
        for writer, topics in list(self.subscribers):
            if topics and topic not in topics:
                continue
            try:
                writer.write(frame)
                await asyncio.wait_for(writer.drain(), timeout=0.25)
            except Exception:
                dead.append((writer, topics))
        for item in dead:
            if item in self.subscribers:
                self.subscribers.remove(item)
                try:
                    item[0].close()
                except Exception:
                    pass

    async def handle_client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        sub_entry = None
        try:
            while not self._stop_evt.is_set():
                line = await reader.readline()
                if not line:
                    break
                try:
                    req = json.loads(line.decode("utf-8").strip())
                except Exception:
                    writer.write(b'{"ok":false,"error":"invalid_json"}\n')
                    await writer.drain()
                    continue

                op = req.get("op")
                if op == "ping":
                    resp = {
                        "ok": True,
                        "protocol": 2,
                        "runtime": "python",
                        "version": self.state["meta"]["version"],
                        "uptime": round(time.time() - self.start_ts, 2),
                        "subscribers": len(self.subscribers),
                        "topics": list(self.state.keys()),
                    }
                    writer.write((json.dumps(resp) + "\n").encode("utf-8"))
                    await writer.drain()

                elif op == "health":
                    writer.write((json.dumps({"ok": True, "protocol": 2, "health": self.state.get("health", {})}) + "\n").encode("utf-8"))
                    await writer.drain()

                elif op == "config_get":
                    path = req.get("path")
                    cfg_obj = {}
                    if CFG_FILE.exists():
                        try:
                            cfg_obj = json.loads(CFG_FILE.read_text(encoding="utf-8"))
                        except Exception:
                            cfg_obj = {}
                    val = cfg_obj
                    if path:
                        for part in str(path).split("."):
                            val = val.get(part) if isinstance(val, dict) else None
                    writer.write((json.dumps({"ok": True, "config": val}, ensure_ascii=False) + "\n").encode("utf-8"))
                    await writer.drain()

                elif op == "get":
                    topic = req.get("topic")
                    if topic:
                        data = self.state.get(str(topic), {})
                    else:
                        data = self.state
                    writer.write((json.dumps({"ok": True, "state": data}, ensure_ascii=False) + "\n").encode("utf-8"))
                    await writer.drain()

                elif op == "publish":
                    topic = str(req.get("topic") or "").strip()
                    data = req.get("data")
                    merge = bool(req.get("merge", True))
                    if not topic or not isinstance(data, dict):
                        writer.write(b'{"ok":false,"error":"invalid_publish"}\n')
                        await writer.drain()
                        continue
                    cur = self.state.setdefault(topic, {})
                    if merge and isinstance(cur, dict):
                        cur.update(data)
                    else:
                        self.state[topic] = data
                    self._dirty = True
                    sig = req.get("waybar_signal")
                    if isinstance(sig, int) and 1 <= sig <= 30:
                        subprocess.Popen(["pkill", f"-RTMIN+{sig}", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    writer.write(b'{"ok":true}\n')
                    await writer.drain()
                    await self.broadcast(topic, self.state[topic])

                elif op == "subscribe":
                    raw_topics = req.get("topics") or []
                    topics = {str(t) for t in raw_topics if str(t).strip()}
                    sub_entry = (writer, topics)
                    self.subscribers.append(sub_entry)
                    writer.write(b'{"ok":true,"subscribed":true}\n')
                    await writer.drain()

                elif op == "clear":
                    topic = str(req.get("topic") or "").strip()
                    if topic in self.state:
                        self.state[topic] = {}
                        self._dirty = True
                    writer.write(b'{"ok":true}\n')
                    await writer.drain()

                else:
                    writer.write(b'{"ok":false,"error":"unknown_op"}\n')
                    await writer.drain()
        except Exception:
            pass
        finally:
            if sub_entry and sub_entry in self.subscribers:
                self.subscribers.remove(sub_entry)
            try:
                writer.close()
            except Exception:
                pass

    async def serve(self) -> None:
        self.sock_path.parent.mkdir(parents=True, exist_ok=True)
        if self.sock_path.exists():
            try:
                self.sock_path.unlink()
            except Exception:
                pass

        loop = asyncio.get_running_loop()
        for sig in (signal.SIGTERM, signal.SIGINT):
            try:
                loop.add_signal_handler(sig, self._stop_evt.set)
            except NotImplementedError:
                pass

        server = await asyncio.start_unix_server(self.handle_client, path=str(self.sock_path))
        os.chmod(self.sock_path, 0o600)
        flush_task = asyncio.create_task(self.flush_loop())
        try:
            await self._stop_evt.wait()
        finally:
            flush_task.cancel()
            server.close()
            try:
                await server.wait_closed()
            except Exception:
                pass
            if self._dirty:
                try:
                    atomic_write_json(STATE_SNAPSHOT, self.state)
                except Exception:
                    pass
            try:
                self.sock_path.unlink(missing_ok=True)
            except Exception:
                pass


def main() -> None:
    args = sys.argv[1:]
    cmd = args[0] if args else "--serve"

    if cmd == "--serve":
        asyncio.run(EventBusServer(SOCK_PATH).serve())
        return

    import importlib.util
    spec = importlib.util.spec_from_file_location("bus_client", str(Path(__file__).resolve().parent / "bus_client.py"))
    bus_client = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(bus_client)

    if cmd == "--ping":
        res = bus_client.ping(SOCK_PATH)
        print(json.dumps(res or {"ok": False}, indent=2))
        raise SystemExit(0 if res and res.get("ok") else 1)
    elif cmd == "--get":
        topic = args[1] if len(args) > 1 else None
        st = bus_client.get_state(topic, SOCK_PATH)
        print(json.dumps(st if st is not None else {}, indent=2))
    elif cmd == "--pub" and len(args) >= 3:
        topic = args[1]
        data = json.loads(args[2])
        ok = bus_client.publish(topic, data, sock_path=SOCK_PATH)
        print(json.dumps({"ok": ok}))
        raise SystemExit(0 if ok else 1)
    else:
        print("Usage: milkywayd.py [--serve | --ping | --get [topic] | --pub <topic> <json>]", file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
