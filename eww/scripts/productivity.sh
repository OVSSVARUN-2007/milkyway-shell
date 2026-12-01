#!/usr/bin/env bash
# productivity.sh — Focus Profiles (Work/Deep/Gaming), Quick Tasks checklist, and Clipboard History picker.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
TASKS_FILE="$STATE_DIR/tasks.json"
TASK_DRAFT_FILE="$STATE_DIR/task-draft"
CLIP_FILE="$STATE_DIR/clipboard.json"
FOCUS_FILE="$STATE_DIR/focus-profile"
PREV_THEME_FILE="$STATE_DIR/focus-prev-theme"

[[ -f "$TASKS_FILE" ]] || echo "[]" > "$TASKS_FILE"

push_tasks() {
  local tasks profile="off" focus_on="false"
  tasks="$(cat "$TASKS_FILE" 2>/dev/null || echo '[]')"
  [[ -f "$FOCUS_FILE" ]] && profile="$(<"$FOCUS_FILE")"
  [[ "$profile" != "off" && -n "$profile" ]] && focus_on="true"
  eww update prod_tasks_json="$tasks" prod_focus_mode="$focus_on" prod_focus_profile="$profile" >/dev/null 2>&1 || true
}

apply_focus_profile() {
  local prof="$1"
  local cur="off"
  [[ -f "$FOCUS_FILE" ]] && cur="$(<"$FOCUS_FILE")"

  if [[ "$prof" == "off" || "$prof" == "$cur" ]]; then
    echo "off" > "$FOCUS_FILE"
    command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1 && swaync-client -df -sw >/dev/null 2>&1 || true
    "$SCRIPTS_DIR/clock-tools.py" --pomo-reset >/dev/null 2>&1 || true
    [[ -f /tmp/waybar-shell-caffeine.pid ]] && "$SCRIPTS_DIR/quicksettings.sh" --toggle-caffeine >/dev/null 2>&1 || true
    if [[ -f "$PREV_THEME_FILE" ]]; then
      local prev
      prev="$(<"$PREV_THEME_FILE")"
      rm -f "$PREV_THEME_FILE"
      [[ -n "$prev" ]] && setsid -f "$WAYBAR_DIR/switch-theme.sh" "$prev" >/dev/null 2>&1
    fi
    notify-send -u normal "Focus" "Focus profile turned off." >/dev/null 2>&1 || true
  else
    if [[ "$cur" == "off" && -f "$STATE_DIR/theme" ]]; then
      cp -f "$STATE_DIR/theme" "$PREV_THEME_FILE"
    fi
    echo "$prof" > "$FOCUS_FILE"
    command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1 && swaync-client -dn -sw >/dev/null 2>&1 || true
    case "$prof" in
      work)
        "$SCRIPTS_DIR/clock-tools.py" --pomo-reset >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/clock-tools.py" --pomo-toggle >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/battery.sh" --set-profile balanced >/dev/null 2>&1 || true
        setsid -f "$WAYBAR_DIR/switch-theme.sh" minimal-flat >/dev/null 2>&1
        notify-send -u normal "Focus: Work" "DND + Pomodoro + Balanced + Minimal Flat" >/dev/null 2>&1 || true
        ;;
      deep)
        "$SCRIPTS_DIR/clock-tools.py" --pomo-reset >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/clock-tools.py" --pomo-toggle >/dev/null 2>&1 || true
        [[ ! -f /tmp/waybar-shell-caffeine.pid ]] && "$SCRIPTS_DIR/quicksettings.sh" --toggle-caffeine >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/battery.sh" --set-profile power-saver >/dev/null 2>&1 || true
        notify-send -u normal "Focus: Deep" "DND + Pomodoro + Caffeine + Power Saver" >/dev/null 2>&1 || true
        ;;
      gaming)
        [[ ! -f /tmp/waybar-shell-caffeine.pid ]] && "$SCRIPTS_DIR/quicksettings.sh" --toggle-caffeine >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/battery.sh" --set-profile performance >/dev/null 2>&1 || true
        setsid -f "$WAYBAR_DIR/switch-theme.sh" cyberpunk-neon >/dev/null 2>&1
        notify-send -u normal "Focus: Gaming" "DND + Caffeine + Performance + Cyberpunk Neon" >/dev/null 2>&1 || true
        ;;
    esac
  fi
  "$SCRIPTS_DIR/quicksettings.sh" --refresh >/dev/null 2>&1 || true
  push_tasks
}

case "${1:-}" in
  --refresh)
    push_tasks
    ;;
  --task-draft)
    printf '%s' "${2:-}" > "$TASK_DRAFT_FILE"
    ;;
  --task-add-draft)
    TEXT=""
    [[ -f "$TASK_DRAFT_FILE" ]] && TEXT="$(<"$TASK_DRAFT_FILE")"
    "$0" --task-add "$TEXT"
    ;;
  --task-add)
    TEXT="${2:-}"
    python3 - "$TASKS_FILE" "$TEXT" <<'PY'
import datetime, json, re, sys, time
from pathlib import Path
p = Path(sys.argv[1])
raw = sys.argv[2].strip()
if not raw:
    raise SystemExit
due_date = ""
due_time = ""
today = datetime.date.today()
m = re.match(r"^@(today|tomorrow|\d{4}-\d{2}-\d{2})(?:\s+(\d{1,2}:\d{2}))?\s+(.+)$", raw, flags=re.I)
if m:
    tag = m.group(1).lower()
    if tag == "today":
        due_date = today.strftime("%Y-%m-%d")
    elif tag == "tomorrow":
        due_date = (today + datetime.timedelta(days=1)).strftime("%Y-%m-%d")
    else:
        due_date = tag
    due_time = m.group(2) or ""
    txt = m.group(3).strip()
else:
    txt = raw
if not txt:
    raise SystemExit
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items.insert(0, {
    "id": str(int(time.time() * 1000)),
    "text": txt,
    "done": False,
    "due_date": due_date,
    "due_time": due_time,
    "badge": (f"{due_date[5:]} {due_time}".strip() if due_date else ""),
})
p.write_text(json.dumps(items[:30], ensure_ascii=False), encoding="utf-8")
PY
    : > "$TASK_DRAFT_FILE"
    eww update prod_task_input=" " >/dev/null 2>&1 || true
    eww update prod_task_input="" >/dev/null 2>&1 || true
    push_tasks
    "$SCRIPTS_DIR/calendar.sh" --refresh-local >/dev/null 2>&1 || true
    ;;
  --task-delete)
    TID="${2:-}"
    python3 - "$TASKS_FILE" "$TID" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
tid = sys.argv[2]
try:
    items = [x for x in json.loads(p.read_text(encoding="utf-8")) if str(x.get("id", "")) != tid]
except Exception:
    items = []
p.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
PY
    push_tasks
    "$SCRIPTS_DIR/calendar.sh" --refresh-local >/dev/null 2>&1 || true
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
    "$SCRIPTS_DIR/calendar.sh" --refresh-local >/dev/null 2>&1 || true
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
    "$SCRIPTS_DIR/calendar.sh" --refresh-local >/dev/null 2>&1 || true
    ;;
  --toggle-focus)
    apply_focus_profile "deep"
    ;;
  --focus-profile)
    apply_focus_profile "${2:-off}"
    ;;
  --clipboard)
    exec "$SCRIPTS_DIR/popup-toggle.sh" clipboard
    ;;
esac
