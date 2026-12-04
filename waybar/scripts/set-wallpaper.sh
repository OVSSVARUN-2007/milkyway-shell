#!/usr/bin/env bash
# set-wallpaper.sh — Applies a wallpaper (defaults to bundled Milkyway wallpaper) via awww/swww/hyprpaper and syncs lock/colors.

set -euo pipefail

WAYBAR_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
REPO_DIR="$(cd "$WAYBAR_DIR/.." && pwd)"
DEFAULT_WP="$REPO_DIR/assets/wallpapers/milkyway-default.jpg"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"

TARGET="${1:-$DEFAULT_WP}"
TARGET="${TARGET/#\~/$HOME}"

if [[ ! -f "$TARGET" ]]; then
  echo "Wallpaper not found: $TARGET" >&2
  exit 1
fi

mkdir -p "$STATE_DIR"
printf '%s\n' "$TARGET" > "$STATE_DIR/wallpaper-path"

if command -v awww >/dev/null 2>&1 && awww query >/dev/null 2>&1; then
  awww img "$TARGET" --transition-type grow --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1 || awww img "$TARGET" >/dev/null 2>&1 || true
elif command -v swww >/dev/null 2>&1 && swww query >/dev/null 2>&1; then
  swww img "$TARGET" --transition-type grow --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1 || swww img "$TARGET" >/dev/null 2>&1 || true
elif command -v hyprctl >/dev/null 2>&1 && pgrep -x hyprpaper >/dev/null 2>&1; then
  hyprctl hyprpaper reload ",$TARGET" >/dev/null 2>&1 || true
fi

if [[ -f "$STATE_DIR/wallpaper-mode" ]] && [[ "$(<"$STATE_DIR/wallpaper-mode")" == "1" ]]; then
  "$WAYBAR_DIR/scripts/generate-colors.sh" --wallpaper "$TARGET" >/dev/null 2>&1 || true
fi

if [[ -x "$LOCK_DIR/scripts/wallpaper-hook.sh" ]]; then
  "$LOCK_DIR/scripts/wallpaper-hook.sh" >/dev/null 2>&1 || true
elif [[ -x "$LOCK_DIR/scripts/blur-background" ]]; then
  "$LOCK_DIR/scripts/blur-background" --force >/dev/null 2>&1 || true
fi

echo "Wallpaper set: $TARGET"
