#!/usr/bin/env bash
# island-ctl.sh — Controls Theme A expanded Dynamic Island box and player switcher.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
HOVER_TOKEN_FILE="$STATE_DIR/island-hover-token"
STATE_JSON="/tmp/waybar-shell-media.json"

case "${1:-}" in
  expand|toggle)
    date +%s%N > "$HOVER_TOKEN_FILE"
    exec "$SCRIPTS_DIR/popup-toggle.sh" dynamic_island
    ;;
  collapse)
    exec "$SCRIPTS_DIR/popup-toggle.sh" --close-all
    ;;
  hover-enter)
    date +%s%N > "$HOVER_TOKEN_FILE"
    ;;
  hover-leave)
    CUR=""
    [[ -f "$ACTIVE_POPUP_FILE" ]] && CUR="$(<"$ACTIVE_POPUP_FILE")"
    [[ "$CUR" == "dynamic_island" ]] || exit 0
    TOKEN="$(date +%s%N)"
    echo "$TOKEN" > "$HOVER_TOKEN_FILE"
    (
      sleep 1
      if [[ -f "$HOVER_TOKEN_FILE" && "$(<"$HOVER_TOKEN_FILE")" == "$TOKEN" ]]; then
        if [[ -f "$ACTIVE_POPUP_FILE" && "$(<"$ACTIVE_POPUP_FILE")" == "dynamic_island" ]]; then
          "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        fi
      fi
    ) >/dev/null 2>&1 &
    ;;
  player-switcher)
    COUNT=0
    if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      COUNT="$(jq -r '.players | length' "$STATE_JSON" 2>/dev/null || echo 0)"
    fi
    if [[ "$COUNT" -gt 1 ]]; then
      exec "$SCRIPTS_DIR/popup-toggle.sh" player_switcher
    fi
    ;;
esac
