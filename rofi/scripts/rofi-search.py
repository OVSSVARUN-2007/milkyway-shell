#!/usr/bin/env python3
"""Unified Rofi Omni Search & Launcher Engine for Milkyway Shell.

Features:
- Smart Fuzzy App Search (name, generic, categories, keywords, domain aliases, frecency)
- Inline Calculator (= / calc) & Unit Converter (unit)
- Clipboard History (clip) with text/image decode & delete
- Offline Fuzzy Emoji Picker (:emoji / :fire) across 1,700+ emojis
- Terminal Command Runner (> cmd) & Manpage Reader (man cmd)
- Web & Quick Triggers (g, yt, gh, wiki, web), Dictionary (dict), Bookmarks (bm)
- World Clock (time), Color Converter (color), Theme Switcher (theme)
- AI Search (ai: Gemini / OpenAI / Ollama / Web fallback)
- Hyprland Window Switcher (win), fd File Finder (find / fd), Path browser (~/ or /)
- System Monitor (sys), Process Killer (kill), Wi-Fi Manager (wifi), Bluetooth (bt)
- Quick Notes (note), Screenshot (shot), Timer (timer), Power Menu (power)
"""

from __future__ import annotations

import ast
import colorsys
from datetime import datetime
import html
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
REPO_ROOT = SCRIPT_DIR.parent.parent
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
EMOJI_FILE = SCRIPT_DIR / "emojis.tsv"
APPS_CACHE = CACHE_DIR / "rofi-apps-cache.json"
FRECENCY_FILE = CACHE_DIR / "rofi-frecency.json"
CALC_HIST_FILE = CACHE_DIR / "rofi-calc-history.json"
AI_HIST_FILE = CACHE_DIR / "ai-history.json"
NOTES_FILE = DATA_DIR / "notes.json"
BOOKMARKS_FILE = DATA_DIR / "bookmarks.json"
LOCK_SCRIPT = CFG_DIR / "lock" / "lock.sh"
WAYBAR_DIR = CFG_DIR / "waybar"
EWW_SCRIPTS = CFG_DIR / "eww" / "scripts"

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
    u = url.strip()
    if not re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*://", u):
        u = "https://" + u.lstrip("/")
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
    data = load_json_obj(SHELL_CFG, {})
    return data if isinstance(data, dict) else {}


# -----------------------------
# Smart Desktop App Search + Frecency
# -----------------------------

def load_frecency() -> dict[str, int]:
    d = load_json_obj(FRECENCY_FILE, {})
    return d if isinstance(d, dict) else {}


def bump_frecency(desktop_id: str) -> None:
    freq = load_frecency()
    freq[desktop_id] = int(freq.get(desktop_id, 0)) + 1
    save_json_obj(FRECENCY_FILE, freq)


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
    if isinstance(cached, dict) and cached.get("mtimes") == dir_mtimes and isinstance(cached.get("apps"), list):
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

                blob = f"{p.stem} {name} {generic} {exec_cmd} {cats} {kws} {comment}".lower()
                extra_aliases = [aw for pat, aw in APP_ALIASES if re.search(pat, blob)]

                tag_parts = [generic] if (generic and generic.lower() != name.lower()) else []
                seen_t = set(name.lower().split())
                clean_tags = []
                for tok in f"{cats} {kws} {' '.join(extra_aliases)}".lower().split():
                    tok = tok.strip(",;")
                    if len(tok) > 1 and tok not in seen_t:
                        seen_t.add(tok)
                        clean_tags.append(tok)
                    if len(clean_tags) >= 8:
                        break
                apps_by_id[p.name] = {
                    "id": p.name,
                    "path": str(p),
                    "name": name,
                    "exec": exec_cmd,
                    "icon": icon,
                    "terminal": terminal,
                    "subtitle": " · ".join(tag_parts[:1] + clean_tags),
                }

        apps = list(apps_by_id.values())
        save_json_obj(APPS_CACHE, {"mtimes": dir_mtimes, "apps": apps})

    freq = load_frecency()
    apps.sort(key=lambda a: (-int(freq.get(a["id"], 0)), a["name"].lower()))
    return apps


def launch_desktop_app(desktop_id: str) -> None:
    apps = {a["id"]: a for a in load_desktop_apps()}
    app = apps.get(desktop_id)
    if not app:
        return
    bump_frecency(desktop_id)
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
    "sqrt": math.sqrt, "sin": math.sin, "cos": math.cos, "tan": math.tan,
    "asin": math.asin, "acos": math.acos, "atan": math.atan,
    "log": math.log10, "ln": math.log, "log2": math.log2, "exp": math.exp,
    "abs": abs, "round": round, "floor": math.floor, "ceil": math.ceil,
    "fact": math.factorial, "factorial": math.factorial,
    "deg": math.degrees, "rad": math.radians,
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
        return SAFE_FUNCS[node.func.id](*(safe_eval_node(a) for a in node.args))
    raise ValueError("Unsupported expression")


def eval_math_rich(expr: str) -> dict | None:
    expr = expr.strip()
    if not expr:
        return None
    if _math_engine is not None:
        res = _math_engine.evaluate_math_query(expr)
        if res is not None:
            return res

    # Support "20% of 150"
    m_pct = re.match(r"^\s*([+-]?\d+(?:\.\d+)?)\s*%\s+of\s+([+-]?\d+(?:\.\d+)?)\s*$", expr, re.I)
    if m_pct:
        val = (float(m_pct.group(1)) / 100.0) * float(m_pct.group(2))
        ans = str(int(val)) if val.is_integer() else f"{val:.10g}"
        return {"answer": ans, "subtitle": f"{m_pct.group(1)}% of {m_pct.group(2)}", "badge": "Math", "preview": ans}

    norm = expr.replace("^", "**").replace("×", "*").replace("÷", "/").replace(",", "")
    try:
        val = safe_eval_node(ast.parse(norm, mode="eval"))
        ans = (str(int(val)) if val.is_integer() else f"{val:.10g}") if isinstance(val, float) else str(val)
        return {"answer": ans, "subtitle": expr, "badge": "Math", "preview": ans}
    except Exception:
        pass
    if shutil.which("qalc"):
        try:
            res = subprocess.check_output(["qalc", "-t", expr], text=True, stderr=subprocess.DEVNULL, timeout=3).strip()
            if res and "error" not in res.lower():
                ans = res.splitlines()[-1].strip()
                return {"answer": ans, "subtitle": expr, "badge": "Qalc", "preview": ans}
        except Exception:
            pass
    return None


def eval_math(expr: str) -> str | None:
    r = eval_math_rich(expr)
    if r and not str(r.get("answer", "")).startswith("Math error:"):
        return str(r["answer"])
    return None


def show_calc_view(expr: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Calc")
    rofi_opt("data", "mode=calc")
    history = load_json_obj(CALC_HIST_FILE, [])
    if not isinstance(history, list):
        history = []

    if expr.strip():
        rich = eval_math_rich(expr)
        res = str(rich["answer"]) if (rich and not str(rich.get("answer", "")).startswith("Math error:")) else None
        if res is not None:
            copy_text(res)
            entry = {"expr": expr.strip(), "res": res}
            history = [entry] + [h for h in history if h.get("expr") != entry["expr"]][:24]
            save_json_obj(CALC_HIST_FILE, history)
            badge = esc(str((rich or {}).get("badge") or "Math"))
            sub = esc(str((rich or {}).get("subtitle") or expr.strip()))
            rofi_opt("message", f"<b>[{badge}] {esc(res)}</b>  <span alpha='65%'>({sub} · copied)</span>")
            rofi_row(f"<b>= {esc(res)}</b>   <span alpha='60%'>Copy result ({sub})</span>", info=f"copy:{res}", icon="accessories-calculator", active=True)
            for s_lbl, s_val in (rich or {}).get("sub_items") or []:
                rofi_row(f"<b>{esc(str(s_lbl))}:</b> {esc(str(s_val))}   <span alpha='55%'>Copy</span>", info=f"copy:{s_val}", icon="accessories-calculator")
        elif rich:
            rofi_opt("message", f"<span foreground='#F38BA8'>{esc(str(rich['answer']))}</span>")
        else:
            rofi_opt("message", f"<span foreground='#F38BA8'>Could not evaluate:</span> {esc(expr)}")
    else:
        rofi_opt("message", "<span alpha='75%' size='small'>Try: <b>integral of x^2</b> · <b>det([[1,2],[3,4]])</b> · <b>triangle (0,0),(4,0),(0,3)</b> · <b>25*45</b></span>")

    for h in history:
        e_txt, r_txt = h.get("expr", ""), h.get("res", "")
        if expr.strip() and e_txt == expr.strip():
            continue
        rofi_row(f"<b>{esc(r_txt)}</b>   <span alpha='55%'>{esc(e_txt)}</span>", info=f"copy:{r_txt}", icon="accessories-calculator")
    if history:
        rofi_row("󰃢  Clear Calculator History", info="act:calc-clear", urgent=True)
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


UNIT_FACTORS = {
    "mm": ("len", 0.001, "mm"), "cm": ("len", 0.01, "cm"), "m": ("len", 1.0, "m"),
    "meter": ("len", 1.0, "m"), "meters": ("len", 1.0, "m"),
    "km": ("len", 1000.0, "km"), "kilometer": ("len", 1000.0, "km"), "kilometers": ("len", 1000.0, "km"),
    "in": ("len", 0.0254, "in"), "inch": ("len", 0.0254, "in"), "inches": ("len", 0.0254, "in"),
    "ft": ("len", 0.3048, "ft"), "foot": ("len", 0.3048, "ft"), "feet": ("len", 0.3048, "ft"),
    "yd": ("len", 0.9144, "yd"), "yard": ("len", 0.9144, "yd"), "yards": ("len", 0.9144, "yd"),
    "mi": ("len", 1609.344, "mi"), "mile": ("len", 1609.344, "mi"), "miles": ("len", 1609.344, "mi"),
    "nmi": ("len", 1852.0, "nmi"),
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
    "kib": ("data", 1024.0, "KiB"), "mib": ("data", 1024.0 ** 2, "MiB"), "gib": ("data", 1024.0 ** 3, "GiB"), "tib": ("data", 1024.0 ** 4, "TiB"),
    "kbps": ("rate", 1e3, "Kbps"), "mbps": ("rate", 1e6, "Mbps"), "gbps": ("rate", 1e9, "Gbps"),
    "mb/s": ("rate", 8e6, "MB/s"), "gb/s": ("rate", 8e9, "GB/s"),
    "ms": ("time", 0.001, "ms"), "s": ("time", 1.0, "s"), "sec": ("time", 1.0, "s"),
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
            out = (val * UNIT_FACTORS[src][1]) / UNIT_FACTORS[dst][1]
            return f"{out:.8g} {UNIT_FACTORS[dst][2]}"

    if shutil.which("qalc"):
        try:
            res = subprocess.check_output(["qalc", "-t", q], text=True, stderr=subprocess.DEVNULL, timeout=3).strip()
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
            rofi_opt("message", f"<b>{esc(query.strip())}  →  {esc(res)}</b>  <span alpha='65%'>(copied)</span>")
            rofi_row(f"<b>{esc(res)}</b>   <span alpha='60%'>Copy result again</span>", info=f"copy:{res}", icon="accessories-calculator", active=True)
        else:
            rofi_opt("message", f"<span foreground='#F38BA8'>Could not convert:</span> {esc(query)}")
    else:
        rofi_opt("message", "<span alpha='75%' size='small'>Type e.g. <b>10 km to miles</b> · <b>100 C to F</b> · <b>70 kg to lbs</b> · <b>1 Gbps to MB/s</b></span>")

    for ex in ("10 km to miles", "100 C to F", "70 kg to lbs", "5 GB to MiB", "100 Mbps to MB/s", "60 mph to km/h"):
        rofi_row(f"󰑭  {esc(ex)}", info=f"act:unit:{ex}")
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
    for line in raw_lines[:500]:
        if "\t" not in line:
            continue
        cid, preview = line.split("\t", 1)
        clean = " ".join(preview.split())
        if len(clean) > 105:
            clean = clean[:102] + "..."
        if q and fuzzy_score(q, clean) <= 0:
            continue
        rows.append((fuzzy_score(q, clean) if q else 1, cid, clean))

    if q:
        rows.sort(key=lambda r: -r[0])

    rofi_opt("message", f"<span alpha='75%' size='small'>{len(rows)} clipboard entries (Enter copies to clipboard)</span>")
    if not rows:
        rofi_row("No matching clipboard entries", info="nav:home")
    for _, cid, clean in rows:
        icon = "image-x-generic" if "binary data" in clean.lower() else "edit-paste"
        rofi_row(esc(clean), info=f"clip:{cid}", icon=icon)
    rofi_row("󰃢  Wipe Clipboard History", info="act:clip-clear", urgent=True)
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def handle_clip_select(cid: str) -> None:
    try:
        data = subprocess.check_output(["cliphist", "decode", cid], stderr=subprocess.DEVNULL)
        subprocess.run(["wl-copy"], input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        notify("Clipboard", "Copied item to clipboard")
    except Exception:
        pass


# -----------------------------
# Emoji Picker (No truncation!)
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

    rofi_opt("message", f"<span alpha='75%' size='small'>{len(matched)} emojis (type to fuzzy-filter · Enter copies emoji)</span>")
    for _, ch, kw in matched:
        rofi_row(f"{esc(ch)}   {esc(kw)}", info=f"emoji:{ch}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Command Runner & Manpages
# -----------------------------

def list_path_commands() -> list[str]:
    cmds = set()
    for p in os.environ.get("PATH", "").split(":"):
        d = Path(p)
        if not d.is_dir():
            continue
        try:
            for item in d.iterdir():
                if item.is_file() and os.access(item, os.X_OK):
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
        cmds = [c for s, c in sorted((x for x in scored if x[0] > 0), key=lambda x: -x[0])]
    rofi_opt("message", f"<span alpha='75%' size='small'>{len(cmds)} commands — type <b>&gt; cmd</b> to run in {esc(detect_terminal())}</span>")
    for c in cmds:
        rofi_row(f"  {esc(c)}", info=f"term:{c}", icon="utilities-terminal")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_man_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Man")
    rofi_opt("data", "mode=man")
    q = query.strip()
    if q:
        spawn_detached([detect_terminal(), "-e", "man", q])
        return
    rofi_opt("message", "<span alpha='75%' size='small'>Type a command (e.g. <b>systemctl</b>, <b>hyprctl</b>, <b>fd</b>) to open its manpage</span>")
    pkg_hint = next((m for m in ("pacman", "dnf", "apt", "zypper", "xbps-install", "apk", "emerge") if shutil.which(m)), "pacman")
    for c in ("hyprctl", "waybar", "rofi", "systemctl", "nmcli", "fd", pkg_hint, "git"):
        rofi_row(f"󰈙  man {esc(c)}", info=f"man:{c}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Simple Web Search Prompts (g, yt, gh, wiki, web)
# -----------------------------

def show_web_prompt(mode: str, prompt_label: str, hint: str) -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", prompt_label)
    rofi_opt("data", f"mode={mode}")
    rofi_opt("message", f"<span alpha='75%' size='small'>{esc(hint)}</span>")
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
        rofi_opt("message", "<span alpha='75%' size='small'>Type any English word (e.g. <b>ephemeral</b>) and press Enter</span>")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    url = f"https://api.dictionaryapi.dev/api/v2/entries/en/{urllib.parse.quote(w)}"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "milkyway-shell-rofi/1.0"})
        with urllib.request.urlopen(req, timeout=4.5) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        entry = data[0]
        phonetic = entry.get("phonetic") or next((p.get("text", "") for p in entry.get("phonetics", []) if p.get("text")), "")
        header = f"<b>{esc(entry.get('word', w))}</b>" + (f"  <span alpha='70%'>{esc(phonetic)}</span>" if phonetic else "")
        rofi_opt("message", header)
        for meaning in entry.get("meanings", []):
            pos = meaning.get("partOfSpeech", "")
            for df in meaning.get("definitions", [])[:3]:
                defn = df.get("definition", "")
                if not defn:
                    continue
                for idx, chunk in enumerate(textwrap.wrap(defn, width=76)):
                    prefix = f"<span alpha='65%'>[{esc(pos)}]</span> " if idx == 0 else "      "
                    rofi_row(f"{prefix}{esc(chunk)}", info=f"copy:{w} ({pos}): {defn}", icon="accessories-dictionary")
                ex = df.get("example", "")
                if ex:
                    rofi_row(f"   <span alpha='55%'>e.g. \"{esc(ex[:110])}\"</span>", info=f"copy:{ex}")
            syns = meaning.get("synonyms", [])[:6]
            if syns:
                syn_str = ", ".join(syns)
                rofi_row(f"<span alpha='65%'>Synonyms:</span> {esc(syn_str)}", info=f"copy:{syn_str}")
    except Exception:
        rofi_opt("message", f"<span foreground='#F38BA8'>No dictionary result for '{esc(w)}'</span>")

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
        results = list(DEFAULT_CITIES)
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
            if len(results) >= 25:
                break

    rofi_opt("message", f"Local: <b>{esc(local_now.strftime('%I:%M %p · %a %b %d'))}</b>")
    if not results:
        rofi_row(f"No matching timezone for '{esc(query)}'", info="nav:home")
    for label, tz in results[:25]:
        tz_obj = ZoneInfo(tz) if tz else local_now.tzinfo
        copy_val = f"{label}: {local_now.astimezone(tz_obj).strftime('%Y-%m-%d %H:%M (%Z)')}"
        rofi_row(format_tz_line(label, tz, local_now), info=f"copy:{copy_val}", icon="preferences-system-time")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# AI Search
# -----------------------------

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
    # Prefer smaller / non-r1 models first for quick desktop queries
    ranked = sorted(models, key=lambda m: (1 if "r1" in (m.get("name") or "").lower() else 0, int(m.get("size", 0) or 0)))
    top = ranked[0]
    return (top.get("name", ""), int(top.get("size", 0) or 0))


def detect_ai_backend() -> tuple[str, str]:
    cfg = load_shell_config().get("ai", {})
    provider = str(cfg.get("provider", "auto")).lower()
    api_key = str(cfg.get("api_key", "")).strip()
    model = str(cfg.get("model", "")).strip()
    ollama_url = str(cfg.get("ollama_url", "http://127.0.0.1:11434")).rstrip("/")

    gemini_key = api_key if provider == "gemini" else os.environ.get("GEMINI_API_KEY", "") or (api_key if api_key.startswith("AIza") else "")
    anthropic_key = api_key if provider == "anthropic" else os.environ.get("ANTHROPIC_API_KEY", "") or (api_key if api_key.startswith("sk-ant-") else "")
    openai_key = api_key if provider == "openai" else os.environ.get("OPENAI_API_KEY", "") or (api_key if (api_key.startswith("sk-") and not api_key.startswith("sk-ant-")) else "")

    if provider in ("auto", "gemini") and gemini_key:
        return (f"Gemini ({model or 'gemini-2.5-flash'})", "")
    if provider in ("auto", "openai") and openai_key:
        return (f"OpenAI ({model or 'gpt-4o-mini'})", "")
    if provider in ("auto", "anthropic") and anthropic_key:
        return (f"Claude ({model or 'claude-3-5-haiku-latest'})", "")
    if provider in ("auto", "ollama"):
        models, warm = get_ollama_state(ollama_url)
        chosen, size_b = pick_ollama_model(models, model)
        if chosen:
            gb = f"{size_b / (1024**3):.1f}GB" if size_b else ""
            if chosen in warm or (size_b and size_b <= 2_800_000_000) or provider == "ollama":
                return (f"Ollama ({chosen})", chosen)
            return (f"Web AI + Terminal Ollama ({chosen} {gb})".strip(), chosen)
    return ("Web AI Search", "")


def query_ai(question: str) -> tuple[str, str]:
    cfg = load_shell_config().get("ai", {})
    provider = str(cfg.get("provider", "auto")).lower()
    api_key = str(cfg.get("api_key", "")).strip()
    model = str(cfg.get("model", "")).strip()
    ollama_url = str(cfg.get("ollama_url", "http://127.0.0.1:11434")).rstrip("/")

    gemini_key = api_key if provider == "gemini" else os.environ.get("GEMINI_API_KEY", "") or (api_key if api_key.startswith("AIza") else "")
    anthropic_key = api_key if provider == "anthropic" else os.environ.get("ANTHROPIC_API_KEY", "") or (api_key if api_key.startswith("sk-ant-") else "")
    openai_key = api_key if provider == "openai" else os.environ.get("OPENAI_API_KEY", "") or (api_key if (api_key.startswith("sk-") and not api_key.startswith("sk-ant-")) else "")
    sys_prompt = "Answer concisely in 2-4 short plain-text sentences suitable for a quick launcher popup."

    if provider in ("auto", "gemini") and gemini_key:
        m = re.sub(r"[^a-zA-Z0-9._-]", "", model or "gemini-2.5-flash") or "gemini-2.5-flash"
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent"
        payload = json.dumps({"contents": [{"parts": [{"text": f"{sys_prompt}\n\nQuestion: {question}"}]}]}).encode("utf-8")
        try:
            req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json", "x-goog-api-key": gemini_key})
            with urllib.request.urlopen(req, timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            return (f"Gemini ({m})", d["candidates"][0]["content"]["parts"][0]["text"].strip())
        except Exception as exc:
            return ("Gemini Error", re.sub(r"key=[^&\s]+", "key=[REDACTED]", str(exc)))

    if provider in ("auto", "openai") and openai_key:
        m = model or "gpt-4o-mini"
        payload = json.dumps({
            "model": m,
            "messages": [{"role": "system", "content": sys_prompt}, {"role": "user", "content": question}],
            "max_tokens": 240,
        }).encode("utf-8")
        try:
            req = urllib.request.Request(
                "https://api.openai.com/v1/chat/completions",
                data=payload,
                headers={"Content-Type": "application/json", "Authorization": f"Bearer {openai_key}"},
            )
            with urllib.request.urlopen(req, timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            return (f"OpenAI ({m})", d["choices"][0]["message"]["content"].strip())
        except Exception as exc:
            return ("OpenAI Error", str(exc))

    if provider in ("auto", "anthropic") and anthropic_key:
        m = model or "claude-3-5-haiku-latest"
        payload = json.dumps({
            "model": m,
            "max_tokens": 240,
            "system": sys_prompt,
            "messages": [{"role": "user", "content": question}],
        }).encode("utf-8")
        try:
            req = urllib.request.Request(
                "https://api.anthropic.com/v1/messages",
                data=payload,
                headers={
                    "Content-Type": "application/json",
                    "x-api-key": anthropic_key,
                    "anthropic-version": "2023-06-01",
                },
            )
            with urllib.request.urlopen(req, timeout=12) as r:
                d = json.loads(r.read().decode("utf-8"))
            parts = d.get("content", [])
            txt = "".join(p.get("text", "") for p in parts if isinstance(p, dict)).strip()
            if txt:
                return (f"Claude ({m})", txt)
        except Exception as exc:
            return ("Claude Error", str(exc))

    if provider in ("auto", "ollama"):
        models, warm = get_ollama_state(ollama_url)
        chosen, size_b = pick_ollama_model(models, model)
        # Heavy cold models (>2.8GB on CPU) take 30s+ and freeze Rofi; run inline only if warm, small, or forced.
        if chosen and (provider == "ollama" or chosen in warm or (size_b and size_b <= 2_800_000_000)):
            payload = json.dumps({
                "model": chosen,
                "messages": [{"role": "system", "content": sys_prompt}, {"role": "user", "content": question}],
                "think": False,
                "stream": False,
                "options": {"num_predict": 140},
            }).encode("utf-8")
            try:
                req = urllib.request.Request(f"{ollama_url}/api/chat", data=payload, headers={"Content-Type": "application/json"})
                with _noproxy_urlopen(req, timeout=12 if provider == "auto" else 45) as r:
                    resp = json.loads(r.read().decode("utf-8"))
                txt = re.sub(r"<think>.*?</think>", "", resp.get("message", {}).get("content", ""), flags=re.DOTALL).strip()
                if txt:
                    return (f"Ollama ({chosen})", txt)
            except Exception:
                pass

    return ("", "")


def save_ai_history(question: str, src: str, answer: str) -> None:
    hist = load_json_obj(AI_HIST_FILE, [])
    if not isinstance(hist, list):
        hist = []
    hist = [h for h in hist if isinstance(h, dict) and h.get("q") != question]
    hist.insert(0, {"q": question, "src": src or "Web AI", "a": answer})
    save_json_obj(AI_HIST_FILE, hist[:12])


def show_ai_view(question: str = "", cached_src: str = "", cached_ans: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "AI Search")
    rofi_opt("data", "mode=ai")
    q = " ".join(question.split()).strip()
    backend_label, ollama_model = detect_ai_backend()

    if not q:
        rofi_opt("message", f"<span alpha='80%' size='small'><b>{esc(backend_label)}</b> — Type any question and press Enter to search in AI</span>")
        rofi_row("󰅍  Ask AI about Clipboard Content", info="act:ai-clip", active=True)
        hist = load_json_obj(AI_HIST_FILE, [])
        if isinstance(hist, list) and hist:
            for idx, item in enumerate(hist[:8]):
                hq = " ".join(str(item.get("q", "")).split())
                hsrc = str(item.get("src", "AI"))
                if hq:
                    rofi_row(f"󰚩  {esc(hq[:64])}  <span alpha='55%' size='x-small'>[{esc(hsrc)}]</span>", info=f"act:ai-hist:{idx}")
            rofi_row("󰆴  Clear AI Search History", info="act:ai-clear")
        rofi_row("󰍉  Open Perplexity AI", info="ai-open:https://www.perplexity.ai/")
        rofi_row("󰚩  Open ChatGPT", info="ai-open:https://chatgpt.com/")
        rofi_row("󰭹  Open Claude AI", info="ai-open:https://claude.ai/")
        rofi_row("󰊭  Open Google Gemini", info="ai-open:https://gemini.google.com/")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    src, answer = (cached_src, cached_ans) if cached_ans else query_ai(q)
    save_ai_history(q, src, answer)

    if answer:
        copy_text(answer)
        rofi_opt("message", f"<b>{esc(src)}</b> — <span alpha='75%'>{esc(q[:65])}</span>  <span alpha='55%'>(copied)</span>")
        for para in answer.splitlines():
            para = para.strip()
            if not para:
                continue
            for line in textwrap.wrap(para, width=82):
                rofi_row(esc(line), info=f"copy:{answer}")
        rofi_row("󰅍  Copy Full Answer", info=f"copy:{answer}", active=True)
    elif ollama_model:
        rofi_opt("message", f"<span alpha='80%'>Instant Web AI or Terminal Ollama (<b>{esc(ollama_model)}</b>) ready for <b>{esc(q[:55])}</b>:</span>")
    else:
        rofi_opt("message", f"<span alpha='80%'>Search in AI for <b>{esc(q[:65])}</b> (add GEMINI/OPENAI/ANTHROPIC key or Ollama for inline replies):</span>")

    enc_q = urllib.parse.quote(q)
    rofi_row(f"󰍉  Search Perplexity: {esc(q[:55])}", info=f"url:https://www.perplexity.ai/search?q={enc_q}")
    rofi_row(f"󰚩  Ask ChatGPT: {esc(q[:55])}", info=f"url:https://chatgpt.com/?q={enc_q}")
    rofi_row(f"󰭹  Ask Claude: {esc(q[:55])}", info=f"url:https://claude.ai/new?q={enc_q}")
    rofi_row(f"󰊭  Ask Google Gemini: {esc(q[:55])}", info=f"url:https://gemini.google.com/app?q={enc_q}")
    rofi_row(f"󰇥  Search Google AI Mode: {esc(q[:55])}", info=f"url:https://www.google.com/search?udm=50&q={enc_q}")
    if shutil.which("ollama"):
        om = ollama_model or "qwen3:latest"
        rofi_row(f"󰐊  Run live with local Ollama ({esc(om)})", info=f"term:ollama run {shlex.quote(om)} {shlex.quote(q)}")
    rofi_row("󰍉  New AI Search", info="act:ai")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Window Switcher & File Finder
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
        blob = f"{cls} {title} {ws}"
        if q and fuzzy_score(q, blob) <= 0:
            continue
        rows.append((fuzzy_score(q, blob) if q else 1, ws, cls, title, addr))
    if q:
        rows.sort(key=lambda r: -r[0])

    rofi_opt("message", f"<span alpha='75%' size='small'>{len(rows)} open windows</span>")
    for _, ws, cls, title, addr in rows:
        t_short = title[:68] + ("..." if len(title) > 68 else "")
        rofi_row(f"<span alpha='60%'>[{esc(str(ws))}]</span> <b>{esc(cls)}</b> · {esc(t_short)}", info=f"win:{addr}", icon=cls.lower())
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_files_view(query: str = "", base_dir: Path | None = None) -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Files")
    rofi_opt("data", "mode=files")
    q = query.strip()

    if base_dir is not None and base_dir.exists():
        if base_dir.is_file():
            spawn_detached(["xdg-open", str(base_dir)])
            return
        try:
            entries = sorted(base_dir.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower()))
        except OSError:
            entries = []
        rofi_opt("message", f"<span alpha='75%' size='small'>Browsing <b>{esc(str(base_dir))}</b> ({len(entries)} items)</span>")
        if base_dir.parent != base_dir:
            rofi_row("󰁝  .. (Parent Folder)", info=f"dir:{base_dir.parent}", icon="go-up")
        for p in entries[:500]:
            rofi_row(esc(p.name) + ("/" if p.is_dir() else ""), info=f"{'dir' if p.is_dir() else 'file'}:{p}", icon="folder" if p.is_dir() else "text-x-generic")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    fd_bin = shutil.which("fd") or shutil.which("fdfind")
    if not fd_bin:
        rofi_opt("message", "fd / fdfind is not installed.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    if q:
        cmd = [fd_bin, "--max-results", "300", "--hidden", "--exclude", ".git", "--exclude", "node_modules", "--exclude", "__pycache__", q, str(HOME)]
    else:
        cmd = [fd_bin, "--max-results", "1000", "--max-depth", "4", "--hidden", "--exclude", ".git", "--exclude", "node_modules", "--exclude", "__pycache__", ".", str(HOME)]
    try:
        paths = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=3.5).splitlines()
    except Exception:
        paths = []

    rofi_opt("message", f"<span alpha='75%' size='small'>{len(paths)} files matching '{esc(q) or '*'}' in ~ (Enter opens)</span>")
    for raw_p in paths:
        p = Path(raw_p)
        try:
            rel = "~/" + str(p.relative_to(HOME))
        except ValueError:
            rel = raw_p
        rofi_row(esc(rel), info=f"file:{raw_p}", icon="folder" if p.is_dir() else "text-x-generic")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# System Monitor & Process Killer
# -----------------------------

def read_sys_stats() -> list[tuple[str, str]]:
    items = []
    try:
        l1, l5, l15 = os.getloadavg()
        items.append(("󰍛  CPU Load", f"{l1:.2f} / {l5:.2f} / {l15:.2f} ({os.cpu_count() or 1} threads)"))
    except OSError:
        pass
    for tz in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
        try:
            t_type = (tz / "type").read_text().strip()
            t_val = int((tz / "temp").read_text().strip()) / 1000.0
            if any(k in t_type.lower() for k in ("x86_pkg", "k10temp", "cpu", "tctl", "acpitz")):
                items.append(("󰔏  Temperature", f"{t_val:.1f} °C ({t_type})"))
                break
        except Exception:
            pass
    try:
        mem = {k: int(v.strip().split()[0]) for k, v in (ln.split(":", 1) for ln in Path("/proc/meminfo").read_text().splitlines() if ":" in ln)}
        tot, avail = mem.get("MemTotal", 1) / 1048576, mem.get("MemAvailable", 0) / 1048576
        used = tot - avail
        sw_tot, sw_free = mem.get("SwapTotal", 0) / 1048576, mem.get("SwapFree", 0) / 1048576
        items.append(("󰘚  Memory", f"{used:.2f} / {tot:.2f} GiB ({int(used / tot * 100)}%) · Swap {(sw_tot - sw_free):.1f}/{sw_tot:.1f} GiB"))
    except Exception:
        pass
    try:
        du = shutil.disk_usage("/")
        items.append(("󰋊  Disk (/)", f"{du.used / 1073741824:.1f} / {du.total / 1073741824:.1f} GiB ({int(du.used / du.total * 100)}%)"))
    except OSError:
        pass
    for bat in sorted(Path("/sys/class/power_supply").glob("BAT*")):
        try:
            cap = (bat / "capacity").read_text().strip()
            st = (bat / "status").read_text().strip()
            prof = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip() if shutil.which("powerprofilesctl") else ""
            items.append(("󰁹  Battery", f"{cap}% ({st})" + (f" · Profile: {prof}" if prof else "")))
            break
        except Exception:
            pass
    try:
        up_s = float(Path("/proc/uptime").read_text().split()[0])
        hrs, rem = divmod(int(up_s), 3600)
        items.append(("󰥔  Uptime", f"{hrs}h {rem // 60}m"))
    except Exception:
        pass
    try:
        for ln in subprocess.check_output(["ps", "-eo", "comm,%cpu,%mem", "--sort=-%cpu", "--no-headers"], text=True, stderr=subprocess.DEVNULL).splitlines()[:5]:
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
    rofi_opt("message", "<span alpha='75%' size='small'>Live hardware &amp; top processes snapshot</span>")
    for label, val in read_sys_stats():
        rofi_row(f"<b>{esc(label)}:</b>  {esc(val)}", info=f"copy:{label}: {val}")
    if shutil.which("btop"):
        rofi_row("  Open Interactive btop Monitor", info="term:btop", icon="utilities-terminal")
    rofi_row("󰅖  Open Process Killer (kill)", info="act:kill")
    if shutil.which("powerprofilesctl"):
        rofi_row("󰾅  Cycle Power Profile", info="act:cycle-profile")
    rofi_row("󰑐  Refresh Stats", info="act:sys")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_kill_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Kill")
    rofi_opt("data", "mode=kill")
    user = os.environ.get("USER", "")
    try:
        lines = subprocess.check_output(
            ["ps", "-u", user, "-o", "pid=,%cpu=,%mem=,rss=,comm=", "--sort=-%mem"],
            text=True,
            stderr=subprocess.DEVNULL,
        ).splitlines()
    except Exception:
        lines = []
    q = query.strip()
    rows = []
    for ln in lines:
        parts = ln.split(None, 4)
        if len(parts) < 5:
            continue
        pid, cpu, mem, rss_kb, comm = parts
        if comm in ("rofi", "rofi-search.py", "ps"):
            continue
        if q and fuzzy_score(q, f"{comm} {pid}") <= 0:
            continue
        rss_mb = int(rss_kb) / 1024.0
        rows.append((fuzzy_score(q, comm) if q else 1, pid, cpu, mem, rss_mb, comm))
    if q:
        rows.sort(key=lambda r: -r[0])

    rofi_opt("message", f"<span alpha='75%' size='small'>{len(rows)} user processes — select to send SIGTERM</span>")
    for _, pid, cpu, mem, rss_mb, comm in rows[:100]:
        rofi_row(
            f"<b>{esc(comm)}</b>  <span alpha='60%'>(PID {esc(pid)} · CPU {esc(cpu)}% · RAM {rss_mb:.0f} MB)</span>",
            info=f"kill:{pid}:{comm}",
            urgent=float(mem) > 10.0,
        )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Wi-Fi & Bluetooth Managers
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
    rofi_row(f"󰤨  Turn Wi-Fi {'OFF' if radio == 'enabled' else 'ON'}", info=f"act:wifi-radio:{'off' if radio == 'enabled' else 'on'}")
    rofi_row("󰑐  Rescan Networks", info="act:wifi-rescan")

    if radio == "enabled":
        try:
            raw = subprocess.check_output(
                ["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL,BARS", "dev", "wifi", "list"],
                text=True, stderr=subprocess.DEVNULL, timeout=4,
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
    parts = payload.split(":", 2)
    if len(parts) < 3:
        return
    action, sec, ssid = parts
    if action == "disconnect":
        subprocess.run(["nmcli", "con", "down", "id", ssid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_wifi_view(f"Disconnected from <b>{esc(ssid)}</b>")
        return
    if subprocess.run(["nmcli", "dev", "wifi", "connect", ssid], capture_output=True, text=True).returncode == 0:
        notify("Wi-Fi", f"Connected to {ssid}")
        show_wifi_view(f"Connected to <b>{esc(ssid)}</b>")
        return
    if sec.lower() != "open" and sec != "--":
        pw = subprocess.run(["rofi", "-dmenu", "-password", "-p", f"Password ({ssid})"], capture_output=True, text=True)
        passwd = pw.stdout.strip()
        if passwd and subprocess.run(["nmcli", "dev", "wifi", "connect", ssid, "password", passwd], capture_output=True, text=True).returncode == 0:
            notify("Wi-Fi", f"Connected to {ssid}")
            show_wifi_view(f"Connected to <b>{esc(ssid)}</b>")
            return
    show_wifi_view(f"<span foreground='#F38BA8'>Connection failed for {esc(ssid)}</span>")


def show_bt_view(status_msg: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Bluetooth")
    rofi_opt("data", "mode=bt")
    if not shutil.which("bluetoothctl"):
        rofi_opt("message", "bluetoothctl is not installed.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return
    info_out = subprocess.check_output(["bluetoothctl", "show"], text=True, stderr=subprocess.DEVNULL)
    powered = "Powered: yes" in info_out
    rofi_opt("message", status_msg or f"Bluetooth Power: <b>{'ON' if powered else 'OFF'}</b>")
    rofi_row(f"󰂯  Turn Bluetooth {'OFF' if powered else 'ON'}", info=f"act:bt-power:{'off' if powered else 'on'}")
    if powered:
        devs = subprocess.check_output(["bluetoothctl", "devices"], text=True, stderr=subprocess.DEVNULL).splitlines()
        for ln in devs:
            m = re.match(r"^Device\s+([0-9A-F:]+)\s+(.+)$", ln.strip(), re.I)
            if not m:
                continue
            mac, name = m.group(1), m.group(2)
            d_info = subprocess.check_output(["bluetoothctl", "info", mac], text=True, stderr=subprocess.DEVNULL)
            conn = "Connected: yes" in d_info
            rofi_row(
                f"{'󰂱  <b>Connected</b> · ' if conn else '󰂯  '}{esc(name)}  <span alpha='55%'>({esc(mac)})</span>",
                info=f"bt:{'disconnect' if conn else 'connect'}:{mac}:{name}",
                active=conn,
            )
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Notes, Bookmarks, Color & Theme Switcher
# -----------------------------

def show_notes_view(new_note: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Notes")
    rofi_opt("data", "mode=note")
    notes = load_json_obj(NOTES_FILE, [])
    if not isinstance(notes, list):
        notes = []
    if new_note.strip():
        notes.insert(0, {"text": new_note.strip(), "ts": datetime.now().strftime("%Y-%m-%d %H:%M")})
        save_json_obj(NOTES_FILE, notes)
        copy_text(new_note.strip())
        rofi_opt("message", f"Saved note: <b>{esc(new_note.strip()[:70])}</b>")
    else:
        rofi_opt("message", f"<span alpha='75%' size='small'>{len(notes)} notes — type text &amp; Enter to save, or click note to copy</span>")

    for idx, item in enumerate(notes):
        txt, ts = item.get("text", ""), item.get("ts", "")
        rofi_row(f"󰠮  {esc(txt)}  <span alpha='50%' size='small'>({esc(ts)})</span>", info=f"copy:{txt}")
        rofi_row(f"   <span alpha='55%' size='small'>󰆴 Delete note #{idx + 1}: {esc(txt[:45])}</span>", info=f"note-del:{idx}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_bookmarks_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Bookmarks")
    rofi_opt("data", "mode=bm")
    bms = load_json_obj(BOOKMARKS_FILE, DEFAULT_BOOKMARKS)
    if not isinstance(bms, list):
        bms = list(DEFAULT_BOOKMARKS)
    q = query.strip()
    if q.lower().startswith("add "):
        rest = q[4:].strip().split(None, 1)
        if rest:
            url = rest[0]
            title = rest[1] if len(rest) > 1 else url
            bms.insert(0, {"title": title, "url": url})
            save_json_obj(BOOKMARKS_FILE, bms)
            rofi_opt("message", f"Added bookmark: <b>{esc(title)}</b>")
            q = ""
    else:
        rofi_opt("message", "<span alpha='75%' size='small'>Select bookmark to open, or type <b>bm add &lt;url&gt; &lt;title&gt;</b></span>")

    for bm in bms:
        t, u = bm.get("title", ""), bm.get("url", "")
        if q and fuzzy_score(q, f"{t} {u}") <= 0:
            continue
        rofi_row(f"󰃀  <b>{esc(t)}</b>  <span alpha='55%'>({esc(u)})</span>", info=f"url:{u}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_color_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Color")
    rofi_opt("data", "mode=color")
    q = query.strip()
    if not q:
        rofi_opt("message", "<span alpha='75%' size='small'>Type hex or RGB (e.g. <b>#89b4fa</b> or <b>137 180 250</b>)</span>")
        if shutil.which("hyprpicker"):
            rofi_row("󰈊  Pick Screen Color (hyprpicker)", info="act:hyprpicker")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return

    rgb = None
    m_hex = re.match(r"^#?([0-9a-fA-F]{6})$", q)
    m_rgb = re.match(r"^(?:rgb\s*\()?\s*(\d{1,3})[,\s]+(\d{1,3})[,\s]+(\d{1,3})\s*\)?$", q, re.I)
    if m_hex:
        hx = m_hex.group(1)
        rgb = (int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16))
    elif m_rgb:
        rgb = tuple(max(0, min(255, int(m_rgb.group(i)))) for i in (1, 2, 3))

    if rgb:
        r, g, b = rgb
        hex_str = f"#{r:02x}{g:02x}{b:02x}".upper()
        rgb_str = f"rgb({r}, {g}, {b})"
        h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        hsl_str = f"hsl({int(round(h * 360))}, {int(round(s * 100))}%, {int(round(l * 100))}%)"
        flt_str = f"{r / 255:.3f}, {g / 255:.3f}, {b / 255:.3f}"
        rofi_opt("message", f"<b><span foreground='{hex_str}'>██</span>  {hex_str}</b>  ·  {rgb_str}  ·  {hsl_str}")
        for val in (hex_str, hex_str.lower(), rgb_str, hsl_str, flt_str):
            rofi_row(f"󰅍  Copy <b>{esc(val)}</b>", info=f"copy:{val}")
    else:
        rofi_opt("message", f"<span foreground='#F38BA8'>Unrecognized color:</span> {esc(q)}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


def show_theme_view(query: str = "") -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Themes")
    rofi_opt("data", "mode=theme")
    sw = WAYBAR_DIR / "switch-theme.sh"
    if not sw.exists():
        rofi_opt("message", "switch-theme.sh not found.")
        rofi_row("󰌍  Back to Omni Search", info="nav:home")
        return
    q = query.strip().lower()
    if q:
        spawn_detached(["bash", str(sw), "--palette", q, "--fixed"])
        return

    rofi_opt("message", "<span alpha='75%' size='small'>Switch Waybar + Eww + Lock + Rofi theme, palette, or surface style</span>")
    rofi_row("󰏘  Next Theme Cycle", info="theme:--next")
    rofi_row("󰖨  Surface: Frosted Glass", info="theme:--popup-style:glass")
    rofi_row("󰘔  Surface: Normal Minimal", info="theme:--popup-style:minimal")
    for p in ("catppuccin", "minimal-dark", "tokyo-night", "dracula", "rose-pine", "everforest", "kanagawa", "nord", "gruvbox", "obsidian", "synthwave", "style-default"):
        rofi_row(f"󰌁  Palette: {esc(p)}", info=f"theme:--palette:{p}")
    for l in ("minimal-flat", "minimal-solid", "split-pills", "floating-islands", "glassmorphism", "liquid-glass", "neumorphism", "cyberpunk-neon", "dock-center"):
        rofi_row(f"󰕮  Bar Layout: {esc(l)}", info=f"theme:layout:{l}")
    rofi_row("󰌍  Back to Omni Search", info="nav:home")


# -----------------------------
# Power Menu
# -----------------------------

def run_power_action(act: str) -> None:
    a = act.strip().lower()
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


def show_power_view() -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Power")
    rofi_opt("data", "mode=power")
    rofi_opt("message", "<span alpha='75%' size='small'>Choose a system power action</span>")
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
# Home View & Query Dispatcher
# -----------------------------

def show_home() -> None:
    rofi_opt("markup-rows", "true")
    rofi_opt("prompt", "Search")
    rofi_opt("data", "mode=home")
    rofi_opt(
        "message",
        "<span alpha='80%' size='small'><b>=</b>math · <b>calc</b> · <b>clip</b> · <b>:</b>emoji · <b>&gt;</b>cmd · <b>g</b>/<b>yt</b>/<b>gh</b>/<b>wiki</b>/<b>web</b>/<b>dict</b>/<b>unit</b>/<b>time</b>/<b>ai</b>/<b>win</b>/<b>find</b>/<b>sys</b>/<b>kill</b>/<b>wifi</b>/<b>bt</b>/<b>note</b>/<b>bm</b>/<b>color</b>/<b>theme</b>/<b>man</b>/<b>power</b></span>",
    )

    for app in load_desktop_apps():
        sub = f"  <span alpha='48%' size='x-small'>{esc(app['subtitle'])}</span>" if app["subtitle"] else ""
        rofi_row(f"{esc(app['name'])}{sub}", info=f"app:{app['id']}", icon=app["icon"])

    quick_tools = [
        ("󰃬  Calculator  <span alpha='55%' size='small'>[=] / [calc]</span>", "act:calc", "accessories-calculator"),
        ("󰑭  Unit Converter  <span alpha='55%' size='small'>[unit]</span>", "act:unit", "accessories-calculator"),
        ("󰅍  Clipboard History  <span alpha='55%' size='small'>[clip]</span>", "act:clip", "edit-paste"),
        ("󰞅  Emoji Picker  <span alpha='55%' size='small'>[:emoji]</span>", "act:emoji", "face-smile"),
        ("  Run Terminal Command  <span alpha='55%' size='small'>[&gt; cmd]</span>", "act:cmd", "utilities-terminal"),
        ("󰥔  World Clock  <span alpha='55%' size='small'>[time]</span>", "act:time", "preferences-system-time"),
        ("󰗊  Dictionary  <span alpha='55%' size='small'>[dict]</span>", "act:dict", "accessories-dictionary"),
        ("󰚩  AI Search  <span alpha='55%' size='small'>[ai]</span>", "act:ai", "system-search"),
        ("󱂬  Window Switcher  <span alpha='55%' size='small'>[win]</span>", "act:win", "preferences-system-windows"),
        ("󰈞  File Finder  <span alpha='55%' size='small'>[find / fd]</span>", "act:files", "system-file-manager"),
        ("󰍛  System Monitor  <span alpha='55%' size='small'>[sys]</span>", "act:sys", "utilities-system-monitor"),
        ("󰅖  Process Killer  <span alpha='55%' size='small'>[kill]</span>", "act:kill", "process-stop"),
        ("󰤨  Wi-Fi Manager  <span alpha='55%' size='small'>[wifi]</span>", "act:wifi", "network-wireless"),
        ("󰂯  Bluetooth Manager  <span alpha='55%' size='small'>[bt]</span>", "act:bt", "bluetooth"),
        ("󰠮  Quick Notes  <span alpha='55%' size='small'>[note]</span>", "act:note", "accessories-text-editor"),
        ("󰃀  Bookmarks  <span alpha='55%' size='small'>[bm]</span>", "act:bm", "user-bookmarks"),
        ("󰈊  Color Converter  <span alpha='55%' size='small'>[color]</span>", "act:color", "preferences-color"),
        ("󰏘  Theme &amp; Palette Switcher  <span alpha='55%' size='small'>[theme]</span>", "act:theme", "preferences-desktop-theme"),
        ("󰈙  Manpage Reader  <span alpha='55%' size='small'>[man]</span>", "act:man", "help-browser"),
        ("󰐥  Power Menu  <span alpha='55%' size='small'>[power]</span>", "act:power", "system-shutdown"),
    ]
    for label, info, icon in quick_tools:
        rofi_row(label, info=info, icon=icon)


EXPLICIT_TRIGGER_RE = re.compile(
    r"^(?:=|>|:|\?|~/|/|(?:g|yt|gh|wiki|web|dict|unit|calc|time|power|ai|ask|win|find|fd|note|notes|clip|kill|bm|color|theme|man|timer)(?:\s+.*)?$|(?:sys|wifi|bt|bluetooth|shot)$)",
    re.I,
)

# Item-level infos that mean user deliberately picked a concrete result item rather than a hint
RESULT_INFO_PREFIXES = (
    "clip:", "emoji:", "win:", "file:", "dir:", "wifi:", "bt:", "power:",
    "note-del:", "kill:", "man:", "theme:", "nav:", "url:", "term:",
)


def dispatch_trigger(query: str) -> bool:
    q = query.strip()
    if not q:
        return False

    if q.startswith(("~/", "/")):
        p = Path(q).expanduser()
        if p.exists():
            show_files_view(base_dir=p)
            return True

    if q.startswith("="):
        show_calc_view(re.sub(r"^(?:=\s*|calc\s+)+", "", q, flags=re.I).strip())
        return True
    if q.startswith(">"):
        cmd = q[1:].strip()
        if cmd:
            run_in_terminal(cmd)
        else:
            show_cmd_view()
        return True
    if q.startswith("?"):
        show_ai_view(q[1:])
        return True
    if q.startswith(":"):
        show_emoji_view(q[1:])
        return True

    parts = q.split(None, 1)
    head = parts[0].lower()
    arg = parts[1].strip() if len(parts) > 1 else ""

    if head == "g":
        open_url(f"https://www.google.com/search?q={urllib.parse.quote(arg)}") if arg else show_web_prompt("g", "Google", "Type search query for Google and press Enter")
        return True
    if head == "yt":
        open_url(f"https://www.youtube.com/results?search_query={urllib.parse.quote(arg)}") if arg else show_web_prompt("yt", "YouTube", "Type video search query for YouTube and press Enter")
        return True
    if head == "gh":
        open_url(f"https://github.com/search?q={urllib.parse.quote(arg)}") if arg else show_web_prompt("gh", "GitHub", "Type repository/code query for GitHub and press Enter")
        return True
    if head == "wiki":
        open_url(f"https://en.wikipedia.org/wiki/Special:Search?search={urllib.parse.quote(arg)}") if arg else show_web_prompt("wiki", "Wikipedia", "Type topic to search Wikipedia and press Enter")
        return True
    if head == "web":
        open_url(arg) if arg else show_web_prompt("web", "Open URL", "Type domain or URL (e.g. github.com) and press Enter")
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
    if head in ("ai", "ask"):
        show_ai_view(arg)
        return True
    if head == "win":
        show_windows_view(arg)
        return True
    if head in ("find", "fd"):
        if head == "find" and eval_math_rich(q) is not None:
            show_calc_view(q)
            return True
        show_files_view(arg)
        return True
    if head == "sys":
        show_sys_view()
        return True
    if head == "wifi":
        show_wifi_view()
        return True
    if head in ("bt", "bluetooth"):
        show_bt_view()
        return True
    if head == "kill":
        show_kill_view(arg)
        return True
    if head in ("note", "notes"):
        show_notes_view(arg)
        return True
    if head == "bm":
        show_bookmarks_view(arg)
        return True
    if head == "color":
        show_color_view(arg)
        return True
    if head == "theme":
        show_theme_view(arg)
        return True
    if head == "man":
        show_man_view(arg)
        return True
    if head == "shot":
        cap = EWW_SCRIPTS / "capture.sh"
        if cap.exists():
            spawn_detached(["bash", str(cap), "--shot-region"])
        return True
    if head in ("privacy", "meeting", "shield"):
        priv = EWW_SCRIPTS / "privacy.sh"
        if priv.exists():
            spawn_detached(["bash", str(priv), "--toggle-meeting"])
        return True
    if head in ("redact", "hidewin"):
        priv = EWW_SCRIPTS / "privacy.sh"
        if priv.exists():
            spawn_detached(["bash", str(priv), "--redact-active"])
        return True
    if head in ("fixcall", "callfix"):
        aud = EWW_SCRIPTS / "audio.sh"
        if aud.exists():
            spawn_detached(["bash", str(aud), "--fix-call-audio"])
        return True
    if head in ("micmute", "mutemic"):
        aud = EWW_SCRIPTS / "audio.sh"
        if aud.exists():
            spawn_detached(["bash", str(aud), "--mic-mute"])
        return True
    if head == "timer":
        mins = arg or "5"
        ct = EWW_SCRIPTS / "clock-tools.py"
        if ct.exists():
            spawn_detached(["bash", "-c", f"python3 {shlex.quote(str(ct))} --timer-set {shlex.quote(mins)} && python3 {shlex.quote(str(ct))} --timer-toggle"])
            notify("Timer Started", f"{mins} minute countdown started")
        return True
    if head == "power":
        run_power_action(arg) if arg else show_power_view()
        return True

    if eval_math_rich(q) is not None:
        show_calc_view(q)
        return True

    # Code Engine in Rofi is only allowed via explicit "code <topic>" prefix when the Code tab is enabled (exam-safe).
    if head == "code" and _code_engine is not None:
        cfg = load_json_obj(SHELL_CFG, {})
        tabs_cfg = ((cfg.get("launcher") or {}).get("tabs")) if isinstance(cfg, dict) else None
        code_tab_on = (not isinstance(tabs_cfg, list)) or ("code" in tabs_cfg)
        code_eng_on = bool(((cfg.get("intelligence") or {}).get("code_engine_enabled", True))) if isinstance(cfg, dict) else True
        if code_tab_on and code_eng_on:
            cres = _code_engine.lookup_code(arg or "code", limit=1)
            if cres and cres.get("matches"):
                algo = cres["matches"][0]
                rofi_opt("markup-rows", "true")
                rofi_opt("prompt", f"Code · {algo['title']}")
                io_preview = f"In: {algo['sample_input'].strip()}  |  Out: {algo['sample_output'].strip()}"
                rofi_opt("message", f"<b>{esc(algo['title'])}</b> ({esc(algo['time_complexity'])}) — {esc(io_preview)}")
                for lang, label in (("python", "Python"), ("cpp", "C++"), ("c", "C"), ("java", "Java")):
                    snippet = (algo.get("code") or {}).get(lang, "")
                    if snippet:
                        rofi_row(f"󰅩  Copy {label} Code: {esc(algo['title'])}", info=f"copy:{snippet}", meta=f"{lang} {algo['title']}")
                rofi_row("󰌍  Back to Omni Search", info="nav:home")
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
    elif info.startswith("ai-open:"):
        open_url(info[8:])
    elif info.startswith("term:"):
        run_in_terminal(info[5:])
    elif info.startswith("clip:"):
        handle_clip_select(info[5:])
    elif info.startswith("emoji:"):
        copy_text(info[6:])
        notify("Emoji Copied", info[6:])
    elif info.startswith("win:") and shutil.which("hyprctl"):
        spawn_detached(["hyprctl", "dispatch", "focuswindow", f"address:{info[4:]}"])
    elif info.startswith("file:"):
        spawn_detached(["xdg-open", info[5:]])
    elif info.startswith("dir:"):
        show_files_view(base_dir=Path(info[4:]))
    elif info.startswith("power:"):
        run_power_action(info[6:])
    elif info.startswith("wifi:"):
        handle_wifi_action(info[5:])
    elif info.startswith("bt:"):
        parts = info[3:].split(":", 2)
        if len(parts) == 3:
            act, mac, name = parts
            subprocess.run(["bluetoothctl", act, mac], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            show_bt_view(f"{'Connected' if act == 'connect' else 'Disconnected'}: <b>{esc(name)}</b>")
    elif info.startswith("kill:"):
        parts = info[5:].split(":", 1)
        pid = int(parts[0])
        name = parts[1] if len(parts) > 1 else parts[0]
        try:
            os.kill(pid, signal.SIGTERM)
            notify("Process Terminated", f"Sent SIGTERM to {name} (PID {pid})")
        except ProcessLookupError:
            pass
        except PermissionError:
            notify("Permission Denied", f"Cannot terminate {name} (PID {pid})")
    elif info.startswith("man:"):
        spawn_detached([detect_terminal(), "-e", "man", info[4:]])
    elif info.startswith("theme:"):
        sw = WAYBAR_DIR / "switch-theme.sh"
        arg = info[6:]
        if arg == "--next":
            spawn_detached(["bash", str(sw), "--next"])
        elif arg.startswith("--popup-style:"):
            spawn_detached(["bash", str(sw), "--popup-style", arg.split(":", 1)[1]])
        elif arg.startswith("--palette:"):
            spawn_detached(["bash", str(sw), "--palette", arg.split(":", 1)[1], "--fixed"])
        elif arg.startswith("layout:"):
            spawn_detached(["bash", str(sw), arg.split(":", 1)[1], "--fixed"])
    elif info.startswith("note-del:"):
        idx = int(info[9:])
        notes = load_json_obj(NOTES_FILE, [])
        if isinstance(notes, list) and 0 <= idx < len(notes):
            notes.pop(idx)
            save_json_obj(NOTES_FILE, notes)
        show_notes_view()
    elif info == "act:calc":
        show_calc_view()
    elif info == "act:calc-clear":
        save_json_obj(CALC_HIST_FILE, [])
        show_calc_view()
    elif info == "act:unit":
        show_unit_view()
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
    elif info == "act:ai-clip":
        clip_q = ""
        if shutil.which("wl-paste"):
            try:
                clip_q = subprocess.check_output(["wl-paste", "-n"], text=True, stderr=subprocess.DEVNULL, timeout=1.5).strip()
            except Exception:
                clip_q = ""
        show_ai_view(" ".join(clip_q.split())[:500] if clip_q else "")
    elif info.startswith("act:ai-hist:"):
        idx = int(info[12:])
        hist = load_json_obj(AI_HIST_FILE, [])
        if isinstance(hist, list) and 0 <= idx < len(hist) and isinstance(hist[idx], dict):
            show_ai_view(hist[idx].get("q", ""), hist[idx].get("src", ""), hist[idx].get("a", ""))
        else:
            show_ai_view()
    elif info == "act:ai-clear":
        save_json_obj(AI_HIST_FILE, [])
        show_ai_view()
    elif info == "act:win":
        show_windows_view()
    elif info == "act:files":
        show_files_view()
    elif info == "act:sys":
        show_sys_view()
    elif info == "act:kill":
        show_kill_view()
    elif info == "act:bt":
        show_bt_view()
    elif info.startswith("act:bt-power:"):
        subprocess.run(["bluetoothctl", "power", info[13:]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        show_bt_view()
    elif info == "act:bm":
        show_bookmarks_view()
    elif info == "act:color":
        show_color_view()
    elif info == "act:hyprpicker":
        spawn_detached(["bash", "-c", "hex=$(hyprpicker -a); [ -n \"$hex\" ] && notify-send 'Picked Color' \"$hex\""])
    elif info == "act:theme":
        show_theme_view()
    elif info == "act:man":
        show_man_view()
    elif info == "act:cycle-profile" and shutil.which("powerprofilesctl"):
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
    elif mode == "man":
        show_man_view(text)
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
    elif mode == "kill":
        show_kill_view(text)
    elif mode == "note":
        show_notes_view(text)
    elif mode == "bm":
        show_bookmarks_view(text)
    elif mode == "color":
        show_color_view(text)
    elif mode == "theme":
        show_theme_view(text)
    elif mode == "power":
        run_power_action(text)
    elif mode == "g":
        open_url(f"https://www.google.com/search?q={urllib.parse.quote(text)}")
    elif mode == "yt":
        open_url(f"https://www.youtube.com/results?search_query={urllib.parse.quote(text)}")
    elif mode == "gh":
        open_url(f"https://github.com/search?q={urllib.parse.quote(text)}")
    elif mode == "wiki":
        open_url(f"https://en.wikipedia.org/wiki/Special:Search?search={urllib.parse.quote(text)}")
    elif mode == "web":
        open_url(text)
    else:
        if not dispatch_trigger(text):
            open_url(f"https://www.google.com/search?q={urllib.parse.quote(text)}")


def should_override_fuzzy_match(mode: str, info: str, raw_input: str) -> bool:
    """Prevent fuzzy-matched rows from swallowing deliberate trigger queries or fresh submode inputs."""
    if not raw_input:
        return False
    if EXPLICIT_TRIGGER_RE.match(raw_input) and not info.startswith(RESULT_INFO_PREFIXES):
        return True
    if mode == "calc" and info.startswith("copy:") and (
        any(ch in raw_input for ch in "+-*/^()%×÷[]=")
        or re.search(r"\b(sqrt|cbrt|sin|cos|tan|log|ln|exp|abs|fact|integral|integrate|diff|derivative|limit|lim|det|inv|rref|eigen|dot|cross|triangle|circle|sphere|cone|polygon|solve|taylor|expand|factor|simplify|gradient|curl)\b", raw_input, re.I)
    ):
        return True
    if mode == "unit" and (info.startswith(("copy:", "act:unit:")) and re.search(r"\s+(?:to|in|->|as)\s+", raw_input, re.I)):
        return True
    if mode in ("dict", "ai", "color", "time", "g", "yt", "gh", "wiki", "web") and info.startswith(("copy:", "nav:", "act:", "ai-open:")) and not raw_input.lower().startswith("back"):
        return True
    return False


def main() -> None:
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

    cur_mode = data[5:] if data.startswith("mode=") else (fixed_mode or "home")

    if retv == 0:
        if fixed_mode == "clip":
            show_clipboard_view()
        elif fixed_mode == "emoji":
            show_emoji_view()
        elif fixed_mode == "files":
            show_files_view()
        elif fixed_mode == "calc":
            show_calc_view()
        elif fixed_mode == "ai":
            show_ai_view()
        else:
            show_home()
        return

    if retv == 1:
        if should_override_fuzzy_match(cur_mode, info, raw_input):
            if dispatch_trigger(raw_input):
                return
            dispatch_submode_input(cur_mode, raw_input)
            return
        if info:
            dispatch_info(info)
        elif raw_input and dispatch_trigger(raw_input):
            return
        return

    if retv == 2:
        typed = raw_input or arg_text
        if not typed:
            if fixed_mode == "ai":
                show_ai_view()
            else:
                show_home()
            return
        if dispatch_trigger(typed):
            return
        dispatch_submode_input(cur_mode, typed)


if __name__ == "__main__":
    main()
