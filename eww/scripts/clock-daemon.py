#!/usr/bin/env python3
"""clock-daemon.py — Background tick service for Timer, Alarm, Stopwatch, and Pomodoro."""

import datetime
import json
import os
import shutil
import signal
import subprocess
import threading
import time
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
REPO_SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
if str(REPO_SCRIPTS) not in sys.path:
    import sys as _sys
    _sys.path.insert(0, str(REPO_SCRIPTS))
try:
    import bus_client as _bus
except Exception:
    _bus = None
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_FILE = STATE_DIR / "clock-state.json"
STOP_EVT = threading.Event()


def play_alert(title: str, body: str):
    if shutil.which("notify-send"):
        subprocess.Popen(["notify-send", "-u", "normal", "-a", "Milkyway Shell", title, body])
    for sound in [
        "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
        "/usr/share/sounds/freedesktop/stereo/complete.oga",
    ]:
        if Path(sound).exists():
            if shutil.which("paplay"):
                subprocess.Popen(["paplay", sound], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                break
            elif shutil.which("pw-play"):
                subprocess.Popen(["pw-play", sound], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                break


def main():
    signal.signal(signal.SIGTERM, lambda *_: STOP_EVT.set())
    signal.signal(signal.SIGINT, lambda *_: STOP_EVT.set())
    last_cal_check = 0.0

    while not STOP_EVT.is_set():
        if not STATE_FILE.exists():
            subprocess.run([str(SCRIPTS_DIR / "clock-tools.py"), "--refresh"], stdout=subprocess.DEVNULL)
            STOP_EVT.wait(2.0)
            continue

        try:
            st = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            STOP_EVT.wait(2.0)
            continue

        now = time.time()
        changed = False
        any_active = False

        # Timer tick
        tmr = st["timer"]
        if tmr["running"]:
            any_active = True
            dt = now - float(tmr.get("last_tick") or now)
            tmr["last_tick"] = now
            tmr["remaining"] = max(0.0, tmr["remaining"] - dt)
            changed = True
            if tmr["remaining"] <= 0:
                tmr["running"] = False
                tmr["remaining"] = tmr["total"]
                play_alert("Timer Complete", "Your countdown timer has finished.")

        # Stopwatch tick
        sw = st["stopwatch"]
        if sw["running"]:
            any_active = True
            dt = now - float(sw.get("last_tick") or now)
            sw["last_tick"] = now
            sw["elapsed"] += dt
            changed = True

        # Pomodoro tick
        pomo = st["pomodoro"]
        if pomo["running"]:
            any_active = True
            dt = now - float(pomo.get("last_tick") or now)
            pomo["last_tick"] = now
            pomo["remaining"] = max(0.0, pomo["remaining"] - dt)
            changed = True
            if pomo["remaining"] <= 0:
                cfg = json.loads(subprocess.check_output([str(SCRIPTS_DIR / "shell-config.py")], text=True)).get("pomodoro", {})
                cycles_long = int(cfg.get("cycles_before_long", 4))
                if pomo["phase"] == "focus":
                    today_s = datetime.datetime.now().strftime("%Y-%m-%d")
                    pstats = st.setdefault("pomo_stats", {"date": today_s, "done": 0})
                    if pstats.get("date") != today_s:
                        pstats["date"] = today_s
                        pstats["done"] = 0
                    pstats["done"] = int(pstats.get("done", 0)) + 1
                    if pomo["cycle"] % cycles_long == 0:
                        pomo["phase"] = "long_break"
                        pomo["remaining"] = int(cfg.get("long_break_min", 15)) * 60
                        play_alert("Pomodoro", "Focus complete! Time for a long break.")
                    else:
                        pomo["phase"] = "short_break"
                        pomo["remaining"] = int(cfg.get("short_break_min", 5)) * 60
                        play_alert("Pomodoro", "Focus complete! Time for a short break.")
                    if cfg.get("auto_dnd") and shutil.which("swaync-client"):
                        subprocess.Popen(["swaync-client", "-df", "-sw"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                else:
                    pomo["phase"] = "focus"
                    pomo["cycle"] += 1
                    pomo["remaining"] = int(cfg.get("focus_min", 25)) * 60
                    play_alert("Pomodoro", f"Break finished! Starting focus cycle {pomo['cycle']}.")
                    if cfg.get("auto_dnd") and shutil.which("swaync-client"):
                        subprocess.Popen(["swaync-client", "-dn", "-sw"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        # Alarm check
        alm = st["alarm"]
        if alm["enabled"]:
            dt_now = datetime.datetime.now()
            today = dt_now.strftime("%Y-%m-%d")
            if dt_now.hour == alm["hour"] and dt_now.minute == alm["minute"] and alm.get("fired_date") != today:
                alm["fired_date"] = today
                alm["enabled"] = False
                changed = True
                play_alert("Alarm", f"Alarm for {alm['hour']:02d}:{alm['minute']:02d}")

        active_pop = ""
        pop_file = STATE_DIR / "active-popup"
        if pop_file.exists():
            try:
                active_pop = pop_file.read_text(encoding="utf-8").strip()
            except Exception:
                pass

        if changed:
            STATE_FILE.write_text(json.dumps(st), encoding="utf-8")
            subprocess.run(["pkill", "-RTMIN+7", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if _bus is not None:
                _bus.publish("clock", st)
        if active_pop == "clock_popup":
            subprocess.run([str(SCRIPTS_DIR / "clock-tools.py"), "--refresh"], stdout=subprocess.DEVNULL)

        if now - last_cal_check >= 60.0:
            last_cal_check = now
            subprocess.Popen(
                [str(SCRIPTS_DIR / "calendar.sh"), "--check-reminders"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            subprocess.Popen(
                [str(SCRIPTS_DIR / "adaptive-daynight.sh"), "--check"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )

        STOP_EVT.wait(1.0 if (any_active or active_pop == "clock_popup") else 5.0)


if __name__ == "__main__":
    main()
