#!/usr/bin/env bash
# spotlight.sh — iOS Spotlight unified launcher (apps, quick actions, math evaluator, clipboard).

set -euo pipefail

SCRIPTS_DIR="$HOME/.config/eww/scripts"
WAYBAR_DIR="$HOME/.config/waybar"

run_action() {
  local choice="$1"
  case "$choice" in
    *"Lock Screen"*) setsid -f bash -c 'command -v hyprlock >/dev/null && hyprlock || loginctl lock-session' >/dev/null 2>&1 ;;
    *"StandBy"*) setsid -f "$SCRIPTS_DIR/standby.sh" --toggle >/dev/null 2>&1 ;;
    *"Next Theme"*) setsid -f "$WAYBAR_DIR/switch-theme.sh" --next >/dev/null 2>&1 ;;
    *"Do Not Disturb"*) setsid -f "$SCRIPTS_DIR/notifications.sh" --toggle-dnd >/dev/null 2>&1 ;;
    *"Capture"*) setsid -f "$SCRIPTS_DIR/popup-toggle.sh" capture >/dev/null 2>&1 ;;
    *"Screenshot"*) setsid -f "$SCRIPTS_DIR/capture.sh" --shot-region >/dev/null 2>&1 ;;
    *"Clipboard"*) setsid -f "$SCRIPTS_DIR/popup-toggle.sh" clipboard >/dev/null 2>&1 ;;
    *"Windows"*) setsid -f "$SCRIPTS_DIR/popup-toggle.sh" overview >/dev/null 2>&1 ;;
    *"Settings"*) setsid -f "$SCRIPTS_DIR/popup-toggle.sh" settings >/dev/null 2>&1 ;;
    *"Timer 5"*) setsid -f bash -c '"$HOME/.config/eww/scripts/clock-tools.py" --timer-set 5 && "$HOME/.config/eww/scripts/clock-tools.py" --timer-toggle' >/dev/null 2>&1 ;;
    *"Pomodoro"*) setsid -f bash -c '"$HOME/.config/eww/scripts/clock-tools.py" --pomo-reset && "$HOME/.config/eww/scripts/clock-tools.py" --pomo-toggle' >/dev/null 2>&1 ;;
    *"Focus: Work"*) setsid -f "$SCRIPTS_DIR/productivity.sh" --focus-profile work >/dev/null 2>&1 ;;
    *"Focus: Deep"*) setsid -f "$SCRIPTS_DIR/productivity.sh" --focus-profile deep >/dev/null 2>&1 ;;
    *"Focus: Gaming"*) setsid -f "$SCRIPTS_DIR/productivity.sh" --focus-profile gaming >/dev/null 2>&1 ;;
    =*)
      local expr="${choice#=}"
      local res
      res="$(python3 -c "import math; print(eval('$expr', {'__builtins__': {}, 'sqrt': math.sqrt, 'pi': math.pi}))" 2>/dev/null || true)"
      if [[ -n "$res" ]]; then
        printf '%s' "$res" | wl-copy 2>/dev/null || true
        notify-send -u normal "Spotlight Math" "$expr = $res (copied)" >/dev/null 2>&1 || true
      fi
      ;;
  esac
}

if [[ "${1:-}" == "--rofi-mode" ]]; then
  if [[ -z "${2:-}" ]]; then
    printf "󱂬  Open Windows Overview\n󰅍  Clipboard History\n󰄀  Capture Studio\n󰘔  Settings & Keybinds\n󰐥  StandBy Desk Mode\n󰌾  Lock Screen\n󰏘  Next Theme\n󰂛  Toggle Do Not Disturb\n󰔛  Timer 5 min\n󱎫  Start Pomodoro\n󰚀  Focus: Work\n󰚀  Focus: Deep\n󰚀  Focus: Gaming\n"
  else
    run_action "$2"
  fi
  exit 0
fi

if pgrep -x rofi >/dev/null 2>&1; then
  pkill -x rofi
  exit 0
fi

if [[ "${1:-}" == "--actions" ]]; then
  CHOICE=$(printf "󱂬  Open Windows Overview\n󰅍  Clipboard History\n󰄀  Capture Studio\n󰘔  Settings & Keybinds\n󰐥  StandBy Desk Mode\n󰌾  Lock Screen\n󰏘  Next Theme\n󰂛  Toggle Do Not Disturb\n󰔛  Timer 5 min\n󱎫  Start Pomodoro\n󰚀  Focus: Work\n󰚀  Focus: Deep\n󰚀  Focus: Gaming" \
    | rofi -dmenu -i -p "Spotlight (or type =math)") || exit 0
  run_action "$CHOICE"
  exit 0
fi

exec rofi -show drun -modi "drun,run,Spotlight:$0 --rofi-mode"
