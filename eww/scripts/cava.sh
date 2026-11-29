#!/usr/bin/env bash
# cava.sh — Streams smooth 30 FPS JSON bar heights from cava while media is Playing.

set -euo pipefail

STATE_JSON="/tmp/waybar-shell-media.json"
CAVA_CONF="/tmp/waybar-shell-cava.conf"
IDLE_BARS='[4,6,8,10,7,9,6,8,5,4]'

cat > "$CAVA_CONF" <<'EOF'
[general]
framerate = 30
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
monstercat = 1.5
waves = 1
noise_reduction = 86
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
      maxv = 0;
      for (i = 1; i <= 10; i++) {
        raw = ($i + 0);
        if (raw > maxv) maxv = raw;
      }
      t += 0.22;
      out = "[";
      for (i = 1; i <= 10; i++) {
        target = ($i + 0) + 3;
        if (maxv == 0) {
          # Subtle flowing wave during silent breaks while track is Playing
          target = int(6 + 4.5 * sin(t + i * 0.65) + 0.5);
        }
        if (s[i] == 0) s[i] = target;
        s[i] = 0.42 * target + 0.58 * s[i];
        v = int(s[i] + 0.5);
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
  sleep 0.3
done
