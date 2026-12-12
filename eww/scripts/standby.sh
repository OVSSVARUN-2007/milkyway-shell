#!/usr/bin/env bash
# standby.sh — Toggles iOS-style StandBy ambient desk dashboard (Clock + Weather + Agenda + Music).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

has_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1
}

toggle_standby() {
  has_eww || exit 0
  if eww active-windows 2>/dev/null | grep -q "standby_overlay"; then
    eww close standby_overlay >/dev/null 2>&1 || true
    exit 0
  fi

  "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/clock-tools.py" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/weather.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/calendar.sh" --refresh >/dev/null 2>&1 || true

  local mon=""
  [[ -f "${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell/focused-monitor" ]] && mon="$(<"${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell/focused-monitor")"
  if [[ -n "$mon" ]]; then
    eww open --no-daemonize standby_overlay --screen "$mon" >/dev/null 2>&1 || true
  else
    eww open --no-daemonize standby_overlay >/dev/null 2>&1 || true
  fi
}

case "${1:---toggle}" in
  --close)
    has_eww && eww close standby_overlay >/dev/null 2>&1 || true
    ;;
  --toggle|*)
    toggle_standby
    ;;
esac
