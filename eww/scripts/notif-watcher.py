#!/usr/bin/env python3
"""notif-watcher.py — Listens to org.freedesktop.Notifications.Notify on D-Bus to populate Notification Center and trigger transients."""

import datetime
import json
import os
import re
import shutil
import signal
import subprocess
import time
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
HISTORY_FILE = STATE_DIR / "notifications.json"
STOP = False


def append_notification(app: str, summary: str, body: str):
    if not summary.strip():
        return
    try:
        items = json.loads(HISTORY_FILE.read_text(encoding="utf-8"))
    except Exception:
        items = []

    nid = str(int(time.time() * 1000))
    items.insert(
        0,
        {
            "id": nid,
            "app": app or "Notification",
            "summary": summary.strip(),
            "body": body.strip(),
            "time": datetime.datetime.now().strftime("%H:%M"),
        },
    )
    HISTORY_FILE.write_text(json.dumps(items[:50], ensure_ascii=False), encoding="utf-8")

    # Skip transient if swaync DND is enabled
    dnd = False
    if shutil.which("swaync-client") and subprocess.run(["pgrep", "-x", "swaync"], stdout=subprocess.DEVNULL).returncode == 0:
        try:
            dnd = subprocess.check_output(["swaync-client", "-D", "-sw"], text=True, stderr=subprocess.DEVNULL, timeout=1).strip() == "true"
        except Exception:
            pass
    if not dnd:
        title = f"{app}: {summary}" if app else summary
        subprocess.Popen(
            [str(SCRIPTS_DIR / "transient.sh"), "notification", "󰂚", title[:42], body[:48], "-1"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def main():
    global STOP
    signal.signal(signal.SIGTERM, lambda *_: globals().update(STOP=True))
    signal.signal(signal.SIGINT, lambda *_: globals().update(STOP=True))

    if not shutil.which("dbus-monitor"):
        while not STOP:
            time.sleep(10)
        return

    proc = subprocess.Popen(
        ["dbus-monitor", "--session", "interface='org.freedesktop.Notifications',member='Notify'"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    strings = []
    in_msg = False
    try:
        assert proc.stdout is not None
        for line in proc.stdout:
            if STOP:
                break
            s = line.strip()
            if s.startswith("method call") and "member=Notify" in s:
                in_msg = True
                strings = []
                continue
            if in_msg:
                m = re.match(r'^string "(.*)"$', s)
                if m:
                    strings.append(m.group(1))
                    # Notify args: (0: app_name, 1: app_icon, 2: summary, 3: body)
                    if len(strings) >= 4:
                        append_notification(strings[0], strings[2], strings[3])
                        in_msg = False
                        strings = []
                elif s.startswith("method ") or s.startswith("signal "):
                    in_msg = False
                    strings = []
    finally:
        proc.terminate()
        proc.wait()


if __name__ == "__main__":
    main()
