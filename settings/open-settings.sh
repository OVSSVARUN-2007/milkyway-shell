#!/usr/bin/env bash
# open-settings.sh — Launches standalone Milkyway Settings window (Quickshell FloatingWindow or GTK3 fallback).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
SETTINGS_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
EWW_TOGGLE="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/popup-toggle.sh"

TAB="appearance"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tab) TAB="${2:-appearance}"; shift 2 ;;
    wallpapers|appearance) TAB="appearance"; shift ;;
    general|desktop|waybar|launcher|control_center|notifications|media|lockscreen|lock|hardware|network|privacy|intelligence|extensions|system|about)
      [[ "$1" == "lock" ]] && TAB="lockscreen" || TAB="$1"
      shift
      ;;
    keybinds) TAB="desktop"; shift ;;
    *) shift ;;
  esac
done

# Close any open Eww popup so the standalone window sits cleanly in focus
if [[ -x "$EWW_TOGGLE" ]] && command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
  "$EWW_TOGGLE" --close-all >/dev/null 2>&1 || true
fi

focus_settings_window() {
  command -v hyprctl >/dev/null 2>&1 || return 0
  [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 0

  local active_ws=""
  active_ws="$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty' 2>/dev/null || true)"
  local hypr_lua="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"

  if [[ -f "$hypr_lua" ]]; then
    if [[ -n "$active_ws" && "$active_ws" =~ ^[0-9]+$ ]]; then
      hyprctl dispatch "hl.dsp.window.move({ workspace = ${active_ws}, window = \"title:^Milkyway Settings$\" })" >/dev/null 2>&1 || true
    fi
    hyprctl dispatch 'hl.dsp.focus({ window = "title:^Milkyway Settings$" })' >/dev/null 2>&1 && return 0
  fi

  if [[ -n "$active_ws" ]]; then
    hyprctl dispatch movetoworkspacesilent "${active_ws},title:^Milkyway Settings$" >/dev/null 2>&1 || true
  fi
  hyprctl dispatch focuswindow 'title:^Milkyway Settings$' >/dev/null 2>&1 || true
}

settings_window_mapped() {
  command -v hyprctl >/dev/null 2>&1 || return 0
  [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 0
  hyprctl clients -j 2>/dev/null | jq -e '.[] | select(.title == "Milkyway Settings" and (.mapped // true))' >/dev/null 2>&1
}

if command -v qs >/dev/null 2>&1 && [[ -f "$SETTINGS_DIR/shell.qml" ]]; then
  if qs ipc -p "$SETTINGS_DIR" call settings setTab "$TAB" >/dev/null 2>&1; then
    if settings_window_mapped; then
      focus_settings_window
      exit 0
    fi
    pkill -f "[q]s.*${SETTINGS_DIR}" >/dev/null 2>&1 || true
    sleep 0.15
  fi
  export MILKYWAY_SETTINGS_DIR="$SETTINGS_DIR"
  export MILKYWAY_SETTINGS_TAB="$TAB"
  LOG_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
  mkdir -p "$LOG_DIR"
  setsid -f qs -n -p "$SETTINGS_DIR" >"$LOG_DIR/settings-qs.log" 2>&1
  exit 0
fi

# Cross-distro GTK3 / Tkinter fallback (prefer system python3 where PyGObject/gi lives)
for py in /usr/bin/python3 python3; do
  command -v "$py" >/dev/null 2>&1 || continue
  if "$py" -c "import gi" >/dev/null 2>&1 || "$py" -c "import tkinter" >/dev/null 2>&1; then
    setsid -f "$py" "$SETTINGS_DIR/settings-gtk.py" "$TAB" >/dev/null 2>&1
    exit 0
  fi
done

echo "No GUI toolkit (quickshell, python-gobject/GTK3, or tkinter) found for Milkyway Settings." >&2
exit 1
