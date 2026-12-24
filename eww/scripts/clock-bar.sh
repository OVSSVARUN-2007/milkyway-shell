#!/usr/bin/env bash
# clock-bar.sh — Ultra-lightweight Waybar clock helper (zero Python, uses date + sysfs/json only when needed).

set -euo pipefail

MODE="${1:---clock}"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
STATE_FILE="$STATE_DIR/clock-state.json"
CFG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/waybar-shell/config.json"

FMT24="false"
if [[ -f "$CFG_FILE" ]] && grep -q '"format_24h": *true' "$CFG_FILE" 2>/dev/null; then
  FMT24="true"
fi

if [[ "$FMT24" == "true" ]]; then
  TIME_STR="$(date '+%H:%M')"
else
  TIME_STR="$(date '+%I:%M %p')"
fi
DATE_SHORT="$(date '+%a, %d %b')"
TIP="$(date '+%A, %d %B %Y')"

POMO_SUFFIX=""
CLS="normal"

if [[ -f "$STATE_FILE" ]] && grep -q '"running": *true' "$STATE_FILE" 2>/dev/null && command -v jq >/dev/null 2>&1; then
  REM="$(jq -r 'if .pomodoro.running then (.pomodoro.remaining // 0 | floor) else -1 end' "$STATE_FILE" 2>/dev/null || echo -1)"
  if [[ "$REM" -ge 0 ]]; then
    printf -v POMO_SUFFIX '  󰔟 %02d:%02d' $(( REM / 60 )) $(( REM % 60 ))
    CLS="pomodoro"
  fi
fi

if [[ "$MODE" == "--date" ]]; then
  TEXT="$(date '+%a, %d %b %Y')"
  CLS="date"
elif [[ "$MODE" == "--flat" ]]; then
  TEXT="${DATE_SHORT}  |  ${TIME_STR}${POMO_SUFFIX}"
else
  TEXT="${TIME_STR}${POMO_SUFFIX}"
fi

printf '{"text":"%s","class":"%s","tooltip":"%s"}\n' "${TEXT//\"/\\\"}" "$CLS" "${TIP//\"/\\\"}"
