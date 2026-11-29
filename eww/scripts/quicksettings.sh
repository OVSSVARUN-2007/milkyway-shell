#!/usr/bin/env bash
# quicksettings.sh — Quick settings toggles (Wi-Fi, BT, DND, night-light, screenshot, screen recorder, power profile).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"

is_recording() {
  if [[ -f "$REC_PID_FILE" ]]; then
    local pid
    pid="$(<"$REC_PID_FILE")"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
    rm -f "$REC_PID_FILE"
  fi
  pgrep -x wf-recorder >/dev/null 2>&1 || pgrep -x wl-screenrec >/dev/null 2>&1
}

refresh_all() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  "$SCRIPTS_DIR/network.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/brightness.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/battery.sh" --refresh >/dev/null 2>&1 || true
  local rec="false"
  is_recording && rec="true"
  eww update qs_recording="$rec" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --refresh)
    refresh_all
    ;;
  --recording-bar)
    if is_recording; then
      echo '{"text":"󰑊 REC","class":"active","tooltip":"Click to stop screen recording"}'
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
  --screenshot)
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    sleep 0.2
    DIR="$HOME/Pictures/Screenshots"
    mkdir -p "$DIR"
    OUT="$DIR/screenshot-$(date +%Y%m%d-%H%M%S).png"
    if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then
      GEOM="$(slurp 2>/dev/null || true)"
      if [[ -n "$GEOM" ]]; then
        grim -g "$GEOM" "$OUT"
        command -v wl-copy >/dev/null 2>&1 && wl-copy < "$OUT" || true
        notify-send -u normal "Screenshot Saved" "$OUT" >/dev/null 2>&1 || true
      fi
    else
      notify-send -u normal "Screenshot" "Install grim and slurp to take screenshots." >/dev/null 2>&1 || true
    fi
    ;;
  --toggle-record)
    if is_recording; then
      if [[ -f "$REC_PID_FILE" ]]; then
        kill -INT "$(<"$REC_PID_FILE")" 2>/dev/null || true
        rm -f "$REC_PID_FILE"
      fi
      pkill -INT -x wf-recorder >/dev/null 2>&1 || pkill -INT -x wl-screenrec >/dev/null 2>&1 || true
      notify-send -u normal "Screen Recording" "Recording stopped and saved." >/dev/null 2>&1 || true
    else
      "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      DIR="$HOME/Videos/Recordings"
      mkdir -p "$DIR"
      OUT="$DIR/recording-$(date +%Y%m%d-%H%M%S).mp4"
      if command -v wf-recorder >/dev/null 2>&1; then
        nohup wf-recorder -f "$OUT" >/dev/null 2>&1 &
        echo $! > "$REC_PID_FILE"
        notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
      elif command -v wl-screenrec >/dev/null 2>&1; then
        nohup wl-screenrec -f "$OUT" >/dev/null 2>&1 &
        echo $! > "$REC_PID_FILE"
        notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
      else
        notify-send -u normal "Screen Recording" "Install wf-recorder or wl-screenrec." >/dev/null 2>&1 || true
      fi
    fi
    sleep 0.2
    refresh_all
    ;;
esac
