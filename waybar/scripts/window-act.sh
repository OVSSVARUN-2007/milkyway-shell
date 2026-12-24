#!/usr/bin/env bash
# window-act.sh — Active window title click actions (Overview / Float Toggle) supporting hyprland.lua & hyprland.conf.

set -euo pipefail

ACTION="${1:---overview}"
EWW_TOGGLE="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/popup-toggle.sh"
HYPR_LUA="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"

case "$ACTION" in
  --overview)
    [[ -x "$EWW_TOGGLE" ]] && exec "$EWW_TOGGLE" overview
    ;;
  --float)
    command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || exit 0
    if [[ -f "$HYPR_LUA" ]]; then
      if out="$(hyprctl dispatch 'hl.dsp.window.float({ action = "toggle" })' 2>&1)" && [[ "$out" == "ok" ]]; then
        exit 0
      fi
    fi
    hyprctl dispatch togglefloating >/dev/null 2>&1 || true
    ;;
  *)
    echo "Usage: $0 [--overview|--float]" >&2
    exit 1
    ;;
esac
