#!/usr/bin/env bash
# media-bar.sh — Shared Waybar helper for Theme A integrated media pill and Theme B media pill.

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
  artist="$(jq -r '.artist // ""' "$STATE_JSON" 2>/dev/null || echo "")"
  status="$(jq -r '.status // "Paused"' "$STATE_JSON" 2>/dev/null || echo "Paused")"
  local cls
  cls="$(echo "$status" | tr '[:upper:]' '[:lower:]')"

  case "$MODE" in
    --title)
      local short="$title"
      [[ ${#short} -gt 20 ]] && short="${short:0:19}…"
      jq -cn --arg text "$short" --arg cls "$cls" --arg tip "$title — $artist" \
        '{text: $text, class: $cls, tooltip: $tip}'
      ;;
    --island-title)
      local combined="$title"
      [[ -n "$artist" ]] && combined="$title — $artist"
      [[ ${#combined} -gt 16 ]] && combined="${combined:0:15}…"
      jq -cn --arg text "$combined" --arg cls "$cls" --arg tip "$title — $artist" \
        '{text: $text, class: $cls, tooltip: $tip}'
      ;;
    --island-prev)
      echo "{\"text\":\"󰒮\",\"class\":\"$cls\",\"tooltip\":\"Previous\"}"
      ;;
    --island-play)
      local ico="󰐊"
      [[ "$status" == "Playing" ]] && ico="󰏤"
      echo "{\"text\":\"$ico\",\"class\":\"$cls\",\"tooltip\":\"Play / Pause\"}"
      ;;
    --island-next)
      echo "{\"text\":\"󰒭\",\"class\":\"$cls\",\"tooltip\":\"Next\"}"
      ;;
    --bars|--island-bars)
      if [[ "$status" == "Playing" ]]; then
        local frames=("▁▃▆▄" "▃▆▄▂" "▆▄▂▅" "▄▂▅▇")
        local idx=$(( $(date +%s) % 4 ))
        echo "{\"text\":\"${frames[$idx]}\",\"class\":\"playing\"}"
      else
        echo '{"text":"▁▂▃▂","class":"paused"}'
      fi
      ;;
  esac
}

trap 'emit' RTMIN+9

emit
while true; do
  if [[ "$MODE" == "--bars" || "$MODE" == "--island-bars" ]]; then
    sleep 1 &
  else
    sleep 5 &
  fi
  wait $! || true
  emit
done
