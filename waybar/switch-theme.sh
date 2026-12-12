#!/usr/bin/env bash
# switch-theme.sh — Switches between the 7 Waybar bar styles, decoupled Color Palettes, and wallpaper-color mode.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME=""
PALETTE=""
WALLPAPER_FLAG=""
WALLPAPER_PATH=""

ALL_THEMES=(
  glassmorphism
  liquid-glass
  floating-islands
  neumorphism
  cyberpunk-neon
  minimal-flat
  dock-center
  minimal-solid
  split-pills
)

normalize_theme() {
  case "$1" in
    floating-purple) echo "floating-islands" ;;
    flat-blue) echo "minimal-flat" ;;
    *) echo "$1" ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    glassmorphism|liquid-glass|floating-islands|neumorphism|cyberpunk-neon|minimal-flat|dock-center|minimal-solid|split-pills|floating-purple|flat-blue)
      THEME="$(normalize_theme "$1")"
      shift
      ;;
    --palette)
      PALETTE="${2:-style-default}"
      echo "0" > "$STATE_DIR/wallpaper-mode"
      shift 2
      ;;
    --popup-style)
      PSTYLE="${2:-glass}"
      [[ "$PSTYLE" == "minimal" ]] || PSTYLE="glass"
      echo "$PSTYLE" > "$STATE_DIR/popup-style"
      if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
        eww update popup_style="$PSTYLE" >/dev/null 2>&1 || true
      fi
      shift 2
      ;;
    --next)
      CUR="floating-islands"
      [[ -f "$STATE_DIR/theme" ]] && CUR="$(normalize_theme "$(<"$STATE_DIR/theme")")"
      for i in "${!ALL_THEMES[@]}"; do
        if [[ "${ALL_THEMES[$i]}" == "$CUR" ]]; then
          THEME="${ALL_THEMES[$(( (i + 1) % ${#ALL_THEMES[@]} ))]}"
          break
        fi
      done
      [[ -n "$THEME" ]] || THEME="floating-islands"
      shift
      ;;
    --toggle-wallpaper)
      CUR_WP="0"
      [[ -f "$STATE_DIR/wallpaper-mode" ]] && CUR_WP="$(<"$STATE_DIR/wallpaper-mode")"
      if [[ "$CUR_WP" == "1" ]]; then
        echo "0" > "$STATE_DIR/wallpaper-mode"
      else
        WALLPAPER_FLAG="--wallpaper"
      fi
      shift
      ;;
    --wallpaper)
      WALLPAPER_FLAG="--wallpaper"
      if [[ $# -gt 1 && "${2:-}" != --* ]]; then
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
      echo "Usage: $0 [glassmorphism|liquid-glass|floating-islands|neumorphism|cyberpunk-neon|minimal-flat|dock-center|minimal-solid|split-pills] [--palette style-default|catppuccin|rose-pine|tokyo-night|nord|gruvbox|obsidian|minimal-dark|dracula|everforest|kanagawa|synthwave] [--popup-style glass|minimal] [--wallpaper [path] | --fixed | --toggle-wallpaper | --next]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

PREV_THEME=""
[[ -f "$STATE_DIR/theme" ]] && PREV_THEME="$(normalize_theme "$(<"$STATE_DIR/theme")")"

if [[ -z "$THEME" ]]; then
  if [[ -n "$PREV_THEME" ]]; then
    THEME="$PREV_THEME"
  else
    THEME="floating-islands"
  fi
fi

if [[ -z "$PALETTE" ]]; then
  if [[ -f "$STATE_DIR/palette" ]]; then
    PALETTE="$(<"$STATE_DIR/palette")"
  else
    PALETTE="style-default"
  fi
fi

if [[ -n "$WALLPAPER_FLAG" ]]; then
  echo "1" > "$STATE_DIR/wallpaper-mode"
elif [[ ! -f "$STATE_DIR/wallpaper-mode" ]]; then
  echo "0" > "$STATE_DIR/wallpaper-mode"
fi

WP_MODE="$(<"$STATE_DIR/wallpaper-mode")"
echo "$THEME" > "$STATE_DIR/theme"
echo "$PALETTE" > "$STATE_DIR/palette"

mkdir -p "$WAYBAR_DIR/themes/$THEME"
ln -sfn ../../colors.css "$WAYBAR_DIR/themes/$THEME/colors.css"
ln -sfn ../../island-state.css "$WAYBAR_DIR/themes/$THEME/island-state.css"

ln -sfn "$WAYBAR_DIR/themes/$THEME/config.jsonc" "$WAYBAR_DIR/active-config.jsonc"
ln -sfn "$WAYBAR_DIR/themes/$THEME/style.css" "$WAYBAR_DIR/active-style.css"

if [[ "$WP_MODE" == "1" ]]; then
  if [[ -n "$WALLPAPER_PATH" ]]; then
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --palette "$PALETTE" --wallpaper "$WALLPAPER_PATH"
  else
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --palette "$PALETTE" --wallpaper
  fi
else
  "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --palette "$PALETTE"
fi

python3 "${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/media-daemon.py" --sync-css >/dev/null 2>&1 || true

[[ -x "$HOME/.config/lock/scripts/apply-config.sh" ]] && setsid -f "$HOME/.config/lock/scripts/apply-config.sh" >/dev/null 2>&1 || true

if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
  WP_BOOL="false"
  [[ "$WP_MODE" == "1" ]] && WP_BOOL="true"
  (
    flock -w 2 9 || exit 0
    eww update active_theme="$THEME" active_palette="$PALETTE" wallpaper_mode="$WP_BOOL" >/dev/null 2>&1 || true
    eww reload >/dev/null 2>&1 || true
  ) 9>/tmp/waybar-shell-reload.lock
fi

if [[ "$THEME" != "$PREV_THEME" ]] || ! pgrep -x waybar >/dev/null 2>&1; then
  if systemctl --user list-unit-files waybar-shell.service >/dev/null 2>&1 && systemctl --user is-active --quiet waybar-shell.target 2>/dev/null || systemctl --user is-active --quiet waybar-shell.service 2>/dev/null; then
    systemctl --user restart waybar-shell.service
  elif pgrep -x waybar >/dev/null 2>&1; then
    pkill -x waybar || true
    sleep 0.2
    nohup waybar -c "$WAYBAR_DIR/active-config.jsonc" -s "$WAYBAR_DIR/active-style.css" >/dev/null 2>&1 &
  fi
else
  pkill -SIGUSR2 -x waybar || true
  pkill -RTMIN+8 -x waybar >/dev/null 2>&1 || true
  pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true
fi
echo "Switched style to: $THEME (palette=$PALETTE, wallpaper_mode=$WP_MODE)"
