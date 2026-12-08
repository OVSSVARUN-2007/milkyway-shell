#!/usr/bin/env python3
"""clock-tools.py — Persistent Timer, Alarm, Stopwatch (+laps), and Pomodoro (+live lengths) for v3."""

import datetime
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from zoneinfo import ZoneInfo

SCRIPTS_DIR = Path(__file__).resolve().parent
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
STATE_FILE = STATE_DIR / "clock-state.json"


def load_shell_cfg() -> dict:
    try:
        if CONFIG_FILE.exists():
            return json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
    except Exception:
        pass
    return {}


def save_shell_cfg(cfg: dict):
    CONFIG_FILE.parent.mkdir(parents=True, exist_ok=True)
    CONFIG_FILE.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")


def default_state() -> dict:
    cfg = load_shell_cfg().get("pomodoro", {})
    focus_sec = int(cfg.get("focus_min", 25)) * 60
    return {
        "active_tab": "menu",
        "timer": {"total": 300, "remaining": 300, "running": False, "last_tick": 0.0},
        "alarm": {"hour": 7, "minute": 30, "enabled": False, "fired_date": ""},
        "stopwatch": {"elapsed": 0.0, "running": False, "last_tick": 0.0, "laps": []},
        "pomodoro": {
            "phase": "focus",
            "remaining": focus_sec,
            "running": False,
            "cycle": 1,
            "last_tick": 0.0,
        },
    }


def load_state() -> dict:
    if not STATE_FILE.exists():
        st = default_state()
        save_state(st)
        return st
    try:
        st = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        st.setdefault("stopwatch", {}).setdefault("laps", [])
        return st
    except Exception:
        return default_state()


def save_state(st: dict):
    STATE_FILE.write_text(json.dumps(st), encoding="utf-8")


def fmt_mmss(sec: float) -> str:
    s = max(0, int(sec))
    h, rem = divmod(s, 3600)
    m, s2 = divmod(rem, 60)
    return f"{h:02d}:{m:02d}:{s2:02d}" if h else f"{m:02d}:{s2:02d}"


def push_eww(st: dict):
    if not shutil.which("eww"):
        return
    cfg = load_shell_cfg()
    fmt24 = cfg.get("clock", {}).get("format_24h", False)
    pomo_cfg = cfg.get("pomodoro", {})
    focus_min = int(pomo_cfg.get("focus_min", 25))
    break_min = int(pomo_cfg.get("short_break_min", 5))

    now = datetime.datetime.now()
    time_str = now.strftime("%H:%M:%S") if fmt24 else now.strftime("%I:%M:%S %p")
    date_str = now.strftime("%a, %d %b %Y")

    pomo = st["pomodoro"]
    tmr = st["timer"]
    alm = st["alarm"]
    sw = st["stopwatch"]
    today_s = now.strftime("%Y-%m-%d")
    pstats = st.get("pomo_stats", {})
    pomo_done_today = int(pstats.get("done", 0)) if pstats.get("date") == today_s else 0

    world_list = []
    zones = cfg.get("clock", {}).get("world_zones", ["UTC", "America/New_York", "Europe/London", "Asia/Tokyo"])
    if isinstance(zones, list):
        for tz in zones[:5]:
            try:
                zt = datetime.datetime.now(ZoneInfo(str(tz)))
                city = str(tz).split("/")[-1].replace("_", " ")
                world_list.append({
                    "tz": str(tz),
                    "city": city,
                    "time": zt.strftime("%H:%M" if fmt24 else "%I:%M %p"),
                    "day": zt.strftime("%a %d"),
                })
            except Exception:
                pass

    phase_labels = {"focus": "Focus", "short_break": "Short Break", "long_break": "Long Break"}
    subprocess.Popen(
        [
            "eww",
            "update",
            f"clock_time={time_str}",
            f"clock_date={date_str}",
            f"clock_tab={st.get('active_tab', 'menu')}",
            f"timer_str={fmt_mmss(tmr['remaining'])}",
            f"timer_running={'true' if tmr['running'] else 'false'}",
            f"alarm_str={alm['hour']:02d}:{alm['minute']:02d}",
            f"alarm_enabled={'true' if alm['enabled'] else 'false'}",
            f"sw_str={fmt_mmss(sw['elapsed'])}",
            f"sw_running={'true' if sw['running'] else 'false'}",
            f"sw_laps_json={json.dumps(sw.get('laps', [])[:4])}",
            f"pomo_str={fmt_mmss(pomo['remaining'])}",
            f"pomo_phase={phase_labels.get(pomo['phase'], 'Focus')}",
            f"pomo_cycle={pomo['cycle']}",
            f"pomo_running={'true' if pomo['running'] else 'false'}",
            f"pomo_focus_min={focus_min}",
            f"pomo_break_min={break_min}",
            f"pomo_done_today={pomo_done_today}",
            f"clock_world_json={json.dumps(world_list)}",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def main():
    if len(sys.argv) < 2:
        sys.exit(0)
    cmd = sys.argv[1]
    st = load_state()
    now = time.time()
    full_cfg = load_shell_cfg()
    cfg = full_cfg.get("pomodoro", {})

    if cmd == "--refresh":
        push_eww(st)
        return
    if cmd == "--tab":
        target = sys.argv[2] if len(sys.argv) > 2 else "menu"
        st["active_tab"] = "menu" if st.get("active_tab") == target else target
    elif cmd == "--timer-set":
        mins = int(sys.argv[2])
        st["timer"] = {"total": mins * 60, "remaining": mins * 60, "running": False, "last_tick": now}
    elif cmd == "--timer-adj":
        delta = int(sys.argv[2]) * 60
        rem = max(60, st["timer"]["remaining"] + delta)
        st["timer"]["remaining"] = rem
        st["timer"]["total"] = max(st["timer"]["total"], rem)
    elif cmd == "--timer-toggle":
        st["timer"]["running"] = not st["timer"]["running"]
        st["timer"]["last_tick"] = now
    elif cmd == "--timer-reset":
        st["timer"]["running"] = False
        st["timer"]["remaining"] = st["timer"]["total"]
    elif cmd == "--alarm-hour":
        st["alarm"]["hour"] = (st["alarm"]["hour"] + int(sys.argv[2])) % 24
        st["alarm"]["fired_date"] = ""
    elif cmd == "--alarm-min":
        st["alarm"]["minute"] = (st["alarm"]["minute"] + int(sys.argv[2])) % 60
        st["alarm"]["fired_date"] = ""
    elif cmd == "--alarm-toggle":
        st["alarm"]["enabled"] = not st["alarm"]["enabled"]
        st["alarm"]["fired_date"] = ""
    elif cmd == "--sw-toggle":
        st["stopwatch"]["running"] = not st["stopwatch"]["running"]
        st["stopwatch"]["last_tick"] = now
    elif cmd == "--sw-lap":
        laps = st["stopwatch"].setdefault("laps", [])
        laps.insert(0, f"Lap {len(laps) + 1}: {fmt_mmss(st['stopwatch']['elapsed'])}")
        st["stopwatch"]["laps"] = laps[:6]
    elif cmd == "--sw-reset":
        st["stopwatch"] = {"elapsed": 0.0, "running": False, "last_tick": now, "laps": []}
    elif cmd == "--pomo-toggle":
        st["pomodoro"]["running"] = not st["pomodoro"]["running"]
        st["pomodoro"]["last_tick"] = now
    elif cmd == "--pomo-adj-focus":
        val = max(5, min(90, int(cfg.get("focus_min", 25)) + int(sys.argv[2])))
        full_cfg.setdefault("pomodoro", {})["focus_min"] = val
        save_shell_cfg(full_cfg)
        if not st["pomodoro"]["running"] and st["pomodoro"]["phase"] == "focus":
            st["pomodoro"]["remaining"] = val * 60
    elif cmd == "--pomo-adj-break":
        val = max(1, min(30, int(cfg.get("short_break_min", 5)) + int(sys.argv[2])))
        full_cfg.setdefault("pomodoro", {})["short_break_min"] = val
        save_shell_cfg(full_cfg)
        if not st["pomodoro"]["running"] and st["pomodoro"]["phase"] == "short_break":
            st["pomodoro"]["remaining"] = val * 60
    elif cmd == "--pomo-reset":
        st["pomodoro"] = {
            "phase": "focus",
            "remaining": int(cfg.get("focus_min", 25)) * 60,
            "running": False,
            "cycle": 1,
            "last_tick": now,
        }
    elif cmd == "--pomo-skip":
        p = st["pomodoro"]
        cycles_long = int(cfg.get("cycles_before_long", 4))
        if p["phase"] == "focus":
            if p["cycle"] % cycles_long == 0:
                p["phase"] = "long_break"
                p["remaining"] = int(cfg.get("long_break_min", 15)) * 60
            else:
                p["phase"] = "short_break"
                p["remaining"] = int(cfg.get("short_break_min", 5)) * 60
        else:
            p["phase"] = "focus"
            p["cycle"] += 1
            p["remaining"] = int(cfg.get("focus_min", 25)) * 60
        p["last_tick"] = now
    elif cmd == "--settings":
        subprocess.run([str(SCRIPTS_DIR / "shell-config.py"), "--toggle", "clock.format_24h"], stdout=subprocess.DEVNULL)

    save_state(st)
    push_eww(st)


if __name__ == "__main__":
    main()
