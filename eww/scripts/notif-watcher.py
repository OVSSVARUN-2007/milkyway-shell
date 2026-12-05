#!/usr/bin/env python3
"""notif-watcher.py — Listens to org.freedesktop.Notifications.Notify on D-Bus to populate Notification Center and trigger transients."""

import datetime
import html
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
MAX_HISTORY = 60
STOP = False
_LAST_ID_MS = 0

_URGENCY_MAP = {
    0: "low",
    1: "normal",
    2: "critical",
}
_TAG_RE = re.compile(r"<[^>]+>")


def clean_text(text: str, single_line: bool = False) -> str:
    """Decode HTML entities/markup commonly sent by desktop apps into clean plain text."""
    if not text:
        return ""
    s = html.unescape(text)
    s = re.sub(r"<br\s*/?>", " " if single_line else "\n", s, flags=re.IGNORECASE)
    s = _TAG_RE.sub("", s)
    if single_line:
        return " ".join(s.split())
    lines = [" ".join(line.split()) for line in s.splitlines()]
    return "\n".join(line for line in lines if line).strip()


def write_history(items: list[dict]) -> None:
    tmp = HISTORY_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(items[:MAX_HISTORY], ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, HISTORY_FILE)


def append_notification(app: str, summary: str, body: str, urgency: str = "normal") -> None:
    global _LAST_ID_MS
    clean_app = clean_text(app, single_line=True) or "Notification"
    clean_summary = clean_text(summary, single_line=True)
    clean_body = clean_text(body, single_line=False)
    if not clean_summary and not clean_body:
        return
    if not clean_summary:
        clean_summary = clean_body.splitlines()[0][:80]

    try:
        items = json.loads(HISTORY_FILE.read_text(encoding="utf-8"))
        if not isinstance(items, list):
            items = []
    except Exception:
        items = []

    now_ms = int(time.time() * 1000)
    if now_ms <= _LAST_ID_MS:
        now_ms = _LAST_ID_MS + 1
    _LAST_ID_MS = now_ms

    items.insert(
        0,
        {
            "id": str(now_ms),
            "app": clean_app,
            "summary": clean_summary,
            "body": clean_body,
            "time": datetime.datetime.now().strftime("%H:%M"),
            "ts": int(time.time()),
            "urgency": urgency if urgency in ("low", "normal", "critical") else "normal",
        },
    )
    write_history(items)

    # Sync Notification Center and Waybar badge/tooltip immediately
    subprocess.Popen(
        [str(SCRIPTS_DIR / "notifications.sh"), "--refresh"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )

    # Skip transient if swaync DND is enabled
    dnd = False
    if shutil.which("swaync-client") and subprocess.run(["pgrep", "-x", "swaync"], stdout=subprocess.DEVNULL).returncode == 0:
        try:
            dnd = (
                subprocess.check_output(["swaync-client", "-D", "-sw"], text=True, stderr=subprocess.DEVNULL, timeout=1).strip()
                == "true"
            )
        except Exception:
            pass
    if not dnd:
        icon = "󰀦" if urgency == "critical" else "󰂚"
        title = f"{clean_app}: {clean_summary}" if clean_app else clean_summary
        body_one_line = " ".join(clean_body.split())
        subprocess.Popen(
            [str(SCRIPTS_DIR / "transient.sh"), "notification", icon, title[:42], body_one_line[:48], "-1"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )


def unescape_dbus_string(raw: str) -> str:
    try:
        return json.loads(f'"{raw}"')
    except Exception:
        return raw.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def main() -> None:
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

    in_msg = False
    depth = 0
    top_strings: list[str] = []
    in_string = False
    str_buf: list[str] = []
    saw_urgency_key = False
    urgency = "normal"

    def flush_msg() -> None:
        nonlocal in_msg, depth, top_strings, in_string, str_buf, saw_urgency_key, urgency
        if in_msg and len(top_strings) >= 4:
            # Notify args (susssasa{sv}i): top-level strings are [0]=app_name, [1]=app_icon, [2]=summary, [3]=body
            append_notification(top_strings[0], top_strings[2], top_strings[3], urgency=urgency)
        in_msg = False
        depth = 0
        top_strings = []
        in_string = False
        str_buf = []
        saw_urgency_key = False
        urgency = "normal"

    try:
        assert proc.stdout is not None
        for raw_line in proc.stdout:
            if STOP:
                break
            line = raw_line.rstrip("\n")
            s = line.strip()

            if s.startswith("method call") and "member=Notify" in s:
                flush_msg()
                in_msg = True
                continue

            if not in_msg:
                continue

            if in_string:
                # Accumulate multiline string literal until unescaped closing quote
                if re.search(r'(?<!\\)"$', s):
                    # Count consecutive backslashes before trailing quote cleanly
                    body_part = s[:-1]
                    bs = len(body_part) - len(body_part.rstrip("\\"))
                    if bs % 2 == 0:
                        str_buf.append(body_part)
                        top_strings.append(unescape_dbus_string("\n".join(str_buf)))
                        in_string = False
                        str_buf = []
                        continue
                str_buf.append(line)
                continue

            if s.startswith("method ") or s.startswith("signal "):
                flush_msg()
                continue

            # Track container depth for Notify (susssasa{sv}i)
            if s.endswith("["):
                depth += 1
                continue
            if s == "]":
                depth = max(0, depth - 1)
                saw_urgency_key = False
                continue

            if depth == 0:
                if s.startswith('string "'):
                    rest = s[len('string "'):]
                    if rest.endswith('"'):
                        inner = rest[:-1]
                        bs = len(inner) - len(inner.rstrip("\\"))
                        if bs % 2 == 0:
                            top_strings.append(unescape_dbus_string(inner))
                            continue
                    in_string = True
                    str_buf = [rest]
                elif s.startswith("int32 "):
                    # expire_timeout is the final argument of Notify
                    flush_msg()
            else:
                if s == 'string "urgency"':
                    saw_urgency_key = True
                elif saw_urgency_key:
                    m_u = re.search(r"\bbyte\s+(\d+)", s)
                    if m_u:
                        urgency = _URGENCY_MAP.get(int(m_u.group(1)), "normal")
                        saw_urgency_key = False
                    elif s.startswith("dict entry"):
                        saw_urgency_key = False
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except Exception:
            proc.kill()


if __name__ == "__main__":
    main()
