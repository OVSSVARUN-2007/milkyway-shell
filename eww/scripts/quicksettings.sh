#!/usr/bin/env bash
# quicksettings.sh — Quick settings toggles, screenshot, screen recorder, and theme/wallpaper switcher.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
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
  local rec="false" theme="floating-purple" wp_bool="false"
  is_recording && rec="true"
  [[ -f "$STATE_DIR/theme" ]] && theme="$(<"$STATE_DIR/theme")"
  [[ -f "$STATE_DIR/wallpaper-mode" && "$(<"$STATE_DIR/wallpaper-mode")" == "1" ]] && wp_bool="true"
  eww update qs_recording="$rec" active_theme="$theme" wallpaper_mode="$wp_bool" >/dev/null 2>&1 || true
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
    setsid -f bash -c '
      sleep 0.25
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
    ' >/dev/null 2>&1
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
        setsid -f wf-recorder -f "$OUT" >/dev/null 2>&1
        sleep 0.2
        pgrep -n -x wf-recorder > "$REC_PID_FILE" 2>/dev/null || true
        notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
      elif command -v wl-screenrec >/dev/null 2>&1; then
        setsid -f wl-screenrec -f "$OUT" >/dev/null 2>&1
        sleep 0.2
        pgrep -n -x wl-screenrec > "$REC_PID_FILE" 2>/dev/null || true
        notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
      else
        notify-send -u normal "Screen Recording" "Install wf-recorder or wl-screenrec." >/dev/null 2>&1 || true
      fi
    fi
    refresh_all
    ;;
  --theme)
    TARGET="${2:-floating-purple}"
    "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    setsid -f "$WAYBAR_DIR/switch-theme.sh" "$TARGET" >/dev/null 2>&1
    ;;
  --toggle-wallpaper)
    setsid -f "$WAYBAR_DIR/switch-theme.sh" --toggle-wallpaper >/dev/null 2>&1
    ;;
esac
