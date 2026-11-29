#!/usr/bin/env bash
# calendar.sh — Month grid, Google Calendar (.ics) + khal/gcalcli 7-day integration, and agenda sync.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/waybar-shell/config.json"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CAL_STATE="$STATE_DIR/calendar-ym"
EVENTS_CACHE="$STATE_DIR/cal-events-cache.json"

emit_bar_date() {
  local d
  d="$(date '+%a, %d %b %Y')"
  jq -cn --arg text "$d" '{text: $text, tooltip: "Open Calendar / Google Agenda"}'
}

refresh_calendar() {
  local ym skip_fetch="${1:-0}" force="${2:-0}"
  if [[ -f "$CAL_STATE" ]]; then
    ym="$(<"$CAL_STATE")"
  else
    ym="$(date '+%Y-%m')"
    echo "$ym" > "$CAL_STATE"
  fi

  python3 - "$ym" "$EVENTS_CACHE" "$CONFIG_FILE" "$skip_fetch" "$force" <<'PY'
import calendar, datetime, json, re, shutil, subprocess, sys, time, urllib.request
from pathlib import Path

ym_str, cache_path_str, cfg_path_str, skip_str, force_str = sys.argv[1:6]
cache_path = Path(cache_path_str)
cfg_path = Path(cfg_path_str)
skip_fetch = skip_str == "1"
force_fetch = force_str == "1"

try:
    year, month = map(int, ym_str.split("-"))
except Exception:
    now = datetime.date.today()
    year, month = now.year, now.month

today = datetime.date.today()
now_local = datetime.datetime.now().astimezone()
end_dt = now_local + datetime.timedelta(days=7)

def load_ics_urls():
    try:
        cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        urls = cfg.get("calendar", {}).get("ics_urls", [])
        return [u.strip() for u in urls if isinstance(u, str) and u.strip()]
    except Exception:
        return []

def parse_ics_dt(raw: str):
    val = raw.split(":", 1)[-1].strip()
    is_utc = val.endswith("Z")
    val = val.rstrip("Z")
    try:
        if len(val) == 8:
            d = datetime.date(int(val[0:4]), int(val[4:6]), int(val[6:8]))
            return datetime.datetime.combine(d, datetime.time(0, 0), tzinfo=now_local.tzinfo), True
        if "T" in val:
            dt = datetime.datetime.strptime(val[:15], "%Y%m%dT%H%M%S")
            if is_utc:
                dt = dt.replace(tzinfo=datetime.timezone.utc).astimezone(now_local.tzinfo)
            else:
                dt = dt.replace(tzinfo=now_local.tzinfo)
            return dt, False
    except Exception:
        pass
    return None, False

def fetch_ics_events(urls):
    found = []
    for url in urls:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "waybar-arch-shell/4.0"})
            with urllib.request.urlopen(req, timeout=5) as resp:
                raw = resp.read().decode("utf-8", errors="ignore")
            # Unfold RFC5545 continuation lines
            raw = re.sub(r"\r?\n[ \t]", "", raw)
            for block in re.findall(r"BEGIN:VEVENT(.*?)END:VEVENT", raw, flags=re.S):
                summary_m = re.search(r"^SUMMARY(?:;[^:]*)?:(.*)$", block, flags=re.M)
                dtstart_m = re.search(r"^DTSTART[^:\r\n]*:(.*)$", block, flags=re.M)
                if not summary_m or not dtstart_m:
                    continue
                summary = summary_m.group(1).strip().replace("\\,", ",").replace("\\n", " ")
                dt, all_day = parse_ics_dt(dtstart_m.group(1))
                if not dt:
                    continue
                if now_local - datetime.timedelta(hours=2) <= dt <= end_dt:
                    when = dt.strftime("%a %d") if all_day else dt.strftime("%a %d · %I:%M %p")
                    found.append({
                        "ts": dt.timestamp(),
                        "date": dt.strftime("%Y-%m-%d"),
                        "when": when,
                        "title": summary,
                        "line": f"{when} — {summary}",
                    })
        except Exception:
            continue
    found.sort(key=lambda x: x["ts"])
    return found

ics_urls = load_ics_urls()
events_data = []
event_dates = set()
has_source = bool(ics_urls)

use_cache = False
if cache_path.exists() and not force_fetch:
    try:
        cached = json.loads(cache_path.read_text(encoding="utf-8"))
        if skip_fetch or (time.time() - cached.get("ts", 0) < 900):
            events_data = cached.get("items", [])
            event_dates = set(cached.get("dates", []))
            has_source = bool(cached.get("has_source", has_source))
            use_cache = True
    except Exception:
        pass

if not use_cache:
    if ics_urls:
        events_data = fetch_ics_events(ics_urls)
        event_dates = {e["date"] for e in events_data}
    if not events_data and shutil.which("khal"):
        try:
            out = subprocess.check_output(["khal", "list", "--format", "{start-date} {start-time} {title}", "today", "7d"], text=True, stderr=subprocess.DEVNULL, timeout=2)
            for line in out.splitlines():
                s = line.strip()
                if s and not s.startswith("No events"):
                    has_source = True
                    events_data.append({"when": "Upcoming", "title": s, "line": s, "date": today.strftime("%Y-%m-%d")})
        except Exception:
            pass
    elif not events_data and shutil.which("gcalcli"):
        try:
            end_s = (today + datetime.timedelta(days=7)).strftime("%Y-%m-%d")
            out = subprocess.check_output(["gcalcli", "--nocolor", "agenda", today.strftime("%Y-%m-%d"), end_s], text=True, stderr=subprocess.DEVNULL, timeout=3)
            for line in out.splitlines():
                s = line.strip()
                if s and "No Events Found" not in s:
                    has_source = True
                    events_data.append({"when": "Agenda", "title": s, "line": s, "date": today.strftime("%Y-%m-%d")})
        except Exception:
            pass
    events_data = events_data[:12]
    try:
        cache_path.write_text(json.dumps({
            "ts": time.time(),
            "has_source": has_source,
            "items": events_data,
            "dates": sorted(event_dates),
        }), encoding="utf-8")
    except Exception:
        pass

cal = calendar.Calendar(firstweekday=6)
weeks = []
for week in cal.monthdatescalendar(year, month):
    row = []
    for d in week:
        row.append({
            "day": d.day,
            "in_month": (d.month == month),
            "is_today": (d == today),
            "has_event": (d.strftime("%Y-%m-%d") in event_dates),
        })
    weeks.append(row)

title = f"{calendar.month_name[month]} {year}"
lines_only = [e.get("line", "") for e in events_data[:4]]

if shutil.which("eww"):
    subprocess.Popen([
        "eww", "update",
        f"cal_title={title}",
        f"cal_weeks_json={json.dumps(weeks)}",
        f"cal_events_json={json.dumps(lines_only)}",
        f"cal_agenda_json={json.dumps(events_data)}",
        f"cal_has_events={'true' if bool(events_data) else 'false'}",
        f"cal_google_configured={'true' if bool(ics_urls) else 'false'}",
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
  refresh_calendar 1 0
}

case "${1:-}" in
  --bar-date)
    emit_bar_date
    ;;
  --tab)
    eww update cal_tab="${2:-month}" >/dev/null 2>&1 || true
    ;;
  --refresh)
    echo "$(date '+%Y-%m')" > "$CAL_STATE"
    refresh_calendar 0 0
    ;;
  --sync)
    refresh_calendar 0 1
    ;;
  --save-ics)
    URL="${2:-}"
    python3 - "$CONFIG_FILE" "$URL" <<'PY'
import json, sys
from pathlib import Path
cfg_p = Path(sys.argv[1])
url = sys.argv[2].strip()
cfg_p.parent.mkdir(parents=True, exist_ok=True)
try:
    cfg = json.loads(cfg_p.read_text(encoding="utf-8"))
except Exception:
    cfg = {}
cal = cfg.setdefault("calendar", {})
if url:
    cal["ics_urls"] = [url]
cfg_p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
    eww update cal_ics_input="" >/dev/null 2>&1 || true
    refresh_calendar 0 1
    ;;
  --prev)
    shift_month -1
    ;;
  --next)
    shift_month 1
    ;;
  --open)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      CMD="$("$HOME/.config/eww/scripts/shell-config.py" --get calendar.open_cmd 2>/dev/null || true)"
      if [[ -n "$CMD" ]]; then
        bash -c "$CMD" >/dev/null 2>&1
      elif command -v gnome-calendar >/dev/null 2>&1; then
        gnome-calendar >/dev/null 2>&1
      elif command -v khal >/dev/null 2>&1 && command -v kitty >/dev/null 2>&1; then
        kitty -e khal interactive >/dev/null 2>&1
      else
        xdg-open "https://calendar.google.com" >/dev/null 2>&1
      fi
    ' >/dev/null 2>&1
    ;;
esac
