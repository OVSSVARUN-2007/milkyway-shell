#!/usr/bin/env bash
# set-wallpaper.sh — Applies a wallpaper (defaults to bundled Milkyway wallpaper) via awww/swww/hyprpaper/swaybg and syncs lock/colors.

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

WAYBAR_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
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

apply_wayland_wallpaper() {
  [[ -n "${WAYLAND_DISPLAY:-}${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 0

  case "${TARGET,,}" in
    *.mp4|*.webm|*.mkv|*.gif)
      if command -v mpvpaper >/dev/null 2>&1; then
        pkill -x mpvpaper >/dev/null 2>&1 || true
        setsid -f mpvpaper -o "--loop --no-audio --hwdec=auto" ALL "$TARGET" >/dev/null 2>&1
        return 0
      fi
      ;;
  esac
  pkill -x mpvpaper >/dev/null 2>&1 || true

  if command -v awww >/dev/null 2>&1; then
    if ! awww query >/dev/null 2>&1 && command -v awww-daemon >/dev/null 2>&1; then
      setsid -f awww-daemon >/dev/null 2>&1
      for _ in $(seq 1 15); do
        awww query >/dev/null 2>&1 && break
        sleep 0.1
      done
    fi
    if awww query >/dev/null 2>&1; then
      awww img "$TARGET" --transition-type grow --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1 || awww img "$TARGET" >/dev/null 2>&1 || true
      return 0
    fi
  fi

  if command -v swww >/dev/null 2>&1; then
    if ! swww query >/dev/null 2>&1 && command -v swww-daemon >/dev/null 2>&1; then
      setsid -f swww-daemon >/dev/null 2>&1
      for _ in $(seq 1 15); do
        swww query >/dev/null 2>&1 && break
        sleep 0.1
      done
    fi
    if swww query >/dev/null 2>&1; then
      swww img "$TARGET" --transition-type grow --transition-fps 60 --transition-duration 1.2 >/dev/null 2>&1 || swww img "$TARGET" >/dev/null 2>&1 || true
      return 0
    fi
  fi

  if command -v swaybg >/dev/null 2>&1; then
    pkill -x swaybg >/dev/null 2>&1 || true
    pkill -x hyprpaper >/dev/null 2>&1 || true
    setsid -f swaybg -m fill -i "$TARGET" >/dev/null 2>&1
    return 0
  fi

  if command -v hyprpaper >/dev/null 2>&1; then
    local hp_conf="$STATE_DIR/hyprpaper.conf"
    printf 'ipc = on\nsplash = false\npreload = %s\nwallpaper = ,%s\n' "$TARGET" "$TARGET" > "$hp_conf"
    if pgrep -x hyprpaper >/dev/null 2>&1 && command -v hyprctl >/dev/null 2>&1; then
      hyprctl hyprpaper preload "$TARGET" >/dev/null 2>&1 || true
      hyprctl hyprpaper wallpaper ",$TARGET" >/dev/null 2>&1 || hyprctl hyprpaper reload ",$TARGET" >/dev/null 2>&1 || true
    else
      pkill -x hyprpaper >/dev/null 2>&1 || true
      setsid -f hyprpaper -c "$hp_conf" >/dev/null 2>&1
    fi
    return 0
  fi

  echo "Warning: No Wayland wallpaper backend running/installed (install swww, swaybg, or hyprpaper)." >&2
  return 1
}

WP_APPLIED=0
if apply_wayland_wallpaper; then
  WP_APPLIED=1
fi

if [[ -f "$STATE_DIR/wallpaper-mode" ]] && [[ "$(<"$STATE_DIR/wallpaper-mode")" == "1" ]]; then
  "$WAYBAR_DIR/scripts/generate-colors.sh" --wallpaper "$TARGET" >/dev/null 2>&1 || true
fi

if [[ -x "$LOCK_DIR/scripts/wallpaper-hook.sh" ]]; then
  "$LOCK_DIR/scripts/wallpaper-hook.sh" >/dev/null 2>&1 || true
elif [[ -x "$LOCK_DIR/scripts/blur-background" ]]; then
  "$LOCK_DIR/scripts/blur-background" --force >/dev/null 2>&1 || true
fi

if [[ "$WP_APPLIED" -eq 1 ]]; then
  echo "Wallpaper set: $TARGET"
fi
