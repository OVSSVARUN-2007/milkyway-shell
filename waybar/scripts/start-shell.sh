#!/usr/bin/env bash
# start-shell.sh — Starts Waybar + eww shell under Hyprland via systemd user services (with supervisor fallback).

set -euo pipefail

[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || exit 0

if command -v swaync >/dev/null 2>&1 && ! pgrep -x swaync >/dev/null 2>&1; then
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user reset-failed swaync.service >/dev/null 2>&1 || true
    if ! systemctl --user start swaync.service >/dev/null 2>&1; then
      nohup swaync >/dev/null 2>&1 &
    fi
  else
    nohup swaync >/dev/null 2>&1 &
  fi
fi

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME="floating-islands"
[[ -f "$STATE_DIR/theme" ]] && THEME="$(<"$STATE_DIR/theme")"
[[ -e "$WAYBAR_DIR/active-config.jsonc" ]] || "$WAYBAR_DIR/switch-theme.sh" "$THEME" >/dev/null 2>&1 || true
[[ -x "$HOME/.config/eww/scripts/privacy.sh" ]] && "$HOME/.config/eww/scripts/privacy.sh" --sync-rules >/dev/null 2>&1 || true

if command -v dbus-update-activation-environment >/dev/null 2>&1; then
  dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE >/dev/null 2>&1 || true
fi

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE >/dev/null 2>&1 || true
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  if systemctl --user start waybar-shell.target >/dev/null 2>&1; then
    exit 0
  fi
fi

# Fallback supervisor if systemd user session cannot be used
supervise() {
  local cmd="$1"
  (
    while true; do
      $cmd >/dev/null 2>&1 || true
      sleep 2
    done
  ) &
}

pkill -x waybar >/dev/null 2>&1 || true
pkill -x eww >/dev/null 2>&1 || true
command -v eww >/dev/null 2>&1 && supervise "eww daemon --no-daemonize"
sleep 0.4
supervise "waybar -c $WAYBAR_DIR/active-config.jsonc -s $WAYBAR_DIR/active-style.css"
supervise "python3 $HOME/.config/eww/scripts/media-daemon.py"
supervise "python3 $HOME/.config/eww/scripts/clock-daemon.py"
supervise "python3 $HOME/.config/eww/scripts/notif-watcher.py"
supervise "python3 $WAYBAR_DIR/scripts/hypr-ipc-watcher.py"
