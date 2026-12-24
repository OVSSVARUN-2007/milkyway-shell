#!/usr/bin/env bash
# quicksettings.sh — Quick settings toggles, external tools (caffeine, color picker, screenshot, recorder), and theme switcher.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"
CAFFEINE_PID_FILE="/tmp/waybar-shell-caffeine.pid"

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

is_caffeine() {
  if [[ -f "$CAFFEINE_PID_FILE" ]]; then
    local pid
    pid="$(<"$CAFFEINE_PID_FILE")"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
    rm -f "$CAFFEINE_PID_FILE"
  fi
  return 1
}

refresh_all() {
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  "$SCRIPTS_DIR/network.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/brightness.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/battery.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/productivity.sh" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/clock-tools.py" --refresh >/dev/null 2>&1 || true
  "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
  local rec="false" caf="false" theme="floating-islands" palette="style-default" pstyle="glass" wp_bool="false"
  is_recording && rec="true"
  is_caffeine && caf="true"
  [[ -f "$STATE_DIR/theme" ]] && theme="$(<"$STATE_DIR/theme")"
  [[ -f "$STATE_DIR/palette" ]] && palette="$(<"$STATE_DIR/palette")"
  [[ -f "$STATE_DIR/popup-style" ]] && pstyle="$(<"$STATE_DIR/popup-style")"
  [[ -f "$STATE_DIR/wallpaper-mode" && "$(<"$STATE_DIR/wallpaper-mode")" == "1" ]] && wp_bool="true"
  local ui_styles="[]"
  local reg_file
  reg_file="$(readlink -f "$SCRIPTS_DIR/../.." 2>/dev/null || echo "$SCRIPTS_DIR/../..")/styles/registry.json"
  if [[ -f "$reg_file" ]] && command -v jq >/dev/null 2>&1; then
    ui_styles="$(jq -c '[.styles[] | {id, name, category}]' "$reg_file" 2>/dev/null || echo '[]')"
  fi
  eww update qs_recording="$rec" qs_caffeine="$caf" active_theme="$theme" active_palette="$palette" popup_style="$pstyle" wallpaper_mode="$wp_bool" ui_styles_json="$ui_styles" >/dev/null 2>&1 || true
  pkill -RTMIN+13 -x waybar >/dev/null 2>&1 || true
  pkill -RTMIN+14 -x waybar >/dev/null 2>&1 || true
}

case "${1:-}" in
  --refresh)
    refresh_all
    ;;
  --tab)
    eww update qs_tab="${2:-controls}" >/dev/null 2>&1 || true
    ;;
  --recording-bar)
    if is_recording; then
      echo '{"text":"󰑊 REC","class":"active","tooltip":"Click to stop screen recording"}'
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
  --screenshot)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      sleep 0.35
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
      setsid -f bash -c '
        "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
        sleep 0.35
        DIR="$HOME/Videos/Recordings"
        mkdir -p "$DIR"
        OUT="$DIR/recording-$(date +%Y%m%d-%H%M%S).mp4"
        if command -v wf-recorder >/dev/null 2>&1; then
          wf-recorder -f "$OUT" >/dev/null 2>&1 &
          echo $! > "'"$REC_PID_FILE"'"
          notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
        elif command -v wl-screenrec >/dev/null 2>&1; then
          wl-screenrec -f "$OUT" >/dev/null 2>&1 &
          echo $! > "'"$REC_PID_FILE"'"
          notify-send -u normal "Screen Recording" "Started recording to $OUT" >/dev/null 2>&1 || true
        else
          notify-send -u normal "Screen Recording" "Install wf-recorder or wl-screenrec." >/dev/null 2>&1 || true
        fi
      ' >/dev/null 2>&1
    fi
    refresh_all
    pkill -RTMIN+13 -x waybar >/dev/null 2>&1 || true
    pkill -RTMIN+14 -x waybar >/dev/null 2>&1 || true
    ;;
  --toggle-caffeine)
    if is_caffeine; then
      kill "$(<"$CAFFEINE_PID_FILE")" 2>/dev/null || true
      pkill -f "Caffeine mode enabled" >/dev/null 2>&1 || true
      rm -f "$CAFFEINE_PID_FILE"
      notify-send -u low "Screen Always On" "Allowed normal idle/sleep." >/dev/null 2>&1 || true
    else
      setsid -f systemd-inhibit --what=idle:sleep --who="waybar-shell" --why="Caffeine mode enabled" sleep infinity >/dev/null 2>&1
      sleep 0.1
      pgrep -n -f "Caffeine mode enabled" > "$CAFFEINE_PID_FILE" 2>/dev/null || true
      notify-send -u low "Screen Always On" "Screen and system kept awake." >/dev/null 2>&1 || true
    fi
    refresh_all
    ;;
  --color-picker)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      sleep 0.35
      if command -v hyprpicker >/dev/null 2>&1; then
        COLOR="$(hyprpicker -a 2>/dev/null || true)"
        if [[ -n "$COLOR" ]]; then
          notify-send -u normal "Color Picked" "$COLOR copied to clipboard" >/dev/null 2>&1 || true
          "$HOME/.config/eww/scripts/transient.sh" notification "󰈊" "Color Picked" "$COLOR copied" -1 >/dev/null 2>&1 || true
        fi
      fi
    ' >/dev/null 2>&1
    ;;
  --theme)
    TARGET="${2:-floating-islands}"
    setsid -f "$WAYBAR_DIR/switch-theme.sh" "$TARGET" >/dev/null 2>&1
    ;;
  --palette)
    PAL="${2:-style-default}"
    setsid -f "$WAYBAR_DIR/switch-theme.sh" --palette "$PAL" >/dev/null 2>&1
    ;;
  --popup-style|--ui-style)
    PSTYLE="${2:-glass}"
    setsid -f "$WAYBAR_DIR/switch-theme.sh" --ui-style "$PSTYLE" >/dev/null 2>&1
    ;;
  --next-theme)
    setsid -f "$WAYBAR_DIR/switch-theme.sh" --next >/dev/null 2>&1
    ;;
  --toggle-wallpaper)
    setsid -f "$WAYBAR_DIR/switch-theme.sh" --toggle-wallpaper >/dev/null 2>&1
    ;;
  --reload)
    setsid -f "$WAYBAR_DIR/scripts/reload.sh" >/dev/null 2>&1
    ;;
esac
