#!/usr/bin/env bash
# weather.sh — Open-Meteo weather with complete WMO codes, day/night icons, geocoded city override, and multi-geo IP fallback.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CACHE_FILE="$STATE_DIR/weather.json"

fetch_weather() {
  python3 - "$SCRIPTS_DIR" "$CACHE_FILE" "${1:-0}" <<'PY'
import datetime, json, subprocess, sys, time, urllib.parse, urllib.request
from pathlib import Path

scripts_dir = Path(sys.argv[1])
cache_file = Path(sys.argv[2])
force = sys.argv[3] == "1"

def get_json(url, timeout=6):
    req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))

cfg = {}
try:
    cfg = json.loads(subprocess.check_output([str(scripts_dir / "shell-config.py")], text=True)).get("weather", {})
except Exception:
    pass

lat, lon, city = cfg.get("lat"), cfg.get("lon"), (cfg.get("city") or "").strip()
unit = cfg.get("unit", "celsius")
cfg_sig = [lat, lon, city, unit]

if not force and cache_file.exists():
    try:
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        if cached.get("ok") and cached.get("cfg_sig") == cfg_sig and (time.time() - cached.get("ts", 0) < 900):
            print(json.dumps(cached))
            raise SystemExit
    except Exception:
        pass

if (lat is None or lon is None) and city:
    try:
        q = urllib.parse.quote(city)
        geo = get_json(f"https://geocoding-api.open-meteo.com/v1/search?name={q}&count=1&language=en&format=json", timeout=6)
        results = geo.get("results") or []
        if results:
            lat, lon = results[0]["latitude"], results[0]["longitude"]
            city = results[0].get("name") or city
    except Exception:
        pass

if lat is None or lon is None:
    providers = [
        ("https://ipwho.is/", lambda d: (d.get("success") is True, d.get("latitude"), d.get("longitude"), d.get("city", ""))),
        ("https://ipapi.co/json/", lambda d: (d.get("latitude") is not None, d.get("latitude"), d.get("longitude"), d.get("city", ""))),
        ("http://ip-api.com/json/?fields=status,city,lat,lon", lambda d: (d.get("status") == "success", d.get("lat"), d.get("lon"), d.get("city", ""))),
    ]
    for url, parse_fn in providers:
        try:
            geo = get_json(url, timeout=5)
            ok, glat, glon, gcity = parse_fn(geo)
            if ok and glat is not None and glon is not None:
                lat, lon = float(glat), float(glon)
                city = city or gcity
                break
        except Exception:
            continue

if lat is None or lon is None:
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("cfg_sig") == cfg_sig:
                print(json.dumps(cached))
                raise SystemExit
        except Exception:
            pass
    print(json.dumps({"ok": False, "temp": "--", "icon": "󰖐", "desc": "Offline", "city": city or "Offline", "feels": "--", "humidity": "--", "wind": "--", "forecast": []}))
    raise SystemExit

WMO = {
    0: ("Clear Sky", "󰖙", "󰖔"),
    1: ("Mainly Clear", "󰖕", "󰼱"),
    2: ("Partly Cloudy", "󰖕", "󰼱"),
    3: ("Overcast", "󰖐", "󰖐"),
    45: ("Fog", "󰖑", "󰖑"),
    48: ("Rime Fog", "󰖑", "󰖑"),
    51: ("Light Drizzle", "󰖗", "󰖗"),
    53: ("Drizzle", "󰖗", "󰖗"),
    55: ("Heavy Drizzle", "󰖗", "󰖗"),
    56: ("Freezing Drizzle", "󰙿", "󰙿"),
    57: ("Heavy Freezing Drizzle", "󰙿", "󰙿"),
    61: ("Light Rain", "󰖗", "󰖗"),
    63: ("Rain", "󰖖", "󰖖"),
    65: ("Heavy Rain", "󰖖", "󰖖"),
    66: ("Freezing Rain", "󰙿", "󰙿"),
    67: ("Heavy Freezing Rain", "󰙿", "󰙿"),
    71: ("Light Snow", "󰖘", "󰖘"),
    73: ("Snow", "󰖘", "󰖘"),
    75: ("Heavy Snow", "󰖘", "󰖘"),
    77: ("Snow Grains", "󰖘", "󰖘"),
    80: ("Rain Showers", "󰖗", "󰖗"),
    81: ("Moderate Showers", "󰖖", "󰖖"),
    82: ("Heavy Showers", "󰖖", "󰖖"),
    85: ("Snow Showers", "󰖘", "󰖘"),
    86: ("Heavy Snow Showers", "󰖘", "󰖘"),
    95: ("Thunderstorm", "󰖓", "󰖓"),
    96: ("Storm & Hail", "󰖓", "󰖓"),
    99: ("Heavy Hail Storm", "󰖓", "󰖓"),
}

unit_param = "fahrenheit" if unit == "fahrenheit" else "celsius"
wind_param = "mph" if unit == "fahrenheit" else "kmh"
wind_unit = "mph" if unit == "fahrenheit" else "km/h"
sym = "°F" if unit == "fahrenheit" else "°C"
url = (
    f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
    f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m"
    f"&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=5"
    f"&temperature_unit={unit_param}&wind_speed_unit={wind_param}"
)
try:
    raw = get_json(url, timeout=6)
    cur = raw.get("current", {})
    code = int(cur.get("weather_code", 3))
    is_day = int(cur.get("is_day", 1)) == 1
    desc, icon_day, icon_night = WMO.get(code, ("Cloudy", "󰖐", "󰖐"))
    icon = icon_day if is_day else icon_night
    daily = raw.get("daily", {})
    dates = daily.get("time", [])
    codes = daily.get("weather_code", [])
    tmax = daily.get("temperature_2m_max", [])
    tmin = daily.get("temperature_2m_min", [])
    forecast = []
    for i in range(min(5, len(dates))):
        dt = datetime.date.fromisoformat(dates[i])
        _, f_icon, _ = WMO.get(int(codes[i]), ("Cloudy", "󰖐", "󰖐"))
        forecast.append({
            "day": "Today" if i == 0 else dt.strftime("%a"),
            "icon": f_icon,
            "high": f"{round(tmax[i])}{sym}",
            "low": f"{round(tmin[i])}{sym}",
        })
    res = {
        "ok": True,
        "ts": time.time(),
        "cfg_sig": cfg_sig,
        "city": city or f"{round(float(lat), 2)}, {round(float(lon), 2)}",
        "temp": f"{round(cur.get('temperature_2m', 0))}{sym}",
        "feels": f"{round(cur.get('apparent_temperature', 0))}{sym}",
        "humidity": f"{cur.get('relative_humidity_2m', 0)}%",
        "wind": f"{round(cur.get('wind_speed_10m', 0))} {wind_unit}",
        "icon": icon,
        "desc": desc,
        "unit": unit,
        "forecast": forecast,
    }
    cache_file.write_text(json.dumps(res), encoding="utf-8")
    print(json.dumps(res))
except Exception:
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("cfg_sig") == cfg_sig:
                print(json.dumps(cached))
                raise SystemExit
        except Exception:
            pass
    print(json.dumps({"ok": False, "temp": "--", "icon": "󰖐", "desc": "Unavailable", "city": city, "feels": "--", "humidity": "--", "wind": "--", "forecast": []}))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update \
    weather_icon="$(jq -r '.icon' <<<"$data")" \
    weather_temp="$(jq -r '.temp' <<<"$data")" \
    weather_desc="$(jq -r '.desc' <<<"$data")" \
    weather_city="$(jq -r '.city' <<<"$data")" \
    weather_feels="$(jq -r '.feels // "--"' <<<"$data")" \
    weather_humidity="$(jq -r '.humidity // "--"' <<<"$data")" \
    weather_wind="$(jq -r '.wind // "--"' <<<"$data")" \
    weather_forecast_json="$(jq -c '.forecast' <<<"$data")" >/dev/null 2>&1 || true
}

notify_waybar() {
  pgrep -x waybar >/dev/null 2>&1 && pkill -RTMIN+10 -x waybar >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    DATA="$(fetch_weather 0)"
    if [[ "$(jq -r '.ok' <<<"$DATA")" != "true" && "$(jq -r '.temp' <<<"$DATA")" == "--" ]]; then
      echo '{"text":"󰖐 --","class":"muted","tooltip":"Weather unavailable"}'
    else
      jq -cn --arg text "$(jq -r '.icon + "  " + .temp' <<<"$DATA" 2>/dev/null || echo '󰖐  --')" \
        --arg tip "$(jq -r '(.city // "") + " — " + .desc + " (Feels " + (.feels // "--") + ", Hum " + (.humidity // "--") + ")"' <<<"$DATA" 2>/dev/null || echo 'Weather')" \
        '{text: $text, class: "normal", tooltip: $tip}' 2>/dev/null || true
    fi
    push_eww "$DATA"
    ;;
  --refresh)
    DATA="$(fetch_weather 0)"
    push_eww "$DATA"
    ;;
  --force)
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    notify_waybar
    ;;
  --toggle-edit)
    CUR="$(eww get weather_edit 2>/dev/null || echo false)"
    if [[ "$CUR" == "true" ]]; then
      eww update weather_edit=false >/dev/null 2>&1 || true
    else
      eww update weather_edit=true >/dev/null 2>&1 || true
    fi
    ;;
  --set-city)
    QUERY="${2:-}"
    [[ -n "${QUERY// }" ]] || exit 0
    RES="$(python3 - "$SCRIPTS_DIR" "$QUERY" <<'PY'
import json, subprocess, sys, urllib.parse, urllib.request
scripts_dir, query = sys.argv[1], sys.argv[2]
url = f"https://geocoding-api.open-meteo.com/v1/search?name={urllib.parse.quote(query)}&count=1&language=en&format=json"
req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell/1.0"})
with urllib.request.urlopen(req, timeout=6) as r:
    data = json.loads(r.read().decode("utf-8"))
results = data.get("results") or []
if not results:
    print("NOT_FOUND")
    raise SystemExit
hit = results[0]
name = hit.get("name", query)
admin = hit.get("admin1") or hit.get("country_code") or ""
label = f"{name}, {admin}" if admin and admin.lower() != name.lower() else name
subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.lat", json.dumps(hit["latitude"])], stdout=subprocess.DEVNULL)
subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.lon", json.dumps(hit["longitude"])], stdout=subprocess.DEVNULL)
subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.city", json.dumps(label)], stdout=subprocess.DEVNULL)
print(label)
PY
)"
    if [[ "$RES" == "NOT_FOUND" ]]; then
      notify-send -u low "Weather" "City '$QUERY' not found." >/dev/null 2>&1 || true
      exit 0
    fi
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    eww update weather_edit=false weather_city_input="" >/dev/null 2>&1 || true
    notify_waybar
    ;;
  --auto-location)
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lat null >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lon null >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.city '""' >/dev/null
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    eww update weather_edit=false >/dev/null 2>&1 || true
    notify_waybar
    ;;
  --toggle-unit)
    CUR_UNIT="$("$SCRIPTS_DIR/shell-config.py" --get weather.unit 2>/dev/null || echo celsius)"
    NEXT_UNIT="fahrenheit"
    [[ "$CUR_UNIT" == "fahrenheit" ]] && NEXT_UNIT="celsius"
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.unit "\"$NEXT_UNIT\"" >/dev/null
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    notify_waybar
    ;;
esac
