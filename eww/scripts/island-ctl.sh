#!/usr/bin/env bash
# island-ctl.sh — Controls Theme A dynamic island states (expand, collapse, hover-leave 1s, player switcher, transient).

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ISLAND_STATE_FILE="$STATE_DIR/island-state"
HOVER_TOKEN_FILE="$STATE_DIR/island-hover-token"
STATE_JSON="/tmp/waybar-shell-media.json"

has_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1
}

expand_island() {
  has_eww || return 0
  # Close any open popup so popup + expanded island never collide
  "$(dirname "$0")/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
  echo "expanded" > "$ISLAND_STATE_FILE"
  date +%s%N > "$HOVER_TOKEN_FILE"
  local mon=""
  [[ -f "$STATE_DIR/focused-monitor" ]] && mon="$(<"$STATE_DIR/focused-monitor")"
  if [[ -n "$mon" ]]; then
    eww open island_backdrop --screen "$mon" >/dev/null 2>&1 || true
    eww open dynamic_island --screen "$mon" >/dev/null 2>&1 || true
  else
    eww open island_backdrop >/dev/null 2>&1 || true
    eww open dynamic_island >/dev/null 2>&1 || true
  fi
  eww update island_state="expanded" >/dev/null 2>&1 || true
}

collapse_island() {
  has_eww || return 0
  local active="false"
  if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
    active="$(jq -r '.active // false' "$STATE_JSON" 2>/dev/null || echo false)"
  fi
  eww close island_backdrop >/dev/null 2>&1 || true
  eww close player_switcher >/dev/null 2>&1 || true
  if [[ "$active" == "true" ]]; then
    echo "pill" > "$ISLAND_STATE_FILE"
    eww update island_state="pill" >/dev/null 2>&1 || true
  else
    echo "hidden" > "$ISLAND_STATE_FILE"
    eww update island_state="hidden" >/dev/null 2>&1 || true
    eww close dynamic_island >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  expand)
    expand_island
    ;;
  collapse)
    collapse_island
    ;;
  toggle)
    CUR="pill"
    [[ -f "$ISLAND_STATE_FILE" ]] && CUR="$(<"$ISLAND_STATE_FILE")"
    if [[ "$CUR" == "expanded" ]]; then
      collapse_island
    else
      expand_island
    fi
    ;;
  hover-enter)
    date +%s%N > "$HOVER_TOKEN_FILE"
    ;;
  hover-leave)
    CUR="pill"
    [[ -f "$ISLAND_STATE_FILE" ]] && CUR="$(<"$ISLAND_STATE_FILE")"
    [[ "$CUR" == "expanded" ]] || exit 0
    TOKEN="$(date +%s%N)"
    echo "$TOKEN" > "$HOVER_TOKEN_FILE"
    (
      sleep 1
      if [[ -f "$HOVER_TOKEN_FILE" && "$(<"$HOVER_TOKEN_FILE")" == "$TOKEN" ]]; then
        if [[ -f "$ISLAND_STATE_FILE" && "$(<"$ISLAND_STATE_FILE")" == "expanded" ]]; then
          "$(dirname "$0")/island-ctl.sh" collapse
        fi
      fi
    ) >/dev/null 2>&1 &
    ;;
  player-switcher)
    has_eww || exit 0
    COUNT=0
    if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      COUNT="$(jq -r '.players | length' "$STATE_JSON" 2>/dev/null || echo 0)"
    fi
    # Show player switcher ONLY when more than one player exists
    if [[ "$COUNT" -gt 1 ]]; then
      "$(dirname "$0")/popup-toggle.sh" player_switcher
    fi
    ;;
esac
