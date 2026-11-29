#!/usr/bin/env bash
# transient.sh — Displays brief (2.5s) transient events on Theme A's Dynamic Island without interrupting expanded/popup states.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ISLAND_STATE_FILE="$STATE_DIR/island-state"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
THEME_FILE="$STATE_DIR/theme"
TOKEN_FILE="$STATE_DIR/transient-token"
STATE_JSON="/tmp/waybar-shell-media.json"

KIND="${1:-}"
ICON="${2:-󰂚}"
TITLE="${3:-Notice}"
BODY="${4:-}"
PROGRESS="${5:--1}"

[[ -n "$KIND" ]] || exit 0

# Only in Theme A
THEME="floating-purple"
[[ -f "$THEME_FILE" ]] && THEME="$(<"$THEME_FILE")"
[[ "$THEME" == "floating-purple" ]] || exit 0

# Respect per-event toggle in ~/.config/waybar-shell/config.json
ENABLED="$("$SCRIPTS_DIR/shell-config.py" --get "transients.$KIND" 2>/dev/null || echo true)"
[[ "$ENABLED" == "true" ]] || exit 0

# Never interrupt an expanded island or an open popup
CUR_ISLAND="hidden"
[[ -f "$ISLAND_STATE_FILE" ]] && CUR_ISLAND="$(<"$ISLAND_STATE_FILE")"
CUR_POPUP=""
[[ -f "$ACTIVE_POPUP_FILE" ]] && CUR_POPUP="$(<"$ACTIVE_POPUP_FILE")"
if [[ "$CUR_ISLAND" == "expanded" || -n "$CUR_POPUP" ]]; then
  exit 0
fi

command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || exit 0

TOKEN="$(date +%s%N)"
echo "$TOKEN" > "$TOKEN_FILE"
echo "transient" > "$ISLAND_STATE_FILE"

MON=""
[[ -f "$STATE_DIR/focused-monitor" ]] && MON="$(<"$STATE_DIR/focused-monitor")"
if [[ -n "$MON" ]]; then
  eww open dynamic_island --screen "$MON" >/dev/null 2>&1 || true
else
  eww open dynamic_island >/dev/null 2>&1 || true
fi

eww update \
  island_state="transient" \
  transient_icon="$ICON" \
  transient_title="$TITLE" \
  transient_body="$BODY" \
  transient_progress="$PROGRESS" >/dev/null 2>&1 || true

pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true

(
  sleep 2.5
  if [[ -f "$TOKEN_FILE" && "$(<"$TOKEN_FILE")" == "$TOKEN" ]]; then
    if [[ -f "$ISLAND_STATE_FILE" && "$(<"$ISLAND_STATE_FILE")" == "transient" ]]; then
      ACTIVE="false"
      if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
        ACTIVE="$(jq -r '.active // false' "$STATE_JSON" 2>/dev/null || echo false)"
      fi
      if [[ "$ACTIVE" == "true" ]]; then
        echo "pill" > "$ISLAND_STATE_FILE"
        eww update island_state="pill" >/dev/null 2>&1 || true
      else
        echo "hidden" > "$ISLAND_STATE_FILE"
        eww update island_state="hidden" >/dev/null 2>&1 || true
        eww close dynamic_island >/dev/null 2>&1 || true
      fi
      pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true
    fi
  fi
) >/dev/null 2>&1 &
