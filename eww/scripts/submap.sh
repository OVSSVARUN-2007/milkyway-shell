#!/usr/bin/env bash
# submap.sh — Live Hyprland submap & CapsLock indicator pill for Waybar (hidden when normal/off).

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
SUBMAP_FILE="$STATE_DIR/submap"

emit() {
  local sub="" caps="0"
  [[ -f "$SUBMAP_FILE" ]] && sub="$(<"$SUBMAP_FILE")"
  for led in /sys/class/leds/input*::capslock/brightness; do
    if [[ -f "$led" && "$(<"$led")" == "1" ]]; then
      caps="1"
      break
    fi
  done

  if [[ -n "$sub" && "$sub" != "reset" ]]; then
    jq -cn --arg text "󰌌 ${sub^^}" --arg tip "Active Hyprland submap: $sub" '{text: $text, class: "submap", tooltip: $tip}'
  elif [[ "$caps" == "1" ]]; then
    echo '{"text":"󰪛 CAPS","class":"capslock","tooltip":"Caps Lock is active"}'
  else
    echo '{"text":"","class":"hidden"}'
  fi
}

emit
