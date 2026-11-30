#!/usr/bin/env bash
# wallpaper-hook.sh — Hook for wallpaper setters (hyprpaper/swww/etc.) to regenerate palette and hot-reload.

set -euo pipefail

WALLPAPER="${1:-}"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

if [[ -n "$WALLPAPER" && -f "$WALLPAPER" ]]; then
  echo "$WALLPAPER" > "$STATE_DIR/wallpaper-path"
fi

echo "1" > "$STATE_DIR/wallpaper-mode"
if [[ -n "$WALLPAPER" ]]; then
  ~/.config/waybar/scripts/generate-colors.sh --wallpaper "$WALLPAPER"
else
  ~/.config/waybar/scripts/generate-colors.sh --wallpaper
fi

~/.config/waybar/scripts/reload.sh
[[ -x "$HOME/.config/lock/scripts/wallpaper-hook.sh" ]] && "$HOME/.config/lock/scripts/wallpaper-hook.sh" || true
