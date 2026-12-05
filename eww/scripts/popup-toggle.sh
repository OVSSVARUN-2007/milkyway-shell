#!/usr/bin/env bash
# popup-toggle.sh — Enforces single-popup rule, collapses expanded island, computes monitor + arrow position.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
ISLAND_STATE_FILE="$STATE_DIR/island-state"

ALL_POPUPS=(
  dynamic_island
  calendar_popup
  clock_popup
  volume_popup
  brightness_popup
  wifi_popup
  bluetooth_popup
  battery_popup
  notifications_popup
  quicksettings_popup
  weather_popup
  sysperf_popup
  media_popup
  player_switcher
  clipboard_popup
  overview_popup
  capture_popup
  settings_popup
  standby_overlay
)

has_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1
}

close_all_popups() {
  echo "" > "$ACTIVE_POPUP_FILE"
  echo "pill" > "$ISLAND_STATE_FILE"
  has_eww || return 0
  local active_wins win_ids
  active_wins="$(eww active-windows 2>/dev/null || true)"
  win_ids="$(awk -F: '{gsub(/^[[:space:]]+|[[:space:]]+$/,"",$1); print $1}' <<<"$active_wins")"
  local to_close=()
  for w in popup_backdrop "${ALL_POPUPS[@]}"; do
    if grep -Fxq "$w" <<<"$win_ids"; then
      to_close+=("$w")
    fi
  done
  if [[ ${#to_close[@]} -gt 0 ]]; then
    eww close "${to_close[@]}" >/dev/null 2>&1 || true
  fi
  eww update island_state="pill" active_popup="" >/dev/null 2>&1 || true
}

popup_width() {
  case "$1" in
    dynamic_island) echo 396 ;;
    calendar_popup) echo 344 ;;
    clock_popup) echo 332 ;;
    volume_popup) echo 356 ;;
    brightness_popup) echo 316 ;;
    wifi_popup) echo 346 ;;
    bluetooth_popup) echo 366 ;;
    battery_popup) echo 316 ;;
    notifications_popup) echo 376 ;;
    quicksettings_popup) echo 396 ;;
    weather_popup) echo 356 ;;
    sysperf_popup) echo 376 ;;
    media_popup) echo 366 ;;
    player_switcher) echo 276 ;;
    clipboard_popup) echo 396 ;;
    overview_popup) echo 396 ;;
    capture_popup) echo 366 ;;
    settings_popup) echo 416 ;;
    *) echo 336 ;;
  esac
}

map_name() {
  case "$1" in
    island|dynamic_island) echo "dynamic_island" ;;
    calendar) echo "calendar_popup" ;;
    clock) echo "clock_popup" ;;
    volume) echo "volume_popup" ;;
    brightness) echo "brightness_popup" ;;
    wifi) echo "wifi_popup" ;;
    bluetooth) echo "bluetooth_popup" ;;
    battery) echo "battery_popup" ;;
    notifications) echo "notifications_popup" ;;
    quicksettings) echo "quicksettings_popup" ;;
    weather) echo "weather_popup" ;;
    sysperf) echo "sysperf_popup" ;;
    media) echo "media_popup" ;;
    player_switcher) echo "player_switcher" ;;
    clipboard) echo "clipboard_popup" ;;
    overview) echo "overview_popup" ;;
    capture) echo "capture_popup" ;;
    settings) echo "settings_popup" ;;
    *) echo "$1" ;;
  esac
}

refresh_popup_data() {
  case "$1" in
    dynamic_island) echo "expanded" > "$ISLAND_STATE_FILE"; eww update island_state="expanded" >/dev/null 2>&1 || true ;;
    calendar_popup) "$SCRIPTS_DIR/calendar.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/productivity.sh" --refresh >/dev/null 2>&1 || true ;;
    clock_popup) "$SCRIPTS_DIR/clock-tools.py" --refresh >/dev/null 2>&1 || true ;;
    volume_popup) "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    brightness_popup) "$SCRIPTS_DIR/brightness.sh" --refresh >/dev/null 2>&1 || true ;;
    wifi_popup) "$SCRIPTS_DIR/network.sh" --fast-refresh >/dev/null 2>&1 || true ;;
    bluetooth_popup) "$SCRIPTS_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true ;;
    battery_popup) "$SCRIPTS_DIR/battery.sh" --refresh >/dev/null 2>&1 || true ;;
    notifications_popup) "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    quicksettings_popup) "$SCRIPTS_DIR/quicksettings.sh" --refresh >/dev/null 2>&1 || true ;;
    weather_popup) "$SCRIPTS_DIR/weather.sh" --refresh >/dev/null 2>&1 || true ;;
    sysperf_popup) "$SCRIPTS_DIR/sysperf.sh" --refresh >/dev/null 2>&1 || true ;;
    clipboard_popup) "$SCRIPTS_DIR/clipboard.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    overview_popup) "$SCRIPTS_DIR/overview.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    capture_popup) "$SCRIPTS_DIR/capture.sh" --refresh >/dev/null 2>&1 || true ;;
    settings_popup) "$SCRIPTS_DIR/settings-ui.sh" --refresh >/dev/null 2>&1 || true ;;
  esac
}

compute_geometry() {
  local pop_w="$1"
  python3 - "$pop_w" <<'PY'
import json, subprocess, sys
pop_w = int(sys.argv[1])
mon_name = ""
mon_w = 1536
rel_x = mon_w // 2

try:
    cur = json.loads(subprocess.check_output(["hyprctl", "cursorpos", "-j"], text=True, stderr=subprocess.DEVNULL))
    mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL))
    cx, cy = float(cur.get("x", 0)), float(cur.get("y", 0))
    chosen = None
    for m in mons:
        mx = float(m.get("x", 0))
        my = float(m.get("y", 0))
        scale = float(m.get("scale", 1.0)) or 1.0
        mw = float(m.get("width", 1920)) / scale
        mh = float(m.get("height", 1080)) / scale
        if mx <= cx <= mx + mw and my <= cy <= my + mh:
            chosen = (str(m.get("id", 0)), mw, cx - mx)
            break
    if not chosen and mons:
        m = next((x for x in mons if x.get("focused")), mons[0])
        scale = float(m.get("scale", 1.0)) or 1.0
        mw = float(m.get("width", 1920)) / scale
        chosen = (str(m.get("id", 0)), mw, mw / 2.0)
    if chosen:
        mon_name, mon_w, rel_x = chosen[0], int(round(chosen[1])), int(round(chosen[2]))
except Exception:
    pass

margin = 14
win_x = max(margin, min(mon_w - pop_w - margin, rel_x - pop_w // 2))
arrow_x = max(18, min(pop_w - 30, rel_x - win_x - 6))
print(f"{mon_name}|{win_x}|{arrow_x}")
PY
}

case "${1:-}" in
  --close-all)
    close_all_popups
    exit 0
    ;;
  --workspace-change)
    PINNED="false"
    [[ -f "$STATE_DIR/popup-pinned" ]] && PINNED="$(<"$STATE_DIR/popup-pinned")"
    [[ "$PINNED" == "true" ]] && exit 0
    close_all_popups
    exit 0
    ;;
  --toggle-pin)
    CUR_PIN="false"
    [[ -f "$STATE_DIR/popup-pinned" ]] && CUR_PIN="$(<"$STATE_DIR/popup-pinned")"
    if [[ "$CUR_PIN" == "true" ]]; then
      echo "false" > "$STATE_DIR/popup-pinned"
      eww update popup_pinned=false >/dev/null 2>&1 || true
    else
      echo "true" > "$STATE_DIR/popup-pinned"
      eww update popup_pinned=true >/dev/null 2>&1 || true
    fi
    exit 0
    ;;
  --escape)
    CUR_POP=""
    [[ -f "$ACTIVE_POPUP_FILE" ]] && CUR_POP="$(<"$ACTIVE_POPUP_FILE")"
    if [[ -n "$CUR_POP" ]]; then
      close_all_popups
    elif [[ -f "$ISLAND_STATE_FILE" && "$(<"$ISLAND_STATE_FILE")" == "expanded" ]]; then
      "$SCRIPTS_DIR/island-ctl.sh" collapse
    fi
    exit 0
    ;;
  "")
    exit 1
    ;;
esac

TARGET="$(map_name "$1")"
CUR=""
[[ -f "$ACTIVE_POPUP_FILE" ]] && CUR="$(<"$ACTIVE_POPUP_FILE")"

if [[ "$CUR" == "$TARGET" ]]; then
  close_all_popups
  exit 0
fi

# Opening a popup collapses the island
if [[ -f "$ISLAND_STATE_FILE" && "$(<"$ISLAND_STATE_FILE")" == "expanded" ]]; then
  "$SCRIPTS_DIR/island-ctl.sh" collapse >/dev/null 2>&1 || true
fi

close_all_popups

POP_W="$(popup_width "$TARGET")"
IFS='|' read -r MON_NAME WIN_X ARROW_X <<<"$(compute_geometry "$POP_W")"

refresh_popup_data "$TARGET"
echo "$TARGET" > "$ACTIVE_POPUP_FILE"

has_eww || exit 0
POP_STYLE="glass"
[[ -f "$STATE_DIR/popup-style" ]] && POP_STYLE="$(<"$STATE_DIR/popup-style")"
eww update popup_x="$WIN_X" popup_arrow_x="$ARROW_X" active_popup="$TARGET" popup_style="$POP_STYLE" >/dev/null 2>&1 || true

if [[ -n "$MON_NAME" ]]; then
  eww open "$TARGET" --screen "$MON_NAME" --pos "${WIN_X}x12" >/dev/null 2>&1 || true
else
  eww open "$TARGET" --pos "${WIN_X}x12" >/dev/null 2>&1 || true
fi

if [[ "$TARGET" == "sysperf_popup" ]]; then
  setsid -f "$SCRIPTS_DIR/sysperf.sh" --watch >/dev/null 2>&1
elif [[ "$TARGET" == "wifi_popup" ]]; then
  setsid -f "$SCRIPTS_DIR/network.sh" --watch-speed >/dev/null 2>&1
  setsid -f "$SCRIPTS_DIR/network.sh" --refresh >/dev/null 2>&1
elif [[ "$TARGET" == "clock_popup" ]]; then
  pkill -USR1 -f "clock-daemon.py" >/dev/null 2>&1 || true
fi
