#!/usr/bin/env bash
# lock.sh — Single entry point for the Quickshell WlSessionLock (or --preview safe window) lockscreen.

set -euo pipefail

LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"
EWW_POPUP_CTL="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/popup-toggle.sh"
# shellcheck source=scripts/lib.sh
source "$LOCK_DIR/scripts/lib.sh"

PREVIEW=0
LOCK_SUSPEND=0
for arg in "$@"; do
  case "$arg" in
    --preview) PREVIEW=1 ;;
    --lock-suspend) LOCK_SUSPEND=1 ;;
  esac
done

is_lock_active() {
  pgrep -x hyprlock >/dev/null 2>&1 && return 0
  pgrep -f "quickshell.*lock/shell\.qml" >/dev/null 2>&1 && return 0
  if sid="$(resolve_graphical_session 2>/dev/null)" && [[ -n "$sid" ]]; then
    [[ "$(loginctl show-session "$sid" -p LockedHint --value 2>/dev/null || echo no)" == "yes" ]] && return 0
  fi
  return 1
}

if [[ "$LOCK_SUSPEND" -eq 1 && "$PREVIEW" -eq 0 ]]; then
  if ! is_lock_active; then
    lock_active_session || setsid -f "$0" >/dev/null 2>&1 || true
    for _ in $(seq 1 30); do
      is_lock_active && break
      sleep 0.1
    done
  fi
  if is_lock_active; then
    exec systemctl suspend
  fi
  command -v notify-send >/dev/null 2>&1 && notify-send -u critical "Lock Failed" "Aborted suspend because screen lock did not engage." >/dev/null 2>&1 || true
  exit 1
fi

LOCAL_QS="$HOME/.local/bin/quickshell"
if [[ -x "$LOCAL_QS" ]]; then
  export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
  export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
  QS_BIN="$LOCAL_QS"
else
  QS_BIN="quickshell"
fi

BACKEND="$(lock_cfg_get backend quickshell)"
if [[ "$PREVIEW" -eq 0 && "$BACKEND" != "hyprlock" ]] && ! command -v "$QS_BIN" >/dev/null 2>&1; then
  # Distros without quickshell (e.g. Fedora Qt conflict or Debian) cleanly use Hyprlock
  BACKEND="hyprlock"
fi

# Avoid spawning duplicate lock instances
if [[ "$PREVIEW" -eq 0 ]]; then
  if [[ "$BACKEND" == "hyprlock" ]]; then
    pgrep -x hyprlock >/dev/null 2>&1 && exit 0
  else
    pgrep -xf "$QS_BIN -p $LOCK_DIR/shell.qml" >/dev/null 2>&1 && exit 0
  fi
fi

# Close overlays so keyboard/pointer focus transfers immediately to the lock surface
pkill -x wlogout >/dev/null 2>&1 || true
pkill -x rofi >/dev/null 2>&1 || true
if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
  swaync-client -cp >/dev/null 2>&1 || true
fi

if [[ -x "$EWW_POPUP_CTL" ]]; then
  "$EWW_POPUP_CTL" --close-all >/dev/null 2>&1 || true
elif command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
  eww close-all >/dev/null 2>&1 || true
fi

THEME_CUR="$(lock_cfg_get theme purple)"
BG_SETTING="$(lock_cfg_get background wallpaper)"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/lock"
mkdir -p "$CACHE_DIR"
BG_CACHE="$CACHE_DIR/bg-$THEME_CUR.png"
if [[ "$PREVIEW" -eq 0 && "$BG_SETTING" == "screenshot" ]] || [[ ! -f "$BG_CACHE" ]]; then
  "$LOCK_DIR/scripts/blur-background" >/dev/null || true
else
  "$LOCK_DIR/scripts/blur-background" >/dev/null 2>&1 &
fi

if [[ "$PREVIEW" -eq 0 ]]; then
  printf '%s launching lock backend=%s theme=%s\n' "$(date -Is)" "$BACKEND" "$THEME_CUR" >> "$CACHE_DIR/lock.log"
  if [[ "$(lock_cfg_get mute_mic_on_lock false)" == "true" ]]; then
    if command -v wpctl >/dev/null 2>&1; then
      wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 1 >/dev/null 2>&1 || true
    elif command -v pactl >/dev/null 2>&1; then
      pactl set-source-mute @DEFAULT_SOURCE@ 1 >/dev/null 2>&1 || true
    fi
  fi
fi

if [[ "$PREVIEW" -eq 1 ]]; then
  export LOCK_PREVIEW=1
  exec "$QS_BIN" -p "$LOCK_DIR/shell.qml"
elif [[ "$BACKEND" == "hyprlock" ]]; then
  "$LOCK_DIR/scripts/render-hyprlock" >/dev/null || true
  exec hyprlock --immediate-render
else
  unset LOCK_PREVIEW || true
  exec "$QS_BIN" -p "$LOCK_DIR/shell.qml"
fi
