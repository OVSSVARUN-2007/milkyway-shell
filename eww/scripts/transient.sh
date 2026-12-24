#!/usr/bin/env bash
# transient.sh — Hardware-reactive Glass HUD / OSD (volume, brightness, device/codec, night-light, notifications).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
THEME_FILE="$STATE_DIR/theme"
TOKEN_FILE="$STATE_DIR/transient-token"

KIND="${1:-}"
ICON="${2:-󰂚}"
TITLE="${3:-Notice}"
BODY="${4:-}"
PROGRESS="${5:--1}"
URGENCY="${6:-normal}"

[[ -n "$KIND" ]] || exit 0

THEME="floating-islands"
[[ -f "$THEME_FILE" ]] && THEME="$(<"$THEME_FILE")"
[[ "$THEME" != "minimal-flat" && "$THEME" != "flat-blue" ]] || exit 0

OSD_ENABLED="$("$SCRIPTS_DIR/shell-config.py" --get "osd.enabled" 2>/dev/null || echo true)"
[[ "$OSD_ENABLED" == "true" ]] || exit 0

ENABLED="$("$SCRIPTS_DIR/shell-config.py" --get "transients.$KIND" 2>/dev/null || echo true)"
[[ "$ENABLED" == "true" ]] || exit 0

# Suppress transient island overlays during active screen sharing or Meeting Privacy Shield
if [[ -f "$STATE_DIR/meeting-privacy" || -f "$STATE_DIR/share-auto-privacy" ]]; then
  exit 0
fi
if [[ -x "$SCRIPTS_DIR/privacy.sh" ]] && "$SCRIPTS_DIR/privacy.sh" --is-sharing >/dev/null 2>&1; then
  exit 0
fi

# Never interrupt an open popup or expanded island
CUR_POPUP=""
[[ -f "$ACTIVE_POPUP_FILE" ]] && CUR_POPUP="$(<"$ACTIVE_POPUP_FILE")"
[[ -z "$CUR_POPUP" ]] || exit 0

command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || exit 0

# Enrich volume OSD with active output device when body is empty
if [[ "$KIND" == "volume" && -z "$BODY" ]] && command -v wpctl >/dev/null 2>&1; then
  DEV="$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.description = "\(.*\)"/\1/p' | head -n1 || true)"
  [[ -n "$DEV" ]] && BODY="$DEV"
fi

TIMEOUT_MS="$("$SCRIPTS_DIR/shell-config.py" --get "osd.timeout_ms" 2>/dev/null || echo 2200)"
SLEEP_SEC="$(python3 -c "print(max(1.0, min(6.0, int('${TIMEOUT_MS:-2200}')/1000.0)))" 2>/dev/null || echo 2.2)"

TOKEN="$(date +%s%N)"
echo "$TOKEN" > "$TOKEN_FILE"

MON=""
[[ -f "$STATE_DIR/focused-monitor" ]] && MON="$(<"$STATE_DIR/focused-monitor")"
BAR_POS="top"
if [[ -x "$SCRIPTS_DIR/shell-config.py" ]] && command -v python3 >/dev/null 2>&1; then
  BAR_POS="$(python3 "$SCRIPTS_DIR/shell-config.py" --get appearance.bar_position 2>/dev/null || echo top)"
fi
[[ "$BAR_POS" == "bottom" ]] || BAR_POS="top"
if [[ -n "$MON" ]]; then
  eww open --no-daemonize transient_island --screen "$MON" --anchor "${BAR_POS} center" >/dev/null 2>&1 || true
else
  eww open --no-daemonize transient_island --anchor "${BAR_POS} center" >/dev/null 2>&1 || true
fi

eww update \
  transient_icon="$ICON" \
  transient_title="$TITLE" \
  transient_body="$BODY" \
  transient_progress="$PROGRESS" \
  transient_urgency="$URGENCY" >/dev/null 2>&1 || true

(
  sleep "$SLEEP_SEC"
  if [[ -f "$TOKEN_FILE" && "$(<"$TOKEN_FILE")" == "$TOKEN" ]]; then
    eww close transient_island >/dev/null 2>&1 || true
  fi
) >/dev/null 2>&1 &
