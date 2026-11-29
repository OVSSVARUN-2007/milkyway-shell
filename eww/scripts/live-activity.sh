#!/usr/bin/env bash
# live-activity.sh — iOS Live Activity pill (Recording, Timer/Pomodoro/Stopwatch, Privacy Mic/Cam, Charging).

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
CLOCK_FILE="$STATE_DIR/clock-state.json"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"

emit() {
  python3 - "$CLOCK_FILE" "$REC_PID_FILE" <<'PY'
import json, os, subprocess, sys
from pathlib import Path

clock_p, rec_p = Path(sys.argv[1]), Path(sys.argv[2])

# 1. Screen Recording
rec_active = False
if rec_p.exists():
    try:
        pid = int(rec_p.read_text().strip())
        os.kill(pid, 0)
        rec_active = True
    except Exception:
        pass
if not rec_active:
    rec_active = subprocess.run(["pgrep", "-x", "wf-recorder"], stdout=subprocess.DEVNULL).returncode == 0
if rec_active:
    print(json.dumps({"text": "󰑊  REC", "class": "recording", "tooltip": "Live Activity: Recording (click to stop)"}))
    raise SystemExit

# 2. Active Timer / Pomodoro / Stopwatch
if clock_p.exists():
    try:
        st = json.loads(clock_p.read_text(encoding="utf-8"))
        tmr = st.get("timer", {})
        if tmr.get("running"):
            s = max(0, int(tmr.get("remaining", 0)))
            print(json.dumps({"text": f"󰔛  {s//60:02d}:{s%60:02d}", "class": "timer", "tooltip": "Live Activity: Timer running"}))
            raise SystemExit
        pomo = st.get("pomodoro", {})
        if pomo.get("running"):
            s = max(0, int(pomo.get("remaining", 0)))
            ph = "Focus" if pomo.get("phase") == "focus" else "Break"
            print(json.dumps({"text": f"󱎫  {ph} {s//60:02d}:{s%60:02d}", "class": "pomodoro", "tooltip": f"Live Activity: Pomodoro {ph}"}))
            raise SystemExit
        sw = st.get("stopwatch", {})
        if sw.get("running"):
            s = max(0, int(sw.get("elapsed", 0)))
            print(json.dumps({"text": f"󰄉  {s//60:02d}:{s%60:02d}", "class": "stopwatch", "tooltip": "Live Activity: Stopwatch running"}))
            raise SystemExit
    except Exception:
        pass

# 3. iOS/macOS Privacy Dots: Active Camera (/dev/video*) or Microphone (source-outputs)
cam_apps = []
for p in Path("/proc").iterdir():
    if not p.name.isdigit():
        continue
    fd_dir = p / "fd"
    try:
        for fd in fd_dir.iterdir():
            target = os.readlink(fd)
            if target.startswith("/dev/video"):
                comm = (p / "comm").read_text(encoding="utf-8", errors="ignore").strip()
                if comm and comm not in cam_apps:
                    cam_apps.append(comm)
                break
    except Exception:
        continue

mic_apps = []
try:
    sout = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL, timeout=1.5))
    for so in sout:
        props = so.get("properties", {})
        aname = props.get("application.name") or props.get("media.name") or ""
        low = aname.lower()
        if any(skip in low for skip in ("cava", "pavucontrol", "peak detect", "pulseeffects", "easyeffects")):
            continue
        if aname and aname not in mic_apps:
            mic_apps.append(aname)
except Exception:
    pass

if cam_apps and mic_apps:
    print(json.dumps({"text": "󰄀 󰍬", "class": "privacy-cam", "tooltip": f"Camera ({', '.join(cam_apps)}) & Mic ({', '.join(mic_apps)}) active"}))
    raise SystemExit
if cam_apps:
    print(json.dumps({"text": "󰄀  Cam", "class": "privacy-cam", "tooltip": f"Camera in use: {', '.join(cam_apps)}"}))
    raise SystemExit
if mic_apps:
    print(json.dumps({"text": "󰍬  Mic", "class": "privacy-mic", "tooltip": f"Microphone in use: {', '.join(mic_apps)}"}))
    raise SystemExit

# 4. Fast Charging Live Activity (only when actively Charging or AC online < 99%)
ac_online = False
for psy in Path("/sys/class/power_supply").iterdir():
    if psy.name.startswith("BAT"):
        continue
    try:
        if (psy / "online").exists() and (psy / "online").read_text().strip() == "1":
            ac_online = True
            break
    except Exception:
        pass

for bat in sorted(Path("/sys/class/power_supply").glob("BAT*")):
    try:
        status = (bat / "status").read_text().strip()
        pct = int((bat / "capacity").read_text().strip())
        if (status == "Charging" or ac_online) and pct < 99:
            print(json.dumps({"text": f"󰂄  Charging {pct}%", "class": "charging", "tooltip": f"Live Activity: Charging ({pct}%)"}))
            raise SystemExit
    except Exception:
        pass
    break

print(json.dumps({"text": "", "class": "hidden"}))
PY
}

case "${1:-}" in
  --click)
    if pgrep -x wf-recorder >/dev/null 2>&1 || [[ -f "$REC_PID_FILE" ]]; then
      exec "$(dirname "$0")/quicksettings.sh" --toggle-record
    fi
    for bat in /sys/class/power_supply/BAT*; do
      if [[ -f "$bat/status" && "$(<"$bat/status")" == "Charging" ]]; then
        if ! grep -q '"running": true' "$CLOCK_FILE" 2>/dev/null; then
          exec "$(dirname "$0")/popup-toggle.sh" battery
        fi
      fi
      break
    done
    exec "$(dirname "$0")/popup-toggle.sh" clock
    ;;
  *)
    emit
    ;;
esac
