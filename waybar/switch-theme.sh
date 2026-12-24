#!/usr/bin/env bash
# switch-theme.sh — Switches Bar Layouts, Color Palettes, 28 UI Surface Styles, Auto-Pair, and Wallpaper-Color mode.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
STYLE_ENGINE="$REPO_ROOT/scripts/style-engine.py"
SHELL_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/shell-config.py"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME=""
PALETTE=""
UI_STYLE=""
AUTO_PAIR_ARG=""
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

validate_ui_style() {
  local raw="${1:-glass}"
  if [[ -f "$STYLE_ENGINE" ]] && command -v python3 >/dev/null 2>&1; then
    local res ok resolved
    res="$(python3 "$STYLE_ENGINE" --validate "$raw" 2>/dev/null || echo '{"valid":false,"resolved":"glass"}')"
    ok="$(jq -r '.valid' <<<"$res" 2>/dev/null || echo false)"
    resolved="$(jq -r '.resolved // "glass"' <<<"$res" 2>/dev/null || echo glass)"
    if [[ "$ok" != "true" ]]; then
      echo "Warning: unknown UI style '$raw', falling back to '$resolved'." >&2
    fi
    echo "$resolved"
  else
    [[ "$raw" == "minimal" ]] && echo "minimal" || echo "glass"
  fi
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
    --popup-style|--ui-style)
      UI_STYLE="$(validate_ui_style "${2:-glass}")"
      shift 2
      ;;
    --auto-pair)
      if [[ "${2:-}" == "on" || "${2:-}" == "true" || "${2:-}" == "off" || "${2:-}" == "false" ]]; then
        AUTO_PAIR_ARG="$2"
        shift 2
      else
        AUTO_PAIR_ARG="true"
        shift
      fi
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
      echo "Usage: $0 [LAYOUT] [--palette PALETTE] [--ui-style|--popup-style STYLE] [--auto-pair on|off] [--wallpaper [path] | --fixed | --toggle-wallpaper | --next]"
      echo "Run 'milkyway theme --list' to inspect all 9 layouts, 12 palettes, and 28 UI styles."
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

# Persist or read auto_pair setting
AUTO_PAIR="false"
if [[ -f "$SHELL_CFG" ]] && command -v python3 >/dev/null 2>&1; then
  if [[ -n "$AUTO_PAIR_ARG" ]]; then
    [[ "$AUTO_PAIR_ARG" == "on" || "$AUTO_PAIR_ARG" == "true" ]] && AUTO_PAIR="true" || AUTO_PAIR="false"
    python3 "$SHELL_CFG" --set-json appearance.auto_pair "$AUTO_PAIR" >/dev/null 2>&1 || true
  else
    AUTO_PAIR="$(python3 "$SHELL_CFG" --get appearance.auto_pair 2>/dev/null || echo false)"
  fi
fi

if [[ -z "$UI_STYLE" ]]; then
  if [[ "$AUTO_PAIR" == "true" && -n "$PREV_THEME" && "$THEME" != "$PREV_THEME" && -f "$STYLE_ENGINE" ]]; then
    UI_STYLE="$(python3 "$STYLE_ENGINE" --auto-pair "$THEME" 2>/dev/null || echo glass)"
  elif [[ -f "$STATE_DIR/popup-style" ]]; then
    UI_STYLE="$(validate_ui_style "$(<"$STATE_DIR/popup-style")")"
  else
    UI_STYLE="glass"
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
echo "$UI_STYLE" > "$STATE_DIR/popup-style"

# Persist selections in unified config.json (schema v700)
if [[ -f "$SHELL_CFG" ]] && command -v python3 >/dev/null 2>&1; then
  python3 "$SHELL_CFG" --set-json appearance.bar_layout "\"$THEME\"" >/dev/null 2>&1 || true
  python3 "$SHELL_CFG" --set-json appearance.palette "\"$PALETTE\"" >/dev/null 2>&1 || true
  python3 "$SHELL_CFG" --set-json appearance.ui_style "\"$UI_STYLE\"" >/dev/null 2>&1 || true
  [[ "$WP_MODE" == "1" ]] && python3 "$SHELL_CFG" --set-json appearance.wallpaper_mode true >/dev/null 2>&1 || python3 "$SHELL_CFG" --set-json appearance.wallpaper_mode false >/dev/null 2>&1 || true
fi

mkdir -p "$WAYBAR_DIR/themes/$THEME"
ln -sfn ../../colors.css "$WAYBAR_DIR/themes/$THEME/colors.css"
ln -sfn ../../style-tokens.css "$WAYBAR_DIR/themes/$THEME/style-tokens.css"
ln -sfn ../../island-state.css "$WAYBAR_DIR/themes/$THEME/island-state.css"

ln -sfn "$WAYBAR_DIR/themes/$THEME/style.css" "$WAYBAR_DIR/active-style.css"

BAR_POS="top"
BAR_HEIGHT="32"
BAR_HIDDEN_JSON="[]"
BAR_PRIMARY_ONLY="false"
if [[ -f "$SHELL_CFG" ]] && command -v python3 >/dev/null 2>&1; then
  BAR_POS="$(python3 "$SHELL_CFG" --get appearance.bar_position 2>/dev/null || echo top)"
  BAR_HEIGHT="$(python3 "$SHELL_CFG" --get appearance.bar_height 2>/dev/null || echo 32)"
  BAR_HIDDEN_JSON="$(python3 "$SHELL_CFG" --get appearance.bar_hidden_modules 2>/dev/null || echo '[]')"
  BAR_PRIMARY_ONLY="$(python3 "$SHELL_CFG" --get appearance.bar_primary_only 2>/dev/null || echo false)"
fi
[[ "$BAR_POS" == "bottom" ]] || BAR_POS="top"
[[ "$BAR_HEIGHT" =~ ^[0-9]+$ ]] || BAR_HEIGHT="32"

PRIMARY_OUTPUT=""
if [[ "$BAR_PRIMARY_ONLY" == "true" ]] && command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
  PRIMARY_OUTPUT="$(hyprctl monitors -j 2>/dev/null | jq -r '(map(select(.focused)) | .[0].name) // (.[0].name) // empty' 2>/dev/null || true)"
fi

if [[ "$BAR_POS" == "top" && "$BAR_HEIGHT" == "32" && ( "$BAR_HIDDEN_JSON" == "[]" || -z "$BAR_HIDDEN_JSON" ) && -z "$PRIMARY_OUTPUT" ]]; then
  ln -sfn "$WAYBAR_DIR/themes/$THEME/config.jsonc" "$WAYBAR_DIR/active-config.jsonc"
else
  rm -f "$WAYBAR_DIR/active-config.jsonc"
  python3 -B - "$WAYBAR_DIR/themes/$THEME/config.jsonc" "$WAYBAR_DIR/active-config.jsonc" "$BAR_POS" "$BAR_HEIGHT" "$BAR_HIDDEN_JSON" "$PRIMARY_OUTPUT" <<'PY'
import json, pathlib, re, sys
src, dst, pos, h_str, hidden_raw, primary_out = sys.argv[1:7]
txt = pathlib.Path(src).read_text(encoding="utf-8")
# Clean comments / trailing commas cleanly when JSON parsing
cleaned = re.sub(r'^\s*//.*$', '', txt, flags=re.M)
cleaned = re.sub(r',(\s*[}\]])', r'\1', cleaned)
data = json.loads(cleaned)

base_h = int(data.get("height", 32) or 32)
delta = int(h_str) - 32
data["height"] = max(24, min(68, base_h + delta))
data["position"] = pos
if pos == "bottom":
    mt = data.get("margin-top", 0)
    mb = data.get("margin-bottom", 0)
    data["margin-top"] = mb
    data["margin-bottom"] = mt

try:
    hidden = set(json.loads(hidden_raw) or [])
except Exception:
    hidden = set()
if "tray" in hidden:
    hidden.add("group/tray-drawer")
if hidden:
    for key in list(data.keys()):
        if key in ("modules-left", "modules-center", "modules-right") and isinstance(data[key], list):
            data[key] = [m for m in data[key] if m not in hidden]
        elif key.startswith("group/") and isinstance(data[key], dict) and isinstance(data[key].get("modules"), list):
            data[key]["modules"] = [m for m in data[key]["modules"] if m not in hidden]

if primary_out:
    data["output"] = [primary_out]

pathlib.Path(dst).write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PY
fi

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
    eww update active_theme="$THEME" active_palette="$PALETTE" popup_style="$UI_STYLE" wallpaper_mode="$WP_BOOL" >/dev/null 2>&1 || true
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

if [[ -f "$REPO_ROOT/scripts/milkywayd.py" ]] && command -v python3 >/dev/null 2>&1; then
  python3 "$REPO_ROOT/scripts/milkywayd.py" --pub style "$(jq -cn --arg l "$THEME" --arg p "$PALETTE" --arg u "$UI_STYLE" '{bar_layout:$l,palette:$p,ui_style:$u}')" >/dev/null 2>&1 || true
fi

echo "Switched style to: $THEME (palette=$PALETTE, ui_style=$UI_STYLE, wallpaper_mode=$WP_MODE, auto_pair=$AUTO_PAIR)"
