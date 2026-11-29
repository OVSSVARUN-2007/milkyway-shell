#!/usr/bin/env bash
# cava.sh — Streams JSON bar heights from cava ONLY while media is Playing; sleeps silently otherwise.

set -euo pipefail

STATE_JSON="/tmp/waybar-shell-media.json"
CAVA_CONF="/tmp/waybar-shell-cava.conf"
IDLE_BARS='[4,6,4,8,5,7,4,6,5,4]'

cat > "$CAVA_CONF" <<'EOF'
[general]
framerate = 24
bars = 10
sensitivity = 100

[input]
method = pulse
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 24
bar_delimiter = 59
frame_delimiter = 10

[smoothing]
monstercat = 1
noise_reduction = 80
EOF

is_playing() {
  if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
    [[ "$(jq -r '.status // "Stopped"' "$STATE_JSON" 2>/dev/null)" == "Playing" ]]
    return $?
  fi
  return 1
}

echo "$IDLE_BARS"

while true; do
  if ! command -v cava >/dev/null 2>&1 || ! is_playing; then
    echo "$IDLE_BARS"
    sleep 1
    continue
  fi

  # Run cava until playback pauses or stops
  cava -p "$CAVA_CONF" 2>/dev/null | while IFS= read -r line; do
    if ! is_playing; then
      pkill -P $$ -x cava >/dev/null 2>&1 || true
      echo "$IDLE_BARS"
      break
    fi
    # Convert semicolon-separated 0..24 values into [h1,h2,...] (min 3px, max 26px)
    python3 -c '
import sys
vals = [max(3, min(26, int(x) + 3)) for x in sys.argv[1].strip("; \n").split(";") if x.isdigit()]
if len(vals) == 10:
    print("[" + ",".join(map(str, vals)) + "]")
' "$line" 2>/dev/null || true
  done
  echo "$IDLE_BARS"
  sleep 0.5
done
