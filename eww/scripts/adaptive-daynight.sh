#!/usr/bin/env bash
# adaptive-daynight.sh — Sunrise/sunset automatic Day/Night wallpaper & style switcher (uses cached weather.json, zero network calls).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
WEATHER_CACHE="$STATE_DIR/weather.json"
PHASE_FILE="$STATE_DIR/adaptive-phase"
SHELL_CFG="$SCRIPTS_DIR/shell-config.py"

[[ "${1:-}" == "--check" ]] || exit 0

ENABLED="$(python3 "$SHELL_CFG" --get appearance.adaptive_day_night 2>/dev/null || echo false)"
[[ "$ENABLED" == "true" ]] || exit 0

PHASE="$(python3 - "$WEATHER_CACHE" <<'PY'
import datetime, json, sys
from pathlib import Path
sr, ss = "06:30", "18:30"
wp = Path(sys.argv[1])
if wp.is_file():
    try:
        w = json.loads(wp.read_text(encoding="utf-8"))
        if w.get("sunrise") and ":" in str(w["sunrise"]):
            sr = str(w["sunrise"])[:5]
        if w.get("sunset") and ":" in str(w["sunset"]):
            ss = str(w["sunset"])[:5]
    except Exception:
        pass
now_hm = datetime.datetime.now().strftime("%H:%M")
print("day" if (sr <= now_hm < ss) else "night")
PY
)"

PREV=""
[[ -f "$PHASE_FILE" ]] && PREV="$(<"$PHASE_FILE")"
[[ "$PHASE" != "$PREV" ]] || exit 0

printf '%s\n' "$PHASE" > "$PHASE_FILE"
WP_CUSTOM="$(python3 "$SHELL_CFG" --get "appearance.wallpaper_${PHASE}" 2>/dev/null || echo "")"
if [[ -n "$WP_CUSTOM" && -f "$WP_CUSTOM" ]]; then
  "$WAYBAR_DIR/scripts/set-wallpaper.sh" "$WP_CUSTOM" >/dev/null 2>&1 || true
fi
