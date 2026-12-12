#!/usr/bin/env bash
# notifications.sh — swaync bar stream, iOS-style App Stacks, rich tooltip, filter, copy, per-item/per-app dismiss, and DND.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
HISTORY_FILE="$STATE_DIR/notifications.json"
FILTER_FILE="$STATE_DIR/notif-filter"
BAR_PID_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-notif-bar.pid"

[[ -f "$HISTORY_FILE" ]] || { echo "[]" > "$HISTORY_FILE"; chmod 600 "$HISTORY_FILE" 2>/dev/null || true; }
[[ -f "$FILTER_FILE" ]] || printf "" > "$FILTER_FILE"

signal_bar() {
  if [[ -f "$BAR_PID_FILE" ]]; then
    local pid
    pid="$(<"$BAR_PID_FILE")"
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill -USR1 "$pid" 2>/dev/null || true
    fi
  fi
}

push_eww() {
  signal_bar
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  local dnd="false"
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    [[ "$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)" == "true" ]] && dnd="true"
  fi
  local filter=""
  [[ -f "$FILTER_FILE" ]] && filter="$(<"$FILTER_FILE")"
  python3 - "$HISTORY_FILE" "$dnd" "$filter" <<'PY'
import json, subprocess, sys
from pathlib import Path

p = Path(sys.argv[1])
dnd = sys.argv[2]
query = sys.argv[3].strip().lower()
try:
    items = json.loads(p.read_text(encoding="utf-8"))
    if not isinstance(items, list):
        items = []
except Exception:
    items = []

if query:
    filtered = [
        it for it in items
        if query in str(it.get("app", "")).lower()
        or query in str(it.get("summary", "")).lower()
        or query in str(it.get("body", "")).lower()
    ]
else:
    filtered = items

# Group into iOS-style App Stacks preserving most recent order
stacks = []
by_app = {}
for it in filtered:
    app = it.get("app") or "System"
    urg = it.get("urgency") or "normal"
    if app not in by_app:
        st = {
            "app": app,
            "count": 1,
            "id": it.get("id", ""),
            "summary": it.get("summary", ""),
            "body": it.get("body", ""),
            "time": it.get("time", ""),
            "urgency": urg,
        }
        by_app[app] = st
        stacks.append(st)
    else:
        by_app[app]["count"] += 1
        if urg == "critical":
            by_app[app]["urgency"] = "critical"

subprocess.Popen([
    "eww", "update",
    f"notif_dnd={dnd}",
    f"notif_count={len(items)}",
    f"notif_filtered_count={len(filtered)}",
    f"notif_list_json={json.dumps(filtered, ensure_ascii=False)}",
    f"notif_stacks_json={json.dumps(stacks, ensure_ascii=False)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

case "${1:-}" in
  --bar)
    exec python3 - "$HISTORY_FILE" "$BAR_PID_FILE" <<'PY'
import html
import json
import os
import queue
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

HIST_FILE = Path(sys.argv[1])
PID_FILE = Path(sys.argv[2])
STOP = threading.Event()
EV_Q: queue.Queue = queue.Queue()

PID_FILE.write_text(str(os.getpid()), encoding="utf-8")


def _cleanup(*_args):
    STOP.set()
    EV_Q.put(("stop", None))


signal.signal(signal.SIGTERM, _cleanup)
signal.signal(signal.SIGINT, _cleanup)
signal.signal(signal.SIGUSR1, lambda *_: EV_Q.put(("refresh", None)))


def load_history() -> list[dict]:
    try:
        data = json.loads(HIST_FILE.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except Exception:
        return []


def clip(text: str, limit: int) -> str:
    one = " ".join(str(text or "").split())
    if len(one) <= limit:
        return one
    return one[: max(1, limit - 1)].rstrip() + "…"


def build_tooltip(cnt: int, dnd: bool, items: list[dict]) -> str:
    state_dir = HIST_FILE.parent
    shielded = (state_dir / "meeting-privacy").exists() or (state_dir / "share-auto-privacy").exists()
    if shielded:
        noun = "notification" if cnt == 1 else "notifications"
        head = f"󰂛  Meeting Privacy Active  •  {cnt} {noun}" if cnt > 0 else "󰂛  Meeting Privacy Active"
        return "\n".join([
            f"<b>{html.escape(head)}</b>",
            "",
            "Previews hidden during call / screen share.",
            "<span alpha='70%'>Click: Center  •  Right: DND  •  Middle: Clear</span>",
        ])

    lines: list[str] = []
    if dnd:
        header = f"󰂛  Do Not Disturb  •  {cnt} unread" if cnt > 0 else "󰂛  Do Not Disturb  •  Active"
    elif cnt > 0:
        noun = "notification" if cnt == 1 else "notifications"
        header = f"󱅫  {cnt} unread {noun}"
    elif items:
        lines_hist = len(items)
        noun = "saved item" if lines_hist == 1 else "saved items"
        header = f"󰂚  No unread  •  {lines_hist} {noun}"
    else:
        header = "󰂚  No notifications"
    lines.append(f"<b>{html.escape(header)}</b>")

    preview = items[:3]
    if preview:
        lines.append("")
        for it in preview:
            app = html.escape(clip(it.get("app") or "System", 18))
            summary = html.escape(clip(it.get("summary") or "", 38))
            tm = html.escape(str(it.get("time") or ""))
            urg = it.get("urgency") or "normal"
            prefix = "󰀦 " if urg == "critical" else "• "
            time_part = f" <i>({tm})</i>" if tm else ""
            lines.append(f"{prefix}<b>{app}</b>{time_part}: {summary}")
        if len(items) > 3:
            lines.append(f"<i>+{len(items) - 3} more in center</i>")

    lines.append("")
    lines.append("<span alpha='70%'>Click: Center  •  Right: DND  •  Middle: Clear</span>")
    return "\n".join(lines)


def emit_bar(cnt: int, dnd: bool) -> None:
    items = load_history()
    has_critical = cnt > 0 and any((it.get("urgency") == "critical") for it in items[:max(cnt, 1)])
    classes: list[str] = []
    if dnd:
        classes.append("dnd")
        text = f"󰂛 {cnt}" if cnt > 0 else "󰂛"
    elif cnt > 0:
        classes.append("unread")
        if has_critical:
            classes.append("critical")
        text = f"󱅫 {cnt}"
    else:
        classes.append("none")
        text = "󰂚"

    payload = {
        "text": text,
        "class": classes[0] if len(classes) == 1 else classes,
        "tooltip": build_tooltip(cnt, dnd, items),
    }
    print(json.dumps(payload, ensure_ascii=False), flush=True)


def swaync_reader() -> None:
    has_client = bool(shutil.which("swaync-client"))
    while not STOP.is_set():
        if not has_client or subprocess.run(["pgrep", "-x", "swaync"], stdout=subprocess.DEVNULL).returncode != 0:
            EV_Q.put(("state", (0, False)))
            STOP.wait(3.0)
            continue

        proc = None
        try:
            proc = subprocess.Popen(
                ["swaync-client", "-swb"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            assert proc.stdout is not None
            for line in proc.stdout:
                if STOP.is_set():
                    break
                line = line.strip()
                if not line:
                    continue
                try:
                    data = json.loads(line)
                except Exception:
                    continue
                cls = str(data.get("class", ""))
                raw_cnt = str(data.get("text", "0")).strip()
                cnt = int(raw_cnt) if raw_cnt.isdigit() else 0
                dnd = "dnd" in cls
                EV_Q.put(("state", (cnt, dnd)))
        except Exception:
            pass
        finally:
            if proc is not None:
                proc.terminate()
                try:
                    proc.wait(timeout=1)
                except Exception:
                    proc.kill()
        if not STOP.is_set():
            STOP.wait(1.5)


cur_cnt = 0
cur_dnd = False
try:
    t = threading.Thread(target=swaync_reader, daemon=True)
    t.start()
    while not STOP.is_set():
        ev, val = EV_Q.get()
        if ev == "stop":
            break
        if ev == "state":
            cur_cnt, cur_dnd = val
        # Drain rapid bursts (e.g. swaync-client + notif-watcher arriving together)
        deadline = time.monotonic() + 0.06
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                break
            try:
                ev2, val2 = EV_Q.get(timeout=rem)
                if ev2 == "stop":
                    STOP.set()
                    break
                if ev2 == "state":
                    cur_cnt, cur_dnd = val2
            except queue.Empty:
                break
        if not STOP.is_set():
            emit_bar(cur_cnt, cur_dnd)
finally:
    try:
        if PID_FILE.exists() and PID_FILE.read_text(encoding="utf-8").strip() == str(os.getpid()):
            PID_FILE.unlink()
    except Exception:
        pass
PY
    ;;
  --refresh)
    push_eww
    ;;
  --view)
    VIEW="${2:-stacks}"
    [[ "$VIEW" == "all" ]] || VIEW="stacks"
    eww update notif_view="$VIEW" >/dev/null 2>&1 || true
    ;;
  --filter)
    FILTER="${2:-}"
    printf "%s" "$FILTER" > "$FILTER_FILE"
    eww update notif_filter="$FILTER" >/dev/null 2>&1 || true
    push_eww
    ;;
  --copy)
    ID="${2:-}"
    python3 - "$HISTORY_FILE" "$ID" <<'PY'
import json, shutil, subprocess, sys
from pathlib import Path
p = Path(sys.argv[1])
tid = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    raise SystemExit(0)
match = next((x for x in items if str(x.get("id", "")) == tid), None)
if not match:
    raise SystemExit(0)
parts = [str(match.get("summary", "")).strip(), str(match.get("body", "")).strip()]
text = "\n".join(part for part in parts if part)
if text and shutil.which("wl-copy"):
    subprocess.run(["wl-copy"], input=text, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
    ;;
  --open-swaync)
    "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    swaync-client -t -sw >/dev/null 2>&1 || true
    ;;
  --focus-app)
    APP="${2:-}"
    python3 - "$APP" <<'PY'
import json, subprocess, sys
app = sys.argv[1].strip().lower()
if not app:
    raise SystemExit
try:
    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
except Exception:
    clients = []
match = None
for c in clients:
    cls = str(c.get("class", "")).lower()
    icls = str(c.get("initialClass", "")).lower()
    ttl = str(c.get("title", "")).lower()
    if app in cls or app in icls or app in ttl or cls in app:
        match = c.get("address")
        break
if match:
    subprocess.run(["hyprctl", "dispatch", "focuswindow", f"address:{match}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
    "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    ;;
  --toggle-dnd)
    swaync-client -d -sw >/dev/null 2>&1 || true
    sleep 0.1
    push_eww
    ;;
  --clear-all)
    echo "[]" > "$HISTORY_FILE"
    printf "" > "$FILTER_FILE"
    eww update notif_filter="" >/dev/null 2>&1 || true
    swaync-client -C -sw >/dev/null 2>&1 || true
    push_eww
    ;;
  --dismiss)
    ID="${2:-}"
    python3 - "$HISTORY_FILE" "$ID" <<'PY'
import json, os, sys
from pathlib import Path
p = Path(sys.argv[1])
tid = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items = [x for x in items if str(x.get("id", "")) != tid]
tmp = p.with_suffix(".json.tmp")
tmp.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp, 0o600)
os.replace(tmp, p)
PY
    push_eww
    ;;
  --dismiss-app)
    APP="${2:-}"
    python3 - "$HISTORY_FILE" "$APP" <<'PY'
import json, os, sys
from pathlib import Path
p = Path(sys.argv[1])
target = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items = [x for x in items if (x.get("app") or "System") != target]
tmp = p.with_suffix(".json.tmp")
tmp.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp, 0o600)
os.replace(tmp, p)
PY
    push_eww
    ;;
esac
