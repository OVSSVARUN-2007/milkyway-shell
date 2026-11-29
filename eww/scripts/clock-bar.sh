#!/usr/bin/env bash
# clock-bar.sh — Outputs Waybar clock pill text (including active Pomodoro countdown) for Themes A & B.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
STATE_FILE="$STATE_DIR/clock-state.json"

python3 - "${1:---clock}" "$STATE_FILE" "$SCRIPTS_DIR" <<'PY'
import datetime, json, subprocess, sys
from pathlib import Path

mode, state_path, scripts_dir = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
fmt24 = False
try:
    fmt24 = subprocess.check_output([str(scripts_dir / "shell-config.py"), "--get", "clock.format_24h"], text=True).strip() == "true"
except Exception:
    pass

now = datetime.datetime.now()
pomo_suffix = ""
cls = "normal"

if state_path.exists():
    try:
        st = json.loads(state_path.read_text(encoding="utf-8"))
        pomo = st.get("pomodoro", {})
        if pomo.get("running"):
            rem = max(0, int(pomo.get("remaining", 0)))
            pomo_suffix = f"  󰔟 {rem // 60:02d}:{rem % 60:02d}"
            cls = "pomodoro"
    except Exception:
        pass

if mode == "--flat":
    t = now.strftime("%H:%M") if fmt24 else now.strftime("%I:%M %p")
    text = f"{now.strftime('%a, %d %b')}  |  {t}{pomo_suffix}"
else:
    t = now.strftime("%H:%M") if fmt24 else now.strftime("%I:%M %p")
    text = f"{t}{pomo_suffix}"

print(json.dumps({"text": text, "class": cls, "tooltip": now.strftime("%A, %d %B %Y")}))
PY
