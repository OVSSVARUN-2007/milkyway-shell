#!/usr/bin/env bash
# notifications.sh — swaync bar stream, expandable App Stacks, OTP/URL actions, muted-app filtering, timed DND snooze, and rich tooltips.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
HISTORY_FILE="$STATE_DIR/notifications.json"
MUTED_FILE="$STATE_DIR/notif-muted-apps.json"
FILTER_FILE="$STATE_DIR/notif-filter"
FILTER_SEQ_FILE="$STATE_DIR/notif-filter.seq"
DND_UNTIL_FILE="$STATE_DIR/dnd-until"
EXPAND_APP_FILE="$STATE_DIR/notif-expand-app"
EXPAND_ID_FILE="$STATE_DIR/notif-expand-id"
VIEW_FILE="$STATE_DIR/notif-view"
BAR_PID_FILE="${XDG_RUNTIME_DIR:-/tmp}/waybar-notif-bar.pid"

[[ -f "$HISTORY_FILE" ]] || { echo "[]" > "$HISTORY_FILE"; chmod 600 "$HISTORY_FILE" 2>/dev/null || true; }
[[ -f "$MUTED_FILE" ]] || { echo "[]" > "$MUTED_FILE"; chmod 600 "$MUTED_FILE" 2>/dev/null || true; }
[[ -f "$FILTER_FILE" ]] || printf "" > "$FILTER_FILE"
[[ -f "$VIEW_FILE" ]] || printf "stacks" > "$VIEW_FILE"
[[ -f "$EXPAND_APP_FILE" ]] || printf "" > "$EXPAND_APP_FILE"
[[ -f "$EXPAND_ID_FILE" ]] || printf "" > "$EXPAND_ID_FILE"

signal_bar() {
  if [[ -f "$BAR_PID_FILE" ]]; then
    local pid
    pid="$(<"$BAR_PID_FILE")"
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill -USR1 "$pid" 2>/dev/null || true
    fi
  fi
}

sync_swaync_if_empty() {
  local has_active
  has_active="$(python3 - "$HISTORY_FILE" "$MUTED_FILE" <<'PY'
import json, sys
from pathlib import Path
try:
    items = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
except Exception:
    items = []
try:
    muted = {str(x).strip().lower() for x in json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))}
except Exception:
    muted = set()
active = [
    x for x in items
    if not (bool(x.get("muted")) or (str(x.get("app", "")).strip().lower() in muted and x.get("urgency") != "critical"))
]
print("1" if active else "0")
PY
)"
  if [[ "$has_active" == "0" ]] && command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    swaync-client -C -sw >/dev/null 2>&1 || true
  fi
}

push_eww() {
  signal_bar
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  local dnd="false"
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    [[ "$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)" == "true" ]] && dnd="true"
  fi
  local filter="" view="stacks" exp_app="" exp_id="" dnd_until="0"
  [[ -f "$FILTER_FILE" ]] && filter="$(<"$FILTER_FILE")"
  [[ -f "$VIEW_FILE" ]] && view="$(<"$VIEW_FILE")"
  [[ -f "$EXPAND_APP_FILE" ]] && exp_app="$(<"$EXPAND_APP_FILE")"
  [[ -f "$EXPAND_ID_FILE" ]] && exp_id="$(<"$EXPAND_ID_FILE")"
  [[ -f "$DND_UNTIL_FILE" ]] && dnd_until="$(<"$DND_UNTIL_FILE")"

  python3 - "$HISTORY_FILE" "$MUTED_FILE" "$dnd" "$filter" "$view" "$exp_app" "$exp_id" "$dnd_until" <<'PY'
import datetime, json, subprocess, sys, time
from pathlib import Path

hist_p = Path(sys.argv[1])
muted_p = Path(sys.argv[2])
dnd = sys.argv[3]
query = sys.argv[4].strip().lower()
view = sys.argv[5].strip() or "stacks"
exp_app = sys.argv[6]
exp_id = sys.argv[7]
try:
    dnd_until = float(sys.argv[8] or 0)
except Exception:
    dnd_until = 0.0

now_t = time.time()
dnd_rem = ""
if dnd == "true" and dnd_until > now_t:
    secs = int(dnd_until - now_t)
    if secs >= 3600:
        dnd_rem = f"{secs // 3600}h {(secs % 3600) // 60}m"
    elif secs >= 60:
        dnd_rem = f"{max(1, (secs + 59) // 60)}m"
    else:
        dnd_rem = "<1m"

try:
    items = json.loads(hist_p.read_text(encoding="utf-8"))
    if not isinstance(items, list):
        items = []
except Exception:
    items = []

try:
    muted_apps = sorted({str(x).strip() for x in json.loads(muted_p.read_text(encoding="utf-8")) if str(x).strip()}, key=str.lower)
except Exception:
    muted_apps = []
muted_set = {m.lower() for m in muted_apps}

def rel_time(ts_val, fallback: str) -> str:
    try:
        ts = float(ts_val or 0)
    except Exception:
        return fallback
    if ts <= 0:
        return fallback
    diff = int(now_t - ts)
    if diff < 60:
        return "Just now"
    if diff < 3600:
        return f"{diff // 60}m ago"
    if diff < 86400:
        return f"{diff // 3600}h ago"
    dt = datetime.datetime.fromtimestamp(ts)
    today = datetime.date.today()
    if dt.date() == today - datetime.timedelta(days=1):
        return f"Yesterday {dt.strftime('%H:%M')}"
    return dt.strftime("%d %b %H:%M")

normalized = []
active_items = []
critical_items = []
muted_items = []

for it in items:
    if not isinstance(it, dict):
        continue
    app = str(it.get("app") or "System")
    urg = str(it.get("urgency") or "normal")
    if urg not in ("low", "normal", "critical"):
        urg = "normal"
    is_muted = (app.lower() in muted_set and urg != "critical") or bool(it.get("muted"))
    entry = {
        "id": str(it.get("id", "")),
        "app": app,
        "glyph": str(it.get("glyph") or ("󰀦" if urg == "critical" else "󰂚")),
        "image": str(it.get("image") or ""),
        "summary": str(it.get("summary") or ""),
        "body": str(it.get("body") or ""),
        "otp": str(it.get("otp") or ""),
        "url": str(it.get("url") or ""),
        "time": str(it.get("time") or ""),
        "rel_time": rel_time(it.get("ts"), str(it.get("time") or "")),
        "urgency": urg,
        "muted": is_muted,
    }
    normalized.append(entry)
    if is_muted:
        muted_items.append(entry)
    else:
        active_items.append(entry)
        if urg == "critical":
            critical_items.append(entry)

def matches_query(it: dict) -> bool:
    if not query:
        return True
    return (
        query in it["app"].lower()
        or query in it["summary"].lower()
        or query in it["body"].lower()
        or query in it["otp"].lower()
    )

filtered_active = [it for it in active_items if matches_query(it)]
filtered_critical = [it for it in critical_items if matches_query(it)]
filtered_muted = [it for it in muted_items if matches_query(it)]

if view == "critical":
    view_list = filtered_critical
elif view == "muted":
    view_list = filtered_muted
else:
    view_list = filtered_active

# Group into expandable App Stacks preserving most recent order
stacks = []
by_app = {}
for it in filtered_active:
    app = it["app"]
    if app not in by_app:
        st = {
            "app": app,
            "count": 1,
            "id": it["id"],
            "glyph": it["glyph"],
            "image": it["image"],
            "summary": it["summary"],
            "body": it["body"],
            "otp": it["otp"],
            "url": it["url"],
            "time": it["time"],
            "rel_time": it["rel_time"],
            "urgency": it["urgency"],
            "children": [it],
        }
        by_app[app] = st
        stacks.append(st)
    else:
        by_app[app]["count"] += 1
        if len(by_app[app]["children"]) < 8:
            by_app[app]["children"].append(it)
        if it["urgency"] == "critical":
            by_app[app]["urgency"] = "critical"
            by_app[app]["glyph"] = "󰀦"

subprocess.Popen([
    "eww", "update",
    f"notif_dnd={dnd}",
    f"notif_dnd_rem={dnd_rem}",
    f"notif_view={view}",
    f"notif_expanded_app={exp_app}",
    f"notif_expanded_id={exp_id}",
    f"notif_count={len(active_items)}",
    f"notif_critical_count={len(critical_items)}",
    f"notif_muted_count={len(muted_apps)}",
    f"notif_filtered_count={len(view_list)}",
    f"notif_list_json={json.dumps(view_list, ensure_ascii=False)}",
    f"notif_stacks_json={json.dumps(stacks, ensure_ascii=False)}",
    f"notif_muted_apps_json={json.dumps(muted_apps, ensure_ascii=False)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

case "${1:-}" in
  --bar)
    exec python3 - "$HISTORY_FILE" "$MUTED_FILE" "$DND_UNTIL_FILE" "$BAR_PID_FILE" <<'PY'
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
MUTED_FILE = Path(sys.argv[2])
DND_UNTIL_FILE = Path(sys.argv[3])
PID_FILE = Path(sys.argv[4])
STOP = threading.Event()
EV_Q: queue.Queue = queue.Queue()

PID_FILE.write_text(str(os.getpid()), encoding="utf-8")


def _cleanup(*_args):
    STOP.set()
    EV_Q.put(("stop", None))


signal.signal(signal.SIGTERM, _cleanup)
signal.signal(signal.SIGINT, _cleanup)
signal.signal(signal.SIGUSR1, lambda *_: EV_Q.put(("refresh", None)))


def load_muted() -> set[str]:
    try:
        data = json.loads(MUTED_FILE.read_text(encoding="utf-8"))
        return {str(x).strip().lower() for x in data if str(x).strip()}
    except Exception:
        return set()


def load_history() -> list[dict]:
    muted = load_muted()
    try:
        data = json.loads(HIST_FILE.read_text(encoding="utf-8"))
        if not isinstance(data, list):
            return []
        return [
            it for it in data
            if isinstance(it, dict)
            and not (bool(it.get("muted")) or (str(it.get("app", "")).strip().lower() in muted and it.get("urgency") != "critical"))
        ]
    except Exception:
        return []


def dnd_remaining_str() -> str:
    try:
        until = float(DND_UNTIL_FILE.read_text(encoding="utf-8").strip() or 0)
    except Exception:
        return ""
    rem = int(until - time.time())
    if rem <= 0:
        return ""
    if rem >= 3600:
        return f"{rem // 3600}h {(rem % 3600) // 60}m"
    if rem >= 60:
        return f"{max(1, (rem + 59) // 60)}m"
    return "<1m"


def check_snooze_expiry() -> None:
    if not DND_UNTIL_FILE.exists():
        return
    try:
        until = float(DND_UNTIL_FILE.read_text(encoding="utf-8").strip() or 0)
    except Exception:
        DND_UNTIL_FILE.unlink(missing_ok=True)
        return
    if until > 0 and time.time() >= until:
        DND_UNTIL_FILE.unlink(missing_ok=True)
        if shutil.which("swaync-client") and subprocess.run(["pgrep", "-x", "swaync"], stdout=subprocess.DEVNULL).returncode == 0:
            subprocess.run(["swaync-client", "-df", "-sw"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def clip(text: str, limit: int) -> str:
    one = " ".join(str(text or "").split())
    if len(one) <= limit:
        return one
    return one[: max(1, limit - 1)].rstrip() + "…"


def rel_short(ts_val, fallback: str) -> str:
    try:
        ts = float(ts_val or 0)
    except Exception:
        return fallback
    if ts <= 0:
        return fallback
    diff = int(time.time() - ts)
    if diff < 60:
        return "now"
    if diff < 3600:
        return f"{diff // 60}m"
    if diff < 86400:
        return f"{diff // 3600}h"
    return fallback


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
        rem = dnd_remaining_str()
        snooze_tag = f" ({rem} left)" if rem else ""
        header = f"󰂛  Do Not Disturb{snooze_tag}  •  {cnt} unread" if cnt > 0 else f"󰂛  Do Not Disturb{snooze_tag}  •  Active"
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
            tm = html.escape(rel_short(it.get("ts"), str(it.get("time") or "")))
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


def snooze_watcher() -> None:
    while not STOP.is_set():
        check_snooze_expiry()
        STOP.wait(15.0)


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
    threading.Thread(target=swaync_reader, daemon=True).start()
    threading.Thread(target=snooze_watcher, daemon=True).start()
    while not STOP.is_set():
        ev, val = EV_Q.get()
        if ev == "stop":
            break
        if ev == "state":
            cur_cnt, cur_dnd = val
            if not cur_dnd and DND_UNTIL_FILE.exists():
                DND_UNTIL_FILE.unlink(missing_ok=True)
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
    case "$VIEW" in
      stacks|all|critical|muted) ;;
      *) VIEW="stacks" ;;
    esac
    printf "%s" "$VIEW" > "$VIEW_FILE"
    eww update notif_view="$VIEW" >/dev/null 2>&1 || true
    push_eww
    ;;
  --filter)
    FILTER="${2:-}"
    printf "%s" "$FILTER" > "$FILTER_FILE"
    seq_id="$(date +%s%N)"
    printf "%s" "$seq_id" > "$FILTER_SEQ_FILE"
    eww update notif_filter="$FILTER" >/dev/null 2>&1 || true
    if [[ -n "$FILTER" ]]; then
      sleep 0.10
      [[ "$(cat "$FILTER_SEQ_FILE" 2>/dev/null || true)" == "$seq_id" ]] || exit 0
    fi
    push_eww
    ;;
  --expand-app)
    APP="${2:-}"
    CUR_APP=""
    [[ -f "$EXPAND_APP_FILE" ]] && CUR_APP="$(<"$EXPAND_APP_FILE")"
    if [[ "$CUR_APP" == "$APP" ]]; then
      printf "" > "$EXPAND_APP_FILE"
      eww update notif_expanded_app="" >/dev/null 2>&1 || true
    else
      printf "%s" "$APP" > "$EXPAND_APP_FILE"
      eww update notif_expanded_app="$APP" >/dev/null 2>&1 || true
    fi
    ;;
  --expand-id)
    ID="${2:-}"
    CUR_ID=""
    [[ -f "$EXPAND_ID_FILE" ]] && CUR_ID="$(<"$EXPAND_ID_FILE")"
    if [[ "$CUR_ID" == "$ID" ]]; then
      printf "" > "$EXPAND_ID_FILE"
      eww update notif_expanded_id="" >/dev/null 2>&1 || true
    else
      printf "%s" "$ID" > "$EXPAND_ID_FILE"
      eww update notif_expanded_id="$ID" >/dev/null 2>&1 || true
    fi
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
  --copy-otp)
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
otp = str(match.get("otp", "")).strip()
if otp and shutil.which("wl-copy"):
    subprocess.run(["wl-copy"], input=otp, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
    ;;
  --open-url)
    ID="${2:-}"
    python3 - "$HISTORY_FILE" "$ID" <<'PY'
import json, re, subprocess, sys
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
url = str(match.get("url", "")).strip()
if re.match(r"^https?://[^\s<>\"']+$", url):
    subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
PY
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    ;;
  --mute-app)
    APP="${2:-}"
    [[ -n "$APP" ]] || exit 0
    python3 - "$MUTED_FILE" "$HISTORY_FILE" "$APP" <<'PY'
import json, os, sys
from pathlib import Path
mp = Path(sys.argv[1])
hp = Path(sys.argv[2])
target = sys.argv[3].strip()
try:
    muted = json.loads(mp.read_text(encoding="utf-8"))
    if not isinstance(muted, list):
        muted = []
except Exception:
    muted = []
if not any(str(x).strip().lower() == target.lower() for x in muted):
    muted.append(target)
tmp_m = mp.with_suffix(".json.tmp")
tmp_m.write_text(json.dumps(muted, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp_m, 0o600)
os.replace(tmp_m, mp)

try:
    items = json.loads(hp.read_text(encoding="utf-8"))
except Exception:
    items = []
for x in items:
    if str(x.get("app", "")).strip().lower() == target.lower() and x.get("urgency") != "critical":
        x["muted"] = True
tmp_h = hp.with_suffix(".json.tmp")
tmp_h.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp_h, 0o600)
os.replace(tmp_h, hp)
PY
    sync_swaync_if_empty
    push_eww
    ;;
  --unmute-app)
    APP="${2:-}"
    [[ -n "$APP" ]] || exit 0
    python3 - "$MUTED_FILE" "$HISTORY_FILE" "$APP" <<'PY'
import json, os, sys
from pathlib import Path
mp = Path(sys.argv[1])
hp = Path(sys.argv[2])
target = sys.argv[3].strip().lower()
try:
    muted = json.loads(mp.read_text(encoding="utf-8"))
    if not isinstance(muted, list):
        muted = []
except Exception:
    muted = []
muted = [x for x in muted if str(x).strip().lower() != target]
tmp_m = mp.with_suffix(".json.tmp")
tmp_m.write_text(json.dumps(muted, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp_m, 0o600)
os.replace(tmp_m, mp)

try:
    items = json.loads(hp.read_text(encoding="utf-8"))
except Exception:
    items = []
for x in items:
    if str(x.get("app", "")).strip().lower() == target:
        x["muted"] = False
tmp_h = hp.with_suffix(".json.tmp")
tmp_h.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
os.chmod(tmp_h, 0o600)
os.replace(tmp_h, hp)
PY
    push_eww
    ;;
  --open-swaync)
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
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
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    ;;
  --toggle-dnd)
    cur_dnd="false"
    if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
      [[ "$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)" == "true" ]] && cur_dnd="true"
      swaync-client -d -sw >/dev/null 2>&1 || true
    fi
    [[ "$cur_dnd" == "true" ]] && rm -f "$DND_UNTIL_FILE"
    sleep 0.1
    push_eww
    ;;
  --dnd-snooze)
    MINS="${2:-15}"
    [[ "$MINS" =~ ^[0-9]+$ ]] || MINS=15
    UNTIL="$(( $(date +%s) + MINS * 60 ))"
    printf "%s" "$UNTIL" > "$DND_UNTIL_FILE"
    if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
      swaync-client -dn -sw >/dev/null 2>&1 || true
    fi
    sleep 0.1
    push_eww
    ;;
  --clear-all)
    echo "[]" > "$HISTORY_FILE"
    printf "" > "$FILTER_FILE"
    printf "" > "$EXPAND_APP_FILE"
    printf "" > "$EXPAND_ID_FILE"
    eww update notif_filter="" notif_expanded_app="" notif_expanded_id="" >/dev/null 2>&1 || true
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
    sync_swaync_if_empty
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
    sync_swaync_if_empty
    push_eww
    ;;
esac
