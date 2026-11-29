#!/usr/bin/env bash
# brightness.sh — Backlight control (brightnessctl), hyprsunset night-light toggle, and udev stream.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

has_backlight() {
  compgen -G "/sys/class/backlight/*" >/dev/null 2>&1
}

get_pct() {
  if ! has_backlight || ! command -v brightnessctl >/dev/null 2>&1; then
    echo 0
    return
  fi
  local cur max
  cur="$(brightnessctl get 2>/dev/null || echo 0)"
  max="$(brightnessctl max 2>/dev/null || echo 100)"
  echo $(( cur * 100 / (max > 0 ? max : 100) ))
}

nightlight_on() {
  pgrep -x hyprsunset >/dev/null 2>&1 || pgrep -x wlsunset >/dev/null 2>&1 || pgrep -x gammastep >/dev/null 2>&1
}

emit_bar() {
  if ! has_backlight; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  local pct icon="󰃠"
  pct="$(get_pct)"
  if [[ "$pct" -lt 35 ]]; then
    icon="󰃞"
  elif [[ "$pct" -lt 70 ]]; then
    icon="󰃟"
  fi
  jq -cn --arg text "$icon" --arg tip "Brightness: ${pct}%" '{text: $text, class: "normal", tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local pct nl="false"
  pct="$(get_pct)"
  nightlight_on && nl="true"
  eww update bright_pct="$pct" nightlight_on="$nl" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    if ! has_backlight; then
      echo '{"text":"","class":"hidden"}'
      sleep infinity
    fi
    emit_bar
    if command -v udevadm >/dev/null 2>&1; then
      udevadm monitor --udev --subsystem-match=backlight 2>/dev/null | while IFS= read -r line; do
        [[ "$line" == *"UDEV"* ]] && emit_bar && push_eww
      done
    else
      while true; do
        sleep 5
        emit_bar
      done
    fi
    ;;
  --refresh)
    push_eww
    ;;
  --set)
    has_backlight || exit 0
    VAL="${2:-50}"
    brightnessctl set "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    "$SCRIPTS_DIR/transient.sh" brightness "󰃠" "Brightness" "${VAL}%" "$VAL" >/dev/null 2>&1 || true
    ;;
  --step)
    has_backlight || exit 0
    STEP="${2:-+5}"
    if [[ "$STEP" == +* ]]; then
      brightnessctl set "${STEP#+}%+" >/dev/null 2>&1 || true
    else
      brightnessctl set "${STEP#-}%-" >/dev/null 2>&1 || true
    fi
    PCT="$(get_pct)"
    push_eww
    "$SCRIPTS_DIR/transient.sh" brightness "󰃠" "Brightness" "${PCT}%" "$PCT" >/dev/null 2>&1 || true
    ;;
  --toggle-nightlight)
    if nightlight_on; then
      pkill -x hyprsunset >/dev/null 2>&1 || true
      pkill -x wlsunset >/dev/null 2>&1 || true
      pkill -x gammastep >/dev/null 2>&1 || true
      hyprctl hyprsunset identity >/dev/null 2>&1 || true
    else
      if command -v hyprsunset >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        setsid -f hyprsunset -t 4200 >/dev/null 2>&1
      elif command -v wlsunset >/dev/null 2>&1; then
        setsid -f wlsunset -T 4500 >/dev/null 2>&1
      elif command -v gammastep >/dev/null 2>&1; then
        setsid -f gammastep -O 4200 >/dev/null 2>&1
      fi
    fi
    sleep 0.25
    push_eww
    ;;
esac
