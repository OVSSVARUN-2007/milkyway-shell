#!/usr/bin/env bash
# weather.sh — Open-Meteo weather (no API key) with config lat/lon, IP geo fallback, 30-min cache, 5-day forecast.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CACHE_FILE="$STATE_DIR/weather.json"

fetch_weather() {
  python3 - "$SCRIPTS_DIR" "$CACHE_FILE" "${1:-0}" <<'PY'
import datetime, json, subprocess, sys, time, urllib.request
from pathlib import Path

scripts_dir = Path(sys.argv[1])
cache_file = Path(sys.argv[2])
force = sys.argv[3] == "1"

if not force and cache_file.exists():
    try:
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        if time.time() - cached.get("ts", 0) < 1800 and cached.get("ok"):
            print(json.dumps(cached))
            raise SystemExit
    except Exception:
        pass

def get_json(url, timeout=6):
    req = urllib.request.Request(url, headers={"User-Agent": "waybar-arch-shell/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))

cfg = {}
try:
    cfg = json.loads(subprocess.check_output([str(scripts_dir / "shell-config.py")], text=True)).get("weather", {})
except Exception:
    pass

lat, lon, city = cfg.get("lat"), cfg.get("lon"), cfg.get("city", "")
unit = cfg.get("unit", "celsius")

if lat is None or lon is None:
    try:
        geo = get_json("http://ip-api.com/json/?fields=status,city,lat,lon", timeout=5)
        if geo.get("status") == "success":
            lat, lon = geo["lat"], geo["lon"]
            city = city or geo.get("city", "")
    except Exception:
        pass

if lat is None or lon is None:
    if cache_file.exists():
        print(cache_file.read_text(encoding="utf-8"))
    else:
        print(json.dumps({"ok": False, "temp": "--", "icon": "󰖐", "desc": "Offline", "city": "", "forecast": []}))
    raise SystemExit

WMO = {
    0: ("Clear Sky", "󰖙"),
    1: ("Mainly Clear", "󰖕"),
    2: ("Partly Cloudy", "󰖕"),
    3: ("Overcast", "󰖐"),
    45: ("Fog", "󰖑"),
    48: ("Rime Fog", "󰖑"),
    51: ("Light Drizzle", "󰖗"),
    53: ("Drizzle", "󰖗"),
    55: ("Heavy Drizzle", "󰖗"),
    61: ("Light Rain", "󰖗"),
    63: ("Rain", "󰖖"),
    65: ("Heavy Rain", "󰖖"),
    71: ("Light Snow", "󰖘"),
    73: ("Snow", "󰖘"),
    75: ("Heavy Snow", "󰖘"),
    80: ("Showers", "󰖗"),
    95: ("Thunderstorm", "󰖓"),
}

unit_param = "fahrenheit" if unit == "fahrenheit" else "celsius"
sym = "°F" if unit == "fahrenheit" else "°C"
url = (
    f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
    f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m"
    f"&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=5"
    f"&temperature_unit={unit_param}"
)
try:
    raw = get_json(url, timeout=6)
    cur = raw.get("current", {})
    code = int(cur.get("weather_code", 3))
    desc, icon = WMO.get(code, ("Cloudy", "󰖐"))
    daily = raw.get("daily", {})
    dates = daily.get("time", [])
    codes = daily.get("weather_code", [])
    tmax = daily.get("temperature_2m_max", [])
    tmin = daily.get("temperature_2m_min", [])
    forecast = []
    for i in range(min(5, len(dates))):
        dt = datetime.date.fromisoformat(dates[i])
        _, f_icon = WMO.get(int(codes[i]), ("Cloudy", "󰖐"))
        forecast.append({
            "day": "Today" if i == 0 else dt.strftime("%a"),
            "icon": f_icon,
            "high": f"{round(tmax[i])}{sym}",
            "low": f"{round(tmin[i])}{sym}",
        })
    res = {
        "ok": True,
        "ts": time.time(),
        "city": city or f"{round(float(lat), 2)}, {round(float(lon), 2)}",
        "temp": f"{round(cur.get('temperature_2m', 0))}{sym}",
        "feels": f"{round(cur.get('apparent_temperature', 0))}{sym}",
        "humidity": f"{cur.get('relative_humidity_2m', 0)}%",
        "wind": f"{round(cur.get('wind_speed_10m', 0))} km/h",
        "icon": icon,
        "desc": desc,
        "forecast": forecast,
    }
    cache_file.write_text(json.dumps(res), encoding="utf-8")
    print(json.dumps(res))
except Exception:
    if cache_file.exists():
        print(cache_file.read_text(encoding="utf-8"))
    else:
        print(json.dumps({"ok": False, "temp": "--", "icon": "󰖐", "desc": "Unavailable", "city": city, "forecast": []}))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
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

case "${1:-}" in
  --bar)
    DATA="$(fetch_weather 0)"
    if [[ "$(jq -r '.ok' <<<"$DATA")" != "true" && "$(jq -r '.temp' <<<"$DATA")" == "--" ]]; then
      echo '{"text":"󰖐 --","class":"muted","tooltip":"Weather unavailable"}'
    else
      jq -cn --arg text "$(jq -r '.icon + "  " + .temp' <<<"$DATA")" \
        --arg tip "$(jq -r '(.city // "") + " — " + .desc' <<<"$DATA")" \
        '{text: $text, class: "normal", tooltip: $tip}'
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
    ;;
esac
