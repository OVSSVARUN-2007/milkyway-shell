#!/usr/bin/env bash
# media-bar.sh — Waybar helper for Theme B media pill (title and animated bars).

set -euo pipefail

MODE="${1:---title}"
STATE_JSON="/tmp/waybar-shell-media.json"

emit() {
  if [[ ! -f "$STATE_JSON" ]] || ! command -v jq >/dev/null 2>&1; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  local active title artist status
  active="$(jq -r '.active // false' "$STATE_JSON" 2>/dev/null || echo false)"
  if [[ "$active" != "true" ]]; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  title="$(jq -r '.title // ""' "$STATE_JSON" 2>/dev/null || echo "")"
  status="$(jq -r '.status // "Paused"' "$STATE_JSON" 2>/dev/null || echo "Paused")"

  if [[ "$MODE" == "--title" ]]; then
    if [[ ${#title} -gt 24 ]]; then
      title="${title:0:23}…"
    fi
    jq -cn --arg text "$title" --arg cls "$(echo "$status" | tr '[:upper:]' '[:lower:]')" \
      '{text: $text, class: $cls, tooltip: $text}'
  else
    if [[ "$status" == "Playing" ]]; then
      local frames=("▁▃▆▄" "▃▆▄▂" "▆▄▂▅" "▄▂▅▇")
      local idx=$(( $(date +%s) % 4 ))
      echo "{\"text\":\"${frames[$idx]}\",\"class\":\"playing\"}"
    else
      echo '{"text":"▁▁▁▁","class":"paused"}'
    fi
  fi
}

trap 'emit' RTMIN+9

emit
while true; do
  if [[ "$MODE" == "--bars" ]]; then
    sleep 1 &
  else
    sleep 5 &
  fi
  wait $! || true
  emit
done
