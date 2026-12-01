#!/usr/bin/env bash
# calendar.sh — Month grid, multi-source .ics (Google Secret iCal / WebCal / local) + khal/gcalcli 7-day sync & diagnostics.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/waybar-shell/config.json"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CAL_STATE="$STATE_DIR/calendar-ym"
EVENTS_CACHE="$STATE_DIR/cal-events-cache.json"
ICS_DRAFT_FILE="$STATE_DIR/cal-ics-draft"

emit_bar_date() {
  local d
  d="$(date '+%a, %d %b %Y')"
  jq -cn --arg text "$d" '{text: $text, tooltip: "Click: Calendar & Tasks · Right-click: Clock Tools"}'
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
import calendar, datetime, json, re, shutil, subprocess, sys, time, urllib.error, urllib.parse, urllib.request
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
start_win = now_local - datetime.timedelta(hours=2)
end_dt = now_local + datetime.timedelta(days=7)

def normalize_url(u: str) -> str:
    u = u.strip()
    if u.startswith("webcal://"):
        u = "https://" + u[len("webcal://"):]
    return u

def load_ics_urls():
    try:
        cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        urls = cfg.get("calendar", {}).get("ics_urls", [])
        out = []
        for u in urls:
            if isinstance(u, str) and u.strip():
                nu = normalize_url(u)
                if nu not in out:
                    out.append(nu)
        return out
    except Exception:
        return []

def label_for_source(u: str) -> str:
    if u.startswith(("http://", "https://")):
        p = urllib.parse.urlparse(u)
        host = p.netloc or u
        if "calendar.google.com" in host:
            tag = "private" if "/private-" in p.path else ("public" if "/public/" in p.path else "gcal")
            parts = [x for x in p.path.split("/") if x]
            ident = urllib.parse.unquote(parts[2]) if len(parts) >= 3 and parts[1] == "ical" else host
            return f"Google ({tag}): {ident[:24]}"
        return f"{host}{p.path[:18]}"
    return Path(u).expanduser().name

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

def expand_rrule_dates(dt, rrule: str):
    if not rrule:
        return [dt] if start_win <= dt <= end_dt else []
    freq_m = re.search(r"FREQ=([A-Z]+)", rrule)
    if not freq_m:
        return [dt] if start_win <= dt <= end_dt else []
    freq = freq_m.group(1)
    int_m = re.search(r"INTERVAL=(\d+)", rrule)
    interval = max(1, int(int_m.group(1))) if int_m else 1
    until_m = re.search(r"UNTIL=([0-9TZ]+)", rrule)
    until_dt = None
    if until_m:
        until_dt, _ = parse_ics_dt(until_m.group(1))

    hits = []
    cur = dt
    steps = 0
    while cur <= end_dt and steps < 800:
        steps += 1
        if until_dt and cur > until_dt:
            break
        if start_win <= cur <= end_dt:
            hits.append(cur)
        if freq == "DAILY":
            cur += datetime.timedelta(days=interval)
        elif freq == "WEEKLY":
            cur += datetime.timedelta(weeks=interval)
        elif freq == "MONTHLY":
            y = cur.year + (cur.month - 1 + interval) // 12
            m = (cur.month - 1 + interval) % 12 + 1
            d = min(cur.day, calendar.monthrange(y, m)[1])
            cur = cur.replace(year=y, month=m, day=d)
        elif freq == "YEARLY":
            y = cur.year + interval
            d = min(cur.day, calendar.monthrange(y, cur.month)[1])
            cur = cur.replace(year=y, month=cur.month, day=d)
        else:
            break
    return hits

def fetch_ics_events(urls):
    found = []
    errors = []
    ok_sources = 0
    for url in urls:
        raw = ""
        try:
            if url.startswith(("http://", "https://")):
                req = urllib.request.Request(url, headers={"User-Agent": "waybar-arch-shell/4.0"})
                with urllib.request.urlopen(req, timeout=6) as resp:
                    raw = resp.read().decode("utf-8", errors="ignore")
            else:
                fp = Path(url[7:] if url.startswith("file://") else url).expanduser()
                raw = fp.read_text(encoding="utf-8", errors="ignore")
            if "BEGIN:VCALENDAR" not in raw:
                errors.append(f"{label_for_source(url)}: Invalid .ics data")
                continue
            ok_sources += 1
            raw = re.sub(r"\r?\n[ \t]", "", raw)
            for block in re.findall(r"BEGIN:VEVENT(.*?)END:VEVENT", raw, flags=re.S):
                summary_m = re.search(r"^SUMMARY(?:;[^:]*)?:(.*)$", block, flags=re.M)
                dtstart_m = re.search(r"^DTSTART[^:\r\n]*:(.*)$", block, flags=re.M)
                if not summary_m or not dtstart_m:
                    continue
                summary = summary_m.group(1).strip().replace("\\,", ",").replace("\\;", ";").replace("\\n", " ")
                dt, all_day = parse_ics_dt(dtstart_m.group(1))
                if not dt:
                    continue
                rrule_m = re.search(r"^RRULE:(.*)$", block, flags=re.M)
                occ_list = expand_rrule_dates(dt, rrule_m.group(1).strip() if rrule_m else "")
                for occ in occ_list:
                    when = occ.strftime("%a %d") if all_day else occ.strftime("%a %d · %I:%M %p")
                    found.append({
                        "ts": occ.timestamp(),
                        "date": occ.strftime("%Y-%m-%d"),
                        "when": when,
                        "title": summary,
                        "line": f"{when} — {summary}",
                    })
        except urllib.error.HTTPError as e:
            if e.code == 404 and "/public/basic.ics" in url:
                errors.append("HTTP 404: Public iCal disabled. Use Google Calendar 'Secret address in iCal format' or make calendar public.")
            else:
                errors.append(f"HTTP {e.code} on calendar source")
        except Exception as e:
            errors.append(f"Sync failed: {str(e)[:60]}")
    found.sort(key=lambda x: x["ts"])
    return found, errors, ok_sources

ics_urls = load_ics_urls()
sources_ui = [{"url": u, "label": label_for_source(u)} for u in ics_urls]
events_data = []
event_dates = set()
has_source = bool(ics_urls)
sync_status = ""

use_cache = False
if cache_path.exists() and not force_fetch:
    try:
        cached = json.loads(cache_path.read_text(encoding="utf-8"))
        if skip_fetch or (time.time() - cached.get("ts", 0) < 900 and cached.get("urls") == ics_urls):
            events_data = cached.get("items", [])
            event_dates = set(cached.get("dates", []))
            has_source = bool(cached.get("has_source", has_source))
            sync_status = str(cached.get("sync_status", ""))
            use_cache = True
    except Exception:
        pass

if not use_cache:
    errors = []
    ok_sources = 0
    if ics_urls:
        events_data, errors, ok_sources = fetch_ics_events(ics_urls)
        event_dates = {e["date"] for e in events_data}
    if not events_data and shutil.which("khal"):
        try:
            out = subprocess.check_output(["khal", "list", "--format", "{start-date} {start-time} {title}", "today", "7d"], text=True, stderr=subprocess.DEVNULL, timeout=2)
            has_source = True
            ok_sources += 1
            for line in out.splitlines():
                s = line.strip()
                if s and not s.startswith("No events"):
                    events_data.append({"when": "Upcoming", "title": s, "line": s, "date": today.strftime("%Y-%m-%d")})
        except Exception:
            pass
    elif not events_data and shutil.which("gcalcli"):
        try:
            end_s = (today + datetime.timedelta(days=7)).strftime("%Y-%m-%d")
            out = subprocess.check_output(["gcalcli", "--nocolor", "agenda", today.strftime("%Y-%m-%d"), end_s], text=True, stderr=subprocess.DEVNULL, timeout=3)
            has_source = True
            ok_sources += 1
            for line in out.splitlines():
                s = line.strip()
                if s and "No Events Found" not in s:
                    events_data.append({"when": "Agenda", "title": s, "line": s, "date": today.strftime("%Y-%m-%d")})
        except Exception:
            pass

    if errors and ok_sources == 0:
        sync_status = errors[0]
    elif errors:
        sync_status = f"Partial sync ({len(events_data)} events) · {errors[0]}"
    elif ok_sources > 0:
        sync_status = f"Synced · {len(events_data)} upcoming event(s)"
    elif not ics_urls:
        sync_status = "Add an .ics URL (Google Secret iCal, iCloud, Nextcloud, Outlook) or local .ics path"

    events_data = events_data[:12]
    try:
        cache_path.write_text(json.dumps({
            "ts": time.time(),
            "urls": ics_urls,
            "has_source": has_source,
            "sync_status": sync_status,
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
        f"cal_sync_status={sync_status}",
        f"cal_sources_json={json.dumps(sources_ui)}",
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

save_ics_url() {
  local url="${1:-}"
  python3 - "$CONFIG_FILE" "$url" <<'PY'
import json, sys
from pathlib import Path
cfg_p = Path(sys.argv[1])
url = sys.argv[2].strip()
if url.startswith("webcal://"):
    url = "https://" + url[len("webcal://"):]
if not url:
    raise SystemExit
cfg_p.parent.mkdir(parents=True, exist_ok=True)
try:
    cfg = json.loads(cfg_p.read_text(encoding="utf-8"))
except Exception:
    cfg = {}
cal = cfg.setdefault("calendar", {})
existing = [u for u in cal.get("ics_urls", []) if isinstance(u, str) and u.strip()]
if url not in existing:
    existing.append(url)
cal["ics_urls"] = existing
cfg_p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
  : > "$ICS_DRAFT_FILE"
  eww update cal_ics_input=" " >/dev/null 2>&1 || true
  eww update cal_ics_input="" >/dev/null 2>&1 || true
  refresh_calendar 0 1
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
  --draft-ics)
    printf '%s' "${2:-}" > "$ICS_DRAFT_FILE"
    ;;
  --save-ics-draft)
    URL=""
    [[ -f "$ICS_DRAFT_FILE" ]] && URL="$(<"$ICS_DRAFT_FILE")"
    save_ics_url "$URL"
    ;;
  --save-ics)
    save_ics_url "${2:-}"
    ;;
  --remove-ics)
    TARGET="${2:-}"
    python3 - "$CONFIG_FILE" "$TARGET" <<'PY'
import json, sys
from pathlib import Path
cfg_p = Path(sys.argv[1])
target = sys.argv[2].strip()
try:
    cfg = json.loads(cfg_p.read_text(encoding="utf-8"))
except Exception:
    raise SystemExit
cal = cfg.setdefault("calendar", {})
cal["ics_urls"] = [u for u in cal.get("ics_urls", []) if u.strip() != target]
cfg_p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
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
