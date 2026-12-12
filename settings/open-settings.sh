#!/usr/bin/env bash
# open-settings.sh — Launches standalone Milkyway Settings window (Quickshell FloatingWindow or GTK3 fallback).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
SETTINGS_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
EWW_TOGGLE="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/popup-toggle.sh"

TAB="wallpapers"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tab) TAB="${2:-wallpapers}"; shift 2 ;;
    wallpapers|appearance|general|lock|privacy|keybinds|system) TAB="$1"; shift ;;
    *) shift ;;
  esac
done

# Close any open Eww popup so the standalone window sits cleanly in focus
if [[ -x "$EWW_TOGGLE" ]] && command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
  "$EWW_TOGGLE" --close-all >/dev/null 2>&1 || true
fi

if command -v qs >/dev/null 2>&1 && [[ -f "$SETTINGS_DIR/shell.qml" ]]; then
  if qs ipc -p "$SETTINGS_DIR" call settings setTab "$TAB" >/dev/null 2>&1; then
    command -v hyprctl >/dev/null 2>&1 && hyprctl dispatch focuswindow 'title:^Milkyway Settings$' >/dev/null 2>&1 || true
    exit 0
  fi
  export MILKYWAY_SETTINGS_DIR="$SETTINGS_DIR"
  export MILKYWAY_SETTINGS_TAB="$TAB"
  setsid -f qs -n -p "$SETTINGS_DIR" >/dev/null 2>&1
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
