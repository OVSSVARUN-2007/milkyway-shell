#!/usr/bin/env bash
# switch-theme.sh — Switches between floating/flat Waybar + eww themes and wallpaper-color mode.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME=""
WALLPAPER_FLAG=""
WALLPAPER_PATH=""

layout_for_theme() {
  case "$1" in
    flat-blue|flat-purple) echo "flat-blue" ;;
    *) echo "floating-purple" ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    floating-purple|flat-blue|floating-blue|flat-purple|emerald-glass|crimson-glass|black-glass|black-theme|black)
      THEME="$1"
      [[ "$THEME" == "black" ]] && THEME="black-theme"
      shift
      ;;
    --next)
      THEMES=(floating-purple flat-blue floating-blue flat-purple emerald-glass crimson-glass black-glass black-theme)
      CUR="floating-purple"
      [[ -f "$STATE_DIR/theme" ]] && CUR="$(<"$STATE_DIR/theme")"
      for i in "${!THEMES[@]}"; do
        if [[ "${THEMES[$i]}" == "$CUR" ]]; then
          THEME="${THEMES[$(( (i + 1) % ${#THEMES[@]} ))]}"
          break
        fi
      done
      [[ -n "$THEME" ]] || THEME="floating-purple"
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
      echo "Usage: $0 [floating-purple|flat-blue|floating-blue|flat-purple|emerald-glass|crimson-glass|black-glass|black-theme] [--wallpaper [path] | --fixed | --toggle-wallpaper]"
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

PREV_LAYOUT="$(layout_for_theme "${PREV_THEME:-floating-purple}")"
NEW_LAYOUT="$(layout_for_theme "$THEME")"

ln -sfn "$WAYBAR_DIR/themes/$NEW_LAYOUT/config.jsonc" "$WAYBAR_DIR/active-config.jsonc"
ln -sfn "$WAYBAR_DIR/themes/$NEW_LAYOUT/style.css" "$WAYBAR_DIR/active-style.css"

if [[ "$WP_MODE" == "1" ]]; then
  if [[ -n "$WALLPAPER_PATH" ]]; then
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --wallpaper "$WALLPAPER_PATH"
  else
    "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME" --wallpaper
  fi
else
  "$WAYBAR_DIR/scripts/generate-colors.sh" --theme "$THEME"
fi

if command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1; then
  WP_BOOL="false"
  [[ "$WP_MODE" == "1" ]] && WP_BOOL="true"
  eww update active_theme="$THEME" wallpaper_mode="$WP_BOOL" >/dev/null 2>&1 || true
  eww reload >/dev/null 2>&1 || true
fi

if pgrep -x waybar >/dev/null 2>&1; then
  if [[ "$NEW_LAYOUT" != "$PREV_LAYOUT" ]]; then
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

pkill -RTMIN+8 -x waybar >/dev/null 2>&1 || true
pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true
echo "Switched theme to: $THEME (layout=$NEW_LAYOUT, wallpaper_mode=$WP_MODE)"
