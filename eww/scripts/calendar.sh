#!/usr/bin/env bash
# calendar.sh — Bar date JSON, month calendar grid generator, navigation, and gcalcli/khal 7-day events.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CAL_STATE="$STATE_DIR/calendar-ym"

emit_bar_date() {
  local d
  d="$(date '+%a, %d %b %Y')"
  jq -cn --arg text "$d" '{text: $text, tooltip: "Open Calendar"}'
}

refresh_calendar() {
  local ym
  if [[ -f "$CAL_STATE" ]]; then
    ym="$(<"$CAL_STATE")"
  else
    ym="$(date '+%Y-%m')"
    echo "$ym" > "$CAL_STATE"
  fi

  python3 - "$ym" "$SCRIPTS_DIR" <<'PY'
import calendar, datetime, json, shutil, subprocess, sys
from pathlib import Path

ym_str, scripts_dir = sys.argv[1], Path(sys.argv[2])
try:
    year, month = map(int, ym_str.split("-"))
except Exception:
    now = datetime.date.today()
    year, month = now.year, now.month

today = datetime.date.today()
cal = calendar.Calendar(firstweekday=6)  # Sunday first like screenshot
weeks = []
for week in cal.monthdatescalendar(year, month):
    row = []
    for d in week:
        row.append({
            "day": d.day,
            "in_month": (d.month == month),
            "is_today": (d == today),
        })
    weeks.append(row)

title = f"{calendar.month_name[month]} {year}"

# Detect upcoming 7-day events via khal or gcalcli
events = []
has_source = False
if shutil.which("khal"):
    has_source = True
    try:
        out = subprocess.check_output(["khal", "list", "today", "7d"], text=True, stderr=subprocess.DEVNULL, timeout=4)
        for line in out.splitlines():
            line = line.strip()
            if line and not line.startswith("No events"):
                events.append(line)
    except Exception:
        pass
elif shutil.which("gcalcli"):
    has_source = True
    try:
        end = (today + datetime.timedelta(days=7)).strftime("%Y-%m-%d")
        out = subprocess.check_output(
            ["gcalcli", "--nocolor", "agenda", today.strftime("%Y-%m-%d"), end],
            text=True, stderr=subprocess.DEVNULL, timeout=5
        )
        for line in out.splitlines():
            line = line.strip()
            if line and "No Events Found" not in line:
                events.append(line)
    except Exception:
        pass

events = events[:8]
has_events = bool(has_source and events)

if shutil.which("eww") and subprocess.run(["pgrep", "-x", "eww"], stdout=subprocess.DEVNULL).returncode == 0:
    subprocess.run([
        "eww", "update",
        f"cal_title={title}",
        f"cal_weeks_json={json.dumps(weeks)}",
        f"cal_events_json={json.dumps(events)}",
        f"cal_has_events={'true' if has_events else 'false'}",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

shift_month() {
  local delta="$1"
  local ym
  [[ -f "$CAL_STATE" ]] && ym="$(<"$CAL_STATE")" || ym="$(date '+%Y-%m')"
  python3 - "$ym" "$delta" "$CAL_STATE" <<'PY'
import sys
from pathlib import Path
y, m = map(int, sys.argv[1].split("-"))
m += int(sys.argv[2])
while m < 1:
    m += 12
    y -= 1
while m > 12:
    m -= 12
    y += 1
Path(sys.argv[3]).write_text(f"{y:04d}-{m:02d}", encoding="utf-8")
PY
  refresh_calendar
}

case "${1:-}" in
  --bar-date)
    emit_bar_date
    ;;
  --refresh)
    echo "$(date '+%Y-%m')" > "$CAL_STATE"
    refresh_calendar
    ;;
  --prev)
    shift_month -1
    ;;
  --next)
    shift_month 1
    ;;
  --open)
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    CMD="$("$SCRIPTS_DIR/shell-config.py" --get calendar.open_cmd 2>/dev/null || true)"
    if [[ -n "$CMD" ]]; then
      nohup bash -c "$CMD" >/dev/null 2>&1 &
    elif command -v gnome-calendar >/dev/null 2>&1; then
      nohup gnome-calendar >/dev/null 2>&1 &
    elif command -v khal >/dev/null 2>&1 && command -v kitty >/dev/null 2>&1; then
      nohup kitty -e khal interactive >/dev/null 2>&1 &
    else
      nohup xdg-open "https://calendar.google.com" >/dev/null 2>&1 &
    fi
    ;;
esac
