#!/usr/bin/env python3
"""shell-config.py — Initializes and queries ~/.config/waybar-shell/config.json."""

import json
import os
import sys
from pathlib import Path

CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell"
CONFIG_FILE = CONFIG_DIR / "config.json"
REPO_VERSION_FILE = Path(__file__).resolve().parents[2] / "VERSION"
SCHEMA_VERSION = 601

DEFAULTS = {
    "schema_version": SCHEMA_VERSION,
    "appearance": {
        "card_radius": "",
        "accent_override": "",
        "surface_alpha": "",
    },
    "sysperf": {
        "net_iface": "auto",
        "disk_mount": "/",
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
    "ai": {
        "provider": "auto",
        "model": "",
        "api_key": "",
        "ollama_url": "http://127.0.0.1:11434",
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


def load_config() -> dict:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if not CONFIG_FILE.exists():
        CONFIG_FILE.write_text(json.dumps(DEFAULTS, indent=2) + "\n", encoding="utf-8")
        return DEFAULTS
    try:
        user_cfg = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        merged = deep_merge(DEFAULTS, user_cfg)
        # Transparent schema migration: fill new defaults if schema_version bumped
        if int(user_cfg.get("schema_version", 0) or 0) < SCHEMA_VERSION:
            merged["schema_version"] = SCHEMA_VERSION
            CONFIG_FILE.write_text(json.dumps(merged, indent=2) + "\n", encoding="utf-8")
        return merged
    except Exception:
        return DEFAULTS


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--version":
        ver = REPO_VERSION_FILE.read_text(encoding="utf-8").strip() if REPO_VERSION_FILE.exists() else "6.1.0"
        print(ver)
        return
    cfg = load_config()
    if len(sys.argv) > 1 and sys.argv[1] == "--path":
        print(CONFIG_FILE)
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
        CONFIG_FILE.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(cur[keys[-1]]))
    elif len(sys.argv) > 3 and sys.argv[1] == "--set-json":
        keys = sys.argv[2].split(".")
        cur = cfg
        for k in keys[:-1]:
            cur = cur.setdefault(k, {})
        cur[keys[-1]] = json.loads(sys.argv[3])
        CONFIG_FILE.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(cur[keys[-1]]))
    else:
        print(json.dumps(cfg, indent=2))


if __name__ == "__main__":
    main()
