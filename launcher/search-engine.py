#!/usr/bin/env python3
"""Hybrid Fuzzy + Semantic Search Engine Daemon for Milkyway Shell (Quickshell & Rofi).

Combines:
- Typo-tolerant Damerau-Levenshtein & FZF subsequence fuzzy matching
- Offline Semantic Intent Parser (natural language math, units, clocks, colors, notes, web, AI)
- Semantic Concept Graph + Character 3-Gram Cosine Similarity across apps, actions & tools
- App frecency boosting + persistent JSON-lines IPC daemon for zero-latency live search
"""

from __future__ import annotations

import ast
import colorsys
from datetime import datetime, timedelta
import json
import math
import operator
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import sys
import urllib.parse
import urllib.request
from zoneinfo import ZoneInfo, available_timezones

HOME = Path.home()
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share")) / "waybar-shell"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "waybar-shell"
SHELL_CFG = CFG_DIR / "waybar-shell" / "config.json"

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = REPO_ROOT / "scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))
try:
    import math_engine as _math_engine
except Exception:
    _math_engine = None
try:
    import code_engine as _code_engine
except Exception:
    _code_engine = None
EMOJI_FILE = CFG_DIR / "rofi" / "scripts" / "emojis.tsv"
if not EMOJI_FILE.exists():
    EMOJI_FILE = REPO_ROOT / "rofi" / "scripts" / "emojis.tsv"

APPS_CACHE = CACHE_DIR / "launcher-apps-v3.json"
FRECENCY_FILE = CACHE_DIR / "rofi-frecency.json"
CALC_HIST_FILE = CACHE_DIR / "rofi-calc-history.json"
NOTES_FILE = DATA_DIR / "notes.json"
TASKS_FILE = CACHE_DIR / "tasks.json"
BOOKMARKS_FILE = DATA_DIR / "bookmarks.json"
LOCK_SCRIPT = CFG_DIR / "lock" / "lock.sh"
WAYBAR_DIR = CFG_DIR / "waybar"
EWW_SCRIPTS = CFG_DIR / "eww" / "scripts"

# Semantic cluster expansion: intent words -> desktop concept descriptors
SEMANTIC_CLUSTERS = [
    ({"browser", "web", "internet", "surf", "google", "chrome", "webpage", "site", "tabs", "link", "search", "online", "visit", "url"},
     "browser web internet chrome brave firefox chromium surf website"),
    ({"code", "coding", "program", "programming", "ide", "editor", "script", "develop", "developer", "debug", "python", "git", "software", "dev"},
     "code editor ide programming development git script"),
    ({"terminal", "console", "shell", "cli", "command", "bash", "zsh", "prompt", "tty", "fastfetch"},
     "terminal console shell cli command bash zsh"),
    ({"file", "files", "folder", "folders", "directory", "explorer", "finder", "downloads", "documents", "browse", "storage"},
     "files folder explorer manager directory finder"),
    ({"music", "song", "songs", "listen", "audio", "track", "playlist", "spotify", "album", "podcast", "sound", "volume", "speaker"},
     "music audio song player media spotify vlc mpv mixer volume"),
    ({"video", "movie", "movies", "watch", "film", "stream", "youtube", "record", "recording", "screen", "obs"},
     "video movie stream watch vlc mpv obs capture record"),
    ({"image", "photo", "photos", "picture", "draw", "paint", "design", "edit", "svg", "screenshot", "snip", "capture"},
     "image photo picture draw design paint screenshot capture"),
    ({"chat", "message", "messages", "social", "talk", "call", "meet", "discord", "telegram", "slack", "community"},
     "chat message social discord telegram slack communication"),
    ({"email", "mail", "inbox", "letter", "gmail"},
     "email mail inbox client"),
    ({"pdf", "ebook", "book", "read", "document", "reader", "paper"},
     "pdf ebook reader document office"),
    ({"office", "write", "spreadsheet", "presentation", "slides", "excel", "word", "docs"},
     "office document writer spreadsheet libreoffice"),
    ({"cpu", "ram", "memory", "temperature", "overheating", "disk", "storage", "battery", "charging", "usage", "stats", "telemetry", "monitor", "btop", "htop", "performance", "hardware"},
     "system monitor telemetry cpu ram memory temperature disk storage battery stats btop free space"),
    ({"kill", "terminate", "close", "freeze", "frozen", "stuck", "hang", "hung", "force", "quit", "pid", "process"},
     "process killer kill terminate pid force quit"),
    ({"wifi", "wireless", "hotspot", "ssid", "network", "lan", "wlan", "reconnect"},
     "wifi wireless network internet connection"),
    ({"bluetooth", "pair", "earbuds", "headphones", "airpods", "bt"},
     "bluetooth wireless audio pair headphones device"),
    ({"clipboard", "copied", "paste", "history", "clip", "yank", "previous"},
     "clipboard copy paste history"),
    ({"emoji", "smiley", "emoticon", "face", "reaction", "icon", "heart", "fire"},
     "emoji emoticon smiley reaction face"),
    ({"note", "notes", "todo", "remember", "reminder", "memo", "jot", "task"},
     "quick notes memo reminder todo write"),
    ({"theme", "dark", "light", "appearance", "colors", "palette", "wallpaper", "glass", "style", "look", "customize"},
     "theme palette wallpaper glass dark appearance style"),
    ({"lock", "sleep", "suspend", "hibernate", "shutdown", "poweroff", "reboot", "restart", "logout", "exit", "off", "power"},
     "power lock suspend sleep hibernate reboot restart shutdown logout"),
    ({"ai", "chatgpt", "claude", "gemini", "ollama", "llm", "explain", "summarize", "ask", "assistant"},
     "ai assistant ask explain question llm ollama chatgpt"),
    ({"time", "clock", "timezone", "zone", "world", "city", "hour"},
     "world clock time timezone city"),
    ({"dict", "dictionary", "meaning", "definition", "define", "synonym", "word"},
     "dictionary meaning definition word synonym"),
    ({"calc", "calculate", "math", "arithmetic", "equation", "percentage", "sum", "multiply", "divide", "integral", "derivative", "limit", "matrix", "determinant", "eigenvalue", "geometry", "triangle", "circle", "algebra", "solve"},
     "calculator math evaluate percentage arithmetic integral derivative calculus matrix determinant eigenvalues linear algebra geometry"),
    ({"convert", "unit", "units", "miles", "kilometers", "km", "celsius", "fahrenheit", "pounds", "kg", "bytes", "gb", "mib"},
     "unit converter convert length mass temperature data speed"),
    ({"window", "windows", "focus", "switch", "workspace", "fullscreen"},
     "window switcher workspace focus"),
    ({"man", "manual", "manpage", "documentation", "flags"},
     "manpage manual documentation command"),
    ({"bookmark", "bookmarks", "favorite", "saved"},
     "bookmarks saved links favorite"),
    ({"timer", "countdown", "alarm", "pomodoro", "minutes"},
     "timer countdown clock alarm pomodoro"),
]

CITY_TIMEZONES = {
    "tokyo": "Asia/Tokyo", "japan": "Asia/Tokyo", "jst": "Asia/Tokyo",
    "seoul": "Asia/Seoul", "korea": "Asia/Seoul",
    "beijing": "Asia/Shanghai", "shanghai": "Asia/Shanghai", "china": "Asia/Shanghai",
    "hong kong": "Asia/Hong_Kong", "hongkong": "Asia/Hong_Kong",
    "taipei": "Asia/Taipei", "singapore": "Asia/Singapore", "sgt": "Asia/Singapore",
    "bangkok": "Asia/Bangkok", "jakarta": "Asia/Jakarta",
    "mumbai": "Asia/Kolkata", "delhi": "Asia/Kolkata", "india": "Asia/Kolkata",
    "hyderabad": "Asia/Kolkata", "bangalore": "Asia/Kolkata", "bengaluru": "Asia/Kolkata",
    "chennai": "Asia/Kolkata", "kolkata": "Asia/Kolkata", "ist": "Asia/Kolkata",
    "dubai": "Asia/Dubai", "uae": "Asia/Dubai", "riyadh": "Asia/Riyadh",
    "istanbul": "Europe/Istanbul", "moscow": "Europe/Moscow",
    "london": "Europe/London", "uk": "Europe/London", "gmt": "UTC", "utc": "UTC",
    "paris": "Europe/Paris", "france": "Europe/Paris",
    "berlin": "Europe/Berlin", "germany": "Europe/Berlin", "cet": "Europe/Berlin",
    "amsterdam": "Europe/Amsterdam", "zurich": "Europe/Zurich",
    "madrid": "Europe/Madrid", "rome": "Europe/Rome",
    "cairo": "Africa/Cairo", "johannesburg": "Africa/Johannesburg",
    "new york": "America/New_York", "nyc": "America/New_York",
    "est": "America/New_York", "edt": "America/New_York", "boston": "America/New_York",
    "toronto": "America/Toronto", "chicago": "America/Chicago",
    "cst": "America/Chicago", "austin": "America/Chicago",
    "denver": "America/Denver", "mst": "America/Denver",
    "los angeles": "America/Los_Angeles", "la": "America/Los_Angeles",
    "san francisco": "America/Los_Angeles", "sf": "America/Los_Angeles",
    "seattle": "America/Los_Angeles", "pst": "America/Los_Angeles", "pdt": "America/Los_Angeles",
    "vancouver": "America/Vancouver", "mexico city": "America/Mexico_City",
    "sao paulo": "America/Sao_Paulo", "buenos aires": "America/Argentina/Buenos_Aires",
    "sydney": "Australia/Sydney", "melbourne": "Australia/Melbourne",
    "auckland": "Pacific/Auckland", "honolulu": "Pacific/Honolulu",
}

DEFAULT_CITIES = [
    ("Local", ""), ("UTC", "UTC"), ("New York", "America/New_York"),
    ("San Francisco", "America/Los_Angeles"), ("London", "Europe/London"),
    ("Berlin", "Europe/Berlin"), ("Dubai", "Asia/Dubai"),
    ("Mumbai / IST", "Asia/Kolkata"), ("Singapore", "Asia/Singapore"),
    ("Tokyo", "Asia/Tokyo"), ("Sydney", "Australia/Sydney"),
]

DEFAULT_BOOKMARKS = [
    {"title": "Arch Wiki", "url": "https://wiki.archlinux.org/"},
    {"title": "Hyprland Wiki", "url": "https://wiki.hypr.land/"},
    {"title": "GitHub", "url": "https://github.com/"},
    {"title": "AUR Packages", "url": "https://aur.archlinux.org/packages"},
]

UNIT_FACTORS = {
    "mm": ("len", 0.001, "mm"), "cm": ("len", 0.01, "cm"), "m": ("len", 1.0, "m"),
    "meter": ("len", 1.0, "m"), "meters": ("len", 1.0, "m"),
    "km": ("len", 1000.0, "km"), "kilometer": ("len", 1000.0, "km"), "kilometers": ("len", 1000.0, "km"),
    "in": ("len", 0.0254, "in"), "inch": ("len", 0.0254, "in"), "inches": ("len", 0.0254, "in"),
    "ft": ("len", 0.3048, "ft"), "foot": ("len", 0.3048, "ft"), "feet": ("len", 0.3048, "ft"),
    "yd": ("len", 0.9144, "yd"), "yard": ("len", 0.9144, "yd"), "yards": ("len", 0.9144, "yd"),
    "mi": ("len", 1609.344, "mi"), "mile": ("len", 1609.344, "mi"), "miles": ("len", 1609.344, "mi"),
    "mg": ("mass", 1e-6, "mg"), "g": ("mass", 0.001, "g"), "gram": ("mass", 0.001, "g"), "grams": ("mass", 0.001, "g"),
    "kg": ("mass", 1.0, "kg"), "kilogram": ("mass", 1.0, "kg"), "kilograms": ("mass", 1.0, "kg"),
    "oz": ("mass", 0.028349523125, "oz"), "ounce": ("mass", 0.028349523125, "oz"), "ounces": ("mass", 0.028349523125, "oz"),
    "lb": ("mass", 0.45359237, "lbs"), "lbs": ("mass", 0.45359237, "lbs"), "pound": ("mass", 0.45359237, "lbs"), "pounds": ("mass", 0.45359237, "lbs"),
    "ton": ("mass", 1000.0, "t"), "tonne": ("mass", 1000.0, "t"),
    "mps": ("spd", 1.0, "m/s"), "m/s": ("spd", 1.0, "m/s"),
    "kph": ("spd", 1 / 3.6, "km/h"), "km/h": ("spd", 1 / 3.6, "km/h"), "kmh": ("spd", 1 / 3.6, "km/h"),
    "mph": ("spd", 0.44704, "mph"), "knot": ("spd", 0.514444, "knots"), "knots": ("spd", 0.514444, "knots"),
    "b": ("data", 1.0, "B"), "byte": ("data", 1.0, "B"), "bytes": ("data", 1.0, "B"),
    "kb": ("data", 1e3, "KB"), "mb": ("data", 1e6, "MB"), "gb": ("data", 1e9, "GB"), "tb": ("data", 1e12, "TB"),
    "gigabyte": ("data", 1e9, "GB"), "gigabytes": ("data", 1e9, "GB"), "megabyte": ("data", 1e6, "MB"), "megabytes": ("data", 1e6, "MB"),
    "kib": ("data", 1024.0, "KiB"), "mib": ("data", 1024.0 ** 2, "MiB"), "gib": ("data", 1024.0 ** 3, "GiB"), "tib": ("data", 1024.0 ** 4, "TiB"),
    "kbps": ("rate", 1e3, "Kbps"), "mbps": ("rate", 1e6, "Mbps"), "gbps": ("rate", 1e9, "Gbps"),
    "mb/s": ("rate", 8e6, "MB/s"), "gb/s": ("rate", 8e9, "GB/s"),
    "ms": ("time", 0.001, "ms"), "s": ("time", 1.0, "s"), "sec": ("time", 1.0, "s"), "seconds": ("time", 1.0, "s"),
    "min": ("time", 60.0, "min"), "mins": ("time", 60.0, "min"), "minute": ("time", 60.0, "min"), "minutes": ("time", 60.0, "min"),
    "h": ("time", 3600.0, "hr"), "hr": ("time", 3600.0, "hr"), "hrs": ("time", 3600.0, "hr"), "hour": ("time", 3600.0, "hr"), "hours": ("time", 3600.0, "hr"),
    "d": ("time", 86400.0, "days"), "day": ("time", 86400.0, "days"), "days": ("time", 86400.0, "days"),
    "wk": ("time", 604800.0, "weeks"), "week": ("time", 604800.0, "weeks"), "weeks": ("time", 604800.0, "weeks"),
    "ml": ("vol", 0.001, "mL"), "l": ("vol", 1.0, "L"), "liter": ("vol", 1.0, "L"), "liters": ("vol", 1.0, "L"),
    "gal": ("vol", 3.785411784, "gal"), "gallon": ("vol", 3.785411784, "gal"), "gallons": ("vol", 3.785411784, "gal"),
    "sqft": ("area", 0.09290304, "sq ft"), "sqm": ("area", 1.0, "m²"),
    "acre": ("area", 4046.8564224, "acres"), "acres": ("area", 4046.8564224, "acres"),
    "ha": ("area", 10000.0, "ha"), "hectare": ("area", 10000.0, "ha"),
    "deg": ("ang", math.pi / 180.0, "deg"), "rad": ("ang", 1.0, "rad"),
    "j": ("eng", 1.0, "J"), "kj": ("eng", 1000.0, "kJ"), "cal": ("eng", 4.184, "cal"), "kcal": ("eng", 4184.0, "kcal"), "kwh": ("eng", 3.6e6, "kWh"),
}
TEMP_NAMES = {"c": "c", "degc": "c", "celsius": "c", "f": "f", "degf": "f", "fahrenheit": "f", "k": "k", "kelvin": "k"}

SAFE_OPS = {
    ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
    ast.Div: operator.truediv, ast.FloorDiv: operator.floordiv, ast.Mod: operator.mod,
    ast.Pow: operator.pow, ast.USub: operator.neg, ast.UAdd: operator.pos,
}
SAFE_FUNCS = {
    "sqrt": math.sqrt, "sin": math.sin, "cos": math.cos, "tan": math.tan,
    "asin": math.asin, "acos": math.acos, "atan": math.atan,
    "log": math.log10, "ln": math.log, "log2": math.log2, "exp": math.exp,
    "abs": abs, "round": round, "floor": math.floor, "ceil": math.ceil,
    "fact": math.factorial, "factorial": math.factorial,
    "deg": math.degrees, "rad": math.radians,
}
SAFE_CONSTS = {"pi": math.pi, "e": math.e, "tau": math.tau}


def load_json_obj(path: Path, default):
    try:
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        pass
    return default


def save_json_obj(path: Path, data) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    except OSError:
        pass


def load_shell_config() -> dict:
    d = load_json_obj(SHELL_CFG, {})
    return d if isinstance(d, dict) else {}


def notify(title: str, body: str) -> None:
    if shutil.which("notify-send"):
        subprocess.Popen(["notify-send", "-u", "normal", title, body], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def copy_text(text: str) -> None:
    if shutil.which("wl-copy"):
        subprocess.run(["wl-copy"], input=text.encode("utf-8"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("xclip"):
        subprocess.run(["xclip", "-selection", "clipboard"], input=text.encode("utf-8"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def spawn_detached(cmd: list[str]) -> None:
    subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def open_url(url: str) -> None:
    u = url.strip()
    if not u:
        return
    if not re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*://", u):
        u = "https://" + u.lstrip("/")
    if not re.match(r"^https?://[^\s<>\"']+$", u, flags=re.I):
        return
    spawn_detached(["xdg-open", u])


def detect_terminal() -> str:
    term = os.environ.get("TERMINAL", "").strip()
    if term and shutil.which(term):
        return term
    for cand in ("kitty", "ghostty", "foot", "alacritty", "wezterm", "konsole", "gnome-terminal"):
        if shutil.which(cand):
            return cand
    return "xterm"


def run_in_terminal(cmd: str) -> None:
    term = detect_terminal()
    shell_cmd = f'{cmd}; rc=$?; printf "\\n\\033[90m[Exited with status $rc — press Enter to close]\\033[0m "; read -r _'
    if term == "wezterm":
        spawn_detached([term, "start", "--", "sh", "-lc", shell_cmd])
    else:
        spawn_detached([term, "-e", "sh", "-lc", shell_cmd])


# -----------------------------
# Hybrid Fuzzy + Semantic Scoring
# -----------------------------

def damerau_levenshtein(a: str, b: str, max_dist: int = 2) -> int:
    if abs(len(a) - len(b)) > max_dist:
        return max_dist + 1
    la, lb = len(a), len(b)
    dp = list(range(lb + 1))
    prev_row = None
    for i in range(1, la + 1):
        curr = [i] + [0] * lb
        min_in_row = i
        for j in range(1, lb + 1):
            cost = 0 if a[i - 1] == b[j - 1] else 1
            curr[j] = min(dp[j] + 1, curr[j - 1] + 1, dp[j - 1] + cost)
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1] and prev_row is not None:
                curr[j] = min(curr[j], prev_row[j - 2] + 1)
            if curr[j] < min_in_row:
                min_in_row = curr[j]
        if min_in_row > max_dist + 1:
            return max_dist + 1
        prev_row, dp = dp, curr
    return dp[lb]


def trigrams(s: str) -> set[str]:
    pad = f"  {s.lower()}  "
    return {pad[i:i + 3] for i in range(len(pad) - 2)}


def trigram_sim(a: str, b: str) -> float:
    ta, tb = trigrams(a), trigrams(b)
    if not ta or not tb:
        return 0.0
    return len(ta & tb) / math.sqrt(len(ta) * len(tb))


def expand_semantic_tokens(query: str) -> set[str]:
    q_tokens = set(re.findall(r"[a-z0-9]+", query.lower()))
    expanded = set()
    for trigger_words, concepts in SEMANTIC_CLUSTERS:
        if q_tokens & trigger_words:
            expanded.update(concepts.split())
    return expanded


def fuzzy_score(query: str, target: str) -> int:
    q = query.strip().lower()
    if not q:
        return 1
    t = target.lower()
    if q == t:
        return 1000
    if t.startswith(q):
        return 850 - min(len(t) - len(q), 60)
    idx = t.find(q)
    if idx != -1:
        return 680 - min(idx * 2, 120)

    # Multi-word token AND/fuzzy check + typo tolerance
    q_words = [w for w in re.findall(r"[a-z0-9.+_-]+", q) if w]
    t_words = [w for w in re.findall(r"[a-z0-9.+_-]+", t) if w]
    if q_words and t_words:
        word_score = 0
        hits = 0
        for qw in q_words:
            best_w = 0
            for tw in t_words:
                if tw == qw:
                    best_w = max(best_w, 300)
                elif tw.startswith(qw):
                    best_w = max(best_w, 240)
                elif qw in tw:
                    best_w = max(best_w, 180)
                elif len(qw) >= 4:
                    d = damerau_levenshtein(qw, tw, 2 if len(qw) >= 6 else 1)
                    if d == 1:
                        best_w = max(best_w, 150)
                    elif d == 2 and len(qw) >= 6:
                        best_w = max(best_w, 110)
            if best_w > 0:
                hits += 1
                word_score += best_w
        if hits == len(q_words):
            return min(760, 260 + word_score // len(q_words))

    # FZF contiguous/boundary subsequence
    qi, sc, last = 0, 0, -1
    for ti, ch in enumerate(t):
        if ch == q[qi]:
            sc += 14 if ti == last + 1 else 4
            if ti == 0 or t[ti - 1] in " /_-.:":
                sc += 8
            last = ti
            qi += 1
            if qi == len(q):
                return max(sc, 80)
    return 0


def hybrid_score(query: str, title: str, doc_text: str, sem_tokens: set[str], boost: int = 0) -> tuple[int, str]:
    """Returns (score, match_type: 'fuzzy'|'semantic'|'exact')."""
    if not query.strip():
        return (1 + boost, "exact")
    f_title = fuzzy_score(query, title)
    f_doc = fuzzy_score(query, doc_text)
    f_best = max(f_title, int(f_doc * 0.85))

    doc_words = set(re.findall(r"[a-z0-9]+", f"{title} {doc_text}".lower()))
    overlap = len(sem_tokens & doc_words)
    tri = trigram_sim(query, f"{title} {doc_text[:120]}")
    sem_score = min(overlap, 4) * 90 + int(tri * 180)

    if f_best >= 120:
        return (f_best + (overlap * 25) + boost, "fuzzy")
    if sem_score >= 120:
        return (sem_score + boost, "semantic")
    return (0, "")


# -----------------------------
# Apps, Emojis & Data Loaders
# -----------------------------

def load_plugin_items() -> list[dict]:
    """Load drop-in user plugin tools from ~/.config/waybar-shell/plugins/*.json."""
    pdir = CFG_DIR / "waybar-shell" / "plugins"
    if not pdir.is_dir():
        return []
    out = []
    for pf in sorted(pdir.glob("*.json")):
        try:
            data = json.loads(pf.read_text(encoding="utf-8"))
            rows = data if isinstance(data, list) else data.get("items", [])
            for idx, r in enumerate(rows):
                if not isinstance(r, dict):
                    continue
                title = str(r.get("title") or "").strip()
                cmd = str(r.get("command") or "").strip()
                if not (title and cmd):
                    continue
                out.append({
                    "id": str(r.get("id") or f"plug:{pf.stem}:{idx}"),
                    "title": title,
                    "subtitle": str(r.get("subtitle") or f"Plugin ({pf.name})"),
                    "doc": f"{title} {r.get('keywords', '')} {r.get('subtitle', '')} plugin",
                    "action": "run_shell",
                    "payload": cmd,
                    "glyph": str(r.get("icon") or "󰐱"),
                })
        except Exception:
            continue
    return out


_APPS_MEM: list[dict] | None = None
_EMOJIS_MEM: list[tuple[str, str]] | None = None


def load_desktop_apps() -> list[dict]:
    app_dirs = [
        HOME / ".local/share/applications",
        HOME / ".local/share/flatpak/exports/share/applications",
        Path("/usr/local/share/applications"),
        Path("/usr/share/applications"),
        Path("/var/lib/flatpak/exports/share/applications"),
    ]
    dir_mtimes = {}
    for d in app_dirs:
        if d.exists():
            try:
                dir_mtimes[str(d)] = d.stat().st_mtime
            except OSError:
                pass

    cached = load_json_obj(APPS_CACHE, {})
    if isinstance(cached, dict) and cached.get("schema") == 3 and cached.get("mtimes") == dir_mtimes and isinstance(cached.get("apps"), list):
        apps = cached["apps"]
    else:
        apps_by_id: dict[str, dict] = {}
        for d in reversed(app_dirs):
            if not d.exists():
                continue
            for p in sorted(d.glob("*.desktop")):
                try:
                    raw = p.read_text(encoding="utf-8", errors="replace")
                except OSError:
                    continue
                in_entry = False
                fields: dict[str, str] = {}
                for line in raw.splitlines():
                    s = line.strip()
                    if not s or s.startswith("#"):
                        continue
                    if s.startswith("["):
                        in_entry = (s == "[Desktop Entry]")
                        continue
                    if not in_entry or "=" not in s:
                        continue
                    k, v = s.split("=", 1)
                    fields.setdefault(k.strip(), v.strip())

                if fields.get("Type") != "Application":
                    continue
                if fields.get("NoDisplay", "").lower() == "true" or fields.get("Hidden", "").lower() == "true":
                    apps_by_id.pop(p.name, None)
                    continue
                name = fields.get("Name", "").strip()
                exec_cmd = fields.get("Exec", "").strip()
                if not name or not exec_cmd:
                    continue

                generic = fields.get("GenericName", "")
                cats = fields.get("Categories", "").replace(";", " ")
                kws = fields.get("Keywords", "").replace(";", " ")
                comment = fields.get("Comment", "")
                icon = fields.get("Icon", "application-x-executable")
                terminal = fields.get("Terminal", "").lower() == "true"
                full_doc = f"{p.stem} {name} {generic} {exec_cmd} {cats} {kws} {comment}"

                apps_by_id[p.name] = {
                    "id": p.name,
                    "path": str(p),
                    "name": name,
                    "generic": generic or cats.split()[0] if (generic or cats.split()) else "Application",
                    "comment": comment,
                    "exec": exec_cmd,
                    "icon": icon,
                    "terminal": terminal,
                    "doc": full_doc,
                }
        apps = list(apps_by_id.values())
        save_json_obj(APPS_CACHE, {"schema": 3, "mtimes": dir_mtimes, "apps": apps})

    freq = load_json_obj(FRECENCY_FILE, {})
    if not isinstance(freq, dict):
        freq = {}
    for a in apps:
        a["uses"] = int(freq.get(a["id"], 0))
    apps.sort(key=lambda a: (-a["uses"], a["name"].lower()))
    return apps


def load_emojis() -> list[tuple[str, str]]:
    global _EMOJIS_MEM
    if _EMOJIS_MEM is not None:
        return _EMOJIS_MEM
    out = []
    if EMOJI_FILE.exists():
        for line in EMOJI_FILE.read_text(encoding="utf-8").splitlines():
            if "\t" in line:
                ch, kw = line.split("\t", 1)
                out.append((ch, kw))
    _EMOJIS_MEM = out
    return out


def launch_desktop_app(desktop_id: str) -> None:
    apps = {a["id"]: a for a in load_desktop_apps()}
    app = apps.get(desktop_id)
    if not app:
        return
    freq = load_json_obj(FRECENCY_FILE, {})
    if not isinstance(freq, dict):
        freq = {}
    freq[desktop_id] = int(freq.get(desktop_id, 0)) + 1
    save_json_obj(FRECENCY_FILE, freq)

    if Path("/usr/bin/gio").exists():
        spawn_detached(["/usr/bin/gio", "launch", app["path"]])
        return
    if Path("/usr/bin/gtk-launch").exists():
        spawn_detached(["/usr/bin/gtk-launch", desktop_id])
        return
    cmd_str = re.sub(r"%[fFuUdDnNickvm]", "", app["exec"]).strip()
    try:
        parts = shlex.split(cmd_str)
    except ValueError:
        parts = ["sh", "-lc", cmd_str]
    spawn_detached(([detect_terminal(), "-e"] + parts) if app.get("terminal") else parts)


# -----------------------------
# Math, Unit, Color, Clock, Dictionary, AI
# -----------------------------

def safe_eval_node(node: ast.AST):
    if isinstance(node, ast.Expression):
        return safe_eval_node(node.body)
    if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
        return node.value
    if isinstance(node, ast.Name) and node.id in SAFE_CONSTS:
        return SAFE_CONSTS[node.id]
    if isinstance(node, ast.BinOp) and type(node.op) in SAFE_OPS:
        return SAFE_OPS[type(node.op)](safe_eval_node(node.left), safe_eval_node(node.right))
    if isinstance(node, ast.UnaryOp) and type(node.op) in SAFE_OPS:
        return SAFE_OPS[type(node.op)](safe_eval_node(node.operand))
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in SAFE_FUNCS:
        return SAFE_FUNCS[node.func.id](*(safe_eval_node(a) for a in node.args))
    raise ValueError("Unsupported expression")


def eval_math_rich(expr: str) -> dict | None:
    s = expr.strip()
    if not s:
        return None
    if _math_engine is not None:
        res = _math_engine.evaluate_math_query(s)
        if res is not None:
            return res

    # Fallback basic AST evaluator + qalc for explicit = / calc prefixes
    s_nl = re.sub(r"^(?:what\s+is|calculate|calc|eval)\s+", "", s, flags=re.I)
    norm = s_nl.replace("^", "**").replace("×", "*").replace("÷", "/").replace(",", "")
    if any(ch in norm for ch in "+-*/%()") or re.match(r"^(sqrt|sin|cos|tan|log|ln|exp|abs|fact)\(", norm):
        try:
            val = safe_eval_node(ast.parse(norm, mode="eval"))
            ans = (str(int(val)) if val.is_integer() else f"{val:.10g}") if isinstance(val, float) else str(val)
            return {"answer": ans, "subtitle": f"{s} = {ans}", "badge": "Math", "preview": f"Expression: {s}\nResult: {ans}"}
        except Exception:
            pass
    if shutil.which("qalc") and (expr.startswith("=") or expr.lower().startswith("calc ")):
        try:
            res_q = subprocess.check_output(["qalc", "-t", s_nl], text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
            if res_q and "error" not in res_q.lower():
                ans = res_q.splitlines()[-1].strip()
                return {"answer": ans, "subtitle": f"{s_nl} = {ans}", "badge": "Qalc", "preview": f"Expression: {s_nl}\nResult: {ans}"}
        except Exception:
            pass
    return None


def eval_math(expr: str) -> str | None:
    r = eval_math_rich(expr)
    if r and not str(r.get("answer", "")).startswith("Math error:"):
        return str(r["answer"])
    return None


def convert_units(query: str) -> str | None:
    q = re.sub(r"^(?:unit|convert|how\s+many\s+)", "", query.strip(), flags=re.I)
    # Also parse "how many miles is 10 km" -> "10 km to miles"
    m_rev = re.match(r"^([a-zA-Z/°²]+)\s+(?:is|in)\s+([+-]?\d+(?:\.\d+)?)\s*([a-zA-Z/°²]+)$", q, re.I)
    if m_rev:
        q = f"{m_rev.group(2)} {m_rev.group(3)} to {m_rev.group(1)}"
    m = re.match(r"^\s*([+-]?\d+(?:\.\d+)?)\s*([a-zA-Z/°²]+)\s+(?:to|in|->|as)\s+([a-zA-Z/°²]+)\s*$", q, re.I)
    if m:
        val = float(m.group(1))
        src = m.group(2).lower().lstrip("°")
        dst = m.group(3).lower().lstrip("°")
        if src in TEMP_NAMES and dst in TEMP_NAMES:
            s, d = TEMP_NAMES[src], TEMP_NAMES[dst]
            c_val = val if s == "c" else ((val - 32.0) * 5.0 / 9.0 if s == "f" else val - 273.15)
            out = c_val if d == "c" else (c_val * 9.0 / 5.0 + 32.0 if d == "f" else c_val + 273.15)
            return f"{out:.6g} " + {"c": "°C", "f": "°F", "k": "K"}[d]
        if src in UNIT_FACTORS and dst in UNIT_FACTORS and UNIT_FACTORS[src][0] == UNIT_FACTORS[dst][0]:
            out = (val * UNIT_FACTORS[src][1]) / UNIT_FACTORS[dst][1]
            return f"{out:.8g} {UNIT_FACTORS[dst][2]}"
    return None


def parse_color(query: str) -> dict | None:
    q = re.sub(r"^color\s+", "", query.strip(), flags=re.I)
    m_hex = re.match(r"^#([0-9a-fA-F]{6})$", q)
    if not m_hex and query.lower().startswith("color "):
        m_hex = re.match(r"^#?([0-9a-fA-F]{6})$", q)
    m_rgb = re.match(r"^(?:rgb\s*\()?\s*(\d{1,3})[,\s]+(\d{1,3})[,\s]+(\d{1,3})\s*\)?$", q, re.I)
    rgb = None
    if m_hex:
        hx = m_hex.group(1)
        rgb = (int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16))
    elif m_rgb and (query.lower().startswith(("color ", "rgb")) or "," in q):
        rgb = tuple(max(0, min(255, int(m_rgb.group(i)))) for i in (1, 2, 3))
    if not rgb:
        return None
    r, g, b = rgb
    hex_u = f"#{r:02x}{g:02x}{b:02x}".upper()
    rgb_s = f"rgb({r}, {g}, {b})"
    h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
    hsl_s = f"hsl({int(round(h * 360))}, {int(round(s * 100))}%, {int(round(l * 100))}%)"
    return {"hex": hex_u, "rgb": rgb_s, "hsl": hsl_s}


def lookup_clock(city_q: str) -> list[dict]:
    local_now = datetime.now().astimezone()
    q = city_q.strip().lower()
    targets = []
    if not q:
        targets = list(DEFAULT_CITIES)
    else:
        seen = set()
        if q in CITY_TIMEZONES:
            seen.add(CITY_TIMEZONES[q])
            targets.append((city_q.strip().title(), CITY_TIMEZONES[q]))
        for c, tz in CITY_TIMEZONES.items():
            if tz not in seen and (q in c or fuzzy_score(q, c) >= 240):
                seen.add(tz)
                targets.append((c.title(), tz))
        for tz in sorted(available_timezones()):
            if tz not in seen and fuzzy_score(q, tz.replace("_", " ")) >= 260:
                seen.add(tz)
                targets.append((tz.split("/")[-1].replace("_", " "), tz))
            if len(targets) >= 12:
                break

    out = []
    for label, tz in targets[:12]:
        tz_obj = ZoneInfo(tz) if tz else local_now.tzinfo
        now = local_now.astimezone(tz_obj)
        off = now.utcoffset()
        diff_sec = (off - local_now.utcoffset()).total_seconds() if (off and local_now.utcoffset()) else 0
        off_h = (off.total_seconds() / 3600) if off else 0
        utc_s = f"UTC{off_h:+.1f}".replace(".0", "")
        diff_h = diff_sec / 3600
        diff_s = "local" if abs(diff_h) < 0.01 else f"{diff_h:+.1f}h".replace(".0", "")
        t_str = now.strftime("%I:%M %p · %H:%M")
        d_str = now.strftime("%a %b %d")
        out.append({
            "id": f"clock:{label}",
            "title": f"{label} — {t_str}",
            "subtitle": f"{d_str} · {utc_s} ({diff_s})",
            "badge": "Clock",
            "matchType": "instant",
            "glyph": "󰥔",
            "preview": f"{label}\nTime: {t_str}\nDate: {d_str}\nZone: {tz or 'System Local'} ({utc_s})\nDelta: {diff_s}",
            "action": "copy",
            "payload": f"{label}: {now.strftime('%Y-%m-%d %H:%M %Z')}",
        })
    return out


# -----------------------------
# Telemetry, Tools & Special Views
# -----------------------------

def make_item(
    id: str, title: str, subtitle: str, badge: str, action: str, payload: str = "",
    icon: str = "", glyph: str = "", colorHex: str = "", preview: str = "", matchType: str = "tool",
    extra: dict | None = None,
) -> dict:
    item = {
        "id": id,
        "title": title,
        "subtitle": subtitle,
        "badge": badge,
        "matchType": matchType,
        "icon": icon,
        "glyph": glyph,
        "colorHex": colorHex,
        "preview": preview or f"{title}\n{subtitle}",
        "action": action,
        "payload": payload,
    }
    if extra:
        item.update(extra)
    return item


def code_items(q: str = "") -> list[dict]:
    if _code_engine is None:
        return [make_item("code:none", "Code Engine unavailable", "scripts/code_engine.py missing", "Code", "none", glyph="󰅩")]
    query = q.strip() or "code"
    res = _code_engine.lookup_code(query, limit=12)
    if not res and not q.strip():
        res = _code_engine.lookup_code("code for", limit=12)
    if not res:
        return [make_item("code:ai", f"Generate Code via AI: {q}", "Ask Gemini / Claude / OpenAI / Ollama for C, C++, Python, Java", "AI Code", "ai_ask", f"Write C, C++, Python, and Java code with sample input and output for: {q}", glyph="󰚩")]
    items = []
    for algo in res["matches"]:
        pref = algo.get("preferred_lang", "python")
        codes = algo.get("code") or {}
        items.append(make_item(
            f"code:{algo['id']}",
            algo["title"],
            f"{algo['category']} · {algo['time_complexity']} · In: {algo['sample_input'].strip().splitlines()[0] if algo['sample_input'] else ''}",
            "Code",
            "copy",
            codes.get(pref, ""),
            glyph="󰅩",
            matchType="instant",
            preview=_code_engine.format_preview(algo, pref),
            extra={
                "codeLangs": codes,
                "activeLang": pref,
                "sampleInput": algo.get("sample_input", ""),
                "sampleOutput": algo.get("sample_output", ""),
                "complexity": f"Time: {algo.get('time_complexity', '?')} · Space: {algo.get('space_complexity', '?')}",
                "edgeCases": algo.get("edge_cases", ""),
                "verified": bool(algo.get("verified", False)),
            },
        ))
    return items


def sys_items() -> list[dict]:
    items = []
    try:
        l1, l5, l15 = os.getloadavg()
        items.append(make_item("sys:cpu", f"CPU Load: {l1:.2f} / {l5:.2f} / {l15:.2f}", f"{os.cpu_count() or 1} logical threads", "Sys", "copy", f"CPU Load: {l1:.2f} / {l5:.2f} / {l15:.2f}", glyph="󰍛"))
    except OSError:
        pass
    for tz in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
        try:
            tp = (tz / "type").read_text().strip()
            tv = int((tz / "temp").read_text().strip()) / 1000.0
            if any(k in tp.lower() for k in ("x86_pkg", "k10temp", "cpu", "tctl", "acpitz")):
                items.append(make_item("sys:temp", f"CPU Temp: {tv:.1f} °C", f"Sensor: {tp}", "Sys", "copy", f"{tv:.1f} °C", glyph="󰔏"))
                break
        except Exception:
            pass
    try:
        mem = {k: int(v.strip().split()[0]) for k, v in (ln.split(":", 1) for ln in Path("/proc/meminfo").read_text().splitlines() if ":" in ln)}
        tot, avail = mem.get("MemTotal", 1) / 1048576, mem.get("MemAvailable", 0) / 1048576
        used = tot - avail
        items.append(make_item("sys:ram", f"Memory: {used:.2f} / {tot:.2f} GiB ({int(used / tot * 100)}%)", f"Available: {avail:.2f} GiB", "Sys", "copy", f"{used:.2f}/{tot:.2f} GiB", glyph="󰘚"))
    except Exception:
        pass
    try:
        du = shutil.disk_usage("/")
        items.append(make_item("sys:disk", f"Disk (/): {du.used / 1073741824:.1f} / {du.total / 1073741824:.1f} GiB ({int(du.used / du.total * 100)}%)", f"Free: {du.free / 1073741824:.1f} GiB", "Sys", "copy", f"{du.free / 1073741824:.1f} GiB free", glyph="󰋊"))
    except OSError:
        pass
    for bat in sorted(Path("/sys/class/power_supply").glob("BAT*")):
        try:
            cap = (bat / "capacity").read_text().strip()
            st = (bat / "status").read_text().strip()
            prof = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip() if shutil.which("powerprofilesctl") else ""
            items.append(make_item("sys:bat", f"Battery: {cap}% ({st})", f"Power Profile: {prof or 'default'}", "Sys", "cycle_profile", "", glyph="󰁹"))
            break
        except Exception:
            pass
    if shutil.which("btop"):
        items.append(make_item("sys:btop", "Open Interactive btop Monitor", "Launch full terminal hardware dashboard", "Tool", "run_term", "btop", glyph=""))
    items.append(make_item("sys:kill", "Open Process Killer", "Inspect & terminate high-RAM/CPU user processes", "Tool", "open_view", "kill:", glyph="󰅖"))
    return items


def kill_items(q: str = "") -> list[dict]:
    user = os.environ.get("USER", "")
    try:
        lines = subprocess.check_output(["ps", "-u", user, "-o", "pid=,%cpu=,%mem=,rss=,comm=", "--sort=-%mem"], text=True, stderr=subprocess.DEVNULL).splitlines()
    except Exception:
        lines = []
    out = []
    for ln in lines:
        parts = ln.split(None, 4)
        if len(parts) < 5:
            continue
        pid, cpu, mem, rss_kb, comm = parts
        if comm in ("search-engine.py", "ps", "qs"):
            continue
        if q and fuzzy_score(q, f"{comm} {pid}") <= 0:
            continue
        rss_mb = int(rss_kb) / 1024.0
        out.append(make_item(
            f"kill:{pid}", f"{comm}", f"PID {pid} · CPU {cpu}% · RAM {rss_mb:.0f} MB ({mem}%)",
            "Kill", "kill_pid", f"{pid}:{comm}", glyph="󰅖",
            preview=f"Process: {comm}\nPID: {pid}\nMemory: {rss_mb:.1f} MB ({mem}%)\nCPU: {cpu}%\n\nPress Enter to send SIGTERM.",
        ))
    return out[:60]


def wifi_items() -> list[dict]:
    if not shutil.which("nmcli"):
        return [make_item("wifi:none", "nmcli not installed", "Install NetworkManager to manage Wi-Fi", "Wi-Fi", "none")]
    radio = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, stderr=subprocess.DEVNULL).strip()
    items = [
        make_item("wifi:toggle", f"Turn Wi-Fi {'OFF' if radio == 'enabled' else 'ON'}", f"Current radio state: {radio}", "Wi-Fi", "wifi_toggle", "off" if radio == "enabled" else "on", glyph="󰤨"),
        make_item("wifi:rescan", "Rescan Wi-Fi Networks", "Refresh nearby access points", "Wi-Fi", "wifi_rescan", "", glyph="󰑐"),
    ]
    if radio == "enabled":
        try:
            raw = subprocess.check_output(["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL,BARS", "dev", "wifi", "list"], text=True, stderr=subprocess.DEVNULL, timeout=4).splitlines()
        except Exception:
            raw = []
        seen = set()
        for ln in raw:
            parts = ln.split(":")
            if len(parts) < 5:
                continue
            in_use, ssid, sec, sig, bars = parts[0], parts[1], parts[2], parts[3], parts[4]
            if not ssid or ssid in seen:
                continue
            seen.add(ssid)
            active = (in_use == "*")
            sec_txt = sec or "Open"
            items.append(make_item(
                f"wifi:{ssid}",
                f"{'Connected · ' if active else ''}{ssid}",
                f"{bars} {sig}% · {sec_txt}",
                "Active" if active else "Wi-Fi",
                "wifi_connect",
                f"{'disconnect' if active else 'connect'}:{sec_txt}:{ssid}",
                glyph="󰤨" if active else "󰤥",
                preview=f"Network: {ssid}\nSignal: {sig}% ({bars})\nSecurity: {sec_txt}\nStatus: {'Connected (Enter disconnects)' if active else 'Click/Enter to connect'}",
            ))
    return items


def bt_items() -> list[dict]:
    if not shutil.which("bluetoothctl"):
        return [make_item("bt:none", "bluetoothctl not installed", "Install bluez-utils", "BT", "none")]
    info = subprocess.check_output(["bluetoothctl", "show"], text=True, stderr=subprocess.DEVNULL)
    powered = "Powered: yes" in info
    items = [make_item("bt:power", f"Turn Bluetooth {'OFF' if powered else 'ON'}", f"Adapter powered: {'yes' if powered else 'no'}", "BT", "bt_power", "off" if powered else "on", glyph="󰂯")]
    if powered:
        for ln in subprocess.check_output(["bluetoothctl", "devices"], text=True, stderr=subprocess.DEVNULL).splitlines():
            m = re.match(r"^Device\s+([0-9A-F:]+)\s+(.+)$", ln.strip(), re.I)
            if not m:
                continue
            mac, name = m.group(1), m.group(2)
            d_info = subprocess.check_output(["bluetoothctl", "info", mac], text=True, stderr=subprocess.DEVNULL)
            conn = "Connected: yes" in d_info
            items.append(make_item(
                f"bt:{mac}", f"{'Connected · ' if conn else ''}{name}", mac,
                "Active" if conn else "BT", "bt_toggle", f"{'disconnect' if conn else 'connect'}:{mac}:{name}",
                glyph="󰂱" if conn else "󰂯",
            ))
    return items


def clip_items(q: str = "") -> list[dict]:
    if not shutil.which("cliphist"):
        return [make_item("clip:none", "cliphist not installed", "Install cliphist to enable clipboard history", "Clip", "none")]
    try:
        lines = subprocess.check_output(["cliphist", "list"], text=True, stderr=subprocess.DEVNULL).splitlines()
    except Exception:
        lines = []
    out = []
    for ln in lines[:400]:
        if "\t" not in ln:
            continue
        cid, prev = ln.split("\t", 1)
        clean = " ".join(prev.split())
        if q and fuzzy_score(q, clean) <= 0:
            continue
        short = clean[:88] + ("..." if len(clean) > 88 else "")
        out.append(make_item(
            f"clip:{cid}", short, f"Clipboard #{cid} · Enter copies to clipboard", "Clip", "clip_copy", cid,
            glyph="󰋩" if "binary data" in clean.lower() else "󰅍",
            preview=clean[:600],
        ))
    out.append(make_item("clip:wipe", "Clear All Clipboard History", "Wipe cliphist database", "Action", "clip_wipe", "", glyph="󰃢"))
    return out


def emoji_items(q: str = "") -> list[dict]:
    emojis = load_emojis()
    sem = expand_semantic_tokens(q) if q else set()
    scored = []
    for ch, kw in emojis:
        if q:
            sc, mtype = hybrid_score(q, kw, kw, sem)
            if sc > 0:
                scored.append((sc, mtype, ch, kw))
        else:
            scored.append((1, "exact", ch, kw))
    if q:
        scored.sort(key=lambda x: -x[0])
    return [
        make_item(
            f"emoji:{ch}", f"{ch}   {kw.title()}", f"Copy {ch} to clipboard", "Emoji", "copy_emoji", ch,
            glyph=ch, matchType=mtype, preview=f"{ch}\n\nKeywords: {kw}\n\nEnter copies to clipboard",
        )
        for _, mtype, ch, kw in scored[:350]
    ]


def file_items(q: str = "") -> list[dict]:
    q_s = q.strip()
    if q_s.startswith(("~/", "/")):
        p = Path(q_s).expanduser()
        if p.exists() and p.is_dir():
            out = []
            try:
                entries = sorted(p.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))
            except OSError:
                entries = []
            for ent in entries[:250]:
                out.append(make_item(
                    f"file:{ent}", ent.name + ("/" if ent.is_dir() else ""), str(ent),
                    "Folder" if ent.is_dir() else "File",
                    "open_file", str(ent), icon="folder" if ent.is_dir() else "text-x-generic",
                ))
            return out

    fd_bin = shutil.which("fd") or shutil.which("fdfind")
    if not fd_bin:
        return [make_item("file:nofd", "fd not installed", "Install fd / fd-find for fast file search", "File", "none")]
    if q_s:
        cmd = [fd_bin, "--max-results", "180", "--hidden", "--exclude", ".git", "--exclude", "node_modules", "--exclude", "__pycache__", q_s, str(HOME)]
    else:
        cmd = [fd_bin, "--max-results", "220", "--max-depth", "3", "--hidden", "--exclude", ".git", "--exclude", "node_modules", "--exclude", "__pycache__", ".", str(HOME)]
    try:
        paths = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=3).splitlines()
    except Exception:
        paths = []
    out = []
    for rp in paths:
        p = Path(rp)
        try:
            rel = "~/" + str(p.relative_to(HOME))
        except ValueError:
            rel = rp
        out.append(make_item(
            f"file:{rp}", p.name, rel, "Folder" if p.is_dir() else "File",
            "open_file", rp, icon="folder" if p.is_dir() else "text-x-generic",
            preview=f"Name: {p.name}\nPath: {rel}\nType: {'Directory' if p.is_dir() else 'File'}\n\nEnter opens with xdg-open",
        ))
    return out


def window_items(q: str = "") -> list[dict]:
    if not shutil.which("hyprctl"):
        return []
    try:
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
    except Exception:
        return []
    out = []
    for c in clients:
        if not c.get("mapped"):
            continue
        ws = c.get("workspace", {}).get("name", "?")
        cls = c.get("class") or c.get("initialClass") or "App"
        title = c.get("title") or cls
        addr = c.get("address", "")
        if q and fuzzy_score(q, f"{cls} {title} {ws}") <= 0:
            continue
        out.append(make_item(
            f"win:{addr}", cls, f"[WS {ws}] {title[:75]}", f"WS {ws}",
            "focus_win", addr, icon=cls.lower(), glyph="󱂬",
            preview=f"Window: {title}\nClass: {cls}\nWorkspace: {ws}\nAddress: {addr}\n\nEnter focuses this window",
        ))
    return out


def note_items(q: str = "") -> list[dict]:
    notes = load_json_obj(NOTES_FILE, [])
    if not isinstance(notes, list):
        notes = []
    out = []
    q_s = q.strip()
    if q_s and not q_s.lower().startswith("note"):
        clean_note = re.sub(r"^(?:remember\s+to|remember|todo|add)\s+", "", q_s, flags=re.I).strip()
        if clean_note:
            out.append(make_item("note:add", f"Save Note: \"{clean_note}\"", "Press Enter to save to Quick Notes", "New Note", "save_note", clean_note, glyph="󰐕"))
    for idx, n in enumerate(notes):
        txt, ts = n.get("text", ""), n.get("ts", "")
        out.append(make_item(f"note:{idx}", txt, f"Saved {ts} · Enter copies", "Note", "copy", txt, glyph="󰠮", preview=f"Note ({ts}):\n\n{txt}"))
        out.append(make_item(f"note-del:{idx}", f"Delete Note #{idx + 1}", txt[:60], "Delete", "del_note", str(idx), glyph="󰆴"))
    return out


def load_tasks() -> list[dict]:
    items = load_json_obj(TASKS_FILE, [])
    return [x for x in items if isinstance(x, dict)] if isinstance(items, list) else []


def save_tasks(items: list[dict]) -> None:
    TASKS_FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = TASKS_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(items[:40], ensure_ascii=False), encoding="utf-8")
    tmp.replace(TASKS_FILE)
    prod = EWW_SCRIPTS / "productivity.sh"
    if prod.exists():
        spawn_detached(["bash", str(prod), "--refresh"])


def add_task_entry(raw: str) -> tuple[list[dict], bool]:
    txt_raw = (raw or "").strip()
    if not txt_raw:
        return load_tasks(), False
    due_date = ""
    due_time = ""
    today = datetime.now().date()
    m = re.match(r"^@(today|tomorrow|\d{4}-\d{2}-\d{2})(?:\s+(\d{1,2}:\d{2}))?\s+(.+)$", txt_raw, flags=re.I)
    if m:
        tag = m.group(1).lower()
        if tag == "today":
            due_date = today.strftime("%Y-%m-%d")
        elif tag == "tomorrow":
            due_date = (today + timedelta(days=1)).strftime("%Y-%m-%d")
        else:
            due_date = tag
        due_time = m.group(2) or ""
        txt = m.group(3).strip()
    else:
        txt = txt_raw
    if not txt:
        return load_tasks(), False
    items = load_tasks()
    tid = str(int(datetime.now().timestamp() * 1000))
    items.insert(0, {
        "id": tid,
        "text": txt,
        "done": False,
        "due_date": due_date,
        "due_time": due_time,
        "badge": (f"{due_date[5:]} {due_time}".strip() if due_date else ""),
    })
    save_tasks(items)
    return items, True


def toggle_task_entry(tid: str) -> list[dict]:
    items = load_tasks()
    for it in items:
        if str(it.get("id", "")) == str(tid):
            it["done"] = not bool(it.get("done", False))
            break
    save_tasks(items)
    return items


def delete_task_entry(tid: str) -> list[dict]:
    items = [x for x in load_tasks() if str(x.get("id", "")) != str(tid)]
    save_tasks(items)
    return items


def clear_done_tasks() -> list[dict]:
    items = [x for x in load_tasks() if not bool(x.get("done", False))]
    save_tasks(items)
    return items


def task_items(q: str = "", raw_tasks: list[dict] | None = None) -> list[dict]:
    tasks = list(raw_tasks) if raw_tasks is not None else load_tasks()
    q_s = (q or "").strip()
    if q_s.lower() in ("task", "tasks", "todo"):
        q_s = ""

    pending: list[dict] = []
    completed: list[dict] = []
    for t in tasks:
        txt = str(t.get("text") or "").strip()
        if not txt:
            continue
        if q_s and fuzzy_score(q_s, txt) <= 0:
            continue
        if bool(t.get("done", False)):
            completed.append(t)
        else:
            pending.append(t)

    out: list[dict] = []
    for t in pending:
        tid = str(t.get("id") or "")
        txt = str(t.get("text") or "")
        due_badge = str(t.get("badge") or "").strip()
        sub = f"Due {due_badge} · Click tick to complete" if due_badge else "Pending · Click tick to complete"
        out.append(make_item(
            f"task:{tid}", txt, sub, due_badge or "Task",
            "toggle_task", tid, glyph="󰄱",
            preview=f"Task: {txt}\nStatus: Pending" + (f"\nDue: {due_badge}" if due_badge else "") + "\n\nClick radio/tick button or press Enter to complete.\nClick delete icon to remove.",
            extra={"isTask": True, "taskId": tid, "taskDone": False, "firstCompleted": False, "completedCount": len(completed)},
        ))
    for idx, t in enumerate(completed):
        tid = str(t.get("id") or "")
        txt = str(t.get("text") or "")
        out.append(make_item(
            f"task:{tid}", txt, "Completed · Click tick to reopen", "Completed",
            "toggle_task", tid, glyph="󰄲",
            preview=f"Task: {txt}\nStatus: Completed\n\nClick tick to reopen, or Delete to remove.",
            extra={"isTask": True, "taskId": tid, "taskDone": True, "firstCompleted": (idx == 0), "completedCount": len(completed)},
        ))
    return out


def bookmark_items(q: str = "") -> list[dict]:
    bms = load_json_obj(BOOKMARKS_FILE, DEFAULT_BOOKMARKS)
    if not isinstance(bms, list):
        bms = list(DEFAULT_BOOKMARKS)
    out = []
    for bm in bms:
        t, u = bm.get("title", ""), bm.get("url", "")
        if q and fuzzy_score(q, f"{t} {u}") <= 0:
            continue
        out.append(make_item(f"bm:{t}", t, u, "Bookmark", "open_url", u, glyph="󰃀"))
    return out


def theme_items(q: str = "") -> list[dict]:
    items = [
        make_item("thm:next", "Next Theme Cycle", "Cycle active Waybar + Eww + Lock + Launcher palette", "Theme", "set_theme", "--next", glyph="󰏘"),
        make_item("thm:glass", "Surface: Frosted Glass", "Translucent blur styling across shell & launcher", "Surface", "set_theme", "--popup-style:glass", glyph="󰖨"),
        make_item("thm:minimal", "Surface: Normal Minimal", "Matte crisp card surface across shell & launcher", "Surface", "set_theme", "--popup-style:minimal", glyph="󰘔"),
    ]
    for p in ("catppuccin", "minimal-dark", "tokyo-night", "dracula", "rose-pine", "everforest", "kanagawa", "nord", "gruvbox", "obsidian", "synthwave", "style-default"):
        if not q or fuzzy_score(q, p) > 0:
            items.append(make_item(f"thm:p:{p}", f"Palette: {p}", "Switch active shell & launcher color palette", "Palette", "set_theme", f"--palette:{p}", glyph="󰌁"))
    for l in ("minimal-flat", "minimal-solid", "split-pills", "floating-islands", "glassmorphism", "liquid-glass", "neumorphism", "cyberpunk-neon", "dock-center"):
        if not q or fuzzy_score(q, l) > 0:
            items.append(make_item(f"thm:l:{l}", f"Layout: {l}", "Switch Waybar geometry layout", "Layout", "set_theme", f"layout:{l}", glyph="󰕮"))
    return items


def power_items() -> list[dict]:
    return [
        make_item("pwr:lock", "Lock Screen", "Lock Wayland session cleanly", "Power", "power", "lock", glyph="󰌾"),
        make_item("pwr:suspend", "Suspend / Sleep", "Put machine to sleep", "Power", "power", "suspend", glyph="󰤄"),
        make_item("pwr:hibernate", "Hibernate", "Save session to disk and power down", "Power", "power", "hibernate", glyph="󰒲"),
        make_item("pwr:logout", "Logout Hyprland", "Exit current graphical session", "Power", "power", "logout", glyph="󰍃"),
        make_item("pwr:reboot", "Reboot System", "Restart computer", "Power", "power", "reboot", glyph="󰜉"),
        make_item("pwr:shutdown", "Shutdown System", "Power off computer", "Power", "power", "shutdown", glyph="󰐥"),
    ]


def dict_lookup(word: str) -> list[dict]:
    w = word.strip()
    if not w:
        return [make_item("dict:hint", "Dictionary Lookup", "Type a word (e.g. dict ephemeral)", "Dict", "none", glyph="󰗊")]
    url = f"https://api.dictionaryapi.dev/api/v2/entries/en/{urllib.parse.quote(w)}"
    items = []
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell-launcher/1.0"})
        with urllib.request.urlopen(req, timeout=4.5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        entry = data[0]
        phon = entry.get("phonetic") or next((p.get("text", "") for p in entry.get("phonetics", []) if p.get("text")), "")
        for meaning in entry.get("meanings", []):
            pos = meaning.get("partOfSpeech", "")
            for df in meaning.get("definitions", [])[:3]:
                defn = df.get("definition", "")
                if not defn:
                    continue
                ex = df.get("example", "")
                prev = f"{entry.get('word', w)} {phon}\n[{pos}]\n\n{defn}" + (f"\n\nExample: \"{ex}\"" if ex else "")
                items.append(make_item(f"dict:{len(items)}", f"[{pos}] {defn[:78]}{'...' if len(defn) > 78 else ''}", f"{entry.get('word', w)} {phon}".strip(), "Dict", "copy", f"{w} ({pos}): {defn}", glyph="󰗊", preview=prev))
            syns = meaning.get("synonyms", [])[:6]
            if syns:
                s_str = ", ".join(syns)
                items.append(make_item(f"dict:syn:{pos}", f"Synonyms ({pos}): {s_str}", "Enter copies synonyms", "Synonym", "copy", s_str, glyph="󰗊"))
    except Exception:
        pass
    items.append(make_item("dict:wiki", f"Open '{w}' on Wiktionary", f"https://en.wiktionary.org/wiki/{w}", "Web", "open_url", f"https://en.wiktionary.org/wiki/{urllib.parse.quote(w)}", glyph="󰖬"))
    return items


def _noproxy_urlopen(req_or_url, timeout: float = 1.5):
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    return opener.open(req_or_url, timeout=timeout)


def get_ollama_state(ollama_url: str) -> tuple[list[dict], set[str]]:
    models = []
    warm = set()
    try:
        with _noproxy_urlopen(f"{ollama_url}/api/tags", timeout=0.6) as r:
            models = [t for t in json.loads(r.read().decode("utf-8")).get("models", []) if t.get("name")]
    except Exception:
        return [], set()
    try:
        with _noproxy_urlopen(f"{ollama_url}/api/ps", timeout=0.5) as r:
            warm = {m.get("name", "") for m in json.loads(r.read().decode("utf-8")).get("models", []) if m.get("name")}
    except Exception:
        warm = set()
    return models, warm


def pick_ollama_model(models: list[dict], preferred: str = "") -> tuple[str, int]:
    if not models:
        return ("", 0)
    if preferred:
        for m in models:
            if m.get("name") == preferred:
                return (preferred, int(m.get("size", 0) or 0))
    ranked = sorted(models, key=lambda m: (1 if "r1" in (m.get("name") or "").lower() else 0, int(m.get("size", 0) or 0)))
    top = ranked[0]
    return (top.get("name", ""), int(top.get("size", 0) or 0))


def query_ai(question: str) -> tuple[str, str]:
    cfg = load_shell_config().get("ai", {})
    provider = str(cfg.get("provider", "auto")).lower()
    api_key = str(cfg.get("api_key", "")).strip()
    model = str(cfg.get("model", "")).strip()
    ollama_url = str(cfg.get("ollama_url", "http://127.0.0.1:11434")).rstrip("/")

    gemini_key = api_key if provider == "gemini" else os.environ.get("GEMINI_API_KEY", "") or (api_key if api_key.startswith("AIza") else "")
    anthropic_key = api_key if provider == "anthropic" else os.environ.get("ANTHROPIC_API_KEY", "") or (api_key if api_key.startswith("sk-ant-") else "")
    openai_key = api_key if provider == "openai" else os.environ.get("OPENAI_API_KEY", "") or (api_key if (api_key.startswith("sk-") and not api_key.startswith("sk-ant-")) else "")
    sys_prompt = "Answer concisely in 2-4 crisp plain sentences suitable for a desktop launcher preview."

    if provider in ("auto", "gemini") and gemini_key:
        m = re.sub(r"[^a-zA-Z0-9._-]", "", model or "gemini-2.5-flash") or "gemini-2.5-flash"
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent"
        payload = json.dumps({"contents": [{"parts": [{"text": f"{sys_prompt}\n\n{question}"}]}]}).encode("utf-8")
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json", "x-goog-api-key": gemini_key}), timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            return (f"Gemini ({m})", d["candidates"][0]["content"]["parts"][0]["text"].strip())
        except Exception as exc:
            return ("Gemini Error", re.sub(r"key=[^&\s]+", "key=[REDACTED]", str(exc)))

    if provider in ("auto", "openai") and openai_key:
        m = model or "gpt-4o-mini"
        payload = json.dumps({"model": m, "messages": [{"role": "system", "content": sys_prompt}, {"role": "user", "content": question}], "max_tokens": 240}).encode("utf-8")
        try:
            req = urllib.request.Request("https://api.openai.com/v1/chat/completions", data=payload, headers={"Content-Type": "application/json", "Authorization": f"Bearer {openai_key}"})
            with urllib.request.urlopen(req, timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            return (f"OpenAI ({m})", d["choices"][0]["message"]["content"].strip())
        except Exception as exc:
            return ("OpenAI Error", str(exc))

    if provider in ("auto", "anthropic") and anthropic_key:
        m = model or "claude-3-5-haiku-latest"
        payload = json.dumps({"model": m, "max_tokens": 240, "system": sys_prompt, "messages": [{"role": "user", "content": question}]}).encode("utf-8")
        try:
            req = urllib.request.Request(
                "https://api.anthropic.com/v1/messages",
                data=payload,
                headers={"Content-Type": "application/json", "x-api-key": anthropic_key, "anthropic-version": "2023-06-01"},
            )
            with urllib.request.urlopen(req, timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            txt = "".join(p.get("text", "") for p in d.get("content", []) if isinstance(p, dict)).strip()
            if txt:
                return (f"Claude ({m})", txt)
        except Exception as exc:
            return ("Claude Error", str(exc))

    if provider in ("auto", "ollama"):
        models, warm = get_ollama_state(ollama_url)
        chosen, size_b = pick_ollama_model(models, model)
        if chosen and (provider == "ollama" or chosen in warm or (size_b and size_b <= 2_800_000_000)):
            payload = json.dumps({
                "model": chosen,
                "messages": [{"role": "system", "content": sys_prompt}, {"role": "user", "content": question}],
                "think": False,
                "stream": False,
                "options": {"num_predict": 140},
            }).encode("utf-8")
            try:
                with _noproxy_urlopen(urllib.request.Request(f"{ollama_url}/api/chat", data=payload, headers={"Content-Type": "application/json"}), timeout=12 if provider == "auto" else 45) as r:
                    resp = json.loads(r.read().decode("utf-8"))
                txt = re.sub(r"<think>.*?</think>", "", resp.get("message", {}).get("content", ""), flags=re.DOTALL).strip()
                if txt:
                    return (f"Ollama ({chosen})", txt)
            except Exception:
                pass
    return ("", "")


def ai_tab_items(question: str) -> list[dict]:
    q = " ".join(question.split()).strip()
    if not q:
        return [
            make_item("ai:prompt", "Ask AI Anything", "Type any question above and press Enter", "AI", "none", glyph="󰚩"),
            make_item("ai:perp", "Open Perplexity AI", "https://www.perplexity.ai/", "Web AI", "open_url", "https://www.perplexity.ai/", glyph="󰍉"),
            make_item("ai:cgpt", "Open ChatGPT", "https://chatgpt.com/", "Web AI", "open_url", "https://chatgpt.com/", glyph="󰚩"),
            make_item("ai:claude", "Open Claude AI", "https://claude.ai/", "Web AI", "open_url", "https://claude.ai/", glyph="󰭹"),
            make_item("ai:gem", "Open Google Gemini", "https://gemini.google.com/", "Web AI", "open_url", "https://gemini.google.com/", glyph="󰊭"),
        ]
    enc = urllib.parse.quote(q)
    models, _ = get_ollama_state(str(load_shell_config().get("ai", {}).get("ollama_url", "http://127.0.0.1:11434")).rstrip("/"))
    om, _ = pick_ollama_model(models, str(load_shell_config().get("ai", {}).get("model", "")).strip())
    items = [
        make_item("ai:ask", f"Ask AI (Inline): {q}", "Query Gemini / OpenAI / Claude / warm Ollama", "AI", "ai_ask", q, glyph="󰚩", matchType="instant"),
        make_item("ai:perp", f"Search Perplexity: {q[:55]}", "Open Perplexity AI answer in browser", "Web AI", "open_url", f"https://www.perplexity.ai/search?q={enc}", glyph="󰍉"),
        make_item("ai:cgpt", f"Ask ChatGPT: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://chatgpt.com/?q={enc}", glyph="󰚩"),
        make_item("ai:claude", f"Ask Claude: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://claude.ai/new?q={enc}", glyph="󰭹"),
        make_item("ai:gem", f"Ask Google Gemini: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://gemini.google.com/app?q={enc}", glyph="󰊭"),
        make_item("ai:gai", f"Google AI Mode: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://www.google.com/search?udm=50&q={enc}", glyph="󰇥"),
    ]
    if shutil.which("ollama"):
        mname = om or "qwen3:latest"
        items.append(make_item("ai:oll", f"Run live in terminal ({mname})", f"ollama run {mname}", "Local AI", "run_term", f"ollama run {mname} {shlex.quote(q)}", glyph=""))
    return items


def ai_items(question: str) -> list[dict]:
    q = " ".join(question.split()).strip()
    if not q:
        return ai_tab_items("")
    src, ans = query_ai(q)
    items = []
    if ans:
        copy_text(ans)
        items.append(make_item("ai:ans", f"{src} Answer (copied)", ans[:90] + ("..." if len(ans) > 90 else ""), "AI", "copy", ans, glyph="󰚩", preview=f"{src}\nQuery: {q}\n\n{ans}"))
    enc = urllib.parse.quote(q)
    models, _ = get_ollama_state(str(load_shell_config().get("ai", {}).get("ollama_url", "http://127.0.0.1:11434")).rstrip("/"))
    om, _ = pick_ollama_model(models, str(load_shell_config().get("ai", {}).get("model", "")).strip())
    items.append(make_item("ai:perp", f"Search Perplexity: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://www.perplexity.ai/search?q={enc}", glyph="󰍉"))
    items.append(make_item("ai:cgpt", f"Ask ChatGPT: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://chatgpt.com/?q={enc}", glyph="󰚩"))
    items.append(make_item("ai:claude", f"Ask Claude: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://claude.ai/new?q={enc}", glyph="󰭹"))
    items.append(make_item("ai:gem", f"Ask Google Gemini: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://gemini.google.com/app?q={enc}", glyph="󰊭"))
    items.append(make_item("ai:gai", f"Google AI Mode: {q[:55]}", "Open in browser", "Web AI", "open_url", f"https://www.google.com/search?udm=50&q={enc}", glyph="󰇥"))
    if shutil.which("ollama"):
        mname = om or "qwen3:latest"
        items.append(make_item("ai:oll", f"Run live in terminal ({mname})", f"ollama run {mname}", "Local AI", "run_term", f"ollama run {mname} {shlex.quote(q)}", glyph=""))
    return items


# -----------------------------
# Main Live Query Router (Fuzzy + Semantic + Triggers)
# -----------------------------

BUILTIN_TOOLS = [
    ("tool:ai", "AI Search", "Ask Gemini, OpenAI, Claude, Ollama or search Web AI", "ai ask chatgpt claude gemini perplexity ollama explain summarize", "switch_tab", "ai", "󰚩"),
    ("tool:sys", "System Monitor", "Live CPU load, temperature, RAM, disk, battery & top processes", "sys monitor cpu ram disk storage free space disk usage battery temperature usage slow health lag", "open_view", "sys:", "󰍛"),
    ("tool:wifi", "Wi-Fi Manager", "Scan networks, toggle Wi-Fi radio, connect & manage SSIDs", "wifi wireless internet network hotspot ssid connect", "open_view", "wifi:", "󰤨"),
    ("tool:bt", "Bluetooth Manager", "Toggle Bluetooth power & connect paired headphones or devices", "bluetooth bt pair wireless headphones earbuds audio device", "open_view", "bt:", "󰂯"),
    ("tool:kill", "Process Killer", "Inspect RAM/CPU heavy processes and terminate frozen apps", "kill process pid terminate freeze stuck hang force quit", "open_view", "kill:", "󰅖"),
    ("tool:clip", "Clipboard History", "Browse and copy recent clipboard text & image history", "clip clipboard copy paste history recent", "switch_tab", "clip", "󰅍"),
    ("tool:emoji", "Emoji Search", "Search 1,736 Unicode emojis by keyword or emotion", "emoji emoticon smiley reaction face heart fire", "switch_tab", "emoji", "󰞅"),
    ("tool:win", "Window Switcher", "Focus any open Hyprland window across workspaces", "win window switch focus workspace", "switch_tab", "windows", "󱂬"),
    ("tool:files", "File Finder", "Search files and directories across Home via fd", "find fd files folder directory search storage", "switch_tab", "files", "󰈞"),
    ("tool:note", "Quick Notes", "Create, copy, and manage persistent quick notes", "note notes memo remember write", "switch_tab", "notes", "󰠮"),
    ("tool:tasks", "Tasks & Checklist", "Add, complete with tick, and delete tasks", "task tasks todo checklist reminder add complete", "switch_tab", "tasks", "󰄲"),
    ("tool:bm", "Bookmarks", "Open saved websites and developer links", "bm bookmark bookmarks saved favorite links", "open_view", "bm:", "󰃀"),
    ("tool:time", "World Clock", "Check live local time across cities & IANA timezones", "time clock timezone world city", "open_view", "time:", "󰥔"),
    ("tool:theme", "Theme & Palette Switcher", "Switch bar layout, color palette & Frosted Glass/Minimal surface", "theme palette wallpaper dark glass minimal layout customize appearance", "open_view", "theme:", "󰏘"),
    ("tool:shot", "Region Screenshot", "Select screen area to capture & copy", "shot screenshot snip capture photo screen", "shot", "", "󰄀"),
    ("tool:privacy", "Toggle Meeting Privacy Shield", "Enable/disable DND, suppress popups & mask notifications/clipboard", "privacy meeting shield screen share dnd call guard", "privacy_toggle", "", "󰒙"),
    ("tool:redact", "Hide Active Window from Share", "Toggle Hyprland no_screen_share on focused window", "redact hide private window screen share blackout", "redact_active", "", "󰈉"),
    ("tool:callfix", "Fix Video Call Audio", "Fix speaker loopback, route BT Call Mic (HFP) & align streams", "fix call audio video call echo loopback mic bluetooth headset", "fix_call_audio", "", "󰁪"),
    ("tool:mic", "Toggle Microphone Mute", "Mute or unmute active call microphone", "mic microphone mute unmute call audio voice", "mic_mute", "", "󰍬"),
    ("tool:avatar", "Change Lockscreen User Image", "Pick a new ~/.face user avatar photo for lock screen", "avatar user image photo profile face picture lockscreen", "set_avatar", "", "󰀄"),
    ("tool:power", "Power Menu", "Lock, Suspend, Hibernate, Logout, Reboot, or Shutdown", "power lock suspend sleep hibernate reboot restart shutdown logout", "open_view", "power:", "󰐥"),
]


BUILTIN_TABS = [
    {"id": "all",     "label": "All",     "icon": "󰍉", "builtin": True, "locked": True},
    {"id": "ai",      "label": "AI",      "icon": "󰚩", "builtin": True},
    {"id": "code",    "label": "Code",    "icon": "󰅩", "builtin": True},
    {"id": "apps",    "label": "Apps",    "icon": "󰀻", "builtin": True},
    {"id": "files",   "label": "Files",   "icon": "󰈞", "builtin": True},
    {"id": "clip",    "label": "Clip",    "icon": "󰅍", "builtin": True},
    {"id": "emoji",   "label": "Emoji",   "icon": "󰞅", "builtin": True},
    {"id": "windows", "label": "Windows", "icon": "󱂬", "builtin": True},
    {"id": "notes",   "label": "Notes",   "icon": "󰠮", "builtin": True},
    {"id": "tasks",   "label": "Tasks",   "icon": "󰄲", "builtin": True},
]


def get_configured_tabs() -> tuple[list[dict], dict[str, dict], bool]:
    cfg = load_shell_config()
    lcfg = cfg.get("launcher") or {}
    intel = cfg.get("intelligence") or {}
    code_enabled = bool(intel.get("code_engine_enabled", True))
    raw_enabled = lcfg.get("tabs")
    if isinstance(raw_enabled, list) and raw_enabled:
        enabled_ids = [str(x) for x in raw_enabled]
    else:
        enabled_ids = [t["id"] for t in BUILTIN_TABS]
    if "all" not in enabled_ids:
        enabled_ids.insert(0, "all")

    builtin_map = {t["id"]: t for t in BUILTIN_TABS}
    tabs: list[dict] = []
    seen: set[str] = set()
    for tid in enabled_ids:
        if tid in builtin_map and tid not in seen:
            if tid == "code" and not code_enabled:
                continue
            tabs.append(dict(builtin_map[tid]))
            seen.add(tid)

    custom_map: dict[str, dict] = {}
    for c in (lcfg.get("custom_tabs") or []):
        if not isinstance(c, dict):
            continue
        cid = str(c.get("id") or "").strip()
        lbl = str(c.get("label") or "").strip()
        if not cid or not lbl or cid in seen:
            continue
        ctab = {
            "id": cid,
            "label": lbl,
            "icon": str(c.get("icon") or "󰀻"),
            "kind": str(c.get("kind") or "apps"),
            "query": str(c.get("query") or ""),
            "enabled": bool(c.get("enabled", True)),
            "builtin": False,
        }
        if ctab["enabled"]:
            tabs.append({"id": cid, "label": lbl, "icon": ctab["icon"], "builtin": False, "kind": ctab["kind"]})
            custom_map[cid] = ctab
            seen.add(cid)
    return tabs, custom_map, code_enabled


def custom_tab_items(ctab: dict, q: str) -> tuple[list[dict], str]:
    kind = ctab.get("kind", "apps")
    base_q = (ctab.get("query") or "").strip()
    label = ctab.get("label") or "Custom"

    if kind == "links":
        items: list[dict] = []
        raw_entries = [part.strip() for part in re.split(r"[\n,;]+", base_q) if part.strip()]
        for idx, entry in enumerate(raw_entries):
            if "=" in entry:
                title, target = (p.strip() for p in entry.split("=", 1))
            else:
                target = entry
                title = entry.removeprefix("cmd:").strip()
            is_cmd = target.startswith("cmd:")
            cmd_val = target.removeprefix("cmd:").strip()
            is_url = (not is_cmd) and (
                target.startswith(("http://", "https://"))
                or ("." in target and " " not in target and not target.startswith(("/", "~")))
            )
            if q and fuzzy_score(q, f"{title} {target}") <= 0:
                continue
            if is_url:
                items.append(make_item(f"ctab:{ctab['id']}:{idx}", title, cmd_val, label, "open_url", cmd_val, glyph="󰖟"))
            else:
                items.append(make_item(f"ctab:{ctab['id']}:{idx}", title, f"Run: {cmd_val}", label, "run_term", cmd_val, glyph=""))
        if not items and q:
            items.append(make_item("ctab:web", f"Open '{q}' in Browser", q, label, "open_url", q, glyph="󰖟"))
        return items, f"{label} · {len(items)} shortcuts"

    if kind == "files":
        if base_q.startswith(("~/", "/")):
            root_path = Path(base_q).expanduser()
            if root_path.is_dir():
                all_ents = file_items(str(root_path))
                if q:
                    all_ents = [it for it in all_ents if fuzzy_score(q, f"{it['title']} {it['subtitle']}") > 0]
                return all_ents, f"{label} · {len(all_ents)} files in {base_q}"
        combined = f"{base_q} {q}".strip()
        items = file_items(combined)
        return items, f"{label} · {len(items)} files"

    if kind == "windows":
        combined = f"{base_q} {q}".strip()
        items = window_items(combined)
        return items, f"{label} · {len(items)} windows"

    # Default: "apps" filtered by base_q + live q
    apps = load_desktop_apps()
    terms = [t.lower() for t in re.split(r"[\s,]+", base_q) if t]
    filtered = []
    for a in apps:
        hay = f"{a['name']} {a.get('generic', '')} {a.get('comment', '')} {a.get('doc', '')}".lower()
        if terms and not any(t in hay for t in terms):
            continue
        filtered.append(a)
    sem = expand_semantic_tokens(q) if q else set()
    scored = []
    for a in filtered:
        sc, mtype = hybrid_score(q, a["name"], a.get("doc", ""), sem, boost=min(a["uses"] * 8, 80))
        if sc > 0:
            scored.append((sc, a, mtype))
    if q:
        scored.sort(key=lambda x: (-x[0], -x[1]["uses"], x[1]["name"].lower()))
    items = [
        make_item(
            f"app:{a['id']}", a["name"], f"{a['generic']}" + (f" · {a['comment'][:55]}" if a["comment"] else ""),
            label, "launch_app", a["id"], icon=a["icon"], matchType=mtype or "exact",
            preview=f"{a['name']}\nCategory: {a['generic']}\n{a['comment']}\n\nDesktop ID: {a['id']}\nLaunches: {a['uses']}",
        )
        for _, a, mtype in scored[:120]
    ]
    return items, f"{label} · {len(items)} applications"


def query_search(tab: str, text: str) -> dict:
    q = text.strip()
    hero = None
    active_tabs, custom_map, code_enabled = get_configured_tabs()
    active_ids = {t["id"] for t in active_tabs}
    if tab not in active_ids:
        tab = "all"

    def finalize(res: dict) -> dict:
        res["tabs"] = active_tabs
        return res

    # Tab-specific views
    if tab in custom_map:
        citems, chint = custom_tab_items(custom_map[tab], q)
        return finalize({"tab": tab, "hero": None, "items": citems, "hint": chint})

    if tab == "ai":
        items = ai_tab_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": "Type a question and press Enter to search in AI"})

    if tab == "apps":
        sem = expand_semantic_tokens(q) if q else set()
        scored = []
        for a in load_desktop_apps():
            sc, mtype = hybrid_score(q, a["name"], a.get("doc", ""), sem, boost=min(a["uses"] * 8, 80))
            if sc > 0:
                scored.append((sc, a, mtype))
        if q:
            scored.sort(key=lambda x: (-x[0], -x[1]["uses"], x[1]["name"].lower()))
        items = [
            make_item(
                f"app:{a['id']}", a["name"], f"{a['generic']}" + (f" · {a['comment'][:55]}" if a["comment"] else ""),
                "App", "launch_app", a["id"], icon=a["icon"], matchType=mtype or "exact",
                preview=f"{a['name']}\nCategory: {a['generic']}\n{a['comment']}\n\nDesktop ID: {a['id']}\nLaunches: {a['uses']}",
            )
            for _, a, mtype in scored[:120]
        ]
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{len(items)} applications"})

    if tab == "files":
        items = file_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{len(items)} files in ~"})

    if tab == "clip":
        items = clip_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{max(0, len(items) - 1)} clipboard items"})

    if tab == "emoji":
        items = emoji_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{len(items)} emojis"})

    if tab == "windows":
        items = window_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{len(items)} open windows"})

    if tab == "notes":
        items = note_items(q)
        return finalize({"tab": tab, "hero": None, "items": items, "hint": "Quick Notes"})

    if tab == "tasks":
        all_t = load_tasks()
        items = task_items(q, all_t)
        p_cnt = sum(1 for t in all_t if not t.get("done"))
        c_cnt = sum(1 for t in all_t if t.get("done"))
        return finalize({"tab": tab, "hero": None, "items": items, "hint": f"{p_cnt} pending · {c_cnt} completed · Type & click + to add"})

    if tab == "code":
        if not code_enabled:
            return finalize({"tab": "all", "hero": None, "items": [], "hint": "Code tab is disabled in Milkyway Settings"})
        items = code_items(q)
        return finalize({"tab": tab, "hero": items[0] if items else None, "items": items, "hint": "Offline 4-language DSA Code Engine (C / C++ / Python / Java)"})

    # Special sub-views triggered via open_view prefix or direct query
    q_low = q.lower()
    if q_low.startswith("sys:"):
        return finalize({"tab": "all", "hero": None, "items": sys_items(), "hint": "System Monitor"})
    if q_low == "sys":
        return finalize({"tab": "all", "hero": None, "items": sys_items(), "hint": "System Monitor"})
    if q_low.startswith("wifi:") or q_low == "wifi":
        return finalize({"tab": "all", "hero": None, "items": wifi_items(), "hint": "Wi-Fi Manager"})
    if q_low.startswith("bt:") or q_low in ("bt", "bluetooth"):
        return finalize({"tab": "all", "hero": None, "items": bt_items(), "hint": "Bluetooth Manager"})
    if q_low.startswith("kill:") or q_low == "kill" or q_low.startswith("kill "):
        arg = q.split(":", 1)[1] if q_low.startswith("kill:") else (q.split(None, 1)[1] if " " in q else "")
        return finalize({"tab": "all", "hero": None, "items": kill_items(arg), "hint": "Process Killer"})
    if q_low.startswith("bm:") or q_low == "bm" or q_low.startswith("bm "):
        arg = q.split(":", 1)[1] if q_low.startswith("bm:") else (q.split(None, 1)[1] if " " in q else "")
        return finalize({"tab": "all", "hero": None, "items": bookmark_items(arg), "hint": "Bookmarks"})
    if q_low.startswith("theme:") or q_low == "theme" or q_low.startswith("theme "):
        arg = q.split(":", 1)[1] if q_low.startswith("theme:") else (q.split(None, 1)[1] if " " in q else "")
        return finalize({"tab": "all", "hero": None, "items": theme_items(arg), "hint": "Theme Switcher"})
    if q_low.startswith("power:") or q_low == "power":
        return finalize({"tab": "all", "hero": None, "items": power_items(), "hint": "Power Menu"})
    if q_low.startswith("time:") or q_low == "time" or q_low.startswith("time "):
        arg = q.split(":", 1)[1] if q_low.startswith("time:") else (q.split(None, 1)[1] if " " in q else "")
        clks = lookup_clock(arg)
        return finalize({"tab": "all", "hero": clks[0] if clks else None, "items": clks, "hint": "World Clock"})
    if q_low == "clip" or q_low.startswith("clip "):
        arg = q.split(None, 1)[1] if " " in q else ""
        return finalize({"tab": "all", "hero": None, "items": clip_items(arg), "hint": "Clipboard History"})
    if q.startswith(":"):
        items = emoji_items(q[1:])
        return finalize({"tab": "all", "hero": None, "items": items, "hint": f"{len(items)} emojis matching :{q[1:]}"})
    if q_low == "win" or q_low.startswith("win "):
        arg = q.split(None, 1)[1] if " " in q else ""
        return finalize({"tab": "all", "hero": None, "items": window_items(arg), "hint": "Open Windows"})
    if (q_low.startswith(("fd ", "~/")) or (q.startswith("/") and len(q) > 1) or (q_low.startswith("find ") and eval_math_rich(q) is None)):
        arg = q.split(None, 1)[1] if q_low.startswith(("find ", "fd ")) else q
        return finalize({"tab": "all", "hero": None, "items": file_items(arg), "hint": f"Files matching '{arg}'"})
    if q_low.startswith(("note ", "notes ")) or q_low in ("note", "notes"):
        arg = q.split(None, 1)[1] if " " in q else ""
        return finalize({"tab": "all", "hero": None, "items": note_items(arg), "hint": "Quick Notes"})
    if q_low.startswith(("task ", "tasks ", "todo ")) or q_low in ("task", "tasks", "todo"):
        arg = q.split(None, 1)[1] if " " in q else ""
        all_t = load_tasks()
        return finalize({"tab": "tasks", "hero": None, "items": task_items(arg, all_t), "hint": "Type a task and click + to add"})

    # Unified "all" Live Search: Instant Calculators, Conversions, Colors, Clocks, Web Triggers + Fuzzy/Semantic Items!
    instant_items = []

    # 1. Live Symbolic & Scientific Calculator (Calculus, Linear Algebra, Geometry, Complex, Basic Arithmetic)
    math_raw = re.sub(r"^(?:=\s*|calc\s+)+", "", q, flags=re.I).strip() if (q.startswith("=") or q_low.startswith("calc ")) else q
    math_rich = eval_math_rich(math_raw)
    if math_rich is not None:
        m_ans = str(math_rich["answer"])
        m_sub = str(math_rich.get("subtitle") or f"{math_raw} = {m_ans}")
        m_badge = str(math_rich.get("badge") or "Math")
        m_prev = str(math_rich.get("preview") or f"Expression: {math_raw}\nResult: {m_ans}")
        hero = make_item(
            "hero:math", m_ans, f"{m_sub}  ·  Enter copies result", m_badge,
            "copy", m_ans, glyph="󰃬", matchType="instant", preview=m_prev,
        )
        instant_items.append(hero)
        for idx_sub, (s_lbl, s_val) in enumerate(math_rich.get("sub_items") or []):
            instant_items.append(make_item(
                f"hero:math:sub:{idx_sub}", f"{s_lbl}: {s_val}",
                f"Enter copies {s_val}", m_badge, "copy", str(s_val),
                glyph="󰃬", matchType="instant", preview=m_prev,
            ))

    # 1b. Live 2D Function Plot ("plot sin(x)", "graph x^2 - 4")
    if (q_low.startswith("plot ") or q_low.startswith("graph ")) and _math_engine is not None and hasattr(_math_engine, "render_plot_png"):
        pl = _math_engine.render_plot_png(q)
        if pl is not None:
            p_item = make_item(
                "hero:plot", f"y = {pl['expr']}",
                f"x ∈ [-10, 10], y ∈ [{pl['y_min']}, {pl['y_max']}] · Enter copies path",
                "Plot", "copy", pl["path"], glyph="󰄨", matchType="instant",
                preview=f"Function: y = {pl['expr']}\nRange: y in [{pl['y_min']}, {pl['y_max']}]\nImage: {pl['path']}",
                extra={"plotPath": pl["path"]},
            )
            hero = hero or p_item
            instant_items.append(p_item)

    # Note: Code Engine results are strictly isolated to the dedicated 'code' tab (exam-safe mode).

    # 2. Live Unit Conversion
    unit_res = convert_units(q)
    if unit_res is not None:
        u_item = make_item("hero:unit", unit_res, f"{q}  ·  Enter copies result", "Unit", "copy", unit_res, glyph="󰑭", matchType="instant", preview=f"Conversion: {q}\nResult: {unit_res}")
        hero = hero or u_item
        instant_items.append(u_item)

    # 3. Live Color Swatch
    clr = parse_color(q)
    if clr is not None:
        c_item = make_item("hero:color", f"{clr['hex']}  ·  {clr['rgb']}", f"{clr['hsl']}  ·  Enter copies Hex", "Color", "copy", clr["hex"], glyph="󰈊", colorHex=clr["hex"], matchType="instant", preview=f"HEX: {clr['hex']}\nRGB: {clr['rgb']}\nHSL: {clr['hsl']}")
        hero = hero or c_item
        instant_items.append(c_item)

    # 4. Natural-language World Clock ("what time in tokyo", "time in london")
    m_clk = re.match(r"^(?:what(?:'s|\s+is)?\s+(?:the\s+)?time\s+(?:in|at)|current\s+time\s+(?:in|at)|time\s+(?:in|at))\s+(.+)$", q, re.I)
    if m_clk:
        clks = lookup_clock(m_clk.group(1))
        if clks:
            hero = hero or clks[0]
            instant_items.extend(clks[:3])

    # 5. Prefix Web / Command / Dict / AI / Man / Timer / Power triggers
    if q.startswith(">"):
        cmd = q[1:].strip()
        if cmd:
            instant_items.append(make_item("trig:cmd", f"Run: {cmd}", f"Execute inside {detect_terminal()} and hold output", "Command", "run_term", cmd, glyph="", matchType="instant"))
        else:
            for c in ("fastfetch", "htop", "btop", "pacman -Qu", "yay -Syu", "journalctl -p 3 -b"):
                instant_items.append(make_item(f"trig:cmd:{c}", f"Run: {c}", f"Execute in {detect_terminal()}", "Command", "run_term", c, glyph=""))

    if q.startswith("?") and len(q) > 1:
        arg_q = q[1:].strip()
        instant_items.append(make_item("trig:ai", f"Ask AI: {arg_q}", "Press Enter to query Gemini / OpenAI / Claude / Ollama / Web AI", "AI", "ai_ask", arg_q, glyph="󰚩", matchType="instant"))

    parts = q.split(None, 1)
    head = parts[0].lower() if parts else ""
    arg = parts[1].strip() if len(parts) > 1 else ""

    if head == "g" and arg:
        instant_items.append(make_item("trig:g", f"Google Search: {arg}", f"https://www.google.com/search?q={arg}", "Google", "open_url", f"https://www.google.com/search?q={urllib.parse.quote(arg)}", glyph="󰇥", matchType="instant"))
    elif head == "yt" and arg:
        instant_items.append(make_item("trig:yt", f"YouTube Search: {arg}", f"Search videos for '{arg}'", "YouTube", "open_url", f"https://www.youtube.com/results?search_query={urllib.parse.quote(arg)}", glyph="󰗃", matchType="instant"))
    elif head == "gh" and arg:
        instant_items.append(make_item("trig:gh", f"GitHub Search: {arg}", f"Search repos & code for '{arg}'", "GitHub", "open_url", f"https://github.com/search?q={urllib.parse.quote(arg)}", glyph="󰊤", matchType="instant"))
    elif head == "wiki" and arg:
        instant_items.append(make_item("trig:wiki", f"Wikipedia: {arg}", f"Search Wikipedia article '{arg}'", "Wiki", "open_url", f"https://en.wikipedia.org/wiki/Special:Search?search={urllib.parse.quote(arg)}", glyph="󰖬", matchType="instant"))
    elif head == "web" and arg:
        instant_items.append(make_item("trig:web", f"Open Website: {arg}", "Launch URL in default browser", "Web", "open_url", arg, glyph="󰖟", matchType="instant"))
    elif head in ("dict", "define") and arg:
        instant_items.append(make_item("trig:dict", f"Dictionary: Define '{arg}'", "Press Enter to fetch phonetics, definitions & synonyms", "Dict", "dict_lookup", arg, glyph="󰗊", matchType="instant"))
    elif head in ("ai", "ask") and arg:
        instant_items.append(make_item("trig:ai", f"Ask AI: {arg}", "Press Enter to query Gemini / OpenAI / Claude / Ollama / Web AI", "AI", "ai_ask", arg, glyph="󰚩", matchType="instant"))
    elif head == "man" and arg:
        instant_items.append(make_item("trig:man", f"Read Manpage: man {arg}", f"Open manual in {detect_terminal()}", "Manual", "man", arg, glyph="󰈙", matchType="instant"))
    elif head == "timer":
        mins = re.sub(r"[^0-9.]", "", arg) or "5"
        instant_items.append(make_item("trig:timer", f"Start {mins}m Countdown Timer", "Runs via clock-tools.py", "Timer", "timer", mins, glyph="󰔛", matchType="instant"))
    elif head == "power" and arg in ("lock", "suspend", "sleep", "hibernate", "logout", "exit", "reboot", "restart", "shutdown", "poweroff"):
        instant_items.append(make_item("trig:pwr", f"System Power: {arg.title()}", "Press Enter to execute immediately", "Power", "power", arg, glyph="󰐥", matchType="instant"))

    # Fuzzy + Semantic matching across Apps, Built-in Tools, and Windows
    sem = expand_semantic_tokens(q) if q else set()
    ranked = []

    if q:
        for tid, title, sub, doc, act, pay, gly in BUILTIN_TOOLS:
            sc, mtype = hybrid_score(q, title, doc, sem)
            if sc > 0:
                ranked.append((sc + 160, make_item(tid, title, sub, "Tool", act, pay, glyph=gly, matchType=mtype)))

        for pl in load_plugin_items():
            sc, mtype = hybrid_score(q, pl["title"], pl["doc"], sem)
            if sc > 0:
                ranked.append((sc + 140, make_item(pl["id"], pl["title"], pl["subtitle"], "Plugin", pl["action"], pl["payload"], glyph=pl["glyph"], matchType=mtype)))

        for w in window_items(q)[:6]:
            ranked.append((540, w))

    for a in load_desktop_apps():
        sc, mtype = hybrid_score(q, a["name"], a["doc"], sem, boost=min(a["uses"] * 8, 80))
        if sc > 0:
            ranked.append((sc, make_item(
                f"app:{a['id']}", a["name"], f"{a['generic']}" + (f" · {a['comment'][:52]}" if a["comment"] else ""),
                "App", "launch_app", a["id"], icon=a["icon"], matchType=mtype or "exact",
                preview=f"{a['name']}\nCategory: {a['generic']}\n{a['comment']}\n\nDesktop ID: {a['id']}\nLaunches: {a['uses']}",
            )))

    if q:
        ranked.sort(key=lambda x: -x[0])
        if len(ranked) < 6 and len(q) >= 3 and " " not in q and not q.startswith(("=", ">", ":")):
            # Subtle semantic fallback options when no strong matches exist
            ranked.append((40, make_item("fb:g", f"Search Google for '{q}'", "Open browser search", "Google", "open_url", f"https://www.google.com/search?q={urllib.parse.quote(q)}", glyph="󰇥")))
            ranked.append((35, make_item("fb:ai", f"Ask AI about '{q}'", "Press Enter to ask AI", "AI", "ai_ask", q, glyph="󰚩")))
            ranked.append((30, make_item("fb:fd", f"Find files matching '{q}'", "Search ~ using fd", "Files", "switch_tab", "files", glyph="󰈞")))

    combined = instant_items + [it for _, it in ranked[:90]]
    if not q:
        combined.extend(make_item(tid, title, sub, "Tool", act, pay, glyph=gly, matchType="tool") for tid, title, sub, _, act, pay, gly in BUILTIN_TOOLS)

    hint = f"{len(combined)} results" + (" · semantic & fuzzy active" if q else " · type =math, :emoji, >cmd, or natural language")
    return finalize({"tab": "all", "hero": hero, "items": combined, "hint": hint})


def exec_action(action: str, payload: str, tab: str, query: str) -> dict:
    if action == "launch_app":
        launch_desktop_app(payload)
        return {"close": True}
    if action == "copy":
        copy_text(payload)
        notify("Copied", payload[:120])
        return {"close": True}
    if action == "copy_emoji":
        copy_text(payload)
        notify("Emoji Copied", payload)
        return {"close": True}
    if action == "open_url":
        open_url(payload)
        return {"close": True}
    if action == "run_term":
        run_in_terminal(payload)
        return {"close": True}
    if action == "run_shell":
        spawn_detached(["sh", "-lc", payload])
        return {"close": True}
    if action == "man":
        spawn_detached([detect_terminal(), "-e", "man", "--", payload])
        return {"close": True}
    if action == "focus_win":
        if shutil.which("hyprctl"):
            spawn_detached(["hyprctl", "dispatch", "focuswindow", f"address:{payload}"])
        return {"close": True}
    if action == "open_file":
        fp = Path(payload).expanduser()
        if fp.exists():
            spawn_detached(["xdg-open", str(fp)])
        return {"close": True}
    if action == "clip_copy":
        try:
            data = subprocess.check_output(["cliphist", "decode", payload], stderr=subprocess.DEVNULL)
            subprocess.run(["wl-copy"], input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            notify("Clipboard", "Copied item to clipboard")
        except Exception:
            pass
        return {"close": True}
    if action == "clip_wipe":
        if shutil.which("cliphist"):
            subprocess.run(["cliphist", "wipe"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": clip_items(), "hint": "Clipboard cleared"}
    if action == "switch_tab":
        res = query_search(payload, "")
        res["close"] = False
        return res
    if action == "open_view":
        res = query_search("all", payload)
        res["close"] = False
        res["setQuery"] = payload
        return res
    if action == "dict_lookup":
        return {"close": False, "items": dict_lookup(payload), "hint": f"Dictionary: {payload}"}
    if action == "ai_ask":
        return {"close": False, "items": ai_items(payload), "hint": f"AI: {payload}"}
    if action == "kill_pid":
        pid_s, name = (payload.split(":", 1) + [""])[:2]
        try:
            os.kill(int(pid_s), signal.SIGTERM)
            notify("Process Terminated", f"Sent SIGTERM to {name} ({pid_s})")
        except Exception:
            pass
        return {"close": False, "items": kill_items(), "hint": "Process Killer"}
    if action == "wifi_toggle":
        subprocess.run(["nmcli", "radio", "wifi", payload], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": wifi_items(), "hint": f"Wi-Fi {payload}"}
    if action == "wifi_rescan":
        subprocess.run(["nmcli", "dev", "wifi", "rescan"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": wifi_items(), "hint": "Wi-Fi rescanned"}
    if action == "wifi_connect":
        parts = payload.split(":", 2)
        if len(parts) == 3:
            act, sec, ssid = parts
            if act == "disconnect":
                subprocess.run(["nmcli", "con", "down", "id", ssid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return {"close": False, "items": wifi_items(), "hint": f"Disconnected {ssid}"}
            if subprocess.run(["nmcli", "dev", "wifi", "connect", ssid], capture_output=True).returncode == 0:
                notify("Wi-Fi", f"Connected to {ssid}")
                return {"close": False, "items": wifi_items(), "hint": f"Connected to {ssid}"}
            if sec.lower() != "open" and sec != "--":
                return {"close": False, "needPasswordFor": ssid}
        return {"close": False, "items": wifi_items(), "hint": "Wi-Fi connection failed"}
    if action == "wifi_password":
        ssid, passwd = payload.split("\t", 1)
        res = subprocess.run(["nmcli", "dev", "wifi", "connect", ssid, "password", passwd], capture_output=True)
        if res.returncode == 0:
            notify("Wi-Fi", f"Connected to {ssid}")
            return {"close": False, "items": wifi_items(), "hint": f"Connected to {ssid}"}
        return {"close": False, "items": wifi_items(), "hint": f"Wrong password or failed ({ssid})"}
    if action == "bt_power":
        subprocess.run(["bluetoothctl", "power", payload], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": bt_items(), "hint": f"Bluetooth {payload}"}
    if action == "bt_toggle":
        parts = payload.split(":", 2)
        if len(parts) == 3:
            subprocess.run(["bluetoothctl", parts[0], parts[1]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": bt_items(), "hint": "Bluetooth"}
    if action == "save_note":
        notes = load_json_obj(NOTES_FILE, [])
        if not isinstance(notes, list):
            notes = []
        notes.insert(0, {"text": payload, "ts": datetime.now().strftime("%Y-%m-%d %H:%M")})
        save_json_obj(NOTES_FILE, notes)
        copy_text(payload)
        return {"close": False, "items": note_items(), "setQuery": "", "hint": "Note saved"}
    if action == "del_note":
        notes = load_json_obj(NOTES_FILE, [])
        idx = int(payload)
        if isinstance(notes, list) and 0 <= idx < len(notes):
            notes.pop(idx)
            save_json_obj(NOTES_FILE, notes)
        return {"close": False, "items": note_items(), "hint": "Note deleted"}
    if action == "add_task":
        all_t, added = add_task_entry(payload)
        items = task_items("", all_t)
        p_cnt = sum(1 for t in all_t if not t.get("done"))
        c_cnt = sum(1 for t in all_t if t.get("done"))
        return {"close": False, "tab": "tasks", "setQuery": "", "items": items, "hint": ("Task added · " if added else "") + f"{p_cnt} pending · {c_cnt} completed"}
    if action == "toggle_task":
        all_t = toggle_task_entry(payload)
        items = task_items(query if tab == "tasks" else "", all_t)
        p_cnt = sum(1 for t in all_t if not t.get("done"))
        c_cnt = sum(1 for t in all_t if t.get("done"))
        return {"close": False, "items": items, "hint": f"{p_cnt} pending · {c_cnt} completed"}
    if action == "del_task":
        all_t = delete_task_entry(payload)
        items = task_items(query if tab == "tasks" else "", all_t)
        p_cnt = sum(1 for t in all_t if not t.get("done"))
        c_cnt = sum(1 for t in all_t if t.get("done"))
        return {"close": False, "items": items, "hint": f"Task deleted · {p_cnt} pending · {c_cnt} completed"}
    if action == "clear_done_tasks":
        all_t = clear_done_tasks()
        items = task_items("", all_t)
        p_cnt = sum(1 for t in all_t if not t.get("done"))
        return {"close": False, "items": items, "hint": f"Completed cleared · {p_cnt} pending"}
    if action == "set_theme":
        sw = WAYBAR_DIR / "switch-theme.sh"
        if payload == "--next":
            spawn_detached(["bash", str(sw), "--next"])
        elif payload.startswith("--popup-style:"):
            spawn_detached(["bash", str(sw), "--popup-style", payload.split(":", 1)[1]])
        elif payload.startswith("--palette:"):
            spawn_detached(["bash", str(sw), "--palette", payload.split(":", 1)[1], "--fixed"])
        elif payload.startswith("layout:"):
            spawn_detached(["bash", str(sw), payload.split(":", 1)[1], "--fixed"])
        return {"close": False, "hint": "Theme updated"}
    if action == "cycle_profile" and shutil.which("powerprofilesctl"):
        cur = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip()
        order = ["power-saver", "balanced", "performance"]
        nxt = order[(order.index(cur) + 1) % len(order)] if cur in order else "balanced"
        subprocess.run(["powerprofilesctl", "set", nxt], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"close": False, "items": sys_items(), "hint": f"Power profile: {nxt}"}
    if action == "shot":
        cap = EWW_SCRIPTS / "capture.sh"
        if cap.exists():
            spawn_detached(["bash", str(cap), "--shot-region"])
        return {"close": True}
    if action == "privacy_toggle":
        priv = EWW_SCRIPTS / "privacy.sh"
        if priv.exists():
            spawn_detached(["bash", str(priv), "--toggle-meeting"])
        return {"close": True}
    if action == "redact_active":
        priv = EWW_SCRIPTS / "privacy.sh"
        if priv.exists():
            spawn_detached(["bash", str(priv), "--redact-active"])
        return {"close": True}
    if action == "fix_call_audio":
        aud = EWW_SCRIPTS / "audio.sh"
        if aud.exists():
            spawn_detached(["bash", str(aud), "--fix-call-audio"])
        return {"close": True}
    if action == "mic_mute":
        aud = EWW_SCRIPTS / "audio.sh"
        if aud.exists():
            spawn_detached(["bash", str(aud), "--mic-mute"])
        return {"close": True}
    if action == "set_avatar":
        av = CFG_DIR / "lock" / "scripts" / "set-avatar.sh"
        if av.exists():
            spawn_detached(["bash", str(av), "--pick"])
        return {"close": True}
    if action == "timer":
        ct = EWW_SCRIPTS / "clock-tools.py"
        if ct.exists():
            spawn_detached(["bash", "-c", f"python3 {shlex.quote(str(ct))} --timer-set {shlex.quote(payload)} && python3 {shlex.quote(str(ct))} --timer-toggle"])
            notify("Timer Started", f"{payload}m countdown started")
        return {"close": True}
    if action == "power":
        a = payload.strip().lower()
        if a == "lock":
            spawn_detached(["bash", str(LOCK_SCRIPT)] if LOCK_SCRIPT.exists() else ["loginctl", "lock-session"])
        elif a in ("suspend", "sleep"):
            spawn_detached(["systemctl", "suspend"])
        elif a == "hibernate":
            spawn_detached(["systemctl", "hibernate"])
        elif a in ("logout", "exit"):
            spawn_detached(["hyprctl", "dispatch", "exit"] if shutil.which("hyprctl") else ["loginctl", "terminate-user", os.environ.get("USER", "")])
        elif a in ("reboot", "restart"):
            spawn_detached(["systemctl", "reboot"])
        elif a in ("shutdown", "poweroff", "halt"):
            spawn_detached(["systemctl", "poweroff"])
        return {"close": True}
    return {"close": False}


def run_daemon() -> None:
    load_desktop_apps()  # warm cache at startup
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except Exception:
            continue
        seq = req.get("seq", 0)
        cmd = req.get("cmd", "query")
        if cmd == "query":
            resp = query_search(req.get("tab", "all"), req.get("text", ""))
            resp["seq"] = seq
            sys.stdout.write(json.dumps(resp, ensure_ascii=False) + "\n")
            sys.stdout.flush()
        elif cmd == "exec":
            resp = exec_action(req.get("action", ""), req.get("payload", ""), req.get("tab", "all"), req.get("query", ""))
            resp["seq"] = seq
            sys.stdout.write(json.dumps(resp, ensure_ascii=False) + "\n")
            sys.stdout.flush()


def main() -> None:
    args = sys.argv[1:]
    if "--daemon" in args:
        run_daemon()
        return
    if "--query" in args:
        idx = args.index("--query")
        q = args[idx + 1] if idx + 1 < len(args) else ""
        tab = args[args.index("--tab") + 1] if "--tab" in args else "all"
        print(json.dumps(query_search(tab, q), indent=2, ensure_ascii=False))
        return
    run_daemon()


if __name__ == "__main__":
    main()
