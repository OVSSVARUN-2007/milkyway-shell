#!/usr/bin/env bash
# popup-toggle.sh — Serialized single-popup controller with live eww window checks, fast geometry, and non-blocking refresh.

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
ISLAND_STATE_FILE="$STATE_DIR/island-state"
LOCK_FILE="$STATE_DIR/popup-toggle.lock"
LOG_FILE="$STATE_DIR/popup-toggle.log"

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

EWW_PROC_RE='eww(-wayland|-x11)?'

has_eww() {
  command -v eww >/dev/null 2>&1 || return 1
  local cnt
  cnt="$(pgrep -xc "$EWW_PROC_RE" 2>/dev/null || true)"
  cnt="${cnt//[^0-9]/}"
  cnt="${cnt:-0}"
  if [[ "$cnt" -eq 1 ]]; then
    return 0
  fi
  if [[ "$cnt" -eq 0 ]]; then
    if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
      systemctl --user start eww-daemon.service 9>&- >/dev/null 2>&1 || true
    fi
    if ! pgrep -x "$EWW_PROC_RE" >/dev/null 2>&1; then
      setsid -f eww daemon --force-wayland --no-daemonize 9>&- >/dev/null 2>&1 || true
    fi
    for _ in 1 2 3 4 5 6; do
      pgrep -x "$EWW_PROC_RE" >/dev/null 2>&1 && return 0
      sleep 0.1
    done
    return 1
  fi
  if [[ "$cnt" -gt 1 ]]; then
    local main_pid="" p
    if command -v systemctl >/dev/null 2>&1; then
      main_pid="$(systemctl --user show -p MainPID --value eww-daemon.service 2>/dev/null || true)"
    fi
    for p in $(pgrep -x "$EWW_PROC_RE" 2>/dev/null || true); do
      [[ -n "$main_pid" && "$main_pid" != "0" && "$p" == "$main_pid" ]] && continue
      kill "$p" >/dev/null 2>&1 || true
    done
    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-enabled --quiet eww-daemon.service 2>/dev/null; then
      systemctl --user restart eww-daemon.service 9>&- >/dev/null 2>&1 || true
      sleep 0.35
    fi
  fi
  pgrep -x "$EWW_PROC_RE" >/dev/null 2>&1
}

write_state() {
  local path="$1" val="$2" tmp
  tmp="$(mktemp "$STATE_DIR/.tmp.XXXXXX")"
  printf '%s\n' "$val" > "$tmp"
  mv -f "$tmp" "$path"
}

get_active_windows() {
  has_eww || return 0
  eww active-windows 2>/dev/null || true
}

is_window_open() {
  local wins="$1" target="$2"
  [[ -n "$wins" ]] || return 1
  awk -F: -v t="$target" '
    {
      a = $1; b = $2
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", a)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", b)
      if (a == t || b == t) found = 1
    }
    END { exit(found ? 0 : 1) }
  ' <<<"$wins"
}

has_any_popup_open() {
  local wins="$1" p
  [[ -n "$wins" ]] || return 1
  for p in "${ALL_POPUPS[@]}"; do
    [[ "$p" == "dynamic_island" || "$p" == "standby_overlay" ]] && continue
    if is_window_open "$wins" "$p"; then
      return 0
    fi
  done
  return 1
}

close_quickshell_calendar() {
  local cal_pid qs_bin cal_ctl="$STATE_DIR/qs-calendar.json"
  qs_bin="$(command -v qs 2>/dev/null || command -v quickshell 2>/dev/null || true)"
  cal_pid="$(ps -eo pid,comm,args | awk '($2=="quickshell" || $2=="qs") && /ui\/quickshell\/calendar/ {print $1; exit}')"
  if [[ -n "$cal_pid" && -n "$qs_bin" ]]; then
    "$qs_bin" ipc --pid "$cal_pid" call calendar close >/dev/null 2>&1 || true
  elif [[ -f "$cal_ctl" ]]; then
    printf '{"open":false,"tab":"planner"}\n' > "$cal_ctl" 2>/dev/null || true
  fi
}

close_quickshell_bluetooth() {
  local bt_pid qs_bin bt_ctl="$STATE_DIR/qs-bluetooth.json"
  qs_bin="$(command -v qs 2>/dev/null || command -v quickshell 2>/dev/null || true)"
  bt_pid="$(ps -eo pid,comm,args | awk '($2=="quickshell" || $2=="qs") && /ui\/quickshell\/bluetooth/ {print $1; exit}')"
  if [[ -n "$bt_pid" && -n "$qs_bin" ]]; then
    "$qs_bin" ipc --pid "$bt_pid" call bluetooth close >/dev/null 2>&1 || true
  elif [[ -f "$bt_ctl" ]]; then
    printf '{"open":false}\n' > "$bt_ctl" 2>/dev/null || true
  fi
}

close_all_popups() {
  local active_wins="${1-}" skip_qs="${2-}"
  write_state "$ACTIVE_POPUP_FILE" ""
  write_state "$ISLAND_STATE_FILE" "pill"
  if [[ "$skip_qs" != "qs-popover.json" && -f "$STATE_DIR/qs-popover.json" ]]; then
    printf '{"open":false}\n' > "$STATE_DIR/qs-popover.json" 2>/dev/null || true
  fi
  if [[ "$skip_qs" != "qs-calendar.json" ]]; then
    close_quickshell_calendar
  fi
  if [[ "$skip_qs" != "qs-bluetooth.json" ]]; then
    close_quickshell_bluetooth
  fi
  has_eww || return 0
  [[ -n "$active_wins" ]] || active_wins="$(get_active_windows)"
  local to_close=() id name matched w seen=""
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    id="${line%%:*}"
    name="${line#*:}"
    id="${id#"${id%%[![:space:]]*}"}"; id="${id%"${id##*[![:space:]]}"}"
    name="${name#"${name%%[![:space:]]*}"}"; name="${name%"${name##*[![:space:]]}"}"
    matched=0
    for w in popup_backdrop "${ALL_POPUPS[@]}"; do
      if [[ "$id" == "$w" || "$name" == "$w" ]]; then
        matched=1
        break
      fi
    done
    if [[ "$matched" -eq 1 && -n "$id" && $'\n'"$seen"$'\n' != *$'\n'"$id"$'\n'* ]]; then
      to_close+=("$id")
      seen+=$'\n'"$id"
    fi
  done <<<"$active_wins"
  if [[ ${#to_close[@]} -gt 0 ]]; then
    eww close "${to_close[@]}" >/dev/null 2>&1 || true
  fi
  eww update island_state="pill" active_popup="" >/dev/null 2>&1 || true
}

popup_width() {
  case "$1" in
    dynamic_island) echo 396 ;;
    calendar_popup) echo 404 ;;
    clock_popup) echo 348 ;;
    volume_popup) echo 386 ;;
    brightness_popup) echo 324 ;;
    wifi_popup) echo 372 ;;
    bluetooth_popup) echo 374 ;;
    battery_popup) echo 356 ;;
    notifications_popup) echo 416 ;;
    quicksettings_popup) echo 424 ;;
    weather_popup) echo 404 ;;
    sysperf_popup) echo 396 ;;
    media_popup) echo 386 ;;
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
    calendar_popup) "$SCRIPTS_DIR/calendar.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/productivity.sh" --refresh >/dev/null 2>&1 || true ;;
    clock_popup) "$SCRIPTS_DIR/clock-tools.py" --refresh >/dev/null 2>&1 || true ;;
    volume_popup) "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    brightness_popup) "$SCRIPTS_DIR/brightness.sh" --refresh >/dev/null 2>&1 || true ;;
    wifi_popup)
      "$SCRIPTS_DIR/network.sh" --fast-refresh >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/network.sh" --refresh >/dev/null 2>&1 || true
      ;;
    bluetooth_popup) "$SCRIPTS_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true ;;
    battery_popup) "$SCRIPTS_DIR/battery.sh" --refresh >/dev/null 2>&1 || true ;;
    notifications_popup) "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    quicksettings_popup) "$SCRIPTS_DIR/quicksettings.sh" --refresh >/dev/null 2>&1 || true ;;
    weather_popup) "$SCRIPTS_DIR/weather.sh" --refresh >/dev/null 2>&1 || true ;;
    sysperf_popup) "$SCRIPTS_DIR/sysperf.sh" --refresh >/dev/null 2>&1 || true ;;
    media_popup|dynamic_island)
      [[ "$1" == "dynamic_island" ]] && { write_state "$ISLAND_STATE_FILE" "expanded"; eww update island_state="expanded" >/dev/null 2>&1 || true; }
      "$SCRIPTS_DIR/media.sh" --sync-pos >/dev/null 2>&1 || true
      ;;
    clipboard_popup) "$SCRIPTS_DIR/clipboard.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    overview_popup) "$SCRIPTS_DIR/overview.sh" --refresh >/dev/null 2>&1 || true; "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true ;;
    capture_popup) "$SCRIPTS_DIR/capture.sh" --refresh >/dev/null 2>&1 || true ;;
    settings_popup) "$SCRIPTS_DIR/settings-ui.sh" --refresh >/dev/null 2>&1 || true ;;
  esac
}

compute_geometry() {
  local pop_w="$1"
  if command -v jq >/dev/null 2>&1 && command -v hyprctl >/dev/null 2>&1; then
    local cur_json mons_json
    cur_json="$(hyprctl cursorpos -j 2>/dev/null || echo '{}')"
    mons_json="$(hyprctl monitors -j 2>/dev/null || echo '[]')"
    local res
    res="$(jq -rn --argjson pop_w "$pop_w" --argjson cur "${cur_json:-"{}"}" --argjson mons "${mons_json:-"[]"}" '
      ($cur.x // 0 | tonumber) as $cx |
      ($cur.y // 0 | tonumber) as $cy |
      (
        first(
          $mons[]? |
          ((.scale // 1.0) | if . == 0 then 1.0 else . end) as $s |
          ((.width // 1920) / $s) as $mw |
          ((.height // 1080) / $s) as $mh |
          select(((.x // 0) <= $cx) and ($cx <= ((.x // 0) + $mw)) and ((.y // 0) <= $cy) and ($cy <= ((.y // 0) + $mh))) |
          { id: ((.id // 0) | tostring), mw: $mw, rel: ($cx - (.x // 0)) }
        ) // (
          ($mons | map(select(.focused)) | .[0]) // ($mons[0] // null) |
          if . == null then { id: "", mw: 1536, rel: 768 }
          else
            ((.scale // 1.0) | if . == 0 then 1.0 else . end) as $s |
            ((.width // 1920) / $s) as $mw |
            { id: ((.id // 0) | tostring), mw: $mw, rel: ($mw / 2.0) }
          end
        )
      ) as $ch |
      ($ch.mw | round) as $mon_w |
      ($ch.rel | round) as $rel_x |
      14 as $margin |
      ([$margin, ([$mon_w - $pop_w - $margin, ($rel_x - (($pop_w / 2) | floor))] | min)] | max) as $win_x |
      ([18, ([$pop_w - 30, ($rel_x - $win_x - 6)] | min)] | max) as $arrow_x |
      "\($ch.id)|\($win_x)|\($arrow_x)"
    ' 2>/dev/null || true)"
    if [[ -n "$res" ]]; then
      printf '%s\n' "$res"
      return 0
    fi
  fi
  local win_x=$((768 - pop_w / 2))
  (( win_x < 14 )) && win_x=14
  echo "|${win_x}|140"
}

if [[ "${1:-}" == "--refresh-only" && -n "${2:-}" ]]; then
  refresh_popup_data "$(map_name "$2")"
  exit 0
fi

# Serialize all window state transitions so rapid clicks or IPC events never race or desync.
exec 9>"$LOCK_FILE"
flock -w 2 9 || exit 0

case "${1:-}" in
  --close-all)
    if [[ -f "$STATE_DIR/qs-popover.json" ]]; then
      printf '{"open":false}\n' > "$STATE_DIR/qs-popover.json" 2>/dev/null || true
    fi
    close_all_popups
    exit 0
    ;;
  --workspace-change)
    PINNED="false"
    [[ -f "$STATE_DIR/popup-pinned" ]] && PINNED="$(<"$STATE_DIR/popup-pinned")"
    [[ "$PINNED" == "true" ]] && exit 0
    if [[ -f "$STATE_DIR/qs-popover.json" ]]; then
      printf '{"open":false}\n' > "$STATE_DIR/qs-popover.json" 2>/dev/null || true
    fi
    close_all_popups
    exit 0
    ;;
  --toggle-pin)
    CUR_PIN="false"
    [[ -f "$STATE_DIR/popup-pinned" ]] && CUR_PIN="$(<"$STATE_DIR/popup-pinned")"
    if [[ "$CUR_PIN" == "true" ]]; then
      write_state "$STATE_DIR/popup-pinned" "false"
      eww update popup_pinned=false >/dev/null 2>&1 || true
    else
      write_state "$STATE_DIR/popup-pinned" "true"
      eww update popup_pinned=true >/dev/null 2>&1 || true
    fi
    exit 0
    ;;
  --escape)
    if [[ -f "$STATE_DIR/qs-popover.json" ]]; then
      printf '{"open":false}\n' > "$STATE_DIR/qs-popover.json" 2>/dev/null || true
    fi
    close_quickshell_calendar
    close_quickshell_bluetooth
    ACTIVE_WINS="$(get_active_windows)"
    if has_any_popup_open "$ACTIVE_WINS"; then
      close_all_popups "$ACTIVE_WINS"
    elif is_window_open "$ACTIVE_WINS" "dynamic_island" || [[ -f "$ISLAND_STATE_FILE" && "$(<"$ISLAND_STATE_FILE")" == "expanded" ]]; then
      close_all_popups "$ACTIVE_WINS"
    fi
    exit 0
    ;;
  "")
    exit 1
    ;;
esac

TARGET="$(map_name "$1")"

# v8 Quickshell popover bridge (progressive replacement for quicksettings/notifications/media/calendar while retaining Eww fallback)
if [[ "$TARGET" == "bluetooth_popup" ]]; then
  POPUP_BE="eww"
  if [[ -x "$SCRIPTS_DIR/shell-config.py" ]] && command -v python3 >/dev/null 2>&1; then
    POPUP_BE="$(python3 "$SCRIPTS_DIR/shell-config.py" --get ui.popup_backend 2>/dev/null || echo quickshell)"
  fi
  REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
  QS_BT_SHELL="$REPO_ROOT/ui/quickshell/bluetooth/shell.qml"
  if [[ "$POPUP_BE" == "quickshell" && -f "$QS_BT_SHELL" ]] && { command -v quickshell >/dev/null 2>&1 || command -v qs >/dev/null 2>&1; }; then
    QS_BT_CTL="$STATE_DIR/qs-bluetooth.json"
    QS_BIN="$(command -v qs 2>/dev/null || command -v quickshell 2>/dev/null || true)"
    BT_PID="$(ps -eo pid,comm,args | awk '($2=="quickshell" || $2=="qs") && /ui\/quickshell\/bluetooth/ {print $1; exit}')"
    close_all_popups "" "qs-bluetooth.json"
    if [[ -n "$BT_PID" && -n "$QS_BIN" ]] && "$QS_BIN" ipc --pid "$BT_PID" call bluetooth toggle >/dev/null 2>&1; then
      exit 0
    fi
    [[ -s "$STATE_DIR/bt-state.json" ]] || "$SCRIPTS_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
    printf '{"open":true}\n' > "$QS_BT_CTL"
    if [[ -z "$BT_PID" && -n "$QS_BIN" ]]; then
      setsid -f "$QS_BIN" -n -p "$QS_BT_SHELL" 9>&- >/dev/null 2>&1 || true
    fi
    exit 0
  fi
fi

if [[ "$TARGET" == "calendar_popup" ]]; then
  POPUP_BE="eww"
  if [[ -x "$SCRIPTS_DIR/shell-config.py" ]] && command -v python3 >/dev/null 2>&1; then
    POPUP_BE="$(python3 "$SCRIPTS_DIR/shell-config.py" --get ui.popup_backend 2>/dev/null || echo quickshell)"
  fi
  REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
  QS_CAL_SHELL="$REPO_ROOT/ui/quickshell/calendar/shell.qml"
  if [[ "$POPUP_BE" == "quickshell" && -f "$QS_CAL_SHELL" ]] && { command -v quickshell >/dev/null 2>&1 || command -v qs >/dev/null 2>&1; }; then
    QS_CAL_CTL="$STATE_DIR/qs-calendar.json"
    QS_BIN="$(command -v qs 2>/dev/null || command -v quickshell 2>/dev/null || true)"
    CAL_PID="$(ps -eo pid,comm,args | awk '($2=="quickshell" || $2=="qs") && /ui\/quickshell\/calendar/ {print $1; exit}')"
    close_all_popups "" "qs-calendar.json"
    if [[ -n "$CAL_PID" && -n "$QS_BIN" ]] && "$QS_BIN" ipc --pid "$CAL_PID" call calendar toggle >/dev/null 2>&1; then
      exit 0
    fi
    [[ -s "$STATE_DIR/cal-state.json" ]] || "$SCRIPTS_DIR/calendar.sh" --refresh-local >/dev/null 2>&1 || true
    printf '{"open":true,"tab":"planner"}\n' > "$QS_CAL_CTL"
    if [[ -z "$CAL_PID" && -n "$QS_BIN" ]]; then
      setsid -f "$QS_BIN" -n -p "$QS_CAL_SHELL" 9>&- >/dev/null 2>&1 || true
    fi
    exit 0
  fi
fi

if [[ "$TARGET" == "quicksettings_popup" || "$TARGET" == "notifications_popup" || "$TARGET" == "media_popup" ]]; then
  POPUP_BE="eww"
  if [[ -x "$SCRIPTS_DIR/shell-config.py" ]] && command -v python3 >/dev/null 2>&1; then
    POPUP_BE="$(python3 "$SCRIPTS_DIR/shell-config.py" --get ui.popup_backend 2>/dev/null || echo quickshell)"
  fi
  REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
  QS_SHELL="$REPO_ROOT/ui/quickshell/control-center/shell.qml"
  if [[ "$POPUP_BE" == "quickshell" && -f "$QS_SHELL" ]] && { command -v quickshell >/dev/null 2>&1 || command -v qs >/dev/null 2>&1; }; then
    QS_CTL="$STATE_DIR/qs-popover.json"
    QS_TAB="control"
    [[ "$TARGET" == "notifications_popup" ]] && QS_TAB="notifications"
    [[ "$TARGET" == "media_popup" ]] && QS_TAB="media"
    close_all_popups "" "qs-popover.json"
    CUR_OPEN="false"
    CUR_TAB=""
    if [[ -f "$QS_CTL" ]] && command -v jq >/dev/null 2>&1; then
      CUR_OPEN="$(jq -r '.open // false' "$QS_CTL" 2>/dev/null || echo false)"
      CUR_TAB="$(jq -r '.tab // ""' "$QS_CTL" 2>/dev/null || true)"
    fi
    if [[ "$CUR_OPEN" == "true" && "$CUR_TAB" == "$QS_TAB" ]]; then
      printf '{"open":false,"tab":"%s"}\n' "$QS_TAB" > "$QS_CTL"
    else
      if ! pgrep -f "ui/quickshell/control-center" >/dev/null 2>&1; then
        QS_BIN="$(command -v quickshell 2>/dev/null || command -v qs)"
        setsid -f "$QS_BIN" -n -p "$QS_SHELL" 9>&- >/dev/null 2>&1 || true
        sleep 0.14
      fi
      printf '{"open":true,"tab":"%s"}\n' "$QS_TAB" > "$QS_CTL"
    fi
    exit 0
  fi
fi

ACTIVE_WINS="$(get_active_windows)"

# Check live eww window visibility first so stale cache files never cause a second click to re-open.
if is_window_open "$ACTIVE_WINS" "$TARGET"; then
  close_all_popups "$ACTIVE_WINS"
  exit 0
fi

close_all_popups "$ACTIVE_WINS"

POP_W="$(popup_width "$TARGET")"
IFS='|' read -r MON_NAME WIN_X ARROW_X <<<"$(compute_geometry "$POP_W")"

has_eww || exit 0
POP_STYLE="glass"
[[ -f "$STATE_DIR/popup-style" ]] && POP_STYLE="$(<"$STATE_DIR/popup-style")"
write_state "$ACTIVE_POPUP_FILE" "$TARGET"
[[ "$TARGET" == "dynamic_island" ]] && write_state "$ISLAND_STATE_FILE" "expanded"

eww update popup_x="$WIN_X" popup_arrow_x="$ARROW_X" active_popup="$TARGET" popup_style="$POP_STYLE" \
  $( [[ "$TARGET" == "dynamic_island" ]] && printf '%s' 'island_state=expanded' ) >/dev/null 2>&1 || true

OPEN_OK=0
OPEN_ERR=""
BAR_POS="top"
if [[ -x "$SCRIPTS_DIR/shell-config.py" ]] && command -v python3 >/dev/null 2>&1; then
  BAR_POS="$(python3 "$SCRIPTS_DIR/shell-config.py" --get appearance.bar_position 2>/dev/null || echo top)"
fi
[[ "$BAR_POS" == "bottom" ]] || BAR_POS="top"
WIN_ANCHOR="${BAR_POS} left"

if [[ -n "$MON_NAME" ]]; then
  if OPEN_ERR="$(eww open --no-daemonize "$TARGET" --screen "$MON_NAME" --anchor "$WIN_ANCHOR" --pos "${WIN_X}x12" 2>&1 >/dev/null)"; then
    OPEN_OK=1
  fi
fi
if [[ "$OPEN_OK" -eq 0 ]]; then
  if OPEN_ERR="$(eww open --no-daemonize "$TARGET" --anchor "$WIN_ANCHOR" --pos "${WIN_X}x12" 2>&1 >/dev/null)"; then
    OPEN_OK=1
  elif OPEN_ERR="$(eww open "$TARGET" --anchor "$WIN_ANCHOR" --pos "${WIN_X}x12" 2>&1 >/dev/null)"; then
    OPEN_OK=1
  elif OPEN_ERR="$(eww open "$TARGET" 2>&1 >/dev/null)"; then
    OPEN_OK=1
  fi
fi

if [[ "$OPEN_OK" -eq 0 ]]; then
  printf '[%s] target=%s mon=%s x=%s err=%s\n' "$(date -Is)" "$TARGET" "${MON_NAME:-none}" "$WIN_X" "${OPEN_ERR//$'\n'/ | }" >> "$LOG_FILE"
  command -v notify-send >/dev/null 2>&1 && notify-send -u normal "Milkyway Shell Popup Error" "${OPEN_ERR:-Failed to open $TARGET}" 9>&- >/dev/null 2>&1 || true
  write_state "$ACTIVE_POPUP_FILE" ""
  [[ "$TARGET" == "dynamic_island" ]] && write_state "$ISLAND_STATE_FILE" "pill"
  eww update active_popup="" island_state="pill" >/dev/null 2>&1 || true
  exit 1
fi

# Run heavy data refreshes detached (closing lock fd 9) so popups open instantaneously and closing never blocks.
setsid -f "$SCRIPTS_DIR/popup-toggle.sh" --refresh-only "$TARGET" 9>&- >/dev/null 2>&1

if [[ "$TARGET" == "sysperf_popup" ]]; then
  setsid -f "$SCRIPTS_DIR/sysperf.sh" --watch 9>&- >/dev/null 2>&1
elif [[ "$TARGET" == "wifi_popup" ]]; then
  setsid -f "$SCRIPTS_DIR/network.sh" --watch-speed 9>&- >/dev/null 2>&1
elif [[ "$TARGET" == "clock_popup" ]]; then
  pkill -USR1 -f "clock-daemon.py" >/dev/null 2>&1 || true
fi
