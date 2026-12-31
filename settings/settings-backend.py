#!/usr/bin/env python3
"""settings-backend.py — Unified state & action backend for Milkyway Settings."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "waybar-shell"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
REPO_DIR = Path(__file__).resolve().parents[1]

EWW_SCRIPTS = REPO_DIR / "eww" / "scripts"
WAYBAR_DIR = REPO_DIR / "waybar"
LOCK_DIR = REPO_DIR / "lock"
WALLPAPER_DIR = REPO_DIR / "assets" / "wallpapers"

LAYOUTS = [
    {"id": "meridian", "label": "Meridian Console", "desc": "Flush Edge-Anchored Instrumentation Rail + Chamfered Cards"},
]

PALETTES = [
    {"id": "minimal-dark",  "label": "Meridian Carbon",  "mood": "Architectural", "accent": "#2DD4BF", "accent2": "#E5A95C", "bg": "#111317", "alt": "#181B21", "green": "#4ADE80"},
    {"id": "style-default", "label": "Milkyway Azure",   "mood": "Cool Azure",    "accent": "#38BDF8", "accent2": "#818CF8", "bg": "#11151E", "alt": "#1A202D", "green": "#4ADE80"},
    {"id": "catppuccin",    "label": "Catppuccin",       "mood": "Soft Pastel",   "accent": "#89B4FA", "accent2": "#94E2D5", "bg": "#181825", "alt": "#222334", "green": "#A6E3A1"},
    {"id": "rose-pine",     "label": "Rose Pine",        "mood": "Velvet Dawn",   "accent": "#EBBCBA", "accent2": "#9CCFD8", "bg": "#191724", "alt": "#221F32", "green": "#9CCFD8"},
    {"id": "tokyo-night",   "label": "Tokyo Night",      "mood": "Deep Indigo",   "accent": "#7AA2F7", "accent2": "#7DCFFF", "bg": "#1A1B26", "alt": "#222434", "green": "#9ECE6A"},
    {"id": "nord",          "label": "Nord Frost",       "mood": "Arctic Matte",  "accent": "#88C0D0", "accent2": "#8FBCBB", "bg": "#2E3440", "alt": "#363D4C", "green": "#A3BE8C"},
    {"id": "gruvbox",       "label": "Gruvbox",          "mood": "Retro Warm",    "accent": "#83A598", "accent2": "#FABD2F", "bg": "#282828", "alt": "#32302F", "green": "#B8BB26"},
    {"id": "obsidian",      "label": "Obsidian",         "mood": "Pure Contrast", "accent": "#E4E4E7", "accent2": "#A1A1AA", "bg": "#0C0C0F", "alt": "#141419", "green": "#4ADE80"},
    {"id": "dracula",       "label": "Dracula",          "mood": "Rich Violet",   "accent": "#BD93F9", "accent2": "#8BE9FD", "bg": "#282A36", "alt": "#323544", "green": "#50FA7B"},
    {"id": "everforest",    "label": "Everforest",       "mood": "Moss & Sage",   "accent": "#A7C080", "accent2": "#83C092", "bg": "#272E33", "alt": "#313940", "green": "#A7C080"},
    {"id": "kanagawa",      "label": "Kanagawa",         "mood": "Ink Wave",      "accent": "#7E9CD8", "accent2": "#DCA561", "bg": "#1F1F28", "alt": "#282834", "green": "#98BB6C"},
    {"id": "synthwave",     "label": "Synthwave",        "mood": "Cyber Retro",   "accent": "#36F9F6", "accent2": "#FF7EDB", "bg": "#160F24", "alt": "#221738", "green": "#72F1B8"},
]

BUILTIN_LAUNCHER_TABS = [
    {"id": "all",     "label": "All (Home)", "sub": "Unified search & system tools (always enabled)", "icon": "󰍉", "locked": True},
    {"id": "ai",      "label": "AI",         "sub": "Gemini, Claude, OpenAI & Ollama queries",       "icon": "󰚩", "locked": False},
    {"id": "code",    "label": "Code",       "sub": "Isolated 4-language DSA Code Engine (hide for exams)", "icon": "󰅩", "locked": False},
    {"id": "apps",    "label": "Apps",       "sub": "Installed desktop applications",                "icon": "󰀻", "locked": False},
    {"id": "files",   "label": "Files",      "sub": "Fast home file finder (fd)",                    "icon": "󰈞", "locked": False},
    {"id": "clip",    "label": "Clip",       "sub": "Clipboard history items",                       "icon": "󰅍", "locked": False},
    {"id": "emoji",   "label": "Emoji",      "sub": "Offline Unicode emoji picker",                  "icon": "󰞅", "locked": False},
    {"id": "windows", "label": "Windows",    "sub": "Open Hyprland windows across workspaces",       "icon": "󱂬", "locked": False},
    {"id": "notes",   "label": "Notes",      "sub": "Persistent quick notes",                        "icon": "󰠮", "locked": False},
    {"id": "tasks",   "label": "Tasks",      "sub": "Interactive tasks with tick & delete",          "icon": "󰄲", "locked": False},
]

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def read_text_trimmed(path: Path, default: str = "") -> str:
    try:
        return path.read_text(encoding="utf-8", errors="ignore").strip() or default
    except OSError:
        return default


def pretty_wallpaper_name(path: Path) -> str:
    stem = path.stem.replace("-", " ").replace("_", " ")
    words = [w.capitalize() if not w.isupper() else w for w in stem.split()]
    return " ".join(words) or path.name


def scan_wallpapers(current_wp: str) -> list[dict]:
    items: list[dict] = []
    seen: set[str] = set()

    def add_wp(p: Path, bundled: bool) -> None:
        if not p.is_file() or p.suffix.lower() not in IMAGE_EXTS:
            return
        real = str(p.resolve())
        if real in seen:
            return
        seen.add(real)
        items.append(
            {
                "name": p.name,
                "label": pretty_wallpaper_name(p),
                "path": str(p),
                "bundled": bundled,
            }
        )

    if WALLPAPER_DIR.is_dir():
        for p in sorted(WALLPAPER_DIR.iterdir(), key=lambda x: (x.name != "milkyway-default.jpg", x.name.lower())):
            add_wp(p, True)

    extra_dirs = [
        HOME / "Pictures" / "Wallpapers",
        HOME / "Pictures" / "wallpapers",
        DATA_DIR / "wallpapers",
        HOME / "Pictures",
    ]
    for d in extra_dirs:
        if not d.is_dir():
            continue
        for p in sorted(d.iterdir(), key=lambda x: x.name.lower()):
            add_wp(p, False)
            if len(items) >= 48:
                break
        if len(items) >= 48:
            break

    if current_wp:
        add_wp(Path(current_wp), False)

    return items


def read_lock_config() -> dict:
    cfg: dict[str, str] = {}
    p = CFG_DIR / "lock" / "config"
    if not p.is_file():
        p = LOCK_DIR / "config"
    if p.is_file():
        for ln in p.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = ln.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, v = s.split("=", 1)
            cfg[k.strip()] = v.strip().strip('"').strip("'")
    dim_t = int(cfg.get("dim_timeout", "150") or "150")
    if dim_t <= 100:
        preset = "short"
    elif dim_t >= 260:
        preset = "relaxed"
    else:
        preset = "balanced"
    return {
        "backend": cfg.get("backend", "quickshell"),
        "theme": cfg.get("theme", "waybar"),
        "clock_style": cfg.get("clock_style", "minimal"),
        "blur_level": cfg.get("blur_level", "sharp"),
        "background": "screenshot" if cfg.get("background", "wallpaper") == "screenshot" else "wallpaper",
        "show_greeting": cfg.get("show_greeting", "true") == "true",
        "show_media": cfg.get("show_media", "true") == "true",
        "show_weather": cfg.get("show_weather", "true") == "true",
        "show_notifications": cfg.get("show_notifications", "true") == "true",
        "notif_privacy": cfg.get("notif_privacy", "false") == "true",
        "strict_privacy": cfg.get("strict_privacy", "false") == "true",
        "mute_mic_on_lock": cfg.get("mute_mic_on_lock", "false") == "true",
        "fingerprint": cfg.get("fingerprint", "false") == "true",
        "fido2": cfg.get("fido2", "true") == "true",
        "post_unlock_summary": cfg.get("post_unlock_summary", "true") == "true",
        "retry_cooldown": cfg.get("retry_cooldown", "true") == "true",
        "grace_warning_seconds": int(cfg.get("grace_warning_seconds", "12") or 12),
        "auto_clear_seconds": int(cfg.get("auto_clear_seconds", "15") or 15),
        "idle_preset": preset,
        "avatar_set": (HOME / ".face").is_file(),
        "avatar_path": str(HOME / ".face") if (HOME / ".face").is_file() else "",
    }


def read_lock_security() -> dict:
    p = LOCK_DIR / "scripts" / "sec-audit.py"
    if p.is_file():
        try:
            out = subprocess.check_output([sys.executable, str(p), "--dashboard"], text=True, stderr=subprocess.DEVNULL, timeout=2)
            return json.loads(out)
        except Exception:
            pass
    return {"failsSinceUnlock": 0, "fails24h": 0, "crashes24h": 0, "activeMethods": ["Password"], "strictPrivacy": False, "lastSummary": {}}


def read_keybinds() -> list[dict]:
    keybinds: list[dict] = []
    lua_file = CFG_DIR / "hypr" / "hyprland.lua"
    if lua_file.is_file():
        for raw in lua_file.read_text(encoding="utf-8", errors="ignore").splitlines():
            line = raw.strip()
            if line.startswith("--") or "hl.bind(" not in line:
                continue
            m = re.match(
                r'hl\.bind\(\s*(?:"([^"]+)"|mainMod\s*\.\.\s*"\s*\+\s*"\s*\.\.\s*(\w+)|([^,]+?))\s*,\s*(.+?)(?:,\s*\{[^}]*\})?\s*\)$',
                line,
            )
            if not m:
                continue
            lhs = m.group(1) or (f"Super+{m.group(2)}" if m.group(2) else (m.group(3) or ""))
            lhs = re.sub(r'mainMod\s*\.\.\s*"\s*\+\s*', "Super+", lhs).replace('"', "").replace("'", "").replace("..", "").strip()
            lhs = lhs.replace(" + ", "+")
            if not lhs or lhs == "Super+key":
                continue
            rhs = m.group(4).strip()
            m_exec = re.search(r'exec_cmd\(["\']([^"\']+)["\']\)', rhs)
            if m_exec:
                rhs = m_exec.group(1)
            keybinds.append({"keys": lhs, "action": rhs[:64]})

    if not keybinds and shutil.which("hyprctl"):
        try:
            raw_binds = json.loads(subprocess.check_output(["hyprctl", "binds", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=2))
            seen: set[str] = set()
            for b in raw_binds:
                key = b.get("key") or ""
                if not key:
                    continue
                mask = int(b.get("modmask", 0) or 0)
                mods = [name for bit, name in ((64, "Super"), (4, "Ctrl"), (8, "Alt"), (1, "Shift")) if mask & bit]
                combo = "+".join([*mods, key])
                if combo in seen:
                    continue
                seen.add(combo)
                act = f"{b.get('dispatcher', '')} {(b.get('arg') or '').strip()}".strip()
                keybinds.append({"keys": combo, "action": act[:64]})
        except Exception:
            pass
    return keybinds[:60]


def read_distro_info() -> dict:
    pretty = "Linux"
    os_id = "linux"
    for p in (Path("/etc/os-release"), Path("/usr/lib/os-release")):
        if p.is_file():
            for ln in p.read_text(encoding="utf-8", errors="ignore").splitlines():
                if ln.startswith("PRETTY_NAME="):
                    pretty = ln.split("=", 1)[1].strip().strip('"').strip("'")
                elif ln.startswith("ID="):
                    os_id = ln.split("=", 1)[1].strip().strip('"').strip("'").lower()
            break
    if any((d.exists() for d in (Path("/etc/omarchy"), DATA_DIR / "omarchy", Path("/usr/share/omarchy")))) or shutil.which("omarchy-version"):
        pretty = "Omarchy (Arch Linux)" if "omarchy" not in pretty.lower() else pretty
        os_id = "omarchy"
    return {"id": os_id, "pretty": pretty}


def read_services() -> list[dict]:
    units = [
        "waybar-shell.target",
        "milkyway-daemon.service",
        "eww-daemon.service",
        "waybar-shell.service",
        "waybar-clock.service",
        "waybar-media.service",
        "waybar-notif-watcher.service",
        "waybar-hypr-ipc.service",
        "waybar-clipboard.service",
        "waybar-launcher.service",
        "hypridle.service",
    ]
    out: list[dict] = []
    has_sys = shutil.which("systemctl") is not None
    for u in units:
        state = "unknown"
        if has_sys:
            try:
                p = subprocess.run(["systemctl", "--user", "is-active", u], capture_output=True, text=True, timeout=2)
                state = (p.stdout or p.stderr or "").strip() or "inactive"
            except Exception:
                state = "unknown"
        out.append({"name": u, "state": state, "active": state == "active"})
    return out


def read_privacy_active() -> bool:
    p = CACHE_DIR / "meeting-privacy"
    if p.is_file():
        return read_text_trimmed(p).lower() in ("1", "true", "on", "manual")
    return False


def load_ui_styles() -> list[dict]:
    reg = REPO_DIR / "styles" / "registry.json"
    if reg.is_file():
        try:
            data = json.loads(reg.read_text(encoding="utf-8"))
            return [
                {"id": s["id"], "label": s["name"], "category": s["category"], "tagline": s.get("tagline", "")}
                for s in (data.get("styles") or [])
            ]
        except Exception:
            pass
    return [{"id": "minimal", "label": "Normal Minimal", "category": "Core", "tagline": "Opaque matte surfaces, subtle 1px border"}]


def read_privacy_status() -> dict:
    p_script = EWW_SCRIPTS / "privacy.sh"
    if p_script.is_file():
        try:
            out = subprocess.check_output([str(p_script), "--status-json"], text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
            return json.loads(out)
        except Exception:
            pass
    return {"active": read_privacy_active(), "camera_active": False, "mic_active": False}


def read_snapshots() -> list[dict]:
    try:
        out = subprocess.check_output([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "list", "--json"], text=True, stderr=subprocess.DEVNULL, timeout=2)
        snaps = json.loads(out)
        return snaps[:8] if isinstance(snaps, list) else []
    except Exception:
        return []


def read_active_tokens(style_id: str) -> dict:
    try:
        out = subprocess.check_output([sys.executable, str(REPO_DIR / "scripts" / "style-engine.py"), "--tokens", style_id], text=True, stderr=subprocess.DEVNULL, timeout=2)
        return json.loads(out)
    except Exception:
        return {}


def read_extensions() -> list[dict]:
    ext_py = REPO_DIR / "scripts" / "extensions.py"
    if not ext_py.is_file():
        return []
    try:
        out = subprocess.check_output([sys.executable, str(ext_py), "--list"], text=True, stderr=subprocess.DEVNULL, timeout=2)
        return json.loads(out)
    except Exception:
        return []


def read_daemon_health() -> dict:
    try:
        sys.path.insert(0, str(REPO_DIR / "scripts"))
        import bus_client
        h = bus_client.health()
        p = bus_client.ping()
        t = bus_client.telemetry(history=False)
        st = bus_client.get_state()
        pwr = (st or {}).get("power", {}) if isinstance(st, dict) else {}
        return {"ping": p or {"ok": False}, "adapters": h or {}, "telemetry": t or {}, "power": pwr if isinstance(pwr, dict) else {}}
    except Exception:
        return {"ping": {"ok": False}, "adapters": {}, "telemetry": {}, "power": {}}


def read_muted_notif_apps() -> list[str]:
    p = CACHE_DIR / "notif-muted-apps.json"
    if not p.is_file():
        return []
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
        return [str(x).strip() for x in data if str(x).strip()] if isinstance(data, list) else []
    except Exception:
        return []


def read_media_summary() -> dict:
    for p in (Path("/tmp/media-pill-state.json"), Path("/tmp/waybar-shell-media.json")):
        if p.is_file():
            try:
                st = json.loads(p.read_text(encoding="utf-8"))
                if isinstance(st, dict):
                    return {
                        "active": bool(st.get("active", False)),
                        "title": str(st.get("title") or "Nothing Playing"),
                        "artist": str(st.get("artist") or ""),
                        "player": str(st.get("player_name") or st.get("player") or "Media"),
                        "status": str(st.get("status") or "Stopped"),
                    }
            except Exception:
                pass
    return {"active": False, "title": "Nothing Playing", "artist": "", "player": "Media", "status": "Stopped"}


def read_system_meta() -> dict:
    import platform
    return {
        "kernel": platform.release(),
        "hostname": platform.node(),
        "arch": platform.machine(),
        "hyprland": bool(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")),
        "cfg_file": str(CFG_DIR / "waybar-shell" / "config.json"),
        "cache_dir": str(CACHE_DIR),
    }


def dump_state() -> dict:
    cfg = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
    version = read_text_trimmed(REPO_DIR / "VERSION", "8.0.5")
    theme = read_text_trimmed(CACHE_DIR / "theme", "meridian")
    palette = read_text_trimmed(CACHE_DIR / "palette", "minimal-dark")
    popup_style = read_text_trimmed(CACHE_DIR / "popup-style", "minimal")
    wp_mode = read_text_trimmed(CACHE_DIR / "wallpaper-mode", "0") == "1"
    wp_path = read_text_trimmed(CACHE_DIR / "wallpaper-path", str(WALLPAPER_DIR / "milkyway-default.jpg"))
    favs = list((cfg.get("appearance") or {}).get("wallpaper_favorites") or [])
    dh = read_daemon_health()
    return {
        "version": version,
        "distro": read_distro_info(),
        "system_meta": read_system_meta(),
        "theme": theme,
        "palette": palette,
        "popup_style": popup_style,
        "ui_styles": load_ui_styles(),
        "active_tokens": read_active_tokens(popup_style),
        "wallpaper_mode": wp_mode,
        "wallpaper_path": wp_path,
        "wallpaper_favorites": favs,
        "wallpapers": scan_wallpapers(wp_path),
        "layouts": LAYOUTS,
        "palettes": PALETTES,
        "cfg": cfg,
        "lock": read_lock_config(),
        "lock_security": read_lock_security(),
        "privacy_active": read_privacy_active(),
        "privacy_status": read_privacy_status(),
        "notif_muted_apps": read_muted_notif_apps(),
        "media_summary": read_media_summary(),
        "services": read_services(),
        "snapshots": read_snapshots(),
        "extensions": read_extensions(),
        "daemon_health": dh,
        "preview_active": (CACHE_DIR / "studio-preview-flag").is_file(),
        "launcher_builtin_tabs": BUILTIN_LAUNCHER_TABS,
        "keybinds": read_keybinds(),
        "repo_dir": str(REPO_DIR),
    }


def sync_live_shell(restart_bar: bool = False) -> None:
    run_cmd([sys.executable, str(REPO_DIR / "scripts" / "style-engine.py"), "--emit"])
    popup_style = read_text_trimmed(CACHE_DIR / "popup-style", "minimal")
    if shutil.which("eww"):
        run_cmd(["eww", "update", f"popup_style={popup_style}"])
        run_cmd(["eww", "reload"])
    if shutil.which("swaync-client"):
        run_cmd(["swaync-client", "-rs"])
    if restart_bar:
        if shutil.which("systemctl"):
            run_cmd(["systemctl", "--user", "restart", "waybar-shell.service"])
    elif shutil.which("pkill"):
        run_cmd(["pkill", "-SIGUSR2", "-x", "waybar"])
    apply_lock = LOCK_DIR / "scripts" / "apply-config.sh"
    if apply_lock.is_file():
        run_cmd([str(apply_lock)], background=True)
    if (REPO_DIR / "scripts" / "milkywayd.py").is_file():
        run_cmd([sys.executable, str(REPO_DIR / "scripts" / "milkywayd.py"), "--pub", "style", json.dumps({"ui_style": popup_style})])


def run_cmd(cmd: list[str], background: bool = False) -> None:
    if background:
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    else:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def open_terminal_with(command_str: str) -> None:
    for term in ("kitty", "foot", "alacritty", "wezterm", "ghostty", "gnome-terminal"):
        if shutil.which(term):
            if term in ("gnome-terminal",):
                run_cmd([term, "--", "bash", "-lc", command_str], background=True)
            else:
                run_cmd([term, "-e", "bash", "-lc", command_str], background=True)
            return


def main() -> None:
    args = sys.argv[1:]
    if not args or args[0] == "--dump":
        print(json.dumps(dump_state(), ensure_ascii=False))
        return

    act = args[0]
    if act == "--apply-wallpaper" and len(args) > 1:
        run_cmd([str(WAYBAR_DIR / "scripts" / "set-wallpaper.sh"), args[1]])
        if read_text_trimmed(CACHE_DIR / "wallpaper-mode", "0") == "1":
            run_cmd([str(WAYBAR_DIR / "scripts" / "generate-colors.sh"), "--wallpaper", args[1]])
    elif act == "--browse-wallpaper":
        chosen = ""
        start = str(HOME / "Pictures" if (HOME / "Pictures").is_dir() else HOME)
        if shutil.which("zenity"):
            p = subprocess.run(
                [
                    "zenity", "--file-selection", "--title=Select Wallpaper",
                    f"--filename={start}/",
                    "--file-filter=Images (*.png *.jpg *.jpeg *.webp *.bmp) | *.png *.jpg *.jpeg *.webp *.bmp *.PNG *.JPG *.JPEG *.WEBP",
                ],
                capture_output=True, text=True,
            )
            chosen = p.stdout.strip()
        elif shutil.which("kdialog"):
            p = subprocess.run(["kdialog", "--getopenfilename", start, "*.png *.jpg *.jpeg *.webp *.bmp"], capture_output=True, text=True)
            chosen = p.stdout.strip()
        if chosen and Path(chosen).is_file():
            run_cmd([str(WAYBAR_DIR / "scripts" / "set-wallpaper.sh"), chosen])
    elif act == "--toggle-wallpaper-mode":
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), "--toggle-wallpaper"])
    elif act == "--set-layout" and len(args) > 1:
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), args[1]])
    elif act == "--set-palette" and len(args) > 1:
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), "--palette", args[1], "--fixed"])
    elif act in ("--set-popup-style", "--ui-style") and len(args) > 1:
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), "--ui-style", args[1]])
    elif act == "--toggle-auto-pair":
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--toggle", "appearance.auto_pair"])
    elif act == "--toggle-dock":
        run_cmd([str(EWW_SCRIPTS / "dock.sh"), "--toggle"])
    elif act == "--studio-set" and len(args) > 2:
        field, val = args[1], args[2]
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", f"appearance.{field}", val])
        if field in ("bar_height", "bar_position", "bar_primary_only"):
            # Refresh active-config.jsonc and restart waybar cleanly
            cur_theme = read_text_trimmed(CACHE_DIR / "theme", "meridian")
            run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), cur_theme])
        else:
            sync_live_shell(restart_bar=False)
    elif act == "--toggle-bar-module" and len(args) > 1:
        mod = args[1]
        cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
        hidden = list((cfg_cur.get("appearance") or {}).get("bar_hidden_modules") or [])
        if mod in hidden:
            hidden.remove(mod)
        else:
            hidden.append(mod)
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "appearance.bar_hidden_modules", json.dumps(hidden)])
        cur_theme = read_text_trimmed(CACHE_DIR / "theme", "minimal-flat")
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), cur_theme])
        if shutil.which("systemctl"):
            run_cmd(["systemctl", "--user", "restart", "waybar-shell.service"])
    elif act == "--launcher-toggle-tab" and len(args) > 1:
        tid = args[1].strip()
        valid_ids = [t["id"] for t in BUILTIN_LAUNCHER_TABS]
        if tid in valid_ids and tid != "all":
            cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
            cur_tabs = list(((cfg_cur.get("launcher") or {}).get("tabs")) or valid_ids)
            if tid in cur_tabs:
                cur_tabs = [x for x in cur_tabs if x != tid]
            else:
                cur_set = set(cur_tabs) | {tid, "all"}
                cur_tabs = [x for x in valid_ids if x in cur_set]
            if "all" not in cur_tabs:
                cur_tabs.insert(0, "all")
            run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "launcher.tabs", json.dumps(cur_tabs)])
    elif act == "--launcher-add-custom" and len(args) >= 5:
        label = args[1].strip()[:32]
        icon = (args[2].strip() or "󰀻")[:8]
        kind = args[3].strip().lower()
        if kind not in ("apps", "files", "links", "windows"):
            kind = "apps"
        query_val = args[4].strip()
        if label:
            cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
            customs = [c for c in list(((cfg_cur.get("launcher") or {}).get("custom_tabs")) or []) if isinstance(c, dict)]
            slug_base = re.sub(r"[^a-z0-9]+", "_", label.lower()).strip("_") or "tab"
            cid = f"custom_{slug_base}"
            existing_ids = {str(c.get("id", "")) for c in customs} | {t["id"] for t in BUILTIN_LAUNCHER_TABS}
            n = 2
            while cid in existing_ids:
                cid = f"custom_{slug_base}_{n}"
                n += 1
            customs.append({
                "id": cid,
                "label": label,
                "icon": icon,
                "kind": kind,
                "query": query_val,
                "enabled": True,
            })
            run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "launcher.custom_tabs", json.dumps(customs)])
    elif act == "--launcher-toggle-custom" and len(args) > 1:
        cid = args[1].strip()
        cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
        customs = [dict(c) for c in list(((cfg_cur.get("launcher") or {}).get("custom_tabs")) or []) if isinstance(c, dict)]
        for c in customs:
            if c.get("id") == cid:
                c["enabled"] = not bool(c.get("enabled", True))
                break
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "launcher.custom_tabs", json.dumps(customs)])
    elif act == "--launcher-del-custom" and len(args) > 1:
        cid = args[1].strip()
        cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
        customs = [c for c in list(((cfg_cur.get("launcher") or {}).get("custom_tabs")) or []) if isinstance(c, dict) and c.get("id") != cid]
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "launcher.custom_tabs", json.dumps(customs)])
    elif act == "--launcher-reset-tabs":
        valid_ids = [t["id"] for t in BUILTIN_LAUNCHER_TABS]
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "launcher.tabs", json.dumps(valid_ids)])
    elif act == "--studio-preview-start":
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        run_cmd([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "create", "studio-preview"])
        (CACHE_DIR / "studio-preview-flag").write_text("1", encoding="utf-8")
    elif act == "--studio-apply":
        (CACHE_DIR / "studio-preview-flag").unlink(missing_ok=True)
        sync_live_shell(restart_bar=False)
    elif act == "--studio-cancel":
        (CACHE_DIR / "studio-preview-flag").unlink(missing_ok=True)
        snaps = json.loads(subprocess.check_output([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "list", "--json"], text=True))
        target = next((s["name"] for s in snaps if s.get("label") == "studio-preview"), "")
        if target:
            run_cmd([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "restore", target])
            sync_live_shell(restart_bar=True)
    elif act == "--studio-rollback":
        (CACHE_DIR / "studio-preview-flag").unlink(missing_ok=True)
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--rollback"])
        sync_live_shell(restart_bar=True)
    elif act == "--unmute-notif-app" and len(args) > 1:
        run_cmd([str(EWW_SCRIPTS / "notifications.sh"), "--unmute-app", args[1]])
    elif act == "--run-ext" and len(args) > 1:
        run_cmd([sys.executable, str(REPO_DIR / "scripts" / "extensions.py"), "--run", args[1], "--status"])
    elif act == "--cc-action" and len(args) > 1:
        cc_py = REPO_DIR / "ui" / "quickshell" / "control-center" / "cc-backend.py"
        if cc_py.is_file():
            run_cmd([sys.executable, str(cc_py), "--action", *args[1:]])
    elif act == "--studio-reset":
        for k, v in (
            ("surface_alpha", '""'), ("card_radius", '""'), ("border_width", "1"),
            ("font_scale", "1.0"), ("bar_height", "36"), ("bar_position", '"top"'),
            ("bar_hidden_modules", "[]"), ("bar_primary_only", "false"),
            ("animation_scale", "1.0"), ("shadow_intensity", "1.0"), ("blur_level", '"sharp"'),
            ("accent_override", '""'), ("custom_gradient", '""'),
        ):
            run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", f"appearance.{k}", v])
        cur_theme = read_text_trimmed(CACHE_DIR / "theme", "minimal-flat")
        run_cmd([str(WAYBAR_DIR / "switch-theme.sh"), cur_theme])
    elif act == "--run-daynight":
        dn = EWW_SCRIPTS / "adaptive-daynight.sh"
        if dn.is_file():
            run_cmd([str(dn), "--apply"])
    elif act == "--snapshot-create":
        lbl = args[1] if len(args) > 1 else "manual"
        run_cmd([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "create", lbl])
    elif act == "--snapshot-restore" and len(args) > 1:
        run_cmd([sys.executable, str(REPO_DIR / "scripts" / "snapshot.py"), "restore", args[1]])
        sync_live_shell(restart_bar=True)
    elif act == "--service-restart" and len(args) > 1:
        allowed = {
            "waybar-shell.target", "milkyway-daemon.service", "eww-daemon.service",
            "waybar-shell.service", "waybar-clock.service", "waybar-media.service",
            "waybar-notif-watcher.service", "waybar-hypr-ipc.service",
            "waybar-clipboard.service", "waybar-launcher.service", "hypridle.service",
        }
        if args[1] in allowed and shutil.which("systemctl"):
            run_cmd(["systemctl", "--user", "restart", args[1]])
    elif act == "--copy-text" and len(args) > 1:
        if shutil.which("wl-copy"):
            subprocess.run(["wl-copy"], input=args[1], text=True)
    elif act == "--run-doctor-fix":
        open_terminal_with(f'"{REPO_DIR}/scripts/doctor.sh" --fix; echo ""; read -rp "Press Enter to close..."')
    elif act == "--fav-wallpaper" and len(args) > 1:
        cfg_cur = json.loads(subprocess.check_output([sys.executable, str(EWW_SCRIPTS / "shell-config.py")], text=True))
        favs = list((cfg_cur.get("appearance") or {}).get("wallpaper_favorites") or [])
        wp = args[1]
        if wp in favs:
            favs.remove(wp)
        else:
            favs.append(wp)
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", "appearance.wallpaper_favorites", json.dumps(favs)])
    elif act == "--card-radius" and len(args) > 1:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--card-radius", args[1]])
    elif act == "--toggle" and len(args) > 1:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--toggle", args[1]])
        if args[1].startswith("dock."):
            run_cmd([str(EWW_SCRIPTS / "dock.sh"), "--refresh"], background=True)
        elif args[1].startswith("appearance."):
            sync_live_shell(restart_bar=False)
    elif act == "--set" and len(args) > 2:
        run_cmd([sys.executable, str(EWW_SCRIPTS / "shell-config.py"), "--set-json", args[1], args[2]])
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--refresh"])
        if args[1].startswith("dock."):
            run_cmd([str(EWW_SCRIPTS / "dock.sh"), "--refresh"], background=True)
        elif args[1].startswith("appearance."):
            sync_live_shell(restart_bar=False)
    elif act == "--step-pomo" and len(args) > 2:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--step-pomo", args[1], args[2]])
    elif act == "--toggle-weather-unit":
        run_cmd([str(EWW_SCRIPTS / "weather.sh"), "--toggle-unit"])
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--refresh"])
    elif act == "--lock-set" and len(args) > 2:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--lock-set", args[1], args[2]])
    elif act == "--lock-toggle" and len(args) > 1:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--lock-toggle", args[1]])
    elif act == "--lock-idle" and len(args) > 1:
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--lock-idle", args[1]])
    elif act == "--lock-avatar":
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--lock-avatar"], background=True)
    elif act == "--lock-avatar-reset":
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--lock-avatar-reset"])
    elif act == "--lock-preview":
        run_cmd([str(LOCK_DIR / "lock.sh"), "--preview"], background=True)
    elif act == "--lock-audit-clear":
        run_cmd([sys.executable, str(LOCK_DIR / "scripts" / "sec-audit.py"), "--clear"])
    elif act == "--privacy-toggle":
        run_cmd([str(EWW_SCRIPTS / "privacy.sh"), "--toggle-meeting"])
    elif act == "--fix-call-audio":
        run_cmd([str(EWW_SCRIPTS / "audio.sh"), "--fix-call"])
    elif act == "--export-snapshot":
        run_cmd([str(EWW_SCRIPTS / "settings-ui.sh"), "--export-snapshot"])
    elif act == "--export-diagnostics":
        rep_path = CACHE_DIR / "diagnostics-report.txt"
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        doc_out = subprocess.run([str(REPO_DIR / "scripts" / "doctor.sh"), "--lint"], capture_output=True, text=True).stdout
        rep_path.write_text(doc_out, encoding="utf-8")
        os.chmod(rep_path, 0o600)
    elif act == "--restart-shell":
        run_cmd(["systemctl", "--user", "restart", "waybar-shell.target"], background=True)
    elif act == "--run-doctor":
        open_terminal_with(f'"{REPO_DIR}/scripts/doctor.sh" --lint; echo ""; read -rp "Press Enter to close..."')
    elif act == "--run-update":
        open_terminal_with(f'"{REPO_DIR}/scripts/update.sh"; echo ""; read -rp "Press Enter to close..."')

    print(json.dumps(dump_state(), ensure_ascii=False))


if __name__ == "__main__":
    main()
