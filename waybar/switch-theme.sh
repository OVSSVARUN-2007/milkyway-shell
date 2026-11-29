#!/usr/bin/env bash
# switch-theme.sh — Switches between floating-purple and flat-blue themes and optionally wallpaper-color mode.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
EWW_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eww"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME=""
WALLPAPER_FLAG=""
WALLPAPER_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    floating-purple|flat-blue)
      THEME="$1"
      shift
      ;;
    --wallpaper)
      WALLPAPER_FLAG="--wallpaper"
      if [[ $# -gt 1 && "${2:-}" != --* && "${2:-}" != "floating-purple" && "${2:-}" != "flat-blue" ]]; then
        WALLPAPER_PATH="$2"
        shift 2
      else
        shift
      fi
      ;;
    --fixed)
      echo "0" > "$STATE_DIR/wallpaper-mode"
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [floating-purple|flat-blue] [--wallpaper [path] | --fixed]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$THEME" ]]; then
  if [[ -f "$STATE_DIR/theme" ]]; then
    THEME="$(<"$STATE_DIR/theme")"
  else
    THEME="floating-purple"
  fi
fi

PREV_THEME=""
[[ -f "$STATE_DIR/theme" ]] && PREV_THEME="$(<"$STATE_DIR/theme")"

if [[ -n "$WALLPAPER_FLAG" ]]; then
  echo "1" > "$STATE_DIR/wallpaper-mode"
elif [[ ! -f "$STATE_DIR/wallpaper-mode" ]]; then
  echo "0" > "$STATE_DIR/wallpaper-mode"
fi

WP_MODE="$(<"$STATE_DIR/wallpaper-mode")"
echo "$THEME" > "$STATE_DIR/theme"

# Update active symlinks for systemd/launchers
ln -sfn "$WAYBAR_DIR/themes/$THEME/config.jsonc" "$WAYBAR_DIR/active-config.jsonc"
ln -sfn "$WAYBAR_DIR/themes/$THEME/style.css" "$WAYBAR_DIR/active-style.css"

# Regenerate colors.css and colors.scss
if [[ "$WP_MODE" == "1" ]]; then
  if [[ -n "$WALLPAPER_PATH" ]]; then
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --wallpaper "$WALLPAPER_PATH"
  else
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --wallpaper
  fi
else
  "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME"
fi

# Update eww theme state and windows
if command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1; then
  eww update active_theme="$THEME" >/dev/null 2>&1 || true
  if [[ "$THEME" == "flat-blue" ]]; then
    eww close dynamic_island >/dev/null 2>&1 || true
  fi
  eww reload >/dev/null 2>&1 || true
fi

# Restart Waybar only when switching bar layout (config changes), otherwise hot-reload CSS
if pgrep -x waybar >/dev/null 2>&1; then
  if [[ "$THEME" != "$PREV_THEME" ]]; then
    if systemctl --user is-active --quiet waybar-shell.service 2>/dev/null; then
      systemctl --user restart waybar-shell.service
    else
      pkill -x waybar || true
      sleep 0.2
      nohup waybar -c "$WAYBAR_DIR/active-config.jsonc" -s "$WAYBAR_DIR/active-style.css" >/dev/null 2>&1 &
    fi
  else
    pkill -SIGUSR2 -x waybar || true
  fi
fi

# Signal flat-art / spacer modules to refresh visibility
pkill -RTMIN+8 -x waybar >/dev/null 2>&1 || true
echo "Switched theme to: $THEME (wallpaper_mode=$WP_MODE)"
