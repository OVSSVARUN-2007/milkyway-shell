#!/usr/bin/env bash
# calendar.sh — Clickable Month grid, TZID/RRULE/BYDAY/EXDATE .ics sync, local dated events, reminders & StandBy/Lock feed.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/waybar-shell/config.json"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CAL_STATE="$STATE_DIR/calendar-ym"
SEL_STATE="$STATE_DIR/calendar-selected"
CAL_STAMP="$STATE_DIR/calendar-stamp"
EVENTS_CACHE="$STATE_DIR/cal-events-cache.json"
CAL_JSON_STATE="$STATE_DIR/cal-state.json"
LOCAL_EVENTS="$STATE_DIR/local-events.json"
TASKS_FILE="$STATE_DIR/tasks.json"
REMINDED_FILE="$STATE_DIR/cal-reminded.json"
ICS_DRAFT_FILE="$STATE_DIR/cal-ics-draft"
EVENT_DRAFT_FILE="$STATE_DIR/cal-event-draft"

emit_bar_date() {
  local d
  d="$(date '+%a, %d %b %Y')"
  jq -cn --arg text "$d" '{text: $text, tooltip: "Click: Calendar & Tasks · Right-click: Clock Tools"}'
}

refresh_calendar() {
  local ym sel skip_fetch="${1:-0}" force="${2:-0}" dump_json="${3:-0}" today_ymd
  today_ymd="$(date '+%Y-%m-%d')"
  if [[ ! -f "$CAL_STAMP" || "$(<"$CAL_STAMP")" != "$today_ymd" ]]; then
    date '+%Y-%m' > "$CAL_STATE"
    echo "$today_ymd" > "$SEL_STATE"
    echo "$today_ymd" > "$CAL_STAMP"
  fi
  if [[ -f "$CAL_STATE" ]]; then
    ym="$(<"$CAL_STATE")"
  else
    ym="$(date '+%Y-%m')"
    echo "$ym" > "$CAL_STATE"
  fi
  if [[ -f "$SEL_STATE" ]]; then
    sel="$(<"$SEL_STATE")"
  else
    sel="$today_ymd"
    echo "$sel" > "$SEL_STATE"
  fi

  python3 - "$ym" "$sel" "$EVENTS_CACHE" "$CONFIG_FILE" "$LOCAL_EVENTS" "$TASKS_FILE" "$CAL_JSON_STATE" "$skip_fetch" "$force" "$dump_json" <<'PY'
import calendar, datetime, json, os, re, shutil, subprocess, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path
from zoneinfo import ZoneInfo

(ym_str, sel_str, cache_path_str, cfg_path_str, local_path_str, tasks_path_str, json_state_str, skip_str, force_str, dump_str) = sys.argv[1:11]
cache_path = Path(cache_path_str)
cfg_path = Path(cfg_path_str)
local_path = Path(local_path_str)
tasks_path = Path(tasks_path_str)
json_state_path = Path(json_state_str)
skip_fetch = skip_str == "1"
force_fetch = force_str == "1"
dump_json = dump_str == "1"

try:
    year, month = map(int, ym_str.split("-"))
    if not (1 <= year <= 9999 and 1 <= month <= 12):
        raise ValueError
except Exception:
    now = datetime.date.today()
    year, month = now.year, now.month

today = datetime.date.today()
try:
    sel_date = datetime.date.fromisoformat(sel_str.strip())
except Exception:
    sel_date = today

now_local = datetime.datetime.now().astimezone()
start_win = now_local - datetime.timedelta(hours=2)
month_first = datetime.date(year, month, 1)
month_last = datetime.date(year, month, calendar.monthrange(year, month)[1])
month_win_start = datetime.datetime.combine(month_first - datetime.timedelta(days=14), datetime.time(0, 0), tzinfo=now_local.tzinfo)
month_win_end = datetime.datetime.combine(month_last + datetime.timedelta(days=21), datetime.time(23, 59), tzinfo=now_local.tzinfo)
today_win_start = datetime.datetime.combine(today - datetime.timedelta(days=14), datetime.time(0, 0), tzinfo=now_local.tzinfo)
today_win_end = datetime.datetime.combine(today + datetime.timedelta(days=60), datetime.time(23, 59), tzinfo=now_local.tzinfo)
grid_start_dt = min(month_win_start, today_win_start)
grid_end_dt = max(month_win_end, today_win_end)
end_dt = now_local + datetime.timedelta(days=7)

def dt_in_scope(dt):
    return (month_win_start <= dt <= month_win_end) or (today_win_start <= dt <= today_win_end)

def scope_years():
    ys = set()
    for d0, d1 in ((month_win_start, month_win_end), (today_win_start, today_win_end)):
        for y in range(d0.year, d1.year + 1):
            ys.add(y)
    return sorted(ys)

COUNTRY_ICS_URLS = {
    "IN": ("India", "https://calendar.google.com/calendar/ical/en.indian%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "US": ("United States", "https://calendar.google.com/calendar/ical/en.usa%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "GB": ("United Kingdom", "https://calendar.google.com/calendar/ical/en.uk%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "CA": ("Canada", "https://calendar.google.com/calendar/ical/en.canadian%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "AU": ("Australia", "https://calendar.google.com/calendar/ical/en.australian%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "DE": ("Germany", "https://calendar.google.com/calendar/ical/en.german%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "JP": ("Japan", "https://calendar.google.com/calendar/ical/en.japanese%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "SG": ("Singapore", "https://calendar.google.com/calendar/ical/en.singapore%23holiday%40group.v.calendar.google.com/public/basic.ics"),
    "AE": ("UAE", "https://calendar.google.com/calendar/ical/en.ae%23holiday%40group.v.calendar.google.com/public/basic.ics"),
}
PRESET_COUNTRIES = {"IN", "US", "GB", "CA", "AU", "DE", "JP", "SG"}
OFFLINE_COUNTRY_FIXED = {
    "IN": [(1, 1, "New Year's Day"), (1, 26, "Republic Day"), (8, 15, "Independence Day"), (10, 2, "Gandhi Jayanti"), (12, 25, "Christmas")],
    "US": [(1, 1, "New Year's Day"), (7, 4, "Independence Day"), (11, 11, "Veterans Day"), (12, 25, "Christmas Day")],
    "GB": [(1, 1, "New Year's Day"), (12, 25, "Christmas Day"), (12, 26, "Boxing Day")],
    "CA": [(1, 1, "New Year's Day"), (7, 1, "Canada Day"), (9, 30, "Truth & Reconciliation Day"), (11, 11, "Remembrance Day"), (12, 25, "Christmas Day"), (12, 26, "Boxing Day")],
    "AU": [(1, 1, "New Year's Day"), (1, 26, "Australia Day"), (4, 25, "ANZAC Day"), (12, 25, "Christmas Day"), (12, 26, "Boxing Day")],
    "DE": [(1, 1, "Neujahr"), (5, 1, "Tag der Arbeit"), (10, 3, "Tag der Deutschen Einheit"), (12, 25, "1. Weihnachtstag"), (12, 26, "2. Weihnachtstag")],
    "JP": [(1, 1, "New Year's Day"), (2, 11, "Foundation Day"), (4, 29, "Showa Day"), (5, 3, "Constitution Memorial Day"), (5, 4, "Greenery Day"), (5, 5, "Children's Day"), (8, 11, "Mountain Day"), (11, 3, "Culture Day"), (11, 23, "Labour Thanksgiving Day")],
    "SG": [(1, 1, "New Year's Day"), (5, 1, "Labour Day"), (8, 9, "National Day"), (12, 25, "Christmas Day")],
}
TELUGU_FESTIVALS = [
    # 2026 Telugu & AP/Telangana Regional Holidays
    ("2026-01-14", "Bhogi"),
    ("2026-01-15", "Makara Sankranti"),
    ("2026-01-16", "Kanuma"),
    ("2026-01-25", "Ratha Saptami"),
    ("2026-02-15", "Maha Shivaratri"),
    ("2026-03-19", "Ugadi (Telugu New Year)"),
    ("2026-03-27", "Sri Rama Navami"),
    ("2026-05-20", "Hanuman Jayanti (Telugu)"),
    ("2026-06-02", "Telangana Formation Day"),
    ("2026-08-10", "Bonalu (Telangana)"),
    ("2026-08-28", "Varalakshmi Vratham"),
    ("2026-09-14", "Vinayaka Chavithi"),
    ("2026-10-18", "Saddula Bathukamma"),
    ("2026-10-20", "Dussehra / Vijayadashami"),
    ("2026-10-28", "Atla Tadde"),
    ("2026-11-01", "Andhra Pradesh Formation Day"),
    ("2026-11-08", "Deepavali"),
    ("2026-11-13", "Nagula Chavithi"),
    ("2026-11-24", "Karthika Pournami"),
    ("2026-12-20", "Vaikunta Ekadashi"),
    # 2027 Telugu & AP/Telangana Regional Holidays
    ("2027-01-14", "Bhogi"),
    ("2027-01-15", "Makara Sankranti"),
    ("2027-01-16", "Kanuma"),
    ("2027-02-13", "Ratha Saptami"),
    ("2027-03-06", "Maha Shivaratri"),
    ("2027-04-07", "Ugadi (Telugu New Year)"),
    ("2027-04-15", "Sri Rama Navami"),
    ("2027-05-31", "Hanuman Jayanti (Telugu)"),
    ("2027-06-02", "Telangana Formation Day"),
    ("2027-08-02", "Bonalu (Telangana)"),
    ("2027-08-13", "Varalakshmi Vratham"),
    ("2027-09-04", "Vinayaka Chavithi"),
    ("2027-10-07", "Saddula Bathukamma"),
    ("2027-10-09", "Dussehra / Vijayadashami"),
    ("2027-10-17", "Atla Tadde"),
    ("2027-10-29", "Deepavali"),
    ("2027-11-01", "Andhra Pradesh Formation Day"),
    ("2027-11-02", "Nagula Chavithi"),
    ("2027-11-14", "Karthika Pournami"),
    # 2028 Telugu & AP/Telangana Regional Holidays
    ("2028-01-08", "Vaikunta Ekadashi"),
    ("2028-01-14", "Bhogi"),
    ("2028-01-15", "Makara Sankranti"),
    ("2028-01-16", "Kanuma"),
    ("2028-03-27", "Ugadi (Telugu New Year)"),
    ("2028-06-02", "Telangana Formation Day"),
    ("2028-08-23", "Vinayaka Chavithi"),
    ("2028-09-27", "Dussehra / Vijayadashami"),
    ("2028-10-17", "Deepavali"),
    ("2028-11-01", "Andhra Pradesh Formation Day"),
    ("2028-12-27", "Vaikunta Ekadashi"),
]
TE_ALIAS_PREFIXES = {
    "ugadi": "ugadi",
    "maha shivaratri": "maha shivaratri",
    "rama navami": "sri rama navami",
    "ganesh chaturthi": "vinayaka chavithi",
    "dussehra": "dussehra",
    "diwali": "deepavali",
    "makar sankranti": "makara sankranti",
}
# Filter minor/observance Islamic entries from Google India feed (keeps major Eid holidays: Ramzan Id, Bakrid)
IN_SKIP_MUSLIM_OBSERVANCES = (
    "hazarat ali",
    "ramadan start",
    "jamat ul-vida",
    "jumat-ul-wida",
    "shab-e-barat",
    "shab e",
    "milad un-nabi",
    "eid-e-milad",
    "muharram",
    "ashura",
    "chehlum",
    "ghadir",
)

WIN_TZ_MAP = {
    "India Standard Time": "Asia/Kolkata",
    "UTC": "UTC",
    "GMT Standard Time": "Europe/London",
    "Central European Standard Time": "Europe/Berlin",
    "W. Europe Standard Time": "Europe/Berlin",
    "Eastern Standard Time": "America/New_York",
    "Central Standard Time": "America/Chicago",
    "Mountain Standard Time": "America/Denver",
    "Pacific Standard Time": "America/Los_Angeles",
    "Tokyo Standard Time": "Asia/Tokyo",
    "China Standard Time": "Asia/Shanghai",
    "Singapore Standard Time": "Asia/Singapore",
    "AUS Eastern Standard Time": "Australia/Sydney",
}
DAY_CODES = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

def normalize_url(u: str) -> str:
    u = u.strip()
    if u.startswith("webcal://"):
        u = "https://" + u[len("webcal://"):]
    return u

def norm_country(code: str) -> str:
    c = str(code).strip().upper()
    if c == "UK":
        c = "GB"
    return c if re.fullmatch(r"[A-Z]{2}", c) else ""

def load_calendar_settings():
    try:
        cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        cal_cfg = cfg.get("calendar", {})
        urls = cal_cfg.get("ics_urls", [])
        out = []
        for u in urls:
            if isinstance(u, str) and u.strip():
                nu = normalize_url(u)
                if nu not in out:
                    out.append(nu)

        if "holiday_countries" in cal_cfg and isinstance(cal_cfg["holiday_countries"], list):
            countries = []
            for c in cal_cfg["holiday_countries"]:
                nc = norm_country(c)
                if nc and nc not in countries:
                    countries.append(nc)
        else:
            countries = ["IN"] if cal_cfg.get("holidays_india", True) else []

        holidays_te = bool(cal_cfg.get("holidays_telugu", True))
        return out, countries, holidays_te
    except Exception:
        return [], ["IN"], True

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

def resolve_tz(tzid: str):
    if not tzid:
        return now_local.tzinfo
    tzid = tzid.strip().strip('"')
    tzid = WIN_TZ_MAP.get(tzid, tzid)
    try:
        return ZoneInfo(tzid)
    except Exception:
        return now_local.tzinfo

def parse_ics_prop_dt(line_val: str, prop_params: str = ""):
    val = line_val.strip()
    is_utc = val.endswith("Z")
    val_clean = val.rstrip("Z")
    tz_m = re.search(r"TZID=([^;:]+)", prop_params or "")
    tz = datetime.timezone.utc if is_utc else resolve_tz(tz_m.group(1) if tz_m else "")
    try:
        if len(val_clean) == 8:
            d = datetime.date(int(val_clean[0:4]), int(val_clean[4:6]), int(val_clean[6:8]))
            return datetime.datetime.combine(d, datetime.time(0, 0), tzinfo=now_local.tzinfo), True
        if "T" in val_clean:
            dt = datetime.datetime.strptime(val_clean[:15], "%Y%m%dT%H%M%S")
            dt = dt.replace(tzinfo=tz).astimezone(now_local.tzinfo)
            return dt, False
    except Exception:
        pass
    return None, False

def parse_exdates(block: str):
    ex = set()
    for m in re.finditer(r"^EXDATE([^:\r\n]*):(.*)$", block, flags=re.M):
        params, vals = m.group(1), m.group(2)
        for v in vals.split(","):
            dt, _ = parse_ics_prop_dt(v, params)
            if dt:
                ex.add(dt.date() if len(v.strip()) == 8 else dt.replace(second=0, microsecond=0))
    return ex

def expand_rrule_dates(dt, rrule: str, exdates: set):
    if not rrule:
        key = dt.date() if (dt.hour == 0 and dt.minute == 0) else dt.replace(second=0, microsecond=0)
        if key in exdates or dt.date() in exdates:
            return []
        return [dt] if dt_in_scope(dt) else []

    freq_m = re.search(r"FREQ=([A-Z]+)", rrule)
    if not freq_m:
        return [dt] if dt_in_scope(dt) else []
    freq = freq_m.group(1)
    int_m = re.search(r"INTERVAL=(\d+)", rrule)
    interval = max(1, int(int_m.group(1))) if int_m else 1
    count_m = re.search(r"COUNT=(\d+)", rrule)
    max_count = int(count_m.group(1)) if count_m else 50000
    until_m = re.search(r"UNTIL=([0-9TZ]+)", rrule)
    until_dt = None
    if until_m:
        until_dt, _ = parse_ics_prop_dt(until_m.group(1), "")

    byday_m = re.search(r"BYDAY=([A-Z,]+)", rrule)
    bydays = [d[-2:] for d in byday_m.group(1).split(",") if len(d) >= 2] if byday_m else []

    hits = []
    seen = 0
    if freq == "WEEKLY" and bydays:
        cur_week = dt - datetime.timedelta(days=dt.weekday())
        steps = 0
        while cur_week <= grid_end_dt and steps < 8000:
            steps += 1
            for offset, code in enumerate(DAY_CODES):
                if code not in bydays:
                    continue
                cand = (cur_week + datetime.timedelta(days=offset)).replace(hour=dt.hour, minute=dt.minute, second=dt.second)
                if cand < dt:
                    continue
                if until_dt and cand > until_dt:
                    return hits
                seen += 1
                if seen > max_count:
                    return hits
                if cand.date() not in exdates and cand.replace(second=0, microsecond=0) not in exdates:
                    if dt_in_scope(cand):
                        hits.append(cand)
            cur_week += datetime.timedelta(weeks=interval)
        return hits

    cur = dt
    steps = 0
    max_steps = 4000 if freq in ("YEARLY", "MONTHLY") else 8000
    while cur <= grid_end_dt and steps < max_steps and seen < max_count:
        steps += 1
        if until_dt and cur > until_dt:
            break
        seen += 1
        if cur.date() not in exdates and cur.replace(second=0, microsecond=0) not in exdates:
            if dt_in_scope(cur):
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
            if y > 9999:
                break
            d = min(cur.day, calendar.monthrange(y, cur.month)[1])
            cur = cur.replace(year=y, month=cur.month, day=d)
        else:
            break
    return hits

def extract_meeting_url(text: str) -> str:
    m = re.search(r"https?://(?:meet\.google\.com|[^\s]*zoom\.us|teams\.microsoft\.com|meet\.jit\.si|calendar\.app\.google)[^\s\\<>\"']+", text)
    if m:
        return m.group(0)
    m2 = re.search(r"https?://[^\s\\<>\"']+", text)
    return m2.group(0) if m2 else ""

def append_holiday_item(found, seen_ev, te_dates, occ, title: str, tag: str, loc_name: str, is_te: bool = False):
    d_iso = occ.strftime("%Y-%m-%d")
    t_low = title.strip().lower()
    if not is_te and tag == "IN":
        if any(tok in t_low for tok in IN_SKIP_MUSLIM_OBSERVANCES):
            return
        # Skip duplicate generic Indian title if Telugu calendar already added that festival on the same date
        for k, mapped in TE_ALIAS_PREFIXES.items():
            if k in t_low and (d_iso, mapped) in te_dates:
                return
    ev_key = (d_iso, t_low, tag)
    if ev_key in seen_ev:
        return
    seen_ev.add(ev_key)
    if is_te:
        for base in ("ugadi", "maha shivaratri", "sri rama navami", "vinayaka chavithi", "dussehra", "deepavali", "makara sankranti"):
            if base in t_low:
                te_dates.add((d_iso, base))
    when = f"{occ.strftime('%a %d')} · {tag}"
    found.append({
        "id": f"hol:{tag}:{d_iso}:{title}",
        "kind": "holiday",
        "ts": occ.timestamp(),
        "date": d_iso,
        "time_str": f"Holiday · {tag}",
        "when": when,
        "title": title,
        "loc": loc_name,
        "url": "",
        "all_day": True,
        "line": f"{occ.strftime('%a %d')} — {title}",
    })

def add_telugu_holidays(found, seen_ev, te_dates):
    cnt = 0
    for d_iso, title in TELUGU_FESTIVALS:
        try:
            d_obj = datetime.date.fromisoformat(d_iso)
        except Exception:
            continue
        occ = datetime.datetime.combine(d_obj, datetime.time(0, 0), tzinfo=now_local.tzinfo)
        if not dt_in_scope(occ):
            continue
        append_holiday_item(found, seen_ev, te_dates, occ, title, "Telugu", "AP / Telangana", is_te=True)
        cnt += 1
    return cnt

def easter_sunday(y: int):
    # Anonymous Gregorian Computus algorithm (valid 1583..4099)
    a = y % 19
    b = y // 100
    c = y % 100
    d = b // 4
    e = b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i = c // 4
    k = c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    day = ((h + l - 7 * m + 114) % 31) + 1
    return datetime.date(y, month, day)

def nth_weekday(y: int, m: int, weekday: int, n: int):
    # weekday: Mon=0..Sun=6, n>=1 or n==-1 for last
    last_d = calendar.monthrange(y, m)[1]
    if n < 0:
        d = datetime.date(y, m, last_d)
        while d.weekday() != weekday:
            d -= datetime.timedelta(days=1)
        return d
    d = datetime.date(y, m, 1)
    diff = (weekday - d.weekday()) % 7
    day = 1 + diff + (n - 1) * 7
    if day > last_d:
        return None
    return datetime.date(y, m, day)

def add_offline_country_holidays(found, seen_ev, te_dates, cc: str):
    added = 0
    years = scope_years()
    loc_name = COUNTRY_ICS_URLS.get(cc, (cc,))[0]
    for y in years:
        for mm, dd, title in OFFLINE_COUNTRY_FIXED.get(cc, []):
            try:
                d_obj = datetime.date(y, mm, dd)
                occ = datetime.datetime.combine(d_obj, datetime.time(0, 0), tzinfo=now_local.tzinfo)
                if dt_in_scope(occ):
                    append_holiday_item(found, seen_ev, te_dates, occ, title, cc, loc_name)
                    added += 1
            except Exception:
                continue
        movable = []
        if cc == "US":
            movable = [
                (nth_weekday(y, 1, 0, 3), "Martin Luther King Jr. Day"),
                (nth_weekday(y, 2, 0, 3), "Presidents' Day"),
                (nth_weekday(y, 5, 0, -1), "Memorial Day"),
                (nth_weekday(y, 9, 0, 1), "Labor Day"),
                (nth_weekday(y, 10, 0, 2), "Columbus Day"),
                (nth_weekday(y, 11, 3, 4), "Thanksgiving Day"),
            ]
            if y >= 2021:
                movable.append((datetime.date(y, 6, 19), "Juneteenth National Independence Day"))
        elif cc == "GB":
            es = easter_sunday(y)
            movable = [
                (es - datetime.timedelta(days=2), "Good Friday"),
                (es + datetime.timedelta(days=1), "Easter Monday"),
                (nth_weekday(y, 5, 0, 1), "Early May Bank Holiday"),
                (nth_weekday(y, 5, 0, -1), "Spring Bank Holiday"),
                (nth_weekday(y, 8, 0, -1), "Summer Bank Holiday"),
            ]
        elif cc == "CA":
            es = easter_sunday(y)
            d_may25 = datetime.date(y, 5, 25)
            vic = d_may25 - datetime.timedelta(days=((d_may25.weekday() + 1) % 7))
            if vic == d_may25:
                vic -= datetime.timedelta(days=7)
            movable = [
                (es - datetime.timedelta(days=2), "Good Friday"),
                (vic, "Victoria Day"),
                (nth_weekday(y, 8, 0, 1), "Civic Holiday"),
                (nth_weekday(y, 9, 0, 1), "Labour Day"),
                (nth_weekday(y, 10, 0, 2), "Thanksgiving Day"),
            ]
        elif cc == "AU":
            es = easter_sunday(y)
            movable = [
                (es - datetime.timedelta(days=2), "Good Friday"),
                (es + datetime.timedelta(days=1), "Easter Monday"),
                (nth_weekday(y, 6, 0, 2), "King's Birthday"),
            ]
        elif cc == "DE":
            es = easter_sunday(y)
            movable = [
                (es - datetime.timedelta(days=2), "Karfreitag"),
                (es + datetime.timedelta(days=1), "Ostermontag"),
                (es + datetime.timedelta(days=39), "Christi Himmelfahrt"),
                (es + datetime.timedelta(days=50), "Pfingstmontag"),
            ]
        elif cc == "IN":
            es = easter_sunday(y)
            movable = [
                (es - datetime.timedelta(days=2), "Good Friday"),
            ]
        elif cc == "JP":
            movable = [
                (nth_weekday(y, 1, 0, 2), "Coming of Age Day"),
                (nth_weekday(y, 7, 0, 3), "Marine Day"),
                (nth_weekday(y, 9, 0, 3), "Respect for the Aged Day"),
                (nth_weekday(y, 10, 0, 2), "Sports Day"),
            ]
            if y >= 2020:
                movable.append((datetime.date(y, 2, 23), "The Emperor's Birthday"))
        elif cc == "SG":
            es = easter_sunday(y)
            movable = [(es - datetime.timedelta(days=2), "Good Friday")]
        for d_obj, ttl in movable:
            if d_obj:
                occ = datetime.datetime.combine(d_obj, datetime.time(0, 0), tzinfo=now_local.tzinfo)
                if dt_in_scope(occ):
                    append_holiday_item(found, seen_ev, te_dates, occ, ttl, cc, loc_name)
                    added += 1
    return added

def fetch_nager_holidays(found, seen_ev, te_dates, cc: str):
    ok = False
    for y in scope_years():
        try:
            req = urllib.request.Request(f"https://date.nager.at/api/v3/PublicHolidays/{y}/{cc}", headers={"User-Agent": "milkyway-shell/1.0"})
            with urllib.request.urlopen(req, timeout=5) as resp:
                items = json.loads(resp.read().decode("utf-8", errors="ignore"))
            if isinstance(items, list):
                ok = True
                for it in items:
                    d_s = str(it.get("date", "")).strip()
                    ttl = str(it.get("name") or it.get("localName") or "").strip()
                    if not (d_s and ttl):
                        continue
                    occ = datetime.datetime.combine(datetime.date.fromisoformat(d_s), datetime.time(0, 0), tzinfo=now_local.tzinfo)
                    if dt_in_scope(occ):
                        append_holiday_item(found, seen_ev, te_dates, occ, ttl, cc, cc)
        except Exception:
            continue
    return ok

def fetch_ics_events(urls, countries, holidays_telugu: bool):
    found = []
    errors = []
    ok_sources = 0
    seen_ev = set()
    te_dates = set()

    if holidays_telugu:
        if add_telugu_holidays(found, seen_ev, te_dates) > 0:
            ok_sources += 1

    raw_cache_path = cache_path.with_name("cal-ics-raw.json")
    try:
        raw_cache = json.loads(raw_cache_path.read_text(encoding="utf-8"))
        if not isinstance(raw_cache, dict):
            raw_cache = {}
    except Exception:
        raw_cache = {}
    raw_cache_dirty = False

    sources = []
    for u in urls:
        sources.append((u, "ics", "", ""))
    for cc in countries:
        if cc in COUNTRY_ICS_URLS:
            cname, curl = COUNTRY_ICS_URLS[cc]
            if curl not in urls:
                sources.append((curl, "holiday", cc, cname))
        else:
            if not skip_fetch and fetch_nager_holidays(found, seen_ev, te_dates, cc):
                ok_sources += 1
            elif skip_fetch:
                add_offline_country_holidays(found, seen_ev, te_dates, cc)
            else:
                errors.append(f"No holiday feed found for {cc}")

    for url, src_kind, tag, loc_label in sources:
        raw = ""
        try:
            if url.startswith(("http://", "https://")):
                entry = raw_cache.get(url) if isinstance(raw_cache.get(url), dict) else None
                now_t = time.time()
                if entry and not force_fetch and (skip_fetch or now_t - float(entry.get("ts", 0)) < 21600):
                    raw = str(entry.get("raw", ""))
                elif skip_fetch and entry:
                    raw = str(entry.get("raw", ""))
                elif not skip_fetch or force_fetch:
                    req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell/1.0"})
                    with urllib.request.urlopen(req, timeout=6) as resp:
                        raw = resp.read().decode("utf-8", errors="ignore")
                    if "BEGIN:VCALENDAR" in raw:
                        raw_cache[url] = {"ts": now_t, "raw": raw}
                        raw_cache_dirty = True
            else:
                fp = Path(url[7:] if url.startswith("file://") else url).expanduser()
                raw = fp.read_text(encoding="utf-8", errors="ignore")
            if "BEGIN:VCALENDAR" not in raw:
                if src_kind == "holiday":
                    if add_offline_country_holidays(found, seen_ev, te_dates, tag) > 0:
                        ok_sources += 1
                elif not skip_fetch:
                    errors.append(f"{label_for_source(url)}: Invalid .ics data")
                continue
            ok_sources += 1
            raw = re.sub(r"\r?\n[ \t]", "", raw)
            for block in re.findall(r"BEGIN:VEVENT(.*?)END:VEVENT", raw, flags=re.S):
                summary_m = re.search(r"^SUMMARY(?:;[^:]*)?:(.*)$", block, flags=re.M)
                dtstart_m = re.search(r"^DTSTART([^:\r\n]*):(.*)$", block, flags=re.M)
                if not summary_m or not dtstart_m:
                    continue
                summary = summary_m.group(1).strip().replace("\\,", ",").replace("\\;", ";").replace("\\n", " ")
                dt, all_day = parse_ics_prop_dt(dtstart_m.group(2), dtstart_m.group(1))
                if not dt:
                    continue
                dur_td = datetime.timedelta(0)
                dtend_m = re.search(r"^DTEND([^:\r\n]*):(.*)$", block, flags=re.M)
                if dtend_m:
                    dtend, _ = parse_ics_prop_dt(dtend_m.group(2), dtend_m.group(1))
                    if dtend and dtend > dt:
                        dur_td = dtend - dt
                loc_m = re.search(r"^LOCATION(?:;[^:]*)?:(.*)$", block, flags=re.M)
                loc = loc_m.group(1).strip().replace("\\,", ",").replace("\\n", " ") if loc_m else ""
                desc_m = re.search(r"^DESCRIPTION(?:;[^:]*)?:(.*)$", block, flags=re.M)
                desc = desc_m.group(1).strip().replace("\\n", " ") if desc_m else ""
                url_m = re.search(r"^URL(?:;[^:]*)?:(.*)$", block, flags=re.M)
                meet_url = url_m.group(1).strip() if url_m else ("" if src_kind == "holiday" else extract_meeting_url(f"{loc} {desc}"))
                rrule_m = re.search(r"^RRULE:(.*)$", block, flags=re.M)
                exdates = parse_exdates(block)

                for occ in expand_rrule_dates(dt, rrule_m.group(1).strip() if rrule_m else "", exdates):
                    if src_kind == "holiday":
                        append_holiday_item(found, seen_ev, te_dates, occ, summary, tag, loc_label)
                        continue
                    d_iso = occ.strftime("%Y-%m-%d")
                    ev_key = (d_iso, summary.lower(), src_kind)
                    if ev_key in seen_ev:
                        continue
                    seen_ev.add(ev_key)
                    if all_day:
                        when = occ.strftime("%a %d")
                        time_str = "All day"
                    else:
                        end_occ = occ + dur_td
                        when = f"{occ.strftime('%a %d · %I:%M %p')}–{end_occ.strftime('%I:%M %p')}" if dur_td.total_seconds() >= 60 else occ.strftime("%a %d · %I:%M %p")
                        time_str = f"{occ.strftime('%I:%M %p')}–{end_occ.strftime('%I:%M %p')}" if dur_td.total_seconds() >= 60 else occ.strftime("%I:%M %p")
                    found.append({
                        "id": f"ics:{hash((summary, occ.timestamp()))}",
                        "kind": "ics",
                        "ts": occ.timestamp(),
                        "date": d_iso,
                        "time_str": time_str,
                        "when": when,
                        "title": summary,
                        "loc": loc[:40],
                        "url": meet_url,
                        "all_day": all_day,
                        "line": f"{when} — {summary}",
                    })
        except urllib.error.HTTPError as e:
            if src_kind == "holiday":
                if add_offline_country_holidays(found, seen_ev, te_dates, tag) > 0:
                    ok_sources += 1
            elif e.code == 404 and "/public/basic.ics" in url:
                errors.append("HTTP 404: Public iCal disabled. Use Google Calendar 'Secret address in iCal format' or make calendar public.")
            else:
                errors.append(f"HTTP {e.code} on calendar source")
        except Exception as e:
            if src_kind == "holiday":
                if add_offline_country_holidays(found, seen_ev, te_dates, tag) > 0:
                    ok_sources += 1
            else:
                errors.append(f"Sync failed: {str(e)[:60]}")
    # Always supplement configured preset countries with exact fixed/computus holidays so all past & future years stay complete
    for cc in countries:
        if cc in COUNTRY_ICS_URLS:
            if add_offline_country_holidays(found, seen_ev, te_dates, cc) > 0 and ok_sources == 0:
                ok_sources += 1
    if raw_cache_dirty:
        try:
            raw_cache_path.write_text(json.dumps(raw_cache), encoding="utf-8")
        except Exception:
            pass
    found.sort(key=lambda x: x["ts"])
    return found, errors, ok_sources

def load_local_items():
    out = []
    try:
        locals_raw = json.loads(local_path.read_text(encoding="utf-8"))
        if isinstance(locals_raw, list):
            for it in locals_raw:
                d_str = str(it.get("date", "")).strip()
                if not d_str:
                    continue
                t_str = str(it.get("time", "")).strip()
                title = str(it.get("title", "")).strip()
                if not title:
                    continue
                try:
                    d_obj = datetime.date.fromisoformat(d_str)
                    if t_str:
                        hh, mm = map(int, t_str.split(":"))
                        dt = datetime.datetime.combine(d_obj, datetime.time(hh, mm), tzinfo=now_local.tzinfo)
                        when = dt.strftime("%a %d · %I:%M %p")
                        time_disp = dt.strftime("%I:%M %p")
                        all_day = False
                    else:
                        dt = datetime.datetime.combine(d_obj, datetime.time(9, 0), tzinfo=now_local.tzinfo)
                        when = dt.strftime("%a %d")
                        time_disp = "All day"
                        all_day = True
                    out.append({
                        "id": str(it.get("id", "")),
                        "kind": "local",
                        "ts": dt.timestamp(),
                        "date": d_str,
                        "time_str": time_disp,
                        "when": when,
                        "title": title,
                        "loc": "",
                        "url": "",
                        "all_day": all_day,
                        "line": f"{when} — {title}",
                    })
                except Exception:
                    continue
    except Exception:
        pass

    try:
        tasks_raw = json.loads(tasks_path.read_text(encoding="utf-8"))
        if isinstance(tasks_raw, list):
            for t in tasks_raw:
                if t.get("done"):
                    continue
                d_str = str(t.get("due_date", "")).strip()
                if not d_str:
                    continue
                t_str = str(t.get("due_time", "")).strip()
                title = str(t.get("text", "")).strip()
                if not title:
                    continue
                try:
                    d_obj = datetime.date.fromisoformat(d_str)
                    if t_str:
                        hh, mm = map(int, t_str.split(":"))
                        dt = datetime.datetime.combine(d_obj, datetime.time(hh, mm), tzinfo=now_local.tzinfo)
                        when = dt.strftime("%a %d · %I:%M %p")
                        time_disp = dt.strftime("%I:%M %p")
                    else:
                        dt = datetime.datetime.combine(d_obj, datetime.time(9, 0), tzinfo=now_local.tzinfo)
                        when = dt.strftime("%a %d")
                        time_disp = "Task"
                    out.append({
                        "id": str(t.get("id", "")),
                        "kind": "task",
                        "ts": dt.timestamp(),
                        "date": d_str,
                        "time_str": time_disp,
                        "when": when,
                        "title": f"Task: {title}",
                        "loc": "",
                        "url": "",
                        "all_day": not bool(t_str),
                        "line": f"{when} — Task: {title}",
                    })
                except Exception:
                    continue
    except Exception:
        pass
    out.sort(key=lambda x: x["ts"])
    return out

ics_urls, holiday_countries, holidays_telugu = load_calendar_settings()
holidays_active = bool(holiday_countries) or holidays_telugu
sources_ui = [{"url": u, "label": label_for_source(u)} for u in ics_urls]
remote_events = []
has_source = bool(ics_urls) or holidays_active
sync_status = ""

use_cache = False
if cache_path.exists() and not force_fetch:
    try:
        cached = json.loads(cache_path.read_text(encoding="utf-8"))
        same_cfg = (
            cached.get("urls") == ics_urls
            and cached.get("holiday_countries") == holiday_countries
            and bool(cached.get("holidays_telugu", False)) == holidays_telugu
        )
        in_win = (
            cached.get("window_start", "") <= month_first.strftime("%Y-%m-%d")
            and cached.get("window_end", "") >= month_last.strftime("%Y-%m-%d")
        )
        if same_cfg and in_win and (skip_fetch or time.time() - cached.get("ts", 0) < 900):
            remote_events = cached.get("all_items", cached.get("items", []))
            has_source = bool(cached.get("has_source", has_source))
            sync_status = str(cached.get("sync_status", ""))
            use_cache = True
    except Exception:
        pass

if not use_cache:
    errors = []
    ok_sources = 0
    if force_fetch and shutil.which("vdirsyncer") and (Path.home() / ".config/vdirsyncer/config").exists():
        try:
            subprocess.run(["vdirsyncer", "sync"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4)
        except Exception:
            pass
    if ics_urls or holidays_active:
        remote_events, errors, ok_sources = fetch_ics_events(ics_urls, holiday_countries, holidays_telugu)
    if not remote_events and shutil.which("khal") and (Path.home() / ".config/khal/config").exists():
        try:
            out = subprocess.check_output(["khal", "list", "--format", "{start-date}\x1f{start-time}\x1f{title}", "today", "14d"], text=True, stderr=subprocess.DEVNULL, timeout=2)
            has_source = True
            ok_sources += 1
            for line in out.splitlines():
                if "\x1f" not in line:
                    continue
                d_s, t_s, ttl = [x.strip() for x in line.split("\x1f", 2)]
                try:
                    d_obj = datetime.datetime.strptime(d_s, "%Y-%m-%d").date() if "-" in d_s else today
                except Exception:
                    d_obj = today
                dt = datetime.datetime.combine(d_obj, datetime.time(9, 0), tzinfo=now_local.tzinfo)
                remote_events.append({
                    "id": f"khal:{d_s}:{ttl}",
                    "kind": "khal",
                    "ts": dt.timestamp(),
                    "date": d_obj.strftime("%Y-%m-%d"),
                    "time_str": t_s or "Upcoming",
                    "when": f"{d_obj.strftime('%a %d')} · {t_s}" if t_s else d_obj.strftime("%a %d"),
                    "title": ttl,
                    "loc": "",
                    "url": "",
                    "all_day": not bool(t_s),
                    "line": f"{d_s} {t_s} — {ttl}".strip(),
                })
        except Exception:
            pass
    elif not remote_events and shutil.which("gcalcli"):
        try:
            end_s = (today + datetime.timedelta(days=7)).strftime("%Y-%m-%d")
            out = subprocess.check_output(["gcalcli", "--nocolor", "agenda", today.strftime("%Y-%m-%d"), end_s], text=True, stderr=subprocess.DEVNULL, timeout=3)
            has_source = True
            ok_sources += 1
            for line in out.splitlines():
                s = line.strip()
                if s and "No Events Found" not in s:
                    remote_events.append({
                        "id": f"gcalcli:{s}",
                        "kind": "gcalcli",
                        "ts": now_local.timestamp(),
                        "date": today.strftime("%Y-%m-%d"),
                        "time_str": "Agenda",
                        "when": "Agenda",
                        "title": s,
                        "loc": "",
                        "url": "",
                        "all_day": True,
                        "line": s,
                    })
        except Exception:
            pass

    hol_cnt = sum(1 for e in remote_events if e.get("kind") == "holiday")
    ev_cnt = len(remote_events) - hol_cnt
    hol_labels = list(holiday_countries) + (["Telugu"] if holidays_telugu else [])
    hol_tag = "+".join(hol_labels)
    if errors and ok_sources == 0:
        sync_status = errors[0]
    elif errors:
        sync_status = f"Partial sync · {errors[0]}"
    elif ok_sources > 0:
        if holidays_active and ev_cnt == 0:
            sync_status = f"Holidays ({hol_tag}) · {hol_cnt} loaded"
        elif holidays_active:
            sync_status = f"Synced · {ev_cnt} event(s), {hol_cnt} holiday(s) ({hol_tag})"
        else:
            sync_status = f"Synced · {ev_cnt} event(s) in range"
    elif not ics_urls and not holidays_active:
        sync_status = "Enable country/Telugu holidays or add an .ics URL below"

local_items = load_local_items()
all_events = sorted(remote_events + local_items, key=lambda x: x["ts"])
upcoming_7d = [e for e in all_events if start_win.timestamp() <= e["ts"] <= end_dt.timestamp()][:12]
event_dates = {e["date"] for e in all_events}
holiday_dates = {e["date"] for e in all_events if e.get("kind") == "holiday"}

sel_iso = sel_date.strftime("%Y-%m-%d")
day_items = [e for e in all_events if e["date"] == sel_iso][:12]
sel_label = ("Today · " if sel_date == today else "Selected · ") + sel_date.strftime("%a, %d %b")

# Nearest upcoming timed event within 24 hours (for StandBy + privacy Lock chip)
now_ts = now_local.timestamp()
next_ev = next((e for e in all_events if not e.get("all_day") and now_ts - 60 <= e["ts"] <= now_ts + 86400), None)
next_ts = int(next_ev["ts"]) if next_ev else 0
next_in_min = max(0, int((next_ts - now_ts + 59) // 60)) if next_ev else -1
if next_ev:
    if next_in_min <= 1:
        in_txt = "Now"
    elif next_in_min < 60:
        in_txt = f"In {next_in_min}m"
    else:
        in_txt = f"In {next_in_min // 60}h {next_in_min % 60}m"
    next_label = f"{in_txt} · {next_ev['title']}"
else:
    next_label = ""

try:
    cache_path.write_text(json.dumps({
        "ts": time.time() if not use_cache else json.loads(cache_path.read_text(encoding="utf-8")).get("ts", time.time()),
        "urls": ics_urls,
        "holiday_countries": holiday_countries,
        "holidays_telugu": holidays_telugu,
        "window_start": month_win_start.strftime("%Y-%m-%d"),
        "window_end": month_win_end.strftime("%Y-%m-%d"),
        "has_source": has_source or bool(local_items),
        "sync_status": sync_status,
        "all_items": remote_events,
        "items": upcoming_7d,
        "dates": sorted(event_dates),
        "holiday_dates": sorted(holiday_dates),
        "next_ts": next_ts,
        "next_in_min": next_in_min,
        "next_title": next_ev["title"] if next_ev else "",
        "next_url": next_ev.get("url", "") if next_ev else "",
        "next_label": next_label,
    }), encoding="utf-8")
except Exception:
    pass

cal = calendar.Calendar(firstweekday=6)
ev_counts = {}
hol_counts = {}
task_dates = set()
month_prefix = f"{year:04d}-{month:02d}-"
month_ev_count = 0
month_hol_count = 0
for e in all_events:
    d_k = str(e.get("date", ""))
    k_kind = e.get("kind", "")
    if k_kind == "holiday":
        hol_counts[d_k] = hol_counts.get(d_k, 0) + 1
        if d_k.startswith(month_prefix):
            month_hol_count += 1
    else:
        ev_counts[d_k] = ev_counts.get(d_k, 0) + 1
        if d_k.startswith(month_prefix):
            month_ev_count += 1
    if k_kind == "task":
        task_dates.add(d_k)

try:
    tasks_raw_list = json.loads(tasks_path.read_text(encoding="utf-8"))
    if not isinstance(tasks_raw_list, list):
        tasks_raw_list = []
except Exception:
    tasks_raw_list = []

month_grid = cal.monthdatescalendar(year, month)
while len(month_grid) < 6:
    last_day = month_grid[-1][-1]
    month_grid.append([last_day + datetime.timedelta(days=i) for i in range(1, 8)])

weeks = []
for week in month_grid:
    row = []
    for d in week:
        d_iso = d.strftime("%Y-%m-%d")
        row.append({
            "day": d.day,
            "date": d_iso,
            "in_month": (d.month == month),
            "is_today": (d == today),
            "is_selected": (d == sel_date),
            "has_event": (d_iso in event_dates),
            "is_holiday": (d_iso in holiday_dates),
            "event_count": ev_counts.get(d_iso, 0),
            "holiday_count": hol_counts.get(d_iso, 0),
            "has_task": (d_iso in task_dates),
        })
    weeks.append(row)

title = f"{calendar.month_name[month]} {year}"
lines_only = [e.get("line", "") for e in upcoming_7d[:4]]
extra_countries = [{"code": c} for c in holiday_countries if c not in PRESET_COUNTRIES]
cset = set(holiday_countries)

snapshot = {
    "ym": f"{year:04d}-{month:02d}",
    "year": year,
    "month": month,
    "month_name": calendar.month_name[month],
    "title": title,
    "today": today.strftime("%Y-%m-%d"),
    "selected_date": sel_iso,
    "selected_label": sel_label,
    "weeks": weeks,
    "day_items": day_items,
    "agenda": upcoming_7d,
    "next_label": next_label,
    "next_url": next_ev.get("url", "") if next_ev else "",
    "next_ts": next_ts,
    "next_in_min": next_in_min,
    "sync_status": sync_status,
    "sources": sources_ui,
    "holiday_countries": holiday_countries,
    "holidays_telugu": holidays_telugu,
    "extra_countries": [c for c in holiday_countries if c not in PRESET_COUNTRIES],
    "tasks": tasks_raw_list,
    "stats": {
        "month_events": month_ev_count,
        "month_holidays": month_hol_count,
        "open_tasks": sum(1 for t in tasks_raw_list if not t.get("done")),
        "done_tasks": sum(1 for t in tasks_raw_list if t.get("done")),
    },
}
try:
    json_state_path.parent.mkdir(parents=True, exist_ok=True)
    json_state_path.write_text(json.dumps(snapshot, ensure_ascii=False), encoding="utf-8")
except Exception:
    pass
if dump_json:
    print(json.dumps(snapshot, ensure_ascii=False))

if shutil.which("eww"):
    subprocess.Popen([
        "eww", "update",
        f"cal_title={title}",
        f"cal_selected_date={sel_iso}",
        f"cal_selected_label={sel_label}",
        f"cal_day_items_json={json.dumps(day_items)}",
        f"cal_weeks_json={json.dumps(weeks)}",
        f"cal_events_json={json.dumps(lines_only)}",
        f"cal_agenda_json={json.dumps(upcoming_7d)}",
        f"cal_has_events={'true' if bool(upcoming_7d) else 'false'}",
        f"cal_google_configured={'true' if (bool(ics_urls) or holidays_active) else 'false'}",
        f"cal_holidays_india={'true' if 'IN' in cset else 'false'}",
        f"cal_holidays_telugu={'true' if holidays_telugu else 'false'}",
        f"cal_hol_us={'true' if 'US' in cset else 'false'}",
        f"cal_hol_gb={'true' if 'GB' in cset else 'false'}",
        f"cal_hol_ca={'true' if 'CA' in cset else 'false'}",
        f"cal_hol_au={'true' if 'AU' in cset else 'false'}",
        f"cal_hol_de={'true' if 'DE' in cset else 'false'}",
        f"cal_hol_jp={'true' if 'JP' in cset else 'false'}",
        f"cal_hol_sg={'true' if 'SG' in cset else 'false'}",
        f"cal_extra_countries_json={json.dumps(extra_countries)}",
        f"cal_sync_status={sync_status}",
        f"cal_sources_json={json.dumps(sources_ui)}",
        f"cal_next_label={next_label}",
        f"cal_next_url={next_ev.get('url', '') if next_ev else ''}",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

check_reminders() {
  python3 - "$EVENTS_CACHE" "$LOCAL_EVENTS" "$TASKS_FILE" "$REMINDED_FILE" <<'PY'
import datetime, json, shutil, subprocess, sys, time
from pathlib import Path

cache_p, local_p, tasks_p, rem_p = [Path(x) for x in sys.argv[1:5]]
now_ts = time.time()
today = datetime.date.today()
now_local = datetime.datetime.now().astimezone()

try:
    reminded = json.loads(rem_p.read_text(encoding="utf-8"))
    if not isinstance(reminded, dict):
        reminded = {}
except Exception:
    reminded = {}

# Prune sent keys older than 24h
reminded = {k: v for k, v in reminded.items() if now_ts - float(v) < 86400}

candidates = []
try:
    c = json.loads(cache_p.read_text(encoding="utf-8"))
    candidates.extend(c.get("items", []))
except Exception:
    pass

for src in (local_p, tasks_p):
    try:
        items = json.loads(src.read_text(encoding="utf-8"))
        if not isinstance(items, list):
            continue
        for it in items:
            if it.get("done"):
                continue
            d_s = str(it.get("date") or it.get("due_date") or "").strip()
            t_s = str(it.get("time") or it.get("due_time") or "").strip()
            ttl = str(it.get("title") or it.get("text") or "").strip()
            if not (d_s and t_s and ttl):
                continue
            d_obj = datetime.date.fromisoformat(d_s)
            hh, mm = map(int, t_s.split(":"))
            dt = datetime.datetime.combine(d_obj, datetime.time(hh, mm), tzinfo=now_local.tzinfo)
            candidates.append({"title": ttl, "ts": dt.timestamp(), "time_str": dt.strftime("%I:%M %p"), "all_day": False})
    except Exception:
        pass

changed = False
auto_meet_priv = False
try:
    import os
    sc = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "eww" / "scripts" / "shell-config.py"
    if sc.exists():
        cfg_raw = subprocess.check_output([str(sc), "--get", "privacy.auto_on_calendar_meet"], text=True, stderr=subprocess.DEVNULL, timeout=1.5).strip()
        auto_meet_priv = (cfg_raw == "true")
except Exception:
    pass

for ev in candidates:
    if ev.get("all_day"):
        continue
    ts = float(ev.get("ts") or 0)
    delta = ts - now_ts
    # Notify once within the 0..10 minute lead window
    if 0 <= delta <= 600:
        key = f"{int(ts)}:{ev.get('title','')}"
        if key not in reminded:
            reminded[key] = now_ts
            changed = True
            mins = max(1, int((delta + 59) // 60))
            if shutil.which("notify-send"):
                subprocess.Popen(
                    ["notify-send", "-u", "normal", "-a", "Calendar",
                     f"Upcoming in {mins}m", f"{ev.get('time_str', '')} — {ev.get('title', '')}".strip(" —")],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                )
    if auto_meet_priv and ev.get("url") and -60 <= delta <= 120:
        mkey = f"meetpriv:{int(ts)}:{ev.get('title','')}"
        if mkey not in reminded:
            reminded[mkey] = now_ts
            changed = True
            priv_sh = Path.home() / ".config" / "eww" / "scripts" / "privacy.sh"
            if priv_sh.exists():
                subprocess.Popen([str(priv_sh), "--meeting-on"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

if changed:
    rem_p.write_text(json.dumps(reminded), encoding="utf-8")
PY
}

add_local_event() {
  local raw="${1:-}"
  local sel_date
  [[ -f "$SEL_STATE" ]] && sel_date="$(<"$SEL_STATE")" || sel_date="$(date '+%Y-%m-%d')"
  python3 - "$LOCAL_EVENTS" "$sel_date" "$raw" <<'PY'
import datetime, json, re, sys, time
from pathlib import Path

p = Path(sys.argv[1])
sel_date = sys.argv[2].strip()
raw = sys.argv[3].strip()
if not raw:
    raise SystemExit

t_str = ""
title = raw
m = re.match(r"^(\d{1,2}:\d{2})\s+(.+)$", raw)
if m:
    try:
        hh, mm = map(int, m.group(1).split(":"))
        if 0 <= hh <= 23 and 0 <= mm <= 59:
            t_str = f"{hh:02d}:{mm:02d}"
            title = m.group(2).strip()
    except Exception:
        pass

if not title:
    raise SystemExit
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items.append({
    "id": f"loc_{int(time.time() * 1000)}",
    "date": sel_date,
    "time": t_str,
    "title": title,
})
p.write_text(json.dumps(items[-60:], ensure_ascii=False), encoding="utf-8")
PY
  : > "$EVENT_DRAFT_FILE"
  eww update cal_event_input=" " >/dev/null 2>&1 || true
  eww update cal_event_input="" >/dev/null 2>&1 || true
  refresh_calendar 1 0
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
y = max(1, min(9999, y))
Path(sys.argv[3]).write_text(f"{y:04d}-{m:02d}", encoding="utf-8")
PY
  refresh_calendar 1 0
}

set_ym() {
  local target_ym="${1:-}"
  local cur_sel
  [[ -f "$SEL_STATE" ]] && cur_sel="$(<"$SEL_STATE")" || cur_sel="$(date '+%Y-%m-%d')"
  python3 - "$target_ym" "$cur_sel" "$CAL_STATE" "$SEL_STATE" <<'PY'
import calendar, datetime, re, sys
from pathlib import Path

raw_ym, cur_sel, cal_p, sel_p = sys.argv[1:5]
m_obj = re.fullmatch(r"(\d{1,4})-(\d{1,2})", raw_ym.strip())
if not m_obj:
    raise SystemExit
y = max(1, min(9999, int(m_obj.group(1))))
m = max(1, min(12, int(m_obj.group(2))))
try:
    old_day = datetime.date.fromisoformat(cur_sel.strip()).day
except Exception:
    old_day = 1
clamped_day = min(old_day, calendar.monthrange(y, m)[1])
Path(cal_p).write_text(f"{y:04d}-{m:02d}", encoding="utf-8")
Path(sel_p).write_text(f"{y:04d}-{m:02d}-{clamped_day:02d}", encoding="utf-8")
PY
  refresh_calendar 1 0
}

toggle_country() {
  local cc="${1:-IN}"
  python3 - "$CONFIG_FILE" "$cc" <<'PY'
import json, re, sys
from pathlib import Path
p = Path(sys.argv[1])
cc = sys.argv[2].strip().upper()
if cc == "UK":
    cc = "GB"
if not re.fullmatch(r"[A-Z]{2}", cc):
    raise SystemExit
p.parent.mkdir(parents=True, exist_ok=True)
try:
    cfg = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    cfg = {}
cal = cfg.setdefault("calendar", {})
cur = cal.get("holiday_countries")
if not isinstance(cur, list):
    cur = ["IN"] if cal.get("holidays_india", True) else []
cur = [str(x).strip().upper() for x in cur if str(x).strip()]
if cc in cur:
    cur = [x for x in cur if x != cc]
else:
    cur.append(cc)
cal["holiday_countries"] = cur
p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
  refresh_calendar 0 1
}

save_ics_url() {
  local url="${1:-}"
  python3 - "$CONFIG_FILE" "$url" <<'PY'
import json, re, sys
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
if re.fullmatch(r"[A-Za-z]{2}", url):
    cc = "GB" if url.upper() == "UK" else url.upper()
    cur = cal.get("holiday_countries")
    if not isinstance(cur, list):
        cur = ["IN"] if cal.get("holidays_india", True) else []
    cur = [str(x).strip().upper() for x in cur if str(x).strip()]
    if cc not in cur:
        cur.append(cc)
    cal["holiday_countries"] = cur
else:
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
  --dump-json)
    refresh_calendar "${2:-1}" 0 1
    ;;
  --tab)
    eww update cal_tab="${2:-month}" >/dev/null 2>&1 || true
    ;;
  --refresh)
    date '+%Y-%m' > "$CAL_STATE"
    date '+%Y-%m-%d' > "$SEL_STATE"
    date '+%Y-%m-%d' > "$CAL_STAMP"
    refresh_calendar 0 0
    ;;
  --refresh-local)
    refresh_calendar 1 0
    ;;
  --today)
    date '+%Y-%m' > "$CAL_STATE"
    date '+%Y-%m-%d' > "$SEL_STATE"
    date '+%Y-%m-%d' > "$CAL_STAMP"
    refresh_calendar 1 0
    ;;
  --select-day)
    TARGET_D="${2:-$(date '+%Y-%m-%d')}"
    echo "$TARGET_D" > "$SEL_STATE"
    echo "${TARGET_D:0:7}" > "$CAL_STATE"
    date '+%Y-%m-%d' > "$CAL_STAMP"
    refresh_calendar 1 0
    ;;
  --set-ym)
    date '+%Y-%m-%d' > "$CAL_STAMP"
    set_ym "${2:-}"
    ;;
  --event-draft)
    printf '%s' "${2:-}" > "$EVENT_DRAFT_FILE"
    ;;
  --add-event-draft)
    TXT=""
    [[ -f "$EVENT_DRAFT_FILE" ]] && TXT="$(<"$EVENT_DRAFT_FILE")"
    add_local_event "$TXT"
    ;;
  --add-event)
    add_local_event "${2:-}"
    ;;
  --delete-event)
    EID="${2:-}"
    python3 - "$LOCAL_EVENTS" "$EID" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
eid = sys.argv[2]
try:
    items = [x for x in json.loads(p.read_text(encoding="utf-8")) if str(x.get("id", "")) != eid]
    p.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
except Exception:
    pass
PY
    refresh_calendar 1 0
    ;;
  --check-reminders)
    check_reminders
    ;;
  --sync)
    refresh_calendar 0 1
    ;;
  --toggle-holidays)
    toggle_country "IN"
    ;;
  --toggle-country)
    toggle_country "${2:-IN}"
    ;;
  --toggle-telugu)
    python3 - "$CONFIG_FILE" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
p.parent.mkdir(parents=True, exist_ok=True)
try:
    cfg = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    cfg = {}
cal = cfg.setdefault("calendar", {})
cal["holidays_telugu"] = not bool(cal.get("holidays_telugu", True))
p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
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
  --open-url)
    URL="${2:-}"
    if [[ "$URL" =~ ^https?://[^[:space:]\"\'\<\>]+$ ]]; then
      setsid -f bash -c '
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        xdg-open "$1" >/dev/null 2>&1
      ' _ "$URL" >/dev/null 2>&1
    fi
    ;;
  --open)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      CMD="$("$HOME/.config/eww/scripts/shell-config.py" --get calendar.open_cmd 2>/dev/null || true)"
      if [[ -n "$CMD" ]]; then
        bash -c "$CMD" >/dev/null 2>&1
      elif command -v gnome-calendar >/dev/null 2>&1; then
        gnome-calendar >/dev/null 2>&1
      elif command -v khal >/dev/null 2>&1 && command -v kitty >/dev/null 2>&1 && [[ -f "$HOME/.config/khal/config" ]]; then
        kitty -e khal interactive >/dev/null 2>&1
      else
        xdg-open "https://calendar.google.com" >/dev/null 2>&1
      fi
    ' >/dev/null 2>&1
    ;;
esac
