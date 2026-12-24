#!/usr/bin/env bash
# workspace-scroll.sh — Scroll workspaces cleanly under both hyprland.lua and hyprland.conf.

set -euo pipefail

DIR="${1:-down}"
command -v hyprctl >/dev/null 2>&1 || exit 0
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || exit 0

TARGET="e+1"
[[ "$DIR" == "up" ]] && TARGET="e-1"

HYPR_LUA="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
if [[ -f "$HYPR_LUA" ]]; then
  if out="$(hyprctl dispatch "hl.dsp.focus({ workspace = \"${TARGET}\" })" 2>&1)" && [[ "$out" == "ok" ]]; then
    exit 0
  fi
fi

hyprctl dispatch workspace "$TARGET" >/dev/null 2>&1 || true
