#!/usr/bin/env bash
# capture.sh — Smart Capture Toolbar (Region, Active Window, Fullscreen screenshot + Screen Record with audio toggle).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"
REC_AUDIO_FILE="$STATE_DIR/capture-audio"
LAST_SHOT_FILE="$STATE_DIR/last-screenshot"

push_eww() {
  local rec="false" aud="false" last=""
  if [[ -f "$REC_PID_FILE" ]] && kill -0 "$(<"$REC_PID_FILE")" 2>/dev/null; then
    rec="true"
  elif pgrep -x wf-recorder >/dev/null 2>&1 || pgrep -x wl-screenrec >/dev/null 2>&1; then
    rec="true"
  fi
  [[ -f "$REC_AUDIO_FILE" && "$(<"$REC_AUDIO_FILE")" == "1" ]] && aud="true"
  [[ -f "$LAST_SHOT_FILE" && -f "$(<"$LAST_SHOT_FILE")" ]] && last="$(<"$LAST_SHOT_FILE")"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update qs_recording="$rec" cap_audio="$aud" cap_last_shot="$last" >/dev/null 2>&1 || true
}

finish_shot() {
  local out="$1"
  if [[ -f "$out" ]]; then
    echo "$out" > "$LAST_SHOT_FILE"
    command -v wl-copy >/dev/null 2>&1 && wl-copy < "$out" || true
    notify-send -u normal -i "$out" "Screenshot Saved & Copied" "$out" >/dev/null 2>&1 || true
    "$SCRIPTS_DIR/transient.sh" notification "󰄀" "Screenshot Captured" "$(basename "$out") copied to clipboard" -1 >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  --refresh)
    push_eww
    ;;
  --toggle-audio)
    if [[ -f "$REC_AUDIO_FILE" && "$(<"$REC_AUDIO_FILE")" == "1" ]]; then
      echo "0" > "$REC_AUDIO_FILE"
    else
      echo "1" > "$REC_AUDIO_FILE"
    fi
    push_eww
    ;;
  --shot-region)
    setsid -f bash -c '
      if [[ "$(cat "'"$STATE_DIR"'/active-popup" 2>/dev/null || true)" == "capture_popup" ]]; then
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        sleep 0.22
      fi
      DIR="$HOME/Pictures/Screenshots"
      mkdir -p "$DIR"
      OUT="$DIR/screenshot-$(date +%Y%m%d-%H%M%S).png"
      if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then
        GEOM="$(slurp 2>/dev/null || true)"
        if [[ -n "$GEOM" ]]; then
          grim -g "$GEOM" "$OUT"
          echo "$OUT" > "'"$LAST_SHOT_FILE"'"
          command -v wl-copy >/dev/null 2>&1 && wl-copy --type image/png < "$OUT" || true
          notify-send -u normal -i "$OUT" "Screenshot Saved & Copied" "$OUT" >/dev/null 2>&1 || true
          "$HOME/.config/eww/scripts/transient.sh" notification "󰄀" "Screenshot Captured" "$(basename "$OUT") copied" -1 >/dev/null 2>&1 || true
        fi
      fi
    ' >/dev/null 2>&1
    ;;
  --shot-window)
    setsid -f bash -c '
      if [[ "$(cat "'"$STATE_DIR"'/active-popup" 2>/dev/null || true)" == "capture_popup" ]]; then
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        sleep 0.22
      fi
      DIR="$HOME/Pictures/Screenshots"
      mkdir -p "$DIR"
      OUT="$DIR/window-$(date +%Y%m%d-%H%M%S).png"
      GEOM="$(hyprctl activewindow -j | jq -r "\"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])\"" 2>/dev/null || true)"
      if [[ -n "$GEOM" && "$GEOM" != *"null"* ]] && command -v grim >/dev/null 2>&1; then
        grim -g "$GEOM" "$OUT"
        echo "$OUT" > "'"$LAST_SHOT_FILE"'"
        command -v wl-copy >/dev/null 2>&1 && wl-copy --type image/png < "$OUT" || true
        notify-send -u normal -i "$OUT" "Window Screenshot Saved & Copied" "$OUT" >/dev/null 2>&1 || true
        "$HOME/.config/eww/scripts/transient.sh" notification "󰄀" "Window Captured" "$(basename "$OUT") copied" -1 >/dev/null 2>&1 || true
      fi
    ' >/dev/null 2>&1
    ;;
  --shot-screen)
    setsid -f bash -c '
      if [[ "$(cat "'"$STATE_DIR"'/active-popup" 2>/dev/null || true)" == "capture_popup" ]]; then
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        sleep 0.22
      fi
      DIR="$HOME/Pictures/Screenshots"
      mkdir -p "$DIR"
      OUT="$DIR/screen-$(date +%Y%m%d-%H%M%S).png"
      if command -v grim >/dev/null 2>&1; then
        grim "$OUT"
        echo "$OUT" > "'"$LAST_SHOT_FILE"'"
        command -v wl-copy >/dev/null 2>&1 && wl-copy --type image/png < "$OUT" || true
        notify-send -u normal -i "$OUT" "Fullscreen Screenshot Saved & Copied" "$OUT" >/dev/null 2>&1 || true
        "$HOME/.config/eww/scripts/transient.sh" notification "󰄀" "Screenshot Captured" "$(basename "$OUT") copied" -1 >/dev/null 2>&1 || true
      fi
    ' >/dev/null 2>&1
    ;;
  --toggle-record)
    if [[ -f "$REC_PID_FILE" ]] && kill -0 "$(<"$REC_PID_FILE")" 2>/dev/null || pgrep -x wf-recorder >/dev/null 2>&1; then
      if [[ -f "$REC_PID_FILE" ]]; then
        kill -INT "$(<"$REC_PID_FILE")" 2>/dev/null || true
        rm -f "$REC_PID_FILE"
      fi
      pkill -INT -x wf-recorder >/dev/null 2>&1 || pkill -INT -x wl-screenrec >/dev/null 2>&1 || true
      notify-send -u normal "Screen Recording" "Recording stopped and saved." >/dev/null 2>&1 || true
    else
      AUD_FLAG=""
      [[ -f "$REC_AUDIO_FILE" && "$(<"$REC_AUDIO_FILE")" == "1" ]] && AUD_FLAG="--audio"
      setsid -f bash -c '
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        sleep 0.30
        DIR="$HOME/Videos/Recordings"
        mkdir -p "$DIR"
        OUT="$DIR/recording-$(date +%Y%m%d-%H%M%S).mp4"
        if command -v wf-recorder >/dev/null 2>&1; then
          wf-recorder '"$AUD_FLAG"' -f "$OUT" >/dev/null 2>&1 &
          echo $! > "'"$REC_PID_FILE"'"
          notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
        elif command -v wl-screenrec >/dev/null 2>&1; then
          wl-screenrec '"$AUD_FLAG"' -f "$OUT" >/dev/null 2>&1 &
          echo $! > "'"$REC_PID_FILE"'"
          notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
        fi
      ' >/dev/null 2>&1
    fi
    push_eww
    ;;
  --open-last)
    if [[ -f "$LAST_SHOT_FILE" && -f "$(<"$LAST_SHOT_FILE")" ]]; then
      setsid -f xdg-open "$(<"$LAST_SHOT_FILE")" >/dev/null 2>&1 || true
    fi
    ;;
esac
