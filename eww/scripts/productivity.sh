#!/usr/bin/env bash
# productivity.sh — Quick Tasks checklist, 1-click Focus Mode (DND + Pomodoro + Caffeine), and Clipboard picker.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
TASKS_FILE="$STATE_DIR/tasks.json"
CLIP_FILE="$STATE_DIR/clipboard.json"
FOCUS_FILE="$STATE_DIR/focus-mode"

[[ -f "$TASKS_FILE" ]] || echo "[]" > "$TASKS_FILE"

push_tasks() {
  local tasks focus_on="false"
  tasks="$(cat "$TASKS_FILE" 2>/dev/null || echo '[]')"
  [[ -f "$FOCUS_FILE" && "$(<"$FOCUS_FILE")" == "1" ]] && focus_on="true"
  eww update prod_tasks_json="$tasks" prod_focus_mode="$focus_on" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --refresh)
    push_tasks
    ;;
  --task-add)
    TEXT="${2:-}"
    python3 - "$TASKS_FILE" "$TEXT" <<'PY'
import json, sys, time
from pathlib import Path
p = Path(sys.argv[1])
txt = sys.argv[2].strip()
if not txt:
    raise SystemExit
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items.insert(0, {"id": str(int(time.time() * 1000)), "text": txt, "done": False})
p.write_text(json.dumps(items[:20], ensure_ascii=False), encoding="utf-8")
PY
    eww update prod_task_input="" >/dev/null 2>&1 || true
    push_tasks
    ;;
  --task-toggle)
    TID="${2:-}"
    python3 - "$TASKS_FILE" "$TID" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
tid = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
for item in items:
    if str(item.get("id", "")) == tid:
        item["done"] = not bool(item.get("done", False))
p.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
PY
    push_tasks
    ;;
  --task-clear-done)
    python3 - "$TASKS_FILE" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
try:
    items = [x for x in json.loads(p.read_text(encoding="utf-8")) if not x.get("done")]
except Exception:
    items = []
p.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
PY
    push_tasks
    ;;
  --toggle-focus)
    CUR="0"
    [[ -f "$FOCUS_FILE" ]] && CUR="$(<"$FOCUS_FILE")"
    if [[ "$CUR" == "1" ]]; then
      echo "0" > "$FOCUS_FILE"
      command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1 && swaync-client -df -sw >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/clock-tools.py" --pomo-reset >/dev/null 2>&1 || true
      [[ -f /tmp/waybar-shell-caffeine.pid ]] && "$SCRIPTS_DIR/quicksettings.sh" --toggle-caffeine >/dev/null 2>&1 || true
      notify-send -u normal "Focus Mode" "Focus session ended." >/dev/null 2>&1 || true
    else
      echo "1" > "$FOCUS_FILE"
      command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1 && swaync-client -dn -sw >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/clock-tools.py" --pomo-reset >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/clock-tools.py" --pomo-toggle >/dev/null 2>&1 || true
      [[ ! -f /tmp/waybar-shell-caffeine.pid ]] && "$SCRIPTS_DIR/quicksettings.sh" --toggle-caffeine >/dev/null 2>&1 || true
      notify-send -u normal "Focus Mode" "DND + Pomodoro + Caffeine active." >/dev/null 2>&1 || true
    fi
    "$SCRIPTS_DIR/quicksettings.sh" --refresh >/dev/null 2>&1 || true
    push_tasks
    ;;
  --clipboard)
    setsid -f python3 - "$CLIP_FILE" <<'PY' >/dev/null 2>&1
import json, subprocess, sys, time
from pathlib import Path

subprocess.run([str(Path.home() / ".config/eww/scripts/popup-toggle.sh"), "--close-all"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(0.25)
p = Path(sys.argv[1])
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
if not items:
    subprocess.run(["notify-send", "-u", "normal", "Clipboard", "History is empty yet."])
    raise SystemExit

labels = [item.replace("\n", " ")[:75] for item in items]
proc = subprocess.run(
    ["rofi", "-dmenu", "-i", "-p", "Clipboard", "-format", "i"],
    input="\n".join(labels),
    text=True,
    capture_output=True,
)
idx = proc.stdout.strip()
if idx.isdigit() and 0 <= int(idx) < len(items):
    subprocess.run(["wl-copy"], input=items[int(idx)], text=True)
PY
    ;;
esac
