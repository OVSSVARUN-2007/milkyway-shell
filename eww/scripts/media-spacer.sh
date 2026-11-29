#!/usr/bin/env bash
# media-spacer.sh — Emits reserved center spacer JSON for Theme A when a player is active.

set -euo pipefail

STATE_JSON="/tmp/waybar-shell-media.json"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"

emit_state() {
  local active="false"
  if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
    active="$(jq -r '.active // false' "$STATE_JSON" 2>/dev/null || echo false)"
  fi
  local island_st="pill"
  [[ -f "$STATE_DIR/island-state" ]] && island_st="$(<"$STATE_DIR/island-state")"
  if [[ "$active" == "true" || "$island_st" == "transient" ]]; then
    echo '{"text":" ","class":"active"}'
  else
    echo '{"text":"","class":"hidden"}'
  fi
}

trap 'emit_state' RTMIN+9

emit_state
while true; do
  sleep 5 &
  wait $! || true
  emit_state
done
