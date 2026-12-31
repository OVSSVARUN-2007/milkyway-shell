#!/usr/bin/env python3
"""shell-config.py — Unified Single Source of Truth configuration (schema v800) with atomic writes, validation, pre-migration backups & rollback."""

import datetime
import json
import os
import shutil
import sys
from pathlib import Path

CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell"
CONFIG_FILE = CONFIG_DIR / "config.json"
BACKUP_DIR = CONFIG_DIR / "backups"
LOCK_CFG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "lock" / "config"
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
REPO_VERSION_FILE = Path(__file__).resolve().parents[2] / "VERSION"
SCHEMA_VERSION = 900

DEFAULTS = {
    "schema_version": SCHEMA_VERSION,
    "appearance": {
        "bar_layout": "minimal-flat",
        "palette": "minimal-dark",
        "ui_style": "minimal",
        "color_scheme": "dark",
        "glass_variant": "minimal",
        "reduced_motion": False,
        "auto_pair": False,
        "wallpaper_mode": False,
        "wallpaper_path": "",
        "wallpaper_day": "",
        "wallpaper_night": "",
        "adaptive_day_night": False,
        "wallpaper_favorites": [],
        "animated_wallpaper": False,
        "card_radius": "",
        "border_width": 1,
        "font_scale": 1.0,
        "icon_scale": 1.0,
        "bar_height": 32,
        "bar_position": "top",
        "bar_hidden_modules": [],
        "bar_primary_only": False,
        "animation_scale": 1.0,
        "shadow_intensity": 1.0,
        "accent_override": "",
        "custom_gradient": "",
        "surface_alpha": "",
        "blur_level": "balanced",
    },
    "ui": {
        "popup_backend": "quickshell",
        "bar_backend": "waybar",
        "notif_backend": "swaync",
    },
    "lock": {
        "backend": "quickshell",
        "theme": "waybar",
        "clock_style": "minimal",
        "blur_level": "sharp",
        "background": "wallpaper",
        "dim_timeout": 150,
        "lock_timeout": 300,
        "dpms_timeout": 330,
        "suspend_timeout": 900,
        "grace_warning_seconds": 12,
        "fingerprint": False,
        "fido2": True,
        "show_greeting": True,
        "show_media": True,
        "show_weather": True,
        "show_notifications": True,
        "notif_privacy": True,
        "strict_privacy": False,
        "mute_mic_on_lock": False,
    },
    "desktop": {
        "widgets_enabled": True,
        "standby_clock_24h": False,
        "standby_show_agenda": True,
        "standby_show_weather": True,
        "standby_show_media": True,
    },
    "dock": {
        "enabled": True,
        "position": "bottom",
        "icon_size": 40,
        "auto_hide": False,
        "pinned": [],
    },
    "osd": {
        "enabled": True,
        "timeout_ms": 2200,
        "show_codec": True,
        "show_device": True,
    },
    "sysperf": {
        "net_iface": "auto",
        "disk_mount": "/",
    },
    "telemetry": {
        "poll_cpu_ms": 2000,
        "poll_gpu_ms": 3000,
        "poll_temp_ms": 3000,
        "history_samples": 60,
    },
    "power": {
        "ac_profile": "balanced",
        "battery_profile": "power-saver",
        "auto_profile_switch": False,
        "low_battery_pct": 15,
    },
    "intelligence": {
        "code_engine_enabled": True,
        "math_plotting": True,
        "contextual_desktop": False,
        "ocr_context": False,
    },
    "launcher": {
        "tabs": ["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes", "tasks"],
        "custom_tabs": [],
        "search_history": [],
        "show_hints": True,
    },
    "audio": {
        "pinned_apps": {},
    },
    "weather": {
        "lat": None,
        "lon": None,
        "city": "",
        "unit": "celsius",
        "provider": "auto",
    },
    "pomodoro": {
        "focus_min": 25,
        "short_break_min": 5,
        "long_break_min": 15,
        "cycles_before_long": 4,
        "auto_dnd": False,
    },
    "clock": {
        "format_24h": False,
        "world_zones": ["UTC", "America/New_York", "Europe/London", "Asia/Tokyo"],
    },
    "calendar": {
        "source": "auto",
        "open_cmd": "",
        "ics_urls": [],
        "holiday_countries": ["IN"],
        "holidays_telugu": True,
    },
    "transients": {
        "volume": True,
        "brightness": True,
        "charger": True,
        "low_battery": True,
        "notification": True,
    },
    "idle": {
        "inhibit_on_fullscreen": True,
        "inhibit_on_media": True,
    },
    "privacy": {
        "auto_meeting_on_share": True,
        "auto_close_popups": True,
        "shield_previews": True,
        "redact_sensitive_apps": True,
        "auto_on_calendar_meet": False,
        "bt_auto_restore": True,
        "redact_apps": [
            "org.keepassxc.KeePassXC",
            "Bitwarden",
            "1Password",
            "Gcr-prompter",
            "pinentry.*",
            "polkit-gnome-authentication-agent-1",
            "hyprpolkitagent",
        ],
    },
    "clipboard": {
        "max_items": 40,
        "pinned": [],
        "sensitive_ttl_sec": 60,
        "auto_expire_sensitive": True,
    },
    "ai": {
        "provider": "auto",
        "model": "",
        "api_key": "",
        "ollama_url": "http://127.0.0.1:11434",
        "stream": True,
    },
}


def deep_merge(base: dict, override: dict) -> dict:
    out = dict(base)
    for k, v in override.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = deep_merge(out[k], v)
        else:
            out[k] = v
    return out


def atomic_write_text(path: Path, content: str, mode: int = 0o600) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(content, encoding="utf-8")
    os.chmod(tmp, mode)
    os.replace(tmp, path)


def atomic_write_json(path: Path, payload: dict, mode: int = 0o600) -> None:
    atomic_write_text(path, json.dumps(payload, indent=2, ensure_ascii=False) + "\n", mode=mode)


def _read_lock_ini(path: Path) -> dict:
    res = {}
    if not path.exists():
        return res
    try:
        for line in path.read_text(encoding="utf-8").splitlines():
            s = line.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, v = s.split("=", 1)
            k = k.strip()
            v = v.strip()
            if v.lower() == "true":
                res[k] = True
            elif v.lower() == "false":
                res[k] = False
            elif v.isdigit():
                res[k] = int(v)
            else:
                res[k] = v
    except Exception:
        pass
    return res


def _seed_from_legacy_state(merged: dict) -> dict:
    """Import existing lock/config & cache style flags when migrating from <700."""
    app = merged.setdefault("appearance", {})
    if STATE_DIR.exists():
        for key, fname in (
            ("bar_layout", "theme"),
            ("palette", "palette"),
            ("ui_style", "popup-style"),
            ("wallpaper_path", "wallpaper-path"),
        ):
            p = STATE_DIR / fname
            if not app.get(key) and p.exists():
                try:
                    val = p.read_text(encoding="utf-8").strip()
                    if val:
                        app[key] = val
                except Exception:
                    pass
        wpm = STATE_DIR / "wallpaper-mode"
        if wpm.exists():
            try:
                app["wallpaper_mode"] = wpm.read_text(encoding="utf-8").strip() == "1"
            except Exception:
                pass
    if LOCK_CFG_FILE.exists():
        lmap = _read_lock_ini(LOCK_CFG_FILE)
        lock_sec = merged.setdefault("lock", {})
        for k, v in lmap.items():
            if k in lock_sec:
                lock_sec[k] = v
    return merged


def backup_before_migration(prev_ver: int) -> Path | None:
    ts = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    dest = BACKUP_DIR / f"pre-v{SCHEMA_VERSION}-from-v{prev_ver}-{ts}"
    try:
        dest.mkdir(parents=True, exist_ok=True)
        if CONFIG_FILE.exists():
            shutil.copy2(CONFIG_FILE, dest / "config.json")
        if LOCK_CFG_FILE.exists():
            shutil.copy2(LOCK_CFG_FILE, dest / "lock.config")
        return dest
    except Exception:
        return None


def rollback_latest() -> tuple[bool, str]:
    if not BACKUP_DIR.exists():
        return False, "No pre-migration backups found"
    snaps = sorted([d for d in BACKUP_DIR.iterdir() if d.is_dir()], key=lambda p: p.name, reverse=True)
    if not snaps:
        return False, "No backup directories found"
    latest = snaps[0]
    cfg_bak = latest / "config.json"
    if not cfg_bak.exists():
        return False, f"Backup {latest.name} has no config.json"
    atomic_write_text(CONFIG_FILE, cfg_bak.read_text(encoding="utf-8"))
    lock_bak = latest / "lock.config"
    if lock_bak.exists():
        atomic_write_text(LOCK_CFG_FILE, lock_bak.read_text(encoding="utf-8"))
    return True, str(latest)


def validate_config(cfg: dict) -> tuple[bool, list[str]]:
    errors: list[str] = []
    if not isinstance(cfg, dict):
        return False, ["Root config must be a JSON object"]
    app = cfg.get("appearance", {})
    if app.get("bar_position") not in ("top", "bottom"):
        errors.append("appearance.bar_position must be 'top' or 'bottom'")
    if app.get("blur_level") not in ("sharp", "soft", "balanced", "deep"):
        errors.append("appearance.blur_level must be sharp|soft|balanced|deep")
    if app.get("color_scheme", "dark") not in ("auto", "light", "dark"):
        errors.append("appearance.color_scheme must be auto|light|dark")
    if app.get("glass_variant", "minimal") not in ("minimal", "clear", "tinted"):
        errors.append("appearance.glass_variant must be minimal|clear|tinted")
    ui = cfg.get("ui", {})
    if ui.get("popup_backend", "quickshell") not in ("quickshell", "eww"):
        errors.append("ui.popup_backend must be quickshell|eww")
    try:
        bh = int(app.get("bar_height", 32))
        if bh < 22 or bh > 64:
            errors.append("appearance.bar_height must be between 22 and 64")
    except Exception:
        errors.append("appearance.bar_height must be an integer")
    try:
        fs = float(app.get("font_scale", 1.0))
        if fs < 0.7 or fs > 1.6:
            errors.append("appearance.font_scale must be between 0.7 and 1.6")
    except Exception:
        errors.append("appearance.font_scale must be numeric")
    w = cfg.get("weather", {})
    if w.get("unit") not in ("celsius", "fahrenheit"):
        errors.append("weather.unit must be celsius|fahrenheit")
    if w.get("provider", "auto") not in ("auto", "metno", "openmeteo", "wttr"):
        errors.append("weather.provider must be auto|metno|openmeteo|wttr")
    lck = cfg.get("lock", {})
    if lck.get("backend") not in ("quickshell", "hyprlock"):
        errors.append("lock.backend must be quickshell|hyprlock")
    if lck.get("clock_style") not in ("minimal", "split", "compact", "ring"):
        errors.append("lock.clock_style must be minimal|split|compact|ring")
    return len(errors) == 0, errors


def sync_lock_ini(cfg: dict) -> None:
    """Write ~/.config/lock/config from unified config if parent exists or lock is managed."""
    if not LOCK_CFG_FILE.parent.exists() and not LOCK_CFG_FILE.exists():
        return
    lck = cfg.get("lock", {})
    lines = [
        "# ~/.config/lock/config — Synced from unified config.json (schema v900)",
        f"backend = {lck.get('backend', 'quickshell')}",
        f"theme = {lck.get('theme', 'waybar')}",
        f"clock_style = {lck.get('clock_style', 'minimal')}",
        f"blur_level = {lck.get('blur_level', 'sharp')}",
        f"background = {lck.get('background', 'wallpaper')}",
        f"dim_timeout = {int(lck.get('dim_timeout', 150))}",
        f"lock_timeout = {int(lck.get('lock_timeout', 300))}",
        f"dpms_timeout = {int(lck.get('dpms_timeout', 330))}",
        f"suspend_timeout = {int(lck.get('suspend_timeout', 900))}",
        f"grace_warning_seconds = {int(lck.get('grace_warning_seconds', 12))}",
    ]
    for bkey in (
        "fingerprint",
        "fido2",
        "show_greeting",
        "show_media",
        "show_weather",
        "show_notifications",
        "notif_privacy",
        "strict_privacy",
        "mute_mic_on_lock",
    ):
        lines.append(f"{bkey} = {'true' if lck.get(bkey, False) else 'false'}")
    atomic_write_text(LOCK_CFG_FILE, "\n".join(lines) + "\n", mode=0o644)


def load_config() -> dict:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if not CONFIG_FILE.exists():
        initial = deep_merge(DEFAULTS, {})
        atomic_write_json(CONFIG_FILE, initial)
        return initial
    try:
        user_cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        prev_ver = int(user_cfg.get("schema_version", 0) or 0)
        merged = deep_merge(DEFAULTS, user_cfg)
        if prev_ver < SCHEMA_VERSION:
            if CONFIG_FILE.exists():
                backup_before_migration(prev_ver)
            if prev_ver > 0:
                merged = _seed_from_legacy_state(merged)
            merged["schema_version"] = SCHEMA_VERSION
            atomic_write_json(CONFIG_FILE, merged)
        return merged
    except Exception:
        return DEFAULTS


def _emit_bus(cfg: dict) -> None:
    try:
        bus_cli = Path(__file__).resolve().parents[2] / "scripts" / "bus_client.py"
        if bus_cli.exists():
            import importlib.util
            spec = importlib.util.spec_from_file_location("bus_client", str(bus_cli))
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            mod.publish("config", {"schema_version": cfg.get("schema_version"), "appearance": cfg.get("appearance", {})})
    except Exception:
        pass


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--version":
        ver = REPO_VERSION_FILE.read_text(encoding="utf-8").strip() if REPO_VERSION_FILE.exists() else "7.0.0"
        print(ver)
        return
    if len(sys.argv) > 1 and sys.argv[1] == "--path":
        print(CONFIG_FILE)
        return
    if len(sys.argv) > 1 and sys.argv[1] == "--rollback":
        ok, info = rollback_latest()
        print(json.dumps({"ok": ok, "detail": info}))
        raise SystemExit(0 if ok else 1)

    cfg = load_config()
    if len(sys.argv) > 1 and sys.argv[1] == "--validate":
        ok, errs = validate_config(cfg)
        print(json.dumps({"ok": ok, "schema_version": cfg.get("schema_version"), "errors": errs}, indent=2))
        raise SystemExit(0 if ok else 1)
    elif len(sys.argv) > 1 and sys.argv[1] == "--sync-lock":
        sync_lock_ini(cfg)
        print(json.dumps({"ok": True}))
        return
    elif len(sys.argv) > 1 and sys.argv[1] == "--get":
        cur = cfg
        for part in sys.argv[2].split("."):
            if isinstance(cur, dict) and part in cur:
                cur = cur[part]
            else:
                cur = ""
                break
        print(json.dumps(cur) if isinstance(cur, (dict, list, bool)) else ("" if cur is None else cur))
    elif len(sys.argv) > 2 and sys.argv[1] == "--toggle":
        keys = sys.argv[2].split(".")
        cur = cfg
        for k in keys[:-1]:
            cur = cur.setdefault(k, {})
        cur[keys[-1]] = not bool(cur.get(keys[-1], False))
        atomic_write_json(CONFIG_FILE, cfg)
        if keys[0] == "lock":
            sync_lock_ini(cfg)
        _emit_bus(cfg)
        print(json.dumps(cur[keys[-1]]))
    elif len(sys.argv) > 3 and sys.argv[1] == "--set-json":
        keys = sys.argv[2].split(".")
        cur = cfg
        for k in keys[:-1]:
            cur = cur.setdefault(k, {})
        cur[keys[-1]] = json.loads(sys.argv[3])
        ok, errs = validate_config(cfg)
        if not ok:
            print(json.dumps({"ok": False, "errors": errs}), file=sys.stderr)
            raise SystemExit(1)
        atomic_write_json(CONFIG_FILE, cfg)
        if keys[0] == "lock":
            sync_lock_ini(cfg)
        _emit_bus(cfg)
        print(json.dumps(cur[keys[-1]]))
    else:
        print(json.dumps(cfg, indent=2))


if __name__ == "__main__":
    main()
