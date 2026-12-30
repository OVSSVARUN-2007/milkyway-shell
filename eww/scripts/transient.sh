#!/usr/bin/env bash
# transient.sh — Hardware-reactive HUD / OSD (volume, brightness, device/codec, night-light, power, alerts).
# Routes to Quickshell OSD when ui.popup_backend == "quickshell", with Eww transient_island fallback.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
REPO_DIR="$(cd "$SCRIPTS_DIR/../.." && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
TOKEN_FILE="$STATE_DIR/transient-token"

KIND="${1:-}"
ICON="${2:-󰂚}"
TITLE="${3:-Notice}"
BODY="${4:-}"
PROGRESS="${5:--1}"
URGENCY="${6:-normal}"

[[ -n "$KIND" ]] || exit 0

OSD_ENABLED="$("$SCRIPTS_DIR/shell-config.py" --get "osd.enabled" 2>/dev/null || echo true)"
[[ "$OSD_ENABLED" == "true" ]] || exit 0

ENABLED="$("$SCRIPTS_DIR/shell-config.py" --get "transients.$KIND" 2>/dev/null || echo true)"
[[ "$ENABLED" == "true" ]] || exit 0

# Suppress OSD overlays during active screen sharing or Meeting Privacy Shield
if [[ -f "$STATE_DIR/meeting-privacy" || -f "$STATE_DIR/share-auto-privacy" ]]; then
  exit 0
fi
if [[ -x "$SCRIPTS_DIR/privacy.sh" ]] && "$SCRIPTS_DIR/privacy.sh" --is-sharing >/dev/null 2>&1; then
  exit 0
fi

# Never interrupt an open Eww popup
CUR_POPUP=""
[[ -f "$ACTIVE_POPUP_FILE" ]] && CUR_POPUP="$(<"$ACTIVE_POPUP_FILE")"
[[ -z "$CUR_POPUP" ]] || exit 0

# Enrich volume OSD with active output device when body is empty
if [[ "$KIND" == "volume" && -z "$BODY" ]] && command -v wpctl >/dev/null 2>&1; then
  DEV="$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.description = "\(.*\)"/\1/p' | head -n1 || true)"
  [[ -n "$DEV" ]] && BODY="$DEV"
fi

TIMEOUT_MS="$("$SCRIPTS_DIR/shell-config.py" --get "osd.timeout_ms" 2>/dev/null || echo 2200)"
BAR_POS="$("$SCRIPTS_DIR/shell-config.py" --get "appearance.bar_position" 2>/dev/null || echo top)"
[[ "$BAR_POS" == "bottom" ]] || BAR_POS="top"
POPUP_BE="$("$SCRIPTS_DIR/shell-config.py" --get "ui.popup_backend" 2>/dev/null || echo quickshell)"

QS_OSD="$REPO_DIR/ui/quickshell/osd/shell.qml"
if [[ "$POPUP_BE" == "quickshell" && -f "$QS_OSD" ]] && { command -v quickshell >/dev/null 2>&1 || command -v qs >/dev/null 2>&1; }; then
  if ! pgrep -f "ui/quickshell/osd" >/dev/null 2>&1; then
    QS_BIN="$(command -v quickshell 2>/dev/null || command -v qs)"
    setsid -f "$QS_BIN" -n -p "$QS_OSD" >/dev/null 2>&1 || true
    sleep 0.08
  fi
  python3 - "$STATE_DIR/qs-osd.json" "$ICON" "$TITLE" "$BODY" "$PROGRESS" "$URGENCY" "$BAR_POS" "$TIMEOUT_MS" <<'PY'
import json, os, sys
p, icon, title, body, prog, urg, bpos, tout = sys.argv[1:9]
try:
    prog_i = int(float(prog))
except Exception:
    prog_i = -1
try:
    tout_i = int(tout)
except Exception:
    tout_i = 2200
tmp = p + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump({"visible": True, "icon": icon, "title": title, "body": body, "progress": prog_i, "urgency": urg, "bar_position": bpos, "timeout_ms": tout_i}, f)
os.replace(tmp, p)
PY
  exit 0
fi

command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || exit 0
SLEEP_SEC="$(python3 -c "print(max(1.0, min(6.0, int('${TIMEOUT_MS:-2200}')/1000.0)))" 2>/dev/null || echo 2.2)"

TOKEN="$(date +%s%N)"
echo "$TOKEN" > "$TOKEN_FILE"

MON=""
[[ -f "$STATE_DIR/focused-monitor" ]] && MON="$(<"$STATE_DIR/focused-monitor")"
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
