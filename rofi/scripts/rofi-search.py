#!/usr/bin/env python3
"""Unified Rofi Omni Search engine for waybar-arch.

Supports smart fuzzy app search (name, categories, keywords, aliases), calculator
(= / calc), unit converter (unit), clipboard history (clip), emoji search (:emoji),
terminal command runner (> cmd), web triggers (g, yt, gh, wiki, web), dictionary
(dict), world clock (time), AI search (ai), Hyprland window switcher (win),
fd file finder (find / fd), system monitor (sys), Wi-Fi manager (wifi),
quick notes (note), and power menu (power).
"""

from __future__ import annotations

import ast
from datetime import datetime, timezone
import html
import json
import math
import operator
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import textwrap
import urllib.parse
import urllib.request
from zoneinfo import ZoneInfo, available_timezones

HOME = Path.home()
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share")) / "waybar-shell"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "waybar-shell"
SHELL_CFG = CFG_DIR / "waybar-shell" / "config.json"

SCRIPT_DIR = Path(__file__).resolve().parent
EMOJI_FILE = SCRIPT_DIR / "emojis.tsv"
APPS_CACHE = CACHE_DIR / "rofi-apps-cache.json"
CALC_HIST_FILE = CACHE_DIR / "rofi-calc-history.json"
CMD_HIST_FILE = CACHE_DIR / "rofi-cmd-history.json"
NOTES_FILE = DATA_DIR / "notes.json"
LOCK_SCRIPT = CFG_DIR / "lock" / "lock.sh"
EWW_SCRIPTS = CFG_DIR / "eww" / "scripts"

# Smart app alias enrichment based on desktop filename, Exec, Name, or Categories
APP_ALIASES = [
    (r"chrome|chromium|brave|firefox|vivaldi|edge|librewolf|zen|browser|webbrowser", "browser web internet chrome google"),
    (r"code|codium|nvim|neovim|vim|helix|zed|emacs|intellij|pycharm|idea|antigravity|kate|gedit|subl", "code editor ide dev programming"),
    (r"kitty|ghostty|foot|alacritty|wezterm|konsole|gnome-terminal|xterm|terminal", "terminal console shell cli bash zsh"),
    (r"thunar|dolphin|nautilus|nemo|pcmanfm|ranger|yazi|files|filemanager", "files folder explorer manager directory"),
    (r"spotify|vlc|mpv|rhythmbox|amberol|elisa|audacious|lollypop|music|audio", "music player audio song media"),
    (r"mpv|vlc|totem|celluloid|obs|kdenlive|video", "video movie stream record screen"),
    (r"gimp|krita|pinta|inkscape|darktable|loupe|eog|gwenview|feh|imv", "image photo draw paint design"),
    (r"discord|telegram|slack|signal|element|vesktop|teams|whatsapp", "chat message social call"),
    (r"thunderbird|geary|mailspring|evolution|mail", "email mail inbox"),
    (r"libreoffice|writer|calc|impress|onlyoffice|obsidian|logseq|notion", "office document notes write spreadsheet"),
    (r"zathura|okular|evince|mupdf|foliate|calibre|pdf", "pdf ebook reader document"),
    (r"btop|htop|missioncenter|systemmonitor|nvtop", "monitor cpu ram top stats process"),
    (r"pavucontrol|pwvucontrol|easyeffects|helvum|mixer|audio", "volume sound audio mixer pipewire"),
    (r"blueman|bluetooth", "bluetooth wireless audio devices"),
    (r"nm-connection|networkmanager|iwgtk|nmtui|wifi", "wifi network internet vpn"),
    (r"steam|lutris|heroic|bottles|retroarch|prism|game", "games gaming play"),
    (r"docker|podman|postman|insomnia|bruno|wireshark|dbeaver", "api devops container database"),
    (r"settings|controlcenter|qt5ct|qt6ct|nwg-look|lxappearance|kvantum", "settings config appearance theme"),
]

CITY_TIMEZONES = {
    "tokyo": "Asia/Tokyo",
    "japan": "Asia/Tokyo",
    "jst": "Asia/Tokyo",
    "seoul": "Asia/Seoul",
    "korea": "Asia/Seoul",
    "beijing": "Asia/Shanghai",
    "shanghai": "Asia/Shanghai",
    "china": "Asia/Shanghai",
    "hong kong": "Asia/Hong_Kong",
    "hongkong": "Asia/Hong_Kong",
    "taipei": "Asia/Taipei",
    "singapore": "Asia/Singapore",
    "sgt": "Asia/Singapore",
    "bangkok": "Asia/Bangkok",
    "jakarta": "Asia/Jakarta",
    "mumbai": "Asia/Kolkata",
    "delhi": "Asia/Kolkata",
    "india": "Asia/Kolkata",
    "hyderabad": "Asia/Kolkata",
    "bangalore": "Asia/Kolkata",
    "bengaluru": "Asia/Kolkata",
    "chennai": "Asia/Kolkata",
    "kolkata": "Asia/Kolkata",
    "ist": "Asia/Kolkata",
    "dubai": "Asia/Dubai",
    "uae": "Asia/Dubai",
    "riyadh": "Asia/Riyadh",
    "istanbul": "Europe/Istanbul",
    "moscow": "Europe/Moscow",
    "london": "Europe/London",
    "uk": "Europe/London",
    "gmt": "UTC",
    "utc": "UTC",
    "paris": "Europe/Paris",
    "france": "Europe/Paris",
    "berlin": "Europe/Berlin",
    "germany": "Europe/Berlin",
    "cet": "Europe/Berlin",
    "amsterdam": "Europe/Amsterdam",
    "zurich": "Europe/Zurich",
    "madrid": "Europe/Madrid",
    "rome": "Europe/Rome",
    "cairo": "Africa/Cairo",
    "johannesburg": "Africa/Johannesburg",
    "new york": "America/New_York",
    "nyc": "America/New_York",
    "est": "America/New_York",
    "edt": "America/New_York",
    "boston": "America/New_York",
    "toronto": "America/Toronto",
    "chicago": "America/Chicago",
    "cst": "America/Chicago",
    "austin": "America/Chicago",
    "denver": "America/Denver",
    "mst": "America/Denver",
    "los angeles": "America/Los_Angeles",
    "la": "America/Los_Angeles",
    "san francisco": "America/Los_Angeles",
    "sf": "America/Los_Angeles",
    "seattle": "America/Los_Angeles",
    "pst": "America/Los_Angeles",
    "pdt": "America/Los_Angeles",
    "vancouver": "America/Vancouver",
    "mexico city": "America/Mexico_City",
    "sao paulo": "America/Sao_Paulo",
    "buenos aires": "America/Argentina/Buenos_Aires",
    "sydney": "Australia/Sydney",
    "melbourne": "Australia/Melbourne",
    "auckland": "Pacific/Auckland",
    "honolulu": "Pacific/Honolulu",
}

DEFAULT_CITIES = [
    ("Local", ""),
    ("UTC", "UTC"),
    ("New York", "America/New_York"),
    ("San Francisco", "America/Los_Angeles"),
    ("London", "Europe/London"),
    ("Berlin", "Europe/Berlin"),
    ("Dubai", "Asia/Dubai"),
    ("Mumbai / IST", "Asia/Kolkata"),
    ("Singapore", "Asia/Singapore"),
    ("Tokyo", "Asia/Tokyo"),
    ("Sydney", "Australia/Sydney"),
]


def esc(text: str) -> str:
    return html.escape(text, quote=False)


def rofi_opt(key: str, val: str) -> None:
    sys.stdout.write(f"\0{key}\x1f{val}\n")


def rofi_row(display: str, info: str = "", icon: str = "", urgent: bool = False, active: bool = False) -> None:
    meta = []
    if icon:
        meta.append(f"icon\x1f{icon}")
    if info:
        meta.append(f"info\x1f{info}")
    if urgent:
        meta.append("urgent\x1ftrue")
    if active:
        meta.append("active\x1ftrue")
    if meta:
        sys.stdout.write(f"{display}\0" + "\x1f".join(meta) + "\n")
    else:
        sys.stdout.write(f"{display}\n")


def notify(title: str, body: str) -> None:
    if shutil.which("notify-send"):
        subprocess.Popen(
            ["notify-send", "-u", "normal", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )


def copy_text(text: str) -> None:
    if shutil.which("wl-copy"):
        subprocess.run(["wl-copy"], input=text.encode("utf-8"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif shutil.which("xclip"):
        subprocess.run(["xclip", "-selection", "clipboard"], input=text.encode("utf-8"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def spawn_detached(cmd: list[str]) -> None:
    subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def open_url(url: str) -> None:
    if not re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*://", url):
        url = "https://" + url.lstrip("/")
    spawn_detached(["xdg-open", url])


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
    if term in ("kitty", "foot", "alacritty", "konsole", "xterm"):
        spawn_detached([term, "-e", "sh", "-lc", shell_cmd])
    elif term == "ghostty":
        spawn_detached([term, "-e", "sh", "-lc", shell_cmd])
    elif term == "wezterm":
        spawn_detached([term, "start", "--", "sh", "-lc", shell_cmd])
    else:
        spawn_detached([term, "-e", "sh", "-lc", shell_cmd])


def fuzzy_score(query: str, text: str) -> int:
    q = query.strip().lower()
    if not q:
        return 1
    t = text.lower()
    if q == t:
        return 1000
    if t.startswith(q):
        return 800 - (len(t) - len(q))
    idx = t.find(q)
    if idx != -1:
        return 600 - idx * 2 - (len(t) - len(q)) // 4
    qi = 0
    score = 0
    last = -1
    for ti, ch in enumerate(t):
        if ch == q[qi]:
            score += 12 if ti == last + 1 else 4
            if ti == 0 or t[ti - 1] in " /_-.:":
                score += 6
            last = ti
            qi += 1
            if qi == len(q):
                return max(score, 1)
    return 0


def load_shell_config() -> dict:
    try:
        if SHELL_CFG.exists():
            return json.loads(SHELL_CFG.read_text(encoding="utf-8"))
    except Exception:
        pass
    return {}


# -----------------------------
# Smart Desktop App Search
# -----------------------------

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

    if APPS_CACHE.exists():
        try:
            cached = json.loads(APPS_CACHE.read_text(encoding="utf-8"))
            if cached.get("mtimes") == dir_mtimes:
                return cached.get("apps", [])
        except Exception:
            pass

    apps_by_id: dict[str, dict] = {}
    for d in reversed(app_dirs):  # higher priority user dirs override system dirs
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

            blob = f"{p.stem} {name} {generic} {exec_cmd} {cats} {kws} {comment}".lower()
            extra_aliases = []
            for pat, alias_words in APP_ALIASES:
                if re.search(pat, blob):
                    extra_aliases.append(alias_words)

            # Deduplicate searchable tags for display
            tag_parts = []
            if generic and generic.lower() != name.lower():
                tag_parts.append(generic)
            raw_tags = f"{cats} {kws} {' '.join(extra_aliases)}".lower().split()
            seen_t = set(name.lower().split())
            clean_tags = []
            for tok in raw_tags:
                tok = tok.strip(",;")
                if len(tok) > 1 and tok not in seen_t:
                    seen_t.add(tok)
                    clean_tags.append(tok)
                if len(clean_tags) >= 8:
                    break
            subtitle = " · ".join(tag_parts[:1] + clean_tags)
            apps_by_id[p.name] = {
                "id": p.name,
                "path": str(p),
                "name": name,
                "exec": exec_cmd,
                "icon": icon,
                "terminal": terminal,
                "subtitle": subtitle,
            }

    apps = sorted(apps_by_id.values(), key=lambda a: a["name"].lower())
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        APPS_CACHE.write_text(json.dumps({"mtimes": dir_mtimes, "apps": apps}), encoding="utf-8")
    except OSError:
        pass
    return apps


def launch_desktop_app(desktop_id: str) -> None:
    apps = {a["id"]: a for a in load_desktop_apps()}
    app = apps.get(desktop_id)
    if not app:
        return
    if shutil.which("gtk-launch"):
        spawn_detached(["gtk-launch", desktop_id])
        return
    cmd_str = re.sub(r"%[fFuUdDnNickvm]", "", app["exec"]).strip()
    try:
        parts = shlex.split(cmd_str)
    except ValueError:
        parts = ["sh", "-lc", cmd_str]
    if app.get("terminal"):
        spawn_detached([detect_terminal(), "-e", *parts])
    else:
        spawn_detached(parts)


# -----------------------------
# Calculator & Unit Converter
# -----------------------------

SAFE_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
    ast.USub: operator.neg,
    ast.UAdd: operator.pos,
}
SAFE_FUNCS = {
    "sqrt": math.sqrt,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "asin": math.asin,
    "acos": math.acos,
    "atan": math.atan,
    "log": math.log10,
    "ln": math.log,
    "log2": math.log2,
    "exp": math.exp,
    "abs": abs,
    "round": round,
    "floor": math.floor,
    "ceil": math.ceil,
    "fact": math.factorial,
    "factorial": math.factorial,
    "deg": math.degrees,
    "rad": math.radians,
}
SAFE_CONSTS = {"pi": math.pi, "e": math.e, "tau": math.tau}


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
        args = [safe_eval_node(a) for a in node.args]
        return SAFE_FUNCS[node.func.id](*args)
    raise ValueError("Unsupported expression")


def eval_math(expr: str) -> str | None:
    expr = expr.strip()
    if not expr:
        return None
    norm = expr.replace("^", "**").replace("×", "*").replace("÷", "/").replace(",", "")
    try:
        tree = ast.parse(norm, mode="eval")
        val = safe_eval_node(tree)
        if isinstance(val, float):
            if val.is_integer():
                return str(int(val))
            return f"{val:.10g}"
        return str(val)
    except Exception:
        pass
    if shutil.which("qalc"):
        try:
            res = subprocess.check_output(
                ["qalc", "-t", "-set", "mixed_units off", expr],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=3,
            ).strip()
            if res and "error" not in res.lower():
                return res.splitlines()[-1].strip()
        except Exception:
            pass
    return None


def load_json_list(path: Path) -> list:
    try:
        if path.exists():
            data = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(data, list):
                return data
    except Exception:
        pass
    return []


def save_json_list(path: Path, data: list) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    except OSError:
        pass


def show_calc_view(expr: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Calc")
    rofi_opt("data", "mode=calc")
    history = load_json_list(CALC_HIST_FILE)

    if expr.strip():
        res = eval_math(expr)
        if res is not None:
            copy_text(res)
            entry = {"expr": expr.strip(), "res": res}
            history = [entry] + [h for h in history if h.get("expr") != entry["expr"]][:19]
            save_json_list(CALC_HIST_FILE, history)
            rofi_opt("message", f"<b>{esc(expr.strip())}</b> = <b>{esc(res)}</b>  <span alpha='65%'>(copied to clipboard)</span>")
        else:
            rofi_opt("message", f"<span foreground='#F38BA8'>Could not evaluate:</span> {esc(expr)}")
    else:
        rofi_opt("message", "<span alpha='70%' size='small'>Type any expression (e.g. <b>25*45</b>, <b>sqrt(144)+2^3</b>) and press Enter</span>")

    for h in history:
        e_txt = h.get("expr", "")
        r_txt = h.get("res", "")
        rofi_row(
            f"<b>{esc(r_txt)}</b>   <span alpha='55%'>{esc(e_txt)}</span>",
            info=f"copy:{r_txt}",
            icon="accessories-calculator",
        )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


UNIT_FACTORS = {
    # Length -> meters
    "mm": ("len", 0.001, "mm"),
    "cm": ("len", 0.01, "cm"),
    "m": ("len", 1.0, "m"),
    "meter": ("len", 1.0, "m"),
    "meters": ("len", 1.0, "m"),
    "km": ("len", 1000.0, "km"),
    "kilometer": ("len", 1000.0, "km"),
    "kilometers": ("len", 1000.0, "km"),
    "in": ("len", 0.0254, "in"),
    "inch": ("len", 0.0254, "in"),
    "inches": ("len", 0.0254, "in"),
    "ft": ("len", 0.3048, "ft"),
    "foot": ("len", 0.3048, "ft"),
    "feet": ("len", 0.3048, "ft"),
    "yd": ("len", 0.9144, "yd"),
    "yard": ("len", 0.9144, "yd"),
    "yards": ("len", 0.9144, "yd"),
    "mi": ("len", 1609.344, "mi"),
    "mile": ("len", 1609.344, "mi"),
    "miles": ("len", 1609.344, "mi"),
    # Mass -> kg
    "mg": ("mass", 1e-6, "mg"),
    "g": ("mass", 0.001, "g"),
    "gram": ("mass", 0.001, "g"),
    "grams": ("mass", 0.001, "g"),
    "kg": ("mass", 1.0, "kg"),
    "kilogram": ("mass", 1.0, "kg"),
    "kilograms": ("mass", 1.0, "kg"),
    "oz": ("mass", 0.028349523125, "oz"),
    "ounce": ("mass", 0.028349523125, "oz"),
    "ounces": ("mass", 0.028349523125, "oz"),
    "lb": ("mass", 0.45359237, "lbs"),
    "lbs": ("mass", 0.45359237, "lbs"),
    "pound": ("mass", 0.45359237, "lbs"),
    "pounds": ("mass", 0.45359237, "lbs"),
    "ton": ("mass", 1000.0, "t"),
    "tonne": ("mass", 1000.0, "t"),
    # Speed -> m/s
    "mps": ("spd", 1.0, "m/s"),
    "m/s": ("spd", 1.0, "m/s"),
    "kph": ("spd", 1 / 3.6, "km/h"),
    "km/h": ("spd", 1 / 3.6, "km/h"),
    "kmh": ("spd", 1 / 3.6, "km/h"),
    "mph": ("spd", 0.44704, "mph"),
    "knot": ("spd", 0.514444, "knots"),
    "knots": ("spd", 0.514444, "knots"),
    # Data -> bytes (decimal & binary)
    "b": ("data", 1.0, "B"),
    "byte": ("data", 1.0, "B"),
    "bytes": ("data", 1.0, "B"),
    "kb": ("data", 1e3, "KB"),
    "mb": ("data", 1e6, "MB"),
    "gb": ("data", 1e9, "GB"),
    "tb": ("data", 1e12, "TB"),
    "kib": ("data", 1024.0, "KiB"),
    "mib": ("data", 1024.0 ** 2, "MiB"),
    "gib": ("data", 1024.0 ** 3, "GiB"),
    "tib": ("data", 1024.0 ** 4, "TiB"),
    # Time -> seconds
    "ms": ("time", 0.001, "ms"),
    "s": ("time", 1.0, "s"),
    "sec": ("time", 1.0, "s"),
    "min": ("time", 60.0, "min"),
    "mins": ("time", 60.0, "min"),
    "minute": ("time", 60.0, "min"),
    "minutes": ("time", 60.0, "min"),
    "h": ("time", 3600.0, "hr"),
    "hr": ("time", 3600.0, "hr"),
    "hrs": ("time", 3600.0, "hr"),
    "hour": ("time", 3600.0, "hr"),
    "hours": ("time", 3600.0, "hr"),
    "d": ("time", 86400.0, "days"),
    "day": ("time", 86400.0, "days"),
    "days": ("time", 86400.0, "days"),
    "wk": ("time", 604800.0, "weeks"),
    "week": ("time", 604800.0, "weeks"),
    "weeks": ("time", 604800.0, "weeks"),
    # Volume -> liters
    "ml": ("vol", 0.001, "mL"),
    "l": ("vol", 1.0, "L"),
    "liter": ("vol", 1.0, "L"),
    "liters": ("vol", 1.0, "L"),
    "gal": ("vol", 3.785411784, "gal"),
    "gallon": ("vol", 3.785411784, "gal"),
    "gallons": ("vol", 3.785411784, "gal"),
    # Area -> m^2
    "sqft": ("area", 0.09290304, "sq ft"),
    "sqm": ("area", 1.0, "m²"),
    "acre": ("area", 4046.8564224, "acres"),
    "acres": ("area", 4046.8564224, "acres"),
    "hectare": ("area", 10000.0, "ha"),
    "ha": ("area", 10000.0, "ha"),
}

TEMP_NAMES = {
    "c": "c", "degc": "c", "celsius": "c",
    "f": "f", "degf": "f", "fahrenheit": "f",
    "k": "k", "kelvin": "k",
}


def convert_units(query: str) -> str | None:
    q = query.strip()
    if not q:
        return None
    m = re.match(r"^\s*([+-]?\d+(?:\.\d+)?)\s*([a-zA-Z/°²]+)\s+(?:to|in|->|as)\s+([a-zA-Z/°²]+)\s*$", q, re.I)
    if m:
        val = float(m.group(1))
        src = m.group(2).lower().lstrip("°")
        dst = m.group(3).lower().lstrip("°")
        if src in TEMP_NAMES and dst in TEMP_NAMES:
            s, d = TEMP_NAMES[src], TEMP_NAMES[dst]
            c_val = val if s == "c" else ((val - 32.0) * 5.0 / 9.0 if s == "f" else val - 273.15)
            out = c_val if d == "c" else (c_val * 9.0 / 5.0 + 32.0 if d == "f" else c_val + 273.15)
            sym = {"c": "°C", "f": "°F", "k": "K"}[d]
            return f"{out:.6g} {sym}"
        if src in UNIT_FACTORS and dst in UNIT_FACTORS and UNIT_FACTORS[src][0] == UNIT_FACTORS[dst][0]:
            _, f_src, _ = UNIT_FACTORS[src]
            _, f_dst, label_dst = UNIT_FACTORS[dst]
            out = (val * f_src) / f_dst
            return f"{out:.8g} {label_dst}"

    if shutil.which("qalc"):
        try:
            res = subprocess.check_output(
                ["qalc", "-t", "-set", "mixed_units off", q],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=3,
            ).strip()
            if res and "error" not in res.lower():
                return res.splitlines()[-1].strip()
        except Exception:
            pass
    return None


def show_unit_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Unit")
    rofi_opt("data", "mode=unit")
    res = convert_units(query) if query.strip() else None
    if query.strip():
        if res:
            copy_text(res)
            rofi_opt("message", f"<b>{esc(query.strip())}</b>  →  <b>{esc(res)}</b>  <span alpha='65%'>(copied)</span>")
            rofi_row(f"<b>{esc(res)}</b>   <span alpha='60%'>Copy result again</span>", info=f"copy:{res}", icon="accessories-calculator")
        else:
            rofi_opt("message", f"<span foreground='#F38BA8'>Could not convert:</span> {esc(query)}")
    else:
        rofi_opt("message", "<span alpha='70%' size='small'>Examples: <b>10 km to miles</b> · <b>100 C to F</b> · <b>70 kg to lbs</b> · <b>5 GB to MiB</b></span>")

    for ex in ("10 km to miles", "100 C to F", "70 kg to lbs", "5 GB to MiB", "60 mph to km/h"):
        rofi_row(f"󰑭  Example: {esc(ex)}", info=f"act:unit:{ex}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Clipboard History
# -----------------------------

def show_clipboard_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Clipboard")
    rofi_opt("data", "mode=clip")
    if not shutil.which("cliphist"):
        rofi_opt("message", "cliphist is not installed.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    try:
        raw_lines = subprocess.check_output(["cliphist", "list"], text=True, stderr=subprocess.DEVNULL).splitlines()
    except Exception:
        raw_lines = []

    q = query.strip()
    rows = []
    for line in raw_lines[:150]:
        if "\t" not in line:
            continue
        cid, preview = line.split("\t", 1)
        clean = " ".join(preview.split())
        if len(clean) > 100:
            clean = clean[:97] + "..."
        if q and fuzzy_score(q, clean) <= 0:
            continue
        score = fuzzy_score(q, clean) if q else 1
        rows.append((score, cid, clean))

    if q:
        rows.sort(key=lambda r: -r[0])

    rofi_opt("message", f"<span alpha='70%' size='small'>{len(rows)} clipboard entries (Enter copies to clipboard)</span>")
    if not rows:
        rofi_row("No matching clipboard entries", info="nav:home")
    for _, cid, clean in rows:
        icon = "image-x-generic" if "binary data" in clean.lower() else "edit-paste"
        rofi_row(esc(clean), info=f"clip:{cid}", icon=icon)
    rofi_row("󰃢  Clear Clipboard History", info="act:clip-clear", urgent=True)
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def handle_clip_select(cid: str) -> None:
    try:
        data = subprocess.check_output(["cliphist", "decode", cid], stderr=subprocess.DEVNULL)
        subprocess.run(["wl-copy"], input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        notify("Clipboard", "Copied item to clipboard")
    except Exception:
        pass


# -----------------------------
# Emoji Picker
# -----------------------------

def load_emojis() -> list[tuple[str, str]]:
    if not EMOJI_FILE.exists():
        return []
    out = []
    for line in EMOJI_FILE.read_text(encoding="utf-8").splitlines():
        if "\t" in line:
            ch, kw = line.split("\t", 1)
            out.append((ch, kw))
    return out


def show_emoji_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Emoji")
    rofi_opt("data", "mode=emoji")
    emojis = load_emojis()
    q = query.lstrip(":").strip()
    if q.lower() == "emoji":
        q = ""

    matched = []
    for ch, kw in emojis:
        if q:
            sc = fuzzy_score(q, kw)
            if sc > 0:
                matched.append((sc, ch, kw))
        else:
            matched.append((1, ch, kw))

    if q:
        matched.sort(key=lambda x: -x[0])

    rofi_opt("message", f"<span alpha='70%' size='small'>{len(matched)} emojis matching '{esc(q) or 'all'}' (Enter copies emoji)</span>")
    for _, ch, kw in matched[:250]:
        rofi_row(f"{esc(ch)}   {esc(kw)}", info=f"emoji:{ch}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Command Runner
# -----------------------------

def list_path_commands() -> list[str]:
    cmds = set()
    for p in os.environ.get("PATH", "").split(":"):
        d = Path(p)
        if not d.is_dir():
            continue
        try:
            for item in d.iterdir():
                if os.access(item, os.X_OK) and item.is_file():
                    cmds.add(item.name)
        except OSError:
            pass
    return sorted(cmds)


def show_cmd_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Run >")
    rofi_opt("data", "mode=cmd")
    q = query.lstrip(">").strip()
    cmds = list_path_commands()
    if q:
        scored = [(fuzzy_score(q, c), c) for c in cmds]
        cmds = [c for s, c in sorted((x for x in scored if x[0] > 0), key=lambda x: -x[0])][:120]
    else:
        cmds = cmds[:150]
    rofi_opt("message", "<span alpha='70%' size='small'>Type &gt; cmd (e.g. <b>&gt; fastfetch</b>) to execute in terminal</span>")
    for c in cmds:
        rofi_row(f"  {esc(c)}", info=f"term:{c}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Dictionary
# -----------------------------

def show_dict_view(word: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Dict")
    rofi_opt("data", "mode=dict")
    w = word.strip()
    if not w:
        rofi_opt("message", "<span alpha='70%' size='small'>Type a word (e.g. <b>ephemeral</b>) to look up definitions</span>")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    url = f"https://api.dictionaryapi.dev/api/v2/entries/en/{urllib.parse.quote(w)}"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "waybar-arch-rofi/1.0"})
        with urllib.request.urlopen(req, timeout=4.5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        entry = data[0]
        phonetic = entry.get("phonetic") or next(
            (p.get("text", "") for p in entry.get("phonetics", []) if p.get("text")), ""
        )
        header = f"<b>{esc(entry.get('word', w))}</b>" + (f"  <span alpha='70%'>{esc(phonetic)}</span>" if phonetic else "")
        rofi_opt("message", header)
        count = 0
        for meaning in entry.get("meanings", []):
            pos = meaning.get("partOfSpeech", "")
            for df in meaning.get("definitions", [])[:3]:
                defn = df.get("definition", "")
                if not defn:
                    continue
                count += 1
                rofi_row(
                    f"<span alpha='65%'>[{esc(pos)}]</span> {esc(defn[:130])}",
                    info=f"copy:{w} ({pos}): {defn}",
                    icon="accessories-dictionary",
                )
                ex = df.get("example", "")
                if ex:
                    rofi_row(f"   <span alpha='55%'>e.g. \"{esc(ex[:120])}\"</span>", info=f"copy:{ex}")
            syns = meaning.get("synonyms", [])[:6]
            if syns:
                syn_str = ", ".join(syns)
                rofi_row(f"<span alpha='65%'>Synonyms:</span> {esc(syn_str)}", info=f"copy:{syn_str}")
        if count == 0:
            rofi_row(f"No definitions parsed for '{esc(w)}'", info="nav:home")
    except Exception:
        rofi_opt("message", f"<span foreground='#F38BA8'>Lookup failed for '{esc(w)}'</span>")

    rofi_row(f"󰖬  Open '{esc(w)}' on Wiktionary", info=f"url:https://en.wiktionary.org/wiki/{urllib.parse.quote(w)}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# World Clock
# -----------------------------

def format_tz_line(label: str, tz_name: str, local_now: datetime) -> str:
    tz = ZoneInfo(tz_name) if tz_name else local_now.tzinfo
    now = local_now.astimezone(tz)
    t_str = now.strftime("%I:%M %p · %H:%M")
    d_str = now.strftime("%a %b %d")
    off = now.utcoffset()
    diff_sec = (now.utcoffset() - local_now.utcoffset()).total_seconds() if (now.utcoffset() and local_now.utcoffset()) else 0
    off_hrs = (off.total_seconds() / 3600) if off else 0
    utc_str = f"UTC{off_hrs:+.1f}".replace(".0", "")
    diff_hrs = diff_sec / 3600
    diff_str = "same" if abs(diff_hrs) < 0.01 else (f"{diff_hrs:+.1f}h".replace(".0", ""))
    return f"<b>{esc(label)}</b>  ·  {esc(t_str)}  <span alpha='65%'>({esc(d_str)}, {esc(utc_str)}, {esc(diff_str)})</span>"


def show_time_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "World Clock")
    rofi_opt("data", "mode=time")
    local_now = datetime.now().astimezone()
    q = query.strip().lower()

    results = []
    if not q:
        for label, tz in DEFAULT_CITIES:
            results.append((label, tz))
    else:
        seen_tz = set()
        if q in CITY_TIMEZONES:
            tz = CITY_TIMEZONES[q]
            results.append((query.strip().title(), tz))
            seen_tz.add(tz)
        for city, tz in CITY_TIMEZONES.items():
            if tz not in seen_tz and fuzzy_score(q, city) >= 24:
                results.append((city.title(), tz))
                seen_tz.add(tz)
        for tz in sorted(available_timezones()):
            if tz in seen_tz:
                continue
            if fuzzy_score(q, tz.replace("_", " ")) >= 32:
                results.append((tz.split("/")[-1].replace("_", " "), tz))
                seen_tz.add(tz)
            if len(results) >= 20:
                break

    rofi_opt("message", f"Local: <b>{esc(local_now.strftime('%I:%M %p · %a %b %d'))}</b>")
    if not results:
        rofi_row(f"No matching city/timezone for '{esc(query)}'", info="nav:home")
    for label, tz in results[:20]:
        line = format_tz_line(label, tz, local_now)
        tz_obj = ZoneInfo(tz) if tz else local_now.tzinfo
        copy_val = f"{label}: {local_now.astimezone(tz_obj).strftime('%Y-%m-%d %H:%M (%Z)')}"
        rofi_row(line, info=f"copy:{copy_val}", icon="preferences-system-time")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# AI Search
# -----------------------------

def query_ai(question: str) -> tuple[str, str]:
    cfg = load_shell_config().get("ai", {})
    provider = str(cfg.get("provider", "auto")).lower()
    api_key = str(cfg.get("api_key", "")).strip()
    model = str(cfg.get("model", "")).strip()
    ollama_url = str(cfg.get("ollama_url", "http://127.0.0.1:11434")).rstrip("/")

    gemini_key = api_key if provider == "gemini" else os.environ.get("GEMINI_API_KEY", "") or (api_key if api_key.startswith("AIza") else "")
    openai_key = api_key if provider == "openai" else os.environ.get("OPENAI_API_KEY", "") or (api_key if api_key.startswith("sk-") else "")

    sys_prompt = "Answer concisely in 2-5 short plain-text sentences suitable for a quick launcher popup."

    if provider in ("auto", "gemini") and gemini_key:
        m = model or "gemini-2.5-flash"
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent?key={urllib.parse.quote(gemini_key)}"
        payload = json.dumps({"contents": [{"parts": [{"text": f"{sys_prompt}\n\nQuestion: {question}"}]}]}).encode("utf-8")
        try:
            req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=15) as r:
                d = json.loads(r.read().decode("utf-8"))
            txt = d["candidates"][0]["content"]["parts"][0]["text"].strip()
            return (f"Gemini ({m})", txt)
        except Exception as exc:
            return ("Gemini Error", str(exc))

    if provider in ("auto", "openai") and openai_key:
        m = model or "gpt-4o-mini"
        payload = json.dumps({
            "model": m,
            "messages": [
                {"role": "system", "content": sys_prompt},
                {"role": "user", "content": question},
            ],
            "max_tokens": 300,
        }).encode("utf-8")
        try:
            req = urllib.request.Request(
                "https://api.openai.com/v1/chat/completions",
                data=payload,
                headers={"Content-Type": "application/json", "Authorization": f"Bearer {openai_key}"},
            )
            with urllib.request.urlopen(req, timeout=15) as r:
                d = json.loads(r.read().decode("utf-8"))
            return (f"OpenAI ({m})", d["choices"][0]["message"]["content"].strip())
        except Exception as exc:
            return ("OpenAI Error", str(exc))

    # Try local Ollama daemon if running
    if provider in ("auto", "ollama"):
        try:
            with urllib.request.urlopen(f"{ollama_url}/api/tags", timeout=1.5) as r:
                tags = json.loads(r.read().decode("utf-8")).get("models", [])
            models = [t.get("name", "") for t in tags if t.get("name")]
            if models:
                chosen = model if model in models else models[0]
                payload = json.dumps({
                    "model": chosen,
                    "messages": [
                        {"role": "system", "content": sys_prompt},
                        {"role": "user", "content": question},
                    ],
                    "think": False,
                    "stream": False,
                }).encode("utf-8")
                req = urllib.request.Request(
                    f"{ollama_url}/api/chat",
                    data=payload,
                    headers={"Content-Type": "application/json"},
                )
                with urllib.request.urlopen(req, timeout=25) as r:
                    resp = json.loads(r.read().decode("utf-8"))
                txt = resp.get("message", {}).get("content", "").strip()
                txt = re.sub(r"<think>.*?</think>", "", txt, flags=re.DOTALL).strip()
                if txt:
                    return (f"Ollama ({chosen})", txt)
        except Exception:
            pass

    return ("", "")


def show_ai_view(question: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "AI Search")
    rofi_opt("data", "mode=ai")
    q = question.strip()
    if not q:
        rofi_opt("message", "<span alpha='70%' size='small'>Type <b>ai &lt;question&gt;</b> (uses local Ollama, Gemini/OpenAI key, or web AI)</span>")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    src, answer = query_ai(q)
    if answer:
        copy_text(answer)
        rofi_opt("message", f"<b>{esc(src)}</b> — <span alpha='75%'>{esc(q[:70])}</span>  <span alpha='55%'>(copied)</span>")
        for para in answer.splitlines():
            para = para.strip()
            if not para:
                continue
            for line in textwrap.wrap(para, width=78):
                rofi_row(esc(line), info=f"copy:{answer}")
        rofi_row("󰅍  Copy Full Answer Again", info=f"copy:{answer}")
    else:
        rofi_opt("message", "<span alpha='75%'>No local Ollama daemon running or API key configured — pick a web AI target:</span>")

    enc_q = urllib.parse.quote(q)
    rofi_row(f"󰚩  Ask ChatGPT: {esc(q[:55])}", info=f"url:https://chatgpt.com/?q={enc_q}")
    rofi_row(f"󰍉  Ask Perplexity: {esc(q[:55])}", info=f"url:https://www.perplexity.ai/search?q={enc_q}")
    rofi_row(f"󰭹  Ask Claude: {esc(q[:55])}", info=f"url:https://claude.ai/new?q={enc_q}")
    rofi_row(f"󰇥  Ask Google AI / Search: {esc(q[:55])}", info=f"url:https://www.google.com/search?udm=50&q={enc_q}")
    if shutil.which("ollama"):
        rofi_row(f"󰐊  Run in terminal via Ollama: {esc(q[:45])}", info=f"term:ollama run qwen3:latest {shlex.quote(q)}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Window Switcher (Hyprland)
# -----------------------------

def show_windows_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Windows")
    rofi_opt("data", "mode=win")
    if not shutil.which("hyprctl"):
        rofi_opt("message", "hyprctl not found.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return
    try:
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
    except Exception:
        clients = []
    q = query.strip()
    rows = []
    for c in clients:
        if not c.get("mapped"):
            continue
        ws = c.get("workspace", {}).get("name", "?")
        cls = c.get("class") or c.get("initialClass") or "App"
        title = c.get("title") or cls
        addr = c.get("address", "")
        text_blob = f"{cls} {title} {ws}"
        if q and fuzzy_score(q, text_blob) <= 0:
            continue
        sc = fuzzy_score(q, text_blob) if q else 1
        rows.append((sc, ws, cls, title, addr))
    if q:
        rows.sort(key=lambda r: -r[0])

    rofi_opt("message", f"<span alpha='70%' size='small'>{len(rows)} open windows</span>")
    for _, ws, cls, title, addr in rows:
        t_short = title[:65] + ("..." if len(title) > 65 else "")
        rofi_row(
            f"<span alpha='60%'>[{esc(str(ws))}]</span> <b>{esc(cls)}</b> · {esc(t_short)}",
            info=f"win:{addr}",
            icon=cls.lower(),
        )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# File Finder (fd)
# -----------------------------

def show_files_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Files")
    rofi_opt("data", "mode=files")
    q = query.strip()
    if not shutil.which("fd"):
        rofi_opt("message", "fd is not installed.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    cmd = ["fd", "--max-results", "120", "--hidden", "--exclude", ".git", "--exclude", "node_modules", "--exclude", "__pycache__"]
    if q:
        cmd.append(q)
    cmd.append(str(HOME))
    try:
        paths = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=3).splitlines()
    except Exception:
        paths = []

    rofi_opt("message", f"<span alpha='70%' size='small'>{len(paths)} files matching '{esc(q) or '*'}' in ~ (Enter opens)</span>")
    for raw_p in paths:
        p = Path(raw_p)
        try:
            rel = "~/" + str(p.relative_to(HOME))
        except ValueError:
            rel = raw_p
        icon = "folder" if p.is_dir() else "text-x-generic"
        rofi_row(esc(rel), info=f"file:{raw_p}", icon=icon)
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# System Monitor
# -----------------------------

def read_sys_stats() -> list[tuple[str, str]]:
    items = []
    # CPU load & cores
    try:
        load1, load5, load15 = os.getloadavg()
        cores = os.cpu_count() or 1
        items.append(("󰍛  CPU Load", f"{load1:.2f} / {load5:.2f} / {load15:.2f} ({cores} threads)"))
    except OSError:
        pass

    # CPU Temperature
    for tz in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
        try:
            t_type = (tz / "type").read_text().strip()
            t_val = int((tz / "temp").read_text().strip()) / 1000.0
            if any(k in t_type.lower() for k in ("x86_pkg", "k10temp", "cpu", "tctl", "acpitz")):
                items.append(("󰔏  Temperature", f"{t_val:.1f} °C ({t_type})"))
                break
        except Exception:
            pass

    # RAM & Swap
    try:
        mem = {}
        for line in Path("/proc/meminfo").read_text().splitlines():
            k, v = line.split(":", 1)
            mem[k] = int(v.strip().split()[0])
        tot = mem.get("MemTotal", 1) / 1024 / 1024
        avail = mem.get("MemAvailable", 0) / 1024 / 1024
        used = tot - avail
        pct = int((used / tot) * 100) if tot else 0
        sw_tot = mem.get("SwapTotal", 0) / 1024 / 1024
        sw_free = mem.get("SwapFree", 0) / 1024 / 1024
        items.append(("󰘚  Memory", f"{used:.2f} / {tot:.2f} GiB ({pct}%) · Swap {(sw_tot - sw_free):.1f}/{sw_tot:.1f} GiB"))
    except Exception:
        pass

    # Disk usage
    try:
        du = shutil.disk_usage("/")
        used_g = du.used / (1024 ** 3)
        tot_g = du.total / (1024 ** 3)
        pct = int((du.used / du.total) * 100) if du.total else 0
        items.append(("󰋊  Disk (/)", f"{used_g:.1f} / {tot_g:.1f} GiB ({pct}%)"))
    except OSError:
        pass

    # Battery & power profile
    for bat in sorted(Path("/sys/class/power_supply").glob("BAT*")):
        try:
            cap = (bat / "capacity").read_text().strip()
            st = (bat / "status").read_text().strip()
            prof = ""
            if shutil.which("powerprofilesctl"):
                prof = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip()
            items.append(("󰁹  Battery", f"{cap}% ({st})" + (f" · Profile: {prof}" if prof else "")))
            break
        except Exception:
            pass

    # Uptime
    try:
        up_s = float(Path("/proc/uptime").read_text().split()[0])
        hrs, rem = divmod(int(up_s), 3600)
        mins = rem // 60
        items.append(("󰥔  Uptime", f"{hrs}h {mins}m"))
    except Exception:
        pass

    # Top processes
    try:
        ps_out = subprocess.check_output(
            ["ps", "-eo", "comm,%cpu,%mem", "--sort=-%cpu", "--no-headers"],
            text=True,
            stderr=subprocess.DEVNULL,
        ).splitlines()[:5]
        for ln in ps_out:
            parts = ln.split()
            if len(parts) >= 3:
                items.append((f"󰒓  {parts[0]}", f"CPU {parts[1]}% · MEM {parts[2]}%"))
    except Exception:
        pass
    return items


def show_sys_view() -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "System")
    rofi_opt("data", "mode=sys")
    rofi_opt("message", "<span alpha='70%' size='small'>Live hardware & top processes snapshot</span>")
    for label, val in read_sys_stats():
        rofi_row(f"<b>{esc(label)}:</b>  {esc(val)}", info=f"copy:{label}: {val}")
    if shutil.which("btop"):
        rofi_row("  Open Interactive btop Monitor", info="term:btop")
    if shutil.which("powerprofilesctl"):
        rofi_row("󰾅  Cycle Power Profile", info="act:cycle-profile")
    rofi_row("󰑐  Refresh Stats", info="act:sys")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Wi-Fi Manager (nmcli)
# -----------------------------

def show_wifi_view(status_msg: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Wi-Fi")
    rofi_opt("data", "mode=wifi")
    if not shutil.which("nmcli"):
        rofi_opt("message", "nmcli (NetworkManager) is not installed.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    radio = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, stderr=subprocess.DEVNULL).strip()
    rofi_opt("message", status_msg or f"Wi-Fi Radio: <b>{esc(radio)}</b> (select network to connect/disconnect)")
    rofi_row(
        f"󰤨  Turn Wi-Fi {'OFF' if radio == 'enabled' else 'ON'}",
        info=f"act:wifi-radio:{'off' if radio == 'enabled' else 'on'}",
    )
    rofi_row("󰑐  Rescan Networks", info="act:wifi-rescan")

    if radio == "enabled":
        try:
            raw = subprocess.check_output(
                ["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL,BARS", "dev", "wifi", "list"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=4,
            ).splitlines()
        except Exception:
            raw = []
        seen_ssid = set()
        for ln in raw:
            parts = ln.split(":")
            if len(parts) < 5:
                continue
            in_use, ssid, sec, sig, bars = parts[0], parts[1], parts[2], parts[3], parts[4]
            if not ssid or ssid in seen_ssid:
                continue
            seen_ssid.add(ssid)
            active = (in_use == "*")
            badge = "<b>Connected</b> · " if active else ""
            sec_txt = sec or "Open"
            rofi_row(
                f"{esc(bars)}  {badge}{esc(ssid)}  <span alpha='60%'>({esc(sig)}% · {esc(sec_txt)})</span>",
                info=f"wifi:{'disconnect' if active else 'connect'}:{sec_txt}:{ssid}",
                active=active,
            )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def handle_wifi_action(payload: str) -> None:
    # payload: connect|disconnect:sec:ssid
    parts = payload.split(":", 2)
    if len(parts) < 3:
        return
    action, sec, ssid = parts
    if action == "disconnect":
        subprocess.run(["nmcli", "dev", "disconnect", "wlan0"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["nmcli", "con", "down", "id", ssid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_wifi_view(f"Disconnected from <b>{esc(ssid)}</b>")
        return

    # Try saved connection first
    res = subprocess.run(["nmcli", "dev", "wifi", "connect", ssid], capture_output=True, text=True)
    if res.returncode == 0:
        notify("Wi-Fi", f"Connected to {ssid}")
        show_wifi_view(f"Connected to <b>{esc(ssid)}</b>")
        return

    if sec.lower() != "open" and sec != "--":
        pw = subprocess.run(
            ["rofi", "-dmenu", "-password", "-p", f"Password ({ssid})"],
            capture_output=True,
            text=True,
        )
        passwd = pw.stdout.strip()
        if passwd:
            res2 = subprocess.run(
                ["nmcli", "dev", "wifi", "connect", ssid, "password", passwd],
                capture_output=True,
                text=True,
            )
            if res2.returncode == 0:
                notify("Wi-Fi", f"Connected to {ssid}")
                show_wifi_view(f"Connected to <b>{esc(ssid)}</b>")
                return
            show_wifi_view(f"<span foreground='#F38BA8'>Failed to connect to {esc(ssid)}</span>")
            return
    show_wifi_view(f"<span foreground='#F38BA8'>Connection failed for {esc(ssid)}</span>")


# -----------------------------
# Quick Notes
# -----------------------------

def show_notes_view(new_note: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Notes")
    rofi_opt("data", "mode=note")
    notes = load_json_list(NOTES_FILE)
    if new_note.strip():
        notes.insert(0, {
            "text": new_note.strip(),
            "ts": datetime.now().strftime("%Y-%m-%d %H:%M"),
        })
        save_json_list(NOTES_FILE, notes)
        copy_text(new_note.strip())
        rofi_opt("message", f"Saved note: <b>{esc(new_note.strip()[:70])}</b>")
    else:
        rofi_opt("message", f"<span alpha='70%' size='small'>{len(notes)} quick notes — type text &amp; press Enter to add, or select to copy</span>")

    for idx, item in enumerate(notes):
        txt = item.get("text", "")
        ts = item.get("ts", "")
        rofi_row(
            f"󰠮  {esc(txt)}  <span alpha='50%' size='small'>({esc(ts)})</span>",
            info=f"copy:{txt}",
        )
        rofi_row(
            f"   <span alpha='55%' size='small'>󰆴 Delete note #{idx + 1}: {esc(txt[:45])}</span>",
            info=f"note-del:{idx}",
        )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Power Menu
# -----------------------------

def run_power_action(act: str) -> None:
    a = act.strip().lower()
    if a in ("lock",):
        if LOCK_SCRIPT.exists():
            spawn_detached(["bash", str(LOCK_SCRIPT)])
        else:
            spawn_detached(["loginctl", "lock-session"])
    elif a in ("suspend", "sleep"):
        spawn_detached(["systemctl", "suspend"])
    elif a in ("hibernate",):
        spawn_detached(["systemctl", "hibernate"])
    elif a in ("logout", "exit"):
        if shutil.which("hyprctl"):
            spawn_detached(["hyprctl", "dispatch", "exit"])
        else:
            spawn_detached(["loginctl", "terminate-user", os.environ.get("USER", "")])
    elif a in ("reboot", "restart"):
        spawn_detached(["systemctl", "reboot"])
    elif a in ("shutdown", "poweroff", "halt"):
        spawn_detached(["systemctl", "poweroff"])


def show_power_view() -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Power")
    rofi_opt("data", "mode=power")
    rofi_opt("message", "<span alpha='70%' size='small'>Choose a system power action</span>")
    for label, act, urg in (
        ("󰌾  Lock Screen", "lock", False),
        ("󰤄  Suspend / Sleep", "suspend", False),
        ("󰒲  Hibernate", "hibernate", False),
        ("󰍃  Logout Hyprland", "logout", False),
        ("󰜉  Reboot System", "reboot", True),
        ("󰐥  Shutdown System", "shutdown", True),
    ):
        rofi_row(label, info=f"power:{act}", urgent=urg)
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Main Home List & Query Dispatcher
# -----------------------------

def show_home() -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Search")
    rofi_opt("data", "mode=home")
    rofi_opt(
        "message",
        "<span alpha='70%' size='small'><b>=</b>math · <b>calc</b> · <b>clip</b> · <b>:</b>emoji · <b>&gt;</b>cmd · <b>g</b>/<b>yt</b>/<b>gh</b>/<b>wiki</b>/<b>web</b>/<b>dict</b>/<b>unit</b>/<b>time</b>/<b>ai</b>/<b>win</b>/<b>find</b>/<b>sys</b>/<b>wifi</b>/<b>note</b>/<b>power</b></span>",
    )

    for app in load_desktop_apps():
        sub = f"  <span alpha='50%' size='x-small'>({esc(app['subtitle'])})</span>" if app["subtitle"] else ""
        rofi_row(f"{esc(app['name'])}{sub}", info=f"app:{app['id']}", icon=app["icon"])

    # Quick interactive triggers at the end (still reachable instantly via fuzzy search or Enter)
    quick_tools = [
        ("󰃬  Calculator  <span alpha='55%' size='small'>(= 25*45 or calc 45*23)</span>", "act:calc", "accessories-calculator"),
        ("󰅍  Clipboard History  <span alpha='55%' size='small'>(clip)</span>", "act:clip", "edit-paste"),
        ("󰞅  Emoji Search  <span alpha='55%' size='small'>(:emoji or :fire)</span>", "act:emoji", "face-smile"),
        ("  Command Search  <span alpha='55%' size='small'>(&gt; fastfetch)</span>", "act:cmd", "utilities-terminal"),
        ("󰑭  Unit Converter  <span alpha='55%' size='small'>(unit 10 km to miles)</span>", "act:unit:", "accessories-calculator"),
        ("󰥔  World Clock  <span alpha='55%' size='small'>(time Tokyo)</span>", "act:time", "preferences-system-time"),
        ("󰗊  Dictionary  <span alpha='55%' size='small'>(dict ephemeral)</span>", "act:dict", "accessories-dictionary"),
        ("󰚩  AI Search  <span alpha='55%' size='small'>(ai question)</span>", "act:ai", "system-search"),
        ("󱂬  Window Switcher  <span alpha='55%' size='small'>(win)</span>", "act:win", "preferences-system-windows"),
        ("󰈞  File Finder  <span alpha='55%' size='small'>(find query)</span>", "act:files", "system-file-manager"),
        ("󰍛  System Monitor  <span alpha='55%' size='small'>(sys)</span>", "act:sys", "utilities-system-monitor"),
        ("󰤨  Wi-Fi Manager  <span alpha='55%' size='small'>(wifi)</span>", "act:wifi", "network-wireless"),
        ("󰠮  Quick Notes  <span alpha='55%' size='small'>(note buy coffee)</span>", "act:note", "accessories-text-editor"),
        ("󰐥  Power Menu  <span alpha='55%' size='small'>(power)</span>", "act:power", "system-shutdown"),
    ]
    for label, info, icon in quick_tools:
        rofi_row(label, info=info, icon=icon)


EXPLICIT_TRIGGER_RE = re.compile(
    r"^(?:=|>|:|(?:g|yt|gh|wiki|web|dict|unit|calc|time|power|ai|win|find|fd|note|notes|clip)(?:\s+.*)?$|sys$|wifi$)",
    re.I,
)


def dispatch_trigger(query: str) -> bool:
    q = query.strip()
    if not q:
        return False

    if q.startswith("="):
        show_calc_view(q[1:])
        return True
    if q.startswith(">"):
        cmd = q[1:].strip()
        if cmd:
            run_in_terminal(cmd)
        else:
            show_cmd_view()
        return True
    if q.startswith(":"):
        show_emoji_view(q[1:])
        return True

    parts = q.split(None, 1)
    head = parts[0].lower()
    arg = parts[1].strip() if len(parts) > 1 else ""

    if head == "g" and arg:
        open_url(f"https://www.google.com/search?q={urllib.parse.quote(arg)}")
        return True
    if head == "yt" and arg:
        open_url(f"https://www.youtube.com/results?search_query={urllib.parse.quote(arg)}")
        return True
    if head == "gh" and arg:
        open_url(f"https://github.com/search?q={urllib.parse.quote(arg)}")
        return True
    if head == "wiki" and arg:
        open_url(f"https://en.wikipedia.org/wiki/Special:Search?search={urllib.parse.quote(arg)}")
        return True
    if head == "web" and arg:
        open_url(arg)
        return True
    if head == "calc":
        show_calc_view(arg)
        return True
    if head == "unit":
        show_unit_view(arg)
        return True
    if head == "dict":
        show_dict_view(arg)
        return True
    if head == "time":
        show_time_view(arg)
        return True
    if head == "clip":
        show_clipboard_view(arg)
        return True
    if head == "ai":
        show_ai_view(arg)
        return True
    if head == "win":
        show_windows_view(arg)
        return True
    if head in ("find", "fd"):
        show_files_view(arg)
        return True
    if head == "sys" and not arg:
        show_sys_view()
        return True
    if head == "wifi" and not arg:
        show_wifi_view()
        return True
    if head in ("note", "notes"):
        show_notes_view(arg)
        return True
    if head == "power":
        if arg:
            run_power_action(arg)
        else:
            show_power_view()
        return True

    return False


def dispatch_info(info: str) -> None:
    if info == "nav:home":
        show_home()
    elif info.startswith("app:"):
        launch_desktop_app(info[4:])
    elif info.startswith("copy:"):
        val = info[5:]
        copy_text(val)
        notify("Copied", val[:120])
    elif info.startswith("url:"):
        open_url(info[4:])
    elif info.startswith("term:"):
        run_in_terminal(info[5:])
    elif info.startswith("clip:"):
        handle_clip_select(info[5:])
    elif info.startswith("emoji:"):
        em = info[6:]
        copy_text(em)
        notify("Emoji Copied", em)
    elif info.startswith("win:"):
        if shutil.which("hyprctl"):
            spawn_detached(["hyprctl", "dispatch", "focuswindow", f"address:{info[4:]}"])
    elif info.startswith("file:"):
        spawn_detached(["xdg-open", info[5:]])
    elif info.startswith("power:"):
        run_power_action(info[6:])
    elif info.startswith("wifi:"):
        handle_wifi_action(info[5:])
    elif info.startswith("note-del:"):
        idx = int(info[9:])
        notes = load_json_list(NOTES_FILE)
        if 0 <= idx < len(notes):
            notes.pop(idx)
            save_json_list(NOTES_FILE, notes)
        show_notes_view()
    elif info == "act:calc":
        show_calc_view()
    elif info.startswith("act:unit:"):
        show_unit_view(info[9:])
    elif info == "act:clip":
        show_clipboard_view()
    elif info == "act:clip-clear":
        if shutil.which("cliphist"):
            subprocess.run(["cliphist", "wipe"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_clipboard_view()
    elif info == "act:emoji":
        show_emoji_view()
    elif info == "act:cmd":
        show_cmd_view()
    elif info == "act:dict":
        show_dict_view()
    elif info == "act:time":
        show_time_view()
    elif info == "act:ai":
        show_ai_view()
    elif info == "act:win":
        show_windows_view()
    elif info == "act:files":
        show_files_view()
    elif info == "act:sys":
        show_sys_view()
    elif info == "act:cycle-profile":
        if shutil.which("powerprofilesctl"):
            cur = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip()
            order = ["power-saver", "balanced", "performance"]
            nxt = order[(order.index(cur) + 1) % len(order)] if cur in order else "balanced"
            subprocess.run(["powerprofilesctl", "set", nxt], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_sys_view()
    elif info == "act:wifi":
        show_wifi_view()
    elif info.startswith("act:wifi-radio:"):
        subprocess.run(["nmcli", "radio", "wifi", info[15:]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_wifi_view()
    elif info == "act:wifi-rescan":
        subprocess.run(["nmcli", "dev", "wifi", "rescan"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_wifi_view("Rescanned Wi-Fi networks")
    elif info == "act:note":
        show_notes_view()
    elif info == "act:power":
        show_power_view()


def dispatch_submode_input(mode: str, text: str) -> None:
    if mode == "calc":
        show_calc_view(text)
    elif mode == "unit":
        show_unit_view(text)
    elif mode == "clip":
        show_clipboard_view(text)
    elif mode == "emoji":
        show_emoji_view(text)
    elif mode == "cmd":
        run_in_terminal(text)
    elif mode == "dict":
        show_dict_view(text)
    elif mode == "time":
        show_time_view(text)
    elif mode == "ai":
        show_ai_view(text)
    elif mode == "win":
        show_windows_view(text)
    elif mode == "files":
        show_files_view(text)
    elif mode == "note":
        show_notes_view(text)
    elif mode == "power":
        run_power_action(text)
    else:
        if not dispatch_trigger(text):
            open_url(f"https://www.google.com/search?q={urllib.parse.quote(text)}")


def main() -> None:
    # Support direct `--mode <clip|emoji|files|calc>` for Rofi top mode-switcher tabs
    args = sys.argv[1:]
    fixed_mode = ""
    if len(args) >= 2 and args[0] == "--mode":
        fixed_mode = args[1]
        args = args[2:]

    retv = int(os.environ.get("ROFI_RETV", "0") or "0")
    info = os.environ.get("ROFI_INFO", "")
    data = os.environ.get("ROFI_DATA", "")
    raw_input = os.environ.get("ROFI_INPUT", "").strip()
    arg_text = " ".join(args).strip()

    cur_mode = "home"
    if data.startswith("mode="):
        cur_mode = data[5:]
    elif fixed_mode:
        cur_mode = fixed_mode

    if retv == 0:
        if fixed_mode == "clip":
            show_clipboard_view()
        elif fixed_mode == "emoji":
            show_emoji_view()
        elif fixed_mode == "files":
            show_files_view()
        elif fixed_mode == "calc":
            show_calc_view()
        else:
            show_home()
        return

    # Ensure explicit trigger queries (e.g. "sys", "wifi", "g arch", "=2+2") override fuzzy app hits on Return
    if retv == 1 and info.startswith("app:") and raw_input and EXPLICIT_TRIGGER_RE.match(raw_input):
        if dispatch_trigger(raw_input):
            return

    if retv == 1:
        if info:
            dispatch_info(info)
        elif raw_input and dispatch_trigger(raw_input):
            return
        return

    if retv == 2:
        typed = raw_input or arg_text
        if not typed:
            show_home()
            return
        if dispatch_trigger(typed):
            return
        dispatch_submode_input(cur_mode, typed)


if __name__ == "__main__":
    main()
