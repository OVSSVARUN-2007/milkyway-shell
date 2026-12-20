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
import sys
import time
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
REPO_SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
if str(REPO_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(REPO_SCRIPTS))
try:
    import bus_client as _bus
except Exception:
    _bus = None
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
HISTORY_FILE = STATE_DIR / "notifications.json"
MUTED_FILE = STATE_DIR / "notif-muted-apps.json"
MAX_HISTORY = 60
STOP = False
_LAST_ID_MS = 0

_URGENCY_MAP = {
    0: "low",
    1: "normal",
    2: "critical",
}
_TAG_RE = re.compile(r"<[^>]+>")
_URL_RE = re.compile(r"https?://[^\s<>\"'\]\)]+")
_OTP_CONTEXT_RE = re.compile(
    r"\b(?:otp|code|pin|passcode|verif(?:y|ication)|auth(?:entication)?|security\s+code|token|2fa|two[- ]factor|login)\b.{0,24}?\b([0-9]{4,8}|[0-9]{3}[- ][0-9]{3})\b",
    re.IGNORECASE,
)
_OTP_SUFFIX_RE = re.compile(
    r"\b([0-9]{4,8})\b(?:\s+(?:is\s+your|to\s+verify|verification|otp|code|passcode))",
    re.IGNORECASE,
)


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


def extract_otp_and_url(summary: str, body: str) -> tuple[str, str]:
    combined = f"{summary}\n{body}".strip()
    otp = ""
    m = _OTP_CONTEXT_RE.search(combined) or _OTP_SUFFIX_RE.search(combined)
    if m:
        otp = re.sub(r"[- ]", "", m.group(1))
    url = ""
    u = _URL_RE.search(combined)
    if u:
        url = u.group(0).rstrip(".,;:!?")
    return otp, url


def resolve_app_glyph(app: str, icon_hint: str = "", category: str = "", urgency: str = "normal") -> str:
    if urgency == "critical":
        return "󰀦"
    probe = f"{app} {icon_hint} {category}".lower()
    mapping = [
        ("spotify", "󰓇"),
        ("music", "󰎈"),
        ("vlc", "󰕼"),
        ("mpv", "󰐌"),
        ("discord", "󰙯"),
        ("slack", "󰒱"),
        ("telegram", ""),
        ("signal", "󰭹"),
        ("whatsapp", "󰖣"),
        ("mail", "󰇮"),
        ("thunderbird", "󰇮"),
        ("gmail", "󰇮"),
        ("firefox", "󰈹"),
        ("chrom", ""),
        ("brave", "󰖟"),
        ("code", "󰨞"),
        ("git", "󰊢"),
        ("terminal", ""),
        ("kitty", ""),
        ("alacritty", ""),
        ("ghostty", ""),
        ("foot", ""),
        ("network", "󰤨"),
        ("nm-", "󰤨"),
        ("bluetooth", "󰂯"),
        ("battery", "󰁹"),
        ("power", "󰚥"),
        ("screenshot", "󰄀"),
        ("grim", "󰄀"),
        ("obs", "󰑋"),
        ("update", "󰚰"),
        ("pacman", "󰮯"),
        ("dnf", "󰣛"),
        ("im", "󰭹"),
        ("email", "󰇮"),
        ("transfer", "󰇚"),
        ("device", "󰌢"),
    ]
    for key, glyph in mapping:
        if key in probe:
            return glyph
    return "󰂚"


def load_muted_apps() -> set[str]:
    try:
        raw = json.loads(MUTED_FILE.read_text(encoding="utf-8"))
        if isinstance(raw, list):
            return {str(x).strip().lower() for x in raw if str(x).strip()}
    except Exception:
        pass
    return set()


def is_privacy_shielded() -> bool:
    return (STATE_DIR / "meeting-privacy").exists() or (STATE_DIR / "share-auto-privacy").exists()


def write_history(items: list[dict]) -> None:
    tmp = HISTORY_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(items[:MAX_HISTORY], ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, HISTORY_FILE)
    if _bus is not None:
        _bus.publish("notifications", {"count": len(items), "latest": items[0] if items else {}})


def append_notification(
    app: str,
    app_icon: str,
    summary: str,
    body: str,
    urgency: str = "normal",
    replaces_id: int = 0,
    image_path: str = "",
    category: str = "",
    is_transient: bool = False,
) -> None:
    global _LAST_ID_MS
    clean_app = clean_text(app, single_line=True) or "Notification"
    clean_summary = clean_text(summary, single_line=True)
    clean_body = clean_text(body, single_line=False)
    if not clean_summary and not clean_body:
        return
    if not clean_summary:
        clean_summary = clean_body.splitlines()[0][:80]

    muted_apps = load_muted_apps()
    is_muted = clean_app.lower() in muted_apps and urgency != "critical"

    resolved_img = ""
    cand_img = image_path or app_icon
    if cand_img.startswith("file://"):
        cand_img = cand_img[7:]
    if cand_img and os.path.isabs(cand_img) and os.path.isfile(cand_img):
        resolved_img = cand_img

    otp, url = extract_otp_and_url(clean_summary, clean_body)
    glyph = resolve_app_glyph(clean_app, app_icon, category, urgency)

    if not is_transient or urgency == "critical":
        try:
            items = json.loads(HISTORY_FILE.read_text(encoding="utf-8"))
            if not isinstance(items, list):
                items = []
        except Exception:
            items = []

        if replaces_id > 0:
            items = [
                x
                for x in items
                if not (
                    int(x.get("replaces_id") or 0) == replaces_id
                    and str(x.get("app") or "").lower() == clean_app.lower()
                )
            ]

        now_ms = int(time.time() * 1000)
        if now_ms <= _LAST_ID_MS:
            now_ms = _LAST_ID_MS + 1
        _LAST_ID_MS = now_ms

        items.insert(
            0,
            {
                "id": str(now_ms),
                "replaces_id": replaces_id,
                "app": clean_app,
                "glyph": glyph,
                "image": resolved_img,
                "summary": clean_summary,
                "body": clean_body,
                "otp": otp,
                "url": url,
                "category": category,
                "muted": is_muted,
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

    # Skip transient if SwayNC DND is enabled, app is muted, or privacy shield is active
    if is_muted or is_privacy_shielded():
        return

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
        icon = "󰀦" if urgency == "critical" else glyph
        title = f"{clean_app}: {clean_summary}" if clean_app else clean_summary
        body_one_line = " ".join(clean_body.split())
        subprocess.Popen(
            [str(SCRIPTS_DIR / "transient.sh"), "notification", icon, title[:42], body_one_line[:64], "-1", urgency],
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
    container_idx = 0
    top_strings: list[str] = []
    replaces_id = 0
    in_string = False
    str_buf: list[str] = []
    hint_key = ""
    urgency = "normal"
    image_path = ""
    category = ""
    is_transient = False
    desktop_entry = ""

    def flush_msg() -> None:
        nonlocal in_msg, depth, container_idx, top_strings, replaces_id, in_string, str_buf
        nonlocal hint_key, urgency, image_path, category, is_transient, desktop_entry
        if in_msg and len(top_strings) >= 4:
            # Notify args (susssasa{sv}i): top-level strings are [0]=app_name, [1]=app_icon, [2]=summary, [3]=body
            app_label = top_strings[0] or desktop_entry or "Notification"
            append_notification(
                app=app_label,
                app_icon=top_strings[1],
                summary=top_strings[2],
                body=top_strings[3],
                urgency=urgency,
                replaces_id=replaces_id,
                image_path=image_path,
                category=category,
                is_transient=is_transient,
            )
        in_msg = False
        depth = 0
        container_idx = 0
        top_strings = []
        replaces_id = 0
        in_string = False
        str_buf = []
        hint_key = ""
        urgency = "normal"
        image_path = ""
        category = ""
        is_transient = False
        desktop_entry = ""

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
                    body_part = s[:-1]
                    bs = len(body_part) - len(body_part.rstrip("\\"))
                    if bs % 2 == 0:
                        str_buf.append(body_part)
                        val = unescape_dbus_string("\n".join(str_buf))
                        if depth == 0:
                            top_strings.append(val)
                        elif container_idx >= 2 and hint_key:
                            if hint_key in ("image-path", "image_path"):
                                image_path = val
                            elif hint_key == "category":
                                category = val
                            elif hint_key == "desktop-entry":
                                desktop_entry = val
                            hint_key = ""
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
                if depth == 0:
                    container_idx += 1
                depth += 1
                continue
            if s == "]":
                depth = max(0, depth - 1)
                hint_key = ""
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
                elif s.startswith("uint32 ") and len(top_strings) == 1 and replaces_id == 0:
                    try:
                        replaces_id = int(s.split()[1])
                    except Exception:
                        replaces_id = 0
                elif s.startswith("int32 "):
                    # expire_timeout is the final argument of Notify
                    flush_msg()
            else:
                # Hints live in the second container (a{sv})
                if container_idx >= 2:
                    if s.startswith('string "') and not hint_key:
                        rest = s[len('string "'):]
                        if rest.endswith('"'):
                            inner = rest[:-1]
                            bs = len(inner) - len(inner.rstrip("\\"))
                            if bs % 2 == 0:
                                key = unescape_dbus_string(inner)
                                if key in ("urgency", "transient", "image-path", "image_path", "category", "desktop-entry"):
                                    hint_key = key
                                continue
                    elif hint_key == "urgency":
                        m_u = re.search(r"\bbyte\s+(\d+)", s)
                        if m_u:
                            urgency = _URGENCY_MAP.get(int(m_u.group(1)), "normal")
                            hint_key = ""
                    elif hint_key == "transient":
                        if "boolean true" in s:
                            is_transient = True
                            hint_key = ""
                        elif "boolean false" in s:
                            hint_key = ""
                    elif hint_key in ("image-path", "image_path", "category", "desktop-entry"):
                        marker = 'variant'
                        idx_str = s.find('string "')
                        if idx_str != -1:
                            rest = s[idx_str + len('string "'):]
                            if rest.endswith('"'):
                                inner = rest[:-1]
                                bs = len(inner) - len(inner.rstrip("\\"))
                                if bs % 2 == 0:
                                    val = unescape_dbus_string(inner)
                                    if hint_key in ("image-path", "image_path"):
                                        image_path = val
                                    elif hint_key == "category":
                                        category = val
                                    elif hint_key == "desktop-entry":
                                        desktop_entry = val
                                    hint_key = ""
                                    continue
                            in_string = True
                            str_buf = [rest]
                        elif marker not in s and s.startswith("dict entry"):
                            hint_key = ""
                    elif s.startswith("dict entry"):
                        hint_key = ""
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except Exception:
            proc.kill()


if __name__ == "__main__":
    main()
