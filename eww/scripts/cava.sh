#!/usr/bin/env bash
# cava.sh — Streams JSON bar heights from cava ONLY while media is Playing using zero per-frame subprocesses.

set -euo pipefail

STATE_JSON="/tmp/waybar-shell-media.json"
CAVA_CONF="/tmp/waybar-shell-cava.conf"
IDLE_BARS='[4,6,4,8,5,7,4,6,5,4]'

cat > "$CAVA_CONF" <<'EOF'
[general]
framerate = 14
bars = 10
sensitivity = 100

[input]
method = pulse
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 22
bar_delimiter = 59
frame_delimiter = 10

[smoothing]
monstercat = 1
noise_reduction = 78
EOF

is_playing() {
  [[ -f "$STATE_JSON" ]] && grep -q '"status": "Playing"' "$STATE_JSON" 2>/dev/null
}

echo "$IDLE_BARS"

while true; do
  if ! command -v cava >/dev/null 2>&1 || ! is_playing; then
    echo "$IDLE_BARS"
    sleep 1
    continue
  fi

  cava -p "$CAVA_CONF" 2>/dev/null | awk -F';' '
    {
      if (NF < 10) next;
      out = "[";
      for (i = 1; i <= 10; i++) {
        v = ($i + 0) + 3;
        if (v < 3) v = 3;
        if (v > 25) v = 25;
        out = out (i > 1 ? "," : "") v;
      }
      out = out "]";
      if (out != prev) {
        print out;
        fflush();
        prev = out;
      }
    }
  ' &
  AWK_PID=$!

  while kill -0 "$AWK_PID" 2>/dev/null; do
    if ! is_playing; then
      pkill -P $$ -x cava >/dev/null 2>&1 || true
      kill "$AWK_PID" 2>/dev/null || true
      break
    fi
    sleep 0.5
  done
  wait "$AWK_PID" 2>/dev/null || true
  echo "$IDLE_BARS"
  sleep 0.4
done
