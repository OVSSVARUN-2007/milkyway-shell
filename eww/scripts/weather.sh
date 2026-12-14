#!/usr/bin/env bash
# weather.sh — Live airport METAR thermometer observations + MET.no + Open-Meteo best_match & Air Quality + multi-city search.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CACHE_FILE="$STATE_DIR/weather.json"
SEARCH_FILE="$STATE_DIR/weather-search.json"

fetch_weather() {
  python3 - "$SCRIPTS_DIR" "$CACHE_FILE" "${1:-0}" <<'PY'
import concurrent.futures, datetime, json, math, os, subprocess, sys, time, urllib.parse, urllib.request
from pathlib import Path

scripts_dir = Path(sys.argv[1])
cache_file = Path(sys.argv[2])
force = sys.argv[3] == "1"
CACHE_TTL = 600  # 10 minutes fresh window


def get_json(url: str, timeout: float = 6.0):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "milkyway-shell/6.1 (https://github.com/OVSSVARUN-2007/milkyway-shell)"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))


def fmt_age(ts_val: float) -> tuple[str, bool]:
    if not ts_val:
        return "Unknown", True
    diff = max(0, int(time.time() - ts_val))
    if diff < 60:
        return "Just now", False
    if diff < 3600:
        mins = diff // 60
        return f"{mins}m ago", diff > 2400
    hrs = diff // 3600
    return f"{hrs}h ago", True


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def magnus_rh(temp_c: float, dewp_c: float) -> int:
    try:
        es = math.exp((17.625 * temp_c) / (243.04 + temp_c))
        e = math.exp((17.625 * dewp_c) / (243.04 + dewp_c))
        return max(1, min(100, int(round(100.0 * e / es))))
    except Exception:
        return 0


def apparent_temp_c(temp_c: float, rh: int, wind_kmh: float) -> float:
    """Australian Apparent Temperature / Steadman formula cleanly handling wind & humidity."""
    e = (rh / 100.0) * 6.105 * math.exp((17.27 * temp_c) / (237.7 + temp_c))
    return temp_c + 0.33 * e - 0.70 * (wind_kmh / 3.6) - 4.00


def deg_to_cardinal(deg_val) -> str:
    try:
        d = float(deg_val) % 360.0
    except Exception:
        return ""
    dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    return dirs[int((d + 22.5) // 45) % 8]


def aqi_meta(aqi_val) -> tuple[str, str]:
    try:
        v = int(round(float(aqi_val)))
    except Exception:
        return "--", "good"
    if v <= 50:
        return f"AQI {v} Good", "good"
    if v <= 100:
        return f"AQI {v} Mod", "moderate"
    if v <= 150:
        return f"AQI {v} Sens", "warn"
    if v <= 200:
        return f"AQI {v} Poor", "bad"
    return f"AQI {v} Haz", "bad"


def decode_metar_condition(wx: str, cover: str, is_day: bool) -> tuple[str, str]:
    wx_u = (wx or "").upper()
    cov_u = (cover or "").upper()
    if "TS" in wx_u:
        return ("Thunderstorm", "󰖓")
    if "SHRA" in wx_u:
        return ("Rain Showers", "󰖗")
    if "RA" in wx_u:
        return ("Light Rain" if "-RA" in wx_u else "Rain", "󰖗" if "-RA" in wx_u else "󰖖")
    if "DZ" in wx_u:
        return ("Drizzle", "󰖗")
    if "SN" in wx_u or "SG" in wx_u:
        return ("Snow", "󰖘")
    if "FG" in wx_u:
        return ("Fog", "󰖑")
    if "BR" in wx_u:
        return ("Mist", "󰖑")
    if "HZ" in wx_u or "FU" in wx_u or "DU" in wx_u:
        label = "Haze" if "HZ" in wx_u else ("Smoke" if "FU" in wx_u else "Dust")
        if cov_u in ("OVC", "BKN"):
            return (f"{label} & Cloudy", "󰖑")
        return (label, "󰖕" if is_day else "󰼱")
    if cov_u == "OVC":
        return ("Overcast", "󰖐")
    if cov_u == "BKN":
        return ("Mostly Cloudy", "󰖕" if is_day else "󰼱")
    if cov_u == "SCT":
        return ("Partly Cloudy", "󰖕" if is_day else "󰼱")
    if cov_u == "FEW":
        return ("Mainly Clear", "󰖕" if is_day else "󰼱")
    return ("Clear Sky", "󰖙" if is_day else "󰖔")


def atomic_write(path: Path, payload: dict) -> None:
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


cfg = {}
try:
    cfg = json.loads(subprocess.check_output([str(scripts_dir / "shell-config.py")], text=True)).get("weather", {})
except Exception:
    pass

lat, lon = cfg.get("lat"), cfg.get("lon")
city = (cfg.get("city") or "").strip()
unit = cfg.get("unit", "celsius")
provider = (cfg.get("provider") or "auto").strip().lower()
if provider not in ("auto", "metno", "openmeteo", "wttr"):
    provider = "auto"
cfg_sig = [lat, lon, city, unit, provider]

if not force and cache_file.exists():
    try:
        cached = json.loads(cache_file.read_text(encoding="utf-8"))
        if cached.get("ok") and cached.get("cfg_sig") == cfg_sig and (time.time() - cached.get("ts", 0) < CACHE_TTL):
            age_str, stale = fmt_age(float(cached.get("obs_ts") or cached.get("ts") or 0))
            cached["updated_str"] = age_str
            cached["stale"] = stale
            print(json.dumps(cached, ensure_ascii=False))
            raise SystemExit
    except SystemExit:
        raise
    except Exception:
        pass

coords_resolved_from_city = False
if (lat is None or lon is None) and city:
    queries = [city]
    if "," in city:
        queries.append(city.split(",")[0].strip())
    for q_txt in queries:
        if not q_txt:
            continue
        try:
            q = urllib.parse.quote(q_txt)
            geo = get_json(f"https://geocoding-api.open-meteo.com/v1/search?name={q}&count=1&language=en&format=json", timeout=6)
            results = geo.get("results") or []
            if results:
                lat, lon = results[0]["latitude"], results[0]["longitude"]
                coords_resolved_from_city = True
                break
        except Exception:
            continue

if lat is None or lon is None:
    ip_providers = [
        ("https://ipwho.is/", lambda d: (d.get("success") is True, d.get("latitude"), d.get("longitude"), d.get("city", ""), d.get("region", ""))),
        ("https://ipapi.co/json/", lambda d: (d.get("latitude") is not None, d.get("latitude"), d.get("longitude"), d.get("city", ""), d.get("region", ""))),
        ("http://ip-api.com/json/?fields=status,city,regionName,lat,lon", lambda d: (d.get("status") == "success", d.get("lat"), d.get("lon"), d.get("city", ""), d.get("regionName", ""))),
    ]
    for url, parse_fn in ip_providers:
        try:
            geo = get_json(url, timeout=5)
            ok, glat, glon, gcity, greg = parse_fn(geo)
            if ok and glat is not None and glon is not None:
                lat, lon = float(glat), float(glon)
                if not city and gcity:
                    city = f"{gcity}, {greg}" if greg and greg.lower() != gcity.lower() else gcity
                break
        except Exception:
            continue

if lat is None or lon is None:
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("cfg_sig") == cfg_sig:
                age_str, _ = fmt_age(float(cached.get("ts", 0)))
                cached["updated_str"] = f"Cached ({age_str})"
                cached["stale"] = True
                print(json.dumps(cached, ensure_ascii=False))
                raise SystemExit
        except SystemExit:
            raise
        except Exception:
            pass
    print(json.dumps({
        "ok": False, "temp": "--", "icon": "󰖐", "desc": "Offline",
        "city": city or "Offline", "feels": "--", "humidity": "--",
        "wind": "--", "rain_prob": "--", "uv": "--", "aqi": "--",
        "aqi_level": "good", "sunrise": "--", "sunset": "--",
        "pressure": "--", "dew_point": "--", "source": "Offline",
        "updated_str": "Offline", "stale": True,
        "provider": provider, "hourly": [], "forecast": [],
    }, ensure_ascii=False))
    raise SystemExit

lat_f, lon_f = float(lat), float(lon)

# Persist newly resolved coordinates for a configured city so IP drift never moves it
if coords_resolved_from_city:
    try:
        subprocess.run([str(scripts_dir / "shell-config.py"), "--set-json", "weather.lat", json.dumps(lat_f)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
        subprocess.run([str(scripts_dir / "shell-config.py"), "--set-json", "weather.lon", json.dumps(lon_f)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
        cfg_sig = [lat_f, lon_f, city, unit, provider]
    except Exception:
        pass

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

WWO_TO_WMO = {
    113: 0, 116: 2, 119: 3, 122: 3, 143: 45, 176: 80, 179: 85, 182: 66,
    185: 56, 200: 95, 227: 73, 230: 75, 248: 45, 260: 48, 263: 51,
    266: 51, 281: 56, 284: 57, 293: 61, 296: 61, 299: 63, 302: 63,
    305: 65, 308: 65, 311: 66, 314: 67, 317: 66, 320: 71, 323: 71,
    326: 71, 329: 73, 332: 73, 335: 75, 338: 75, 350: 77, 353: 80,
    356: 81, 359: 82, 362: 80, 365: 81, 368: 85, 371: 86, 374: 77,
    377: 77, 386: 95, 389: 95, 392: 95, 395: 99,
}

is_f = (unit == "fahrenheit")
unit_param = "fahrenheit" if is_f else "celsius"
wind_param = "mph" if is_f else "kmh"
wind_unit = "mph" if is_f else "km/h"
sym = "°F" if is_f else "°C"

def c_to_unit(c_val: float) -> float:
    return (c_val * 9.0 / 5.0 + 32.0) if is_f else c_val


def kmh_to_unit(kmh_val: float) -> float:
    return (kmh_val * 0.621371) if is_f else kmh_val


om_url = (
    f"https://api.open-meteo.com/v1/forecast?latitude={lat_f}&longitude={lon_f}"
    f"&models=best_match"
    f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,surface_pressure,dew_point_2m,uv_index"
    f"&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
    f"&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max,sunrise,sunset"
    f"&timezone=auto&forecast_days=5&forecast_hours=16"
    f"&temperature_unit={unit_param}&wind_speed_unit={wind_param}"
)
aq_url = f"https://air-quality-api.open-meteo.com/v1/air-quality?latitude={lat_f}&longitude={lon_f}&current=us_aqi,pm2_5&timezone=auto"
metar_url = f"https://aviationweather.gov/api/data/metar?bbox={lat_f - 0.9:.3f},{lon_f - 0.9:.3f},{lat_f + 0.9:.3f},{lon_f + 0.9:.3f}&format=json"
metno_url = f"https://api.met.no/weatherapi/locationforecast/2.0/compact?lat={lat_f:.4f}&lon={lon_f:.4f}"
wttr_url = f"https://wttr.in/{urllib.parse.quote(f'{lat_f},{lon_f}')}?format=j1"


def safe_fetch(url: str, timeout: float = 6.0):
    try:
        return get_json(url, timeout=timeout)
    except Exception:
        return None


with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    fut_om = pool.submit(safe_fetch, om_url, 6.5)
    fut_aq = pool.submit(safe_fetch, aq_url, 5.0)
    fut_metar = pool.submit(safe_fetch, metar_url, 5.5) if provider == "auto" else None
    fut_metno = pool.submit(safe_fetch, metno_url, 5.5) if provider == "metno" else None
    fut_wttr = pool.submit(safe_fetch, wttr_url, 5.5) if provider == "wttr" else None

    om_raw = fut_om.result()
    aq_raw = fut_aq.result()
    metar_raw = fut_metar.result() if fut_metar else None
    metno_raw = fut_metno.result() if fut_metno else None
    wttr_raw = fut_wttr.result() if fut_wttr else None

# Pick closest fresh (< 2h old) METAR station with valid temperature
best_metar = None
best_metar_dist = 9999.0
now_t = time.time()
if isinstance(metar_raw, list):
    for st in metar_raw:
        if not isinstance(st, dict) or st.get("temp") is None:
            continue
        obs_t = float(st.get("obsTime") or 0)
        if obs_t > 0 and (now_t - obs_t) > 7200:
            continue
        slat, slon = st.get("lat"), st.get("lon")
        if slat is None or slon is None:
            continue
        dist = haversine_km(lat_f, lon_f, float(slat), float(slon))
        if dist <= 120.0 and dist < best_metar_dist:
            best_metar = st
            best_metar_dist = dist

if not om_raw and not best_metar and not metno_raw and not wttr_raw:
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if cached.get("cfg_sig") == cfg_sig:
                age_str, _ = fmt_age(float(cached.get("obs_ts") or cached.get("ts") or 0))
                cached["updated_str"] = f"Cached ({age_str})"
                cached["stale"] = True
                print(json.dumps(cached, ensure_ascii=False))
                raise SystemExit
        except SystemExit:
            raise
        except Exception:
            pass
    print(json.dumps({
        "ok": False, "temp": "--", "icon": "󰖐", "desc": "Unavailable",
        "city": city or "Offline", "feels": "--", "humidity": "--",
        "wind": "--", "rain_prob": "--", "uv": "--", "aqi": "--",
        "aqi_level": "good", "sunrise": "--", "sunset": "--",
        "pressure": "--", "dew_point": "--", "source": "Unavailable",
        "updated_str": "Unavailable", "stale": True,
        "provider": provider, "hourly": [], "forecast": [],
    }, ensure_ascii=False))
    raise SystemExit

om_cur = (om_raw or {}).get("current", {})
is_day = int(om_cur.get("is_day", 1) or 1) == 1
om_code = int(om_cur.get("weather_code", 3) or 3)
desc_om, ic_d_om, ic_n_om = WMO.get(om_code, ("Cloudy", "󰖐", "󰖐"))
icon_om = ic_d_om if is_day else ic_n_om

obs_ts = now_t
t_val = None
fl_val = None
hum_val = None
wind_val = None
wind_dir = ""
desc = desc_om
icon = icon_om
press_val = om_cur.get("surface_pressure")
dew_val = om_cur.get("dew_point_2m")
uv_val = om_cur.get("uv_index")
source_label = "Open-Meteo"

# 1. Auto mode: live physical METAR station measurement first
if provider == "auto" and best_metar is not None:
    try:
        temp_c = float(best_metar["temp"])
        dewp_c = float(best_metar["dewp"]) if best_metar.get("dewp") is not None else None
        wspd_kt = float(best_metar.get("wspd") or 0)
        wind_kmh = wspd_kt * 1.852
        rh = magnus_rh(temp_c, dewp_c) if dewp_c is not None else int(round(float(om_cur.get("relative_humidity_2m") or 50)))
        feels_c = apparent_temp_c(temp_c, rh, wind_kmh)

        t_val = c_to_unit(temp_c)
        fl_val = c_to_unit(feels_c)
        hum_val = rh
        wind_val = kmh_to_unit(wind_kmh)
        wind_dir = deg_to_cardinal(best_metar.get("wdir"))
        dew_val = c_to_unit(dewp_c) if dewp_c is not None else dew_val
        press_val = best_metar.get("altim") or press_val
        desc, icon = decode_metar_condition(best_metar.get("wxString", ""), best_metar.get("cover", ""), is_day)
        obs_ts = float(best_metar.get("obsTime") or now_t)
        icao = best_metar.get("icaoId") or "Station"
        source_label = f"METAR {icao}"
    except Exception:
        t_val = None

# 2. MET Norway mode
if t_val is None and provider == "metno" and metno_raw:
    try:
        det = metno_raw["properties"]["timeseries"][0]["data"]["instant"]["details"]
        temp_c = float(det["air_temperature"])
        rh = int(round(float(det.get("relative_humidity") or 50)))
        wind_kmh = float(det.get("wind_speed") or 0) * 3.6
        t_val = c_to_unit(temp_c)
        fl_val = c_to_unit(apparent_temp_c(temp_c, rh, wind_kmh))
        hum_val = rh
        wind_val = kmh_to_unit(wind_kmh)
        wind_dir = deg_to_cardinal(det.get("wind_from_direction"))
        press_val = det.get("air_pressure_at_sea_level") or press_val
        source_label = "MET Norway"
    except Exception:
        t_val = None

# 3. wttr.in mode
if t_val is None and provider == "wttr" and wttr_raw and isinstance(wttr_raw.get("current_condition"), list) and wttr_raw["current_condition"]:
    try:
        wc = wttr_raw["current_condition"][0]
        t_val = float(wc.get("temp_F" if is_f else "temp_C"))
        fl_val = float(wc.get("FeelsLikeF" if is_f else "FeelsLikeC"))
        hum_val = int(float(wc.get("humidity", 0)))
        wind_val = float(wc.get("windspeedMiles" if is_f else "windspeedKmph", 0))
        wind_dir = str(wc.get("winddir16Point") or "")
        w_code = WWO_TO_WMO.get(int(wc.get("weatherCode", 119) or 119), om_code)
        _, ic_d, ic_n = WMO.get(w_code, (desc_om, icon_om, icon_om))
        raw_desc = ""
        if isinstance(wc.get("weatherDesc"), list) and wc["weatherDesc"]:
            raw_desc = str(wc["weatherDesc"][0].get("value") or "").strip()
        desc = raw_desc or WMO.get(w_code, ("Cloudy", "", ""))[0]
        icon = ic_d if is_day else ic_n
        press_val = wc.get("pressure") or press_val
        uv_val = om_cur.get("uv_index") if om_cur.get("uv_index") is not None else wc.get("uvIndex")
        source_label = "wttr.in"
    except Exception:
        t_val = None

# 4. Open-Meteo best_match fallback
if t_val is None:
    t_val = float(om_cur.get("temperature_2m", 0) or 0)
    fl_val = float(om_cur.get("apparent_temperature", t_val) or t_val)
    hum_val = int(round(float(om_cur.get("relative_humidity_2m", 0) or 0)))
    wind_val = float(om_cur.get("wind_speed_10m", 0) or 0)
    wind_dir = deg_to_cardinal(om_cur.get("wind_direction_10m"))
    desc = desc_om
    icon = icon_om
    source_label = "Open-Meteo"

# Daily forecast + Sunrise/Sunset
daily = (om_raw or {}).get("daily", {})
dates = daily.get("time", [])
codes = daily.get("weather_code", [])
tmax = daily.get("temperature_2m_max", [])
tmin = daily.get("temperature_2m_min", [])
rain_max = daily.get("precipitation_probability_max", [])
sunrises = daily.get("sunrise", [])
sunsets = daily.get("sunset", [])

forecast = []
for i in range(min(5, len(dates))):
    dt = datetime.date.fromisoformat(dates[i])
    _, f_icon, _ = WMO.get(int(codes[i]), ("Cloudy", "󰖐", "󰖐"))
    rp = f"{int(round(rain_max[i]))}%" if i < len(rain_max) and rain_max[i] is not None else ""
    forecast.append({
        "day": "Today" if i == 0 else dt.strftime("%a"),
        "icon": f_icon,
        "high": f"{round(tmax[i])}{sym}",
        "low": f"{round(tmin[i])}{sym}",
        "rain": rp,
    })

sunrise_str = sunrises[0].split("T")[1][:5] if sunrises and "T" in sunrises[0] else "--"
sunset_str = sunsets[0].split("T")[1][:5] if sunsets and "T" in sunsets[0] else "--"

# Hourly forecast (6 upcoming 2-hour slots from current hour)
hourly = (om_raw or {}).get("hourly", {})
h_times = hourly.get("time", [])
h_temps = hourly.get("temperature_2m", [])
h_codes = hourly.get("weather_code", [])
h_probs = hourly.get("precipitation_probability", [])
h_isday = hourly.get("is_day", [])

hourly_list = []
now_iso = datetime.datetime.now().strftime("%Y-%m-%dT%H:00")
start_idx = 0
for idx, t_iso in enumerate(h_times):
    if t_iso >= now_iso:
        start_idx = idx
        break

for idx in range(start_idx, min(len(h_times), start_idx + 12), 2):
    t_str = h_times[idx].split("T")[1][:5] if "T" in h_times[idx] else h_times[idx]
    h_d = int(h_isday[idx]) == 1 if idx < len(h_isday) else True
    _, hd_ic, hn_ic = WMO.get(int(h_codes[idx]) if idx < len(h_codes) else 3, ("", "󰖐", "󰖐"))
    prob = int(round(h_probs[idx])) if idx < len(h_probs) and h_probs[idx] is not None else 0
    hourly_list.append({
        "time": t_str,
        "icon": hd_ic if h_d else hn_ic,
        "temp": f"{round(h_temps[idx])}{sym}" if idx < len(h_temps) else "--",
        "rain": f"{prob}%" if prob >= 10 else "",
    })

rain_now = f"{int(round(h_probs[start_idx]))}%" if start_idx < len(h_probs) and h_probs[start_idx] is not None else "0%"

aq_cur = (aq_raw or {}).get("current", {})
aqi_text, aqi_lvl = aqi_meta(aq_cur.get("us_aqi"))
pm25 = aq_cur.get("pm2_5")
aqi_full = f"{aqi_text} ({round(pm25)}µg)" if pm25 is not None else aqi_text

uv_str = f"UV {round(float(uv_val), 1)}" if uv_val is not None else "UV --"
press_str = f"{round(float(press_val))} hPa" if press_val is not None else "-- hPa"
dew_str = f"{round(float(dew_val))}{sym}" if dew_val is not None else "--"
wind_str = f"{round(wind_val)} {wind_unit}" + (f" {wind_dir}" if wind_dir else "")

obs_age_str, obs_stale = fmt_age(obs_ts)

res = {
    "ok": True,
    "ts": now_t,
    "obs_ts": obs_ts,
    "cfg_sig": cfg_sig,
    "city": city or f"{round(lat_f, 2)}, {round(lon_f, 2)}",
    "temp": f"{round(t_val)}{sym}",
    "feels": f"{round(fl_val)}{sym}",
    "humidity": f"{hum_val}%",
    "wind": wind_str,
    "rain_prob": rain_now,
    "uv": uv_str,
    "aqi": aqi_text,
    "aqi_detail": aqi_full,
    "aqi_level": aqi_lvl,
    "sunrise": sunrise_str,
    "sunset": sunset_str,
    "pressure": press_str,
    "dew_point": dew_str,
    "icon": icon,
    "desc": desc,
    "unit": unit,
    "provider": provider,
    "source": source_label,
    "updated_str": obs_age_str,
    "stale": obs_stale,
    "hourly": hourly_list[:6],
    "forecast": forecast,
}
atomic_write(cache_file, res)
print(json.dumps(res, ensure_ascii=False))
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
    weather_rain_prob="$(jq -r '.rain_prob // "--"' <<<"$data")" \
    weather_uv="$(jq -r '.uv // "--"' <<<"$data")" \
    weather_aqi="$(jq -r '.aqi // "--"' <<<"$data")" \
    weather_aqi_level="$(jq -r '.aqi_level // "good"' <<<"$data")" \
    weather_sunrise="$(jq -r '.sunrise // "--"' <<<"$data")" \
    weather_sunset="$(jq -r '.sunset // "--"' <<<"$data")" \
    weather_pressure="$(jq -r '.pressure // "--"' <<<"$data")" \
    weather_dew_point="$(jq -r '.dew_point // "--"' <<<"$data")" \
    weather_source="$(jq -r '.source // ""' <<<"$data")" \
    weather_updated="$(jq -r '.updated_str // ""' <<<"$data")" \
    weather_provider="$(jq -r '.provider // "auto"' <<<"$data")" \
    weather_hourly_json="$(jq -c '.hourly // []' <<<"$data")" \
    weather_forecast_json="$(jq -c '.forecast // []' <<<"$data")" >/dev/null 2>&1 || true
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
      jq -cn --argjson d "$DATA" '{
        text: ($d.icon + "  " + $d.temp),
        class: (if ($d.stale // false) then "warning" else "normal" end),
        tooltip: (
          "<b>" + ($d.city // "Weather") + "</b> — " + ($d.desc // "") + " (" + ($d.temp // "--") + ")" +
          "\nFeels: " + ($d.feels // "--") + " · Hum: " + ($d.humidity // "--") + " · Rain: " + ($d.rain_prob // "--") +
          "\nWind: " + ($d.wind // "--") + " · " + ($d.uv // "--") + " · " + ($d.aqi // "--") +
          "\nSunrise " + ($d.sunrise // "--") + " · Sunset " + ($d.sunset // "--") +
          "\n<span alpha=\"70%\">" + ($d.source // "") + " · Obs " + ($d.updated_str // "") + "</span>"
        )
      }' 2>/dev/null || echo '{"text":"󰖐 --","class":"muted","tooltip":"Weather"}'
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
      eww update weather_edit=false weather_search_results_json="[]" >/dev/null 2>&1 || true
    else
      eww update weather_edit=true >/dev/null 2>&1 || true
    fi
    ;;
  --search)
    QUERY="${2:-}"
    if [[ -z "${QUERY// }" ]]; then
      echo "[]" > "$SEARCH_FILE"
      eww update weather_search_results_json="[]" >/dev/null 2>&1 || true
      exit 0
    fi
    RESULTS="$(python3 - "$QUERY" <<'PY'
import json, re, sys, urllib.parse, urllib.request
q = sys.argv[1].strip()
m = re.match(r"^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$", q)
if m:
    lat, lon = float(m.group(1)), float(m.group(2))
    print(json.dumps([{"label": f"{round(lat, 3)}, {round(lon, 3)}", "sub": "Custom coordinates", "lat": lat, "lon": lon}]))
    raise SystemExit
search_q = q.split(",")[0].strip() if "," in q else q
url = f"https://geocoding-api.open-meteo.com/v1/search?name={urllib.parse.quote(search_q)}&count=5&language=en&format=json"
req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell/6.1"})
try:
    with urllib.request.urlopen(req, timeout=5) as r:
        data = json.loads(r.read().decode("utf-8"))
except Exception:
    print("[]")
    raise SystemExit
out = []
for hit in (data.get("results") or [])[:5]:
    name = hit.get("name", q)
    admin = hit.get("admin1") or ""
    cc = hit.get("country_code") or hit.get("country") or ""
    label = f"{name}, {admin}" if admin and admin.lower() != name.lower() else name
    sub_parts = [p for p in (admin, cc) if p]
    out.append({
        "label": label,
        "sub": ", ".join(sub_parts),
        "lat": hit["latitude"],
        "lon": hit["longitude"],
    })
print(json.dumps(out, ensure_ascii=False))
PY
)"
    printf "%s" "$RESULTS" > "$SEARCH_FILE"
    eww update weather_search_results_json="$RESULTS" >/dev/null 2>&1 || true
    ;;
  --set-coords)
    LAT="${2:-}"
    LON="${3:-}"
    LABEL="${4:-}"
    [[ -n "$LAT" && -n "$LON" ]] || exit 0
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lat "$LAT" >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lon "$LON" >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.city "$(jq -Rn --arg c "$LABEL" '$c')" >/dev/null
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    eww update weather_edit=false weather_city_input="" weather_search_results_json="[]" >/dev/null 2>&1 || true
    notify_waybar
    ;;
  --set-city)
    QUERY="${2:-}"
    [[ -n "${QUERY// }" ]] || exit 0
    RES="$(python3 - "$SCRIPTS_DIR" "$QUERY" <<'PY'
import json, re, subprocess, sys, urllib.parse, urllib.request
scripts_dir, query = sys.argv[1], sys.argv[2].strip()
m = re.match(r"^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$", query)
if m:
    lat, lon = float(m.group(1)), float(m.group(2))
    label = f"{round(lat, 3)}, {round(lon, 3)}"
    subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.lat", json.dumps(lat)], stdout=subprocess.DEVNULL)
    subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.lon", json.dumps(lon)], stdout=subprocess.DEVNULL)
    subprocess.check_call([f"{scripts_dir}/shell-config.py", "--set-json", "weather.city", json.dumps(label)], stdout=subprocess.DEVNULL)
    print(label)
    raise SystemExit
search_q = query.split(",")[0].strip() if "," in query else query
url = f"https://geocoding-api.open-meteo.com/v1/search?name={urllib.parse.quote(search_q)}&count=1&language=en&format=json"
req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell/6.1"})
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
    eww update weather_edit=false weather_city_input="" weather_search_results_json="[]" >/dev/null 2>&1 || true
    notify_waybar
    ;;
  --auto-location)
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lat null >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.lon null >/dev/null
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.city '""' >/dev/null
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    eww update weather_edit=false weather_search_results_json="[]" >/dev/null 2>&1 || true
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
  --toggle-provider)
    CUR_PROV="$("$SCRIPTS_DIR/shell-config.py" --get weather.provider 2>/dev/null || echo auto)"
    case "$CUR_PROV" in
      auto) NEXT_PROV="metno" ;;
      metno) NEXT_PROV="openmeteo" ;;
      openmeteo) NEXT_PROV="wttr" ;;
      *) NEXT_PROV="auto" ;;
    esac
    "$SCRIPTS_DIR/shell-config.py" --set-json weather.provider "\"$NEXT_PROV\"" >/dev/null
    DATA="$(fetch_weather 1)"
    push_eww "$DATA"
    notify_waybar
    ;;
esac
