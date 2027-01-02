#!/usr/bin/env bash
# start-shell.sh — Starts Waybar + eww shell + wallpaper under Hyprland via systemd user services (with supervisor fallback).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || exit 0

# Ensure a graphical Polkit authentication agent is available on minimal Hyprland installs
if ! pgrep -f 'hyprpolkitagent|polkit-gnome-authentication-agent|polkit-kde-authentication-agent|lxqt-policykit' >/dev/null 2>&1; then
  if command -v systemctl >/dev/null 2>&1 && systemctl --user list-unit-files hyprpolkitagent.service >/dev/null 2>&1; then
    systemctl --user start hyprpolkitagent.service >/dev/null 2>&1 || true
  else
    for polkit_bin in \
      "$(command -v hyprpolkitagent 2>/dev/null || true)" \
      /usr/libexec/hyprpolkitagent \
      /usr/lib/hyprpolkitagent \
      /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 \
      /usr/libexec/polkit-gnome-authentication-agent-1 \
      /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 \
      /usr/lib/x86_64-linux-gnu/polkit-gnome/polkit-gnome-authentication-agent-1 \
      /usr/lib/polkit-kde-authentication-agent-1; do
      if [[ -n "$polkit_bin" && -x "$polkit_bin" ]]; then
        setsid -f "$polkit_bin" >/dev/null 2>&1
        break
      fi
    done
  fi
fi

if command -v swaync >/dev/null 2>&1; then
  if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
    sway_state="$(systemctl --user show -p ActiveState --value swaync.service 2>/dev/null || true)"
    if [[ "$sway_state" != "active" ]]; then
      # Replace any unmanaged swaync spawned before systemd (e.g. compositor exec_once) so swaync.service doesn't fail with start-limit-hit
      pkill -x swaync >/dev/null 2>&1 || true
      sleep 0.15
      systemctl --user reset-failed swaync.service >/dev/null 2>&1 || true
      if ! systemctl --user start swaync.service >/dev/null 2>&1; then
        nohup swaync >/dev/null 2>&1 &
      fi
    else
      systemctl --user reset-failed swaync.service >/dev/null 2>&1 || true
    fi
  elif ! pgrep -x swaync >/dev/null 2>&1; then
    nohup swaync >/dev/null 2>&1 &
  fi
fi

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

THEME="minimal-flat"
[[ -f "$STATE_DIR/theme" ]] && THEME="$(<"$STATE_DIR/theme")"
[[ -e "$WAYBAR_DIR/active-config.jsonc" ]] || "$WAYBAR_DIR/switch-theme.sh" "$THEME" >/dev/null 2>&1 || true
[[ -f "$WAYBAR_DIR/colors.css" && -f "$HOME/.config/eww/colors.scss" && -f "$HOME/.config/rofi/themes/colors.rasi" ]] || "$WAYBAR_DIR/scripts/generate-colors.sh" >/dev/null 2>&1 || true
[[ -f "$WAYBAR_DIR/island-state.css" ]] || : > "$WAYBAR_DIR/island-state.css"
[[ -x "$HOME/.config/eww/scripts/privacy.sh" ]] && "$HOME/.config/eww/scripts/privacy.sh" --sync-rules >/dev/null 2>&1 || true

# Ensure saved or bundled Milkyway wallpaper is applied when no wallpaper daemon is displaying one yet
WP_TARGET="$REPO_DIR/assets/wallpapers/milkyway-default.jpg"
[[ -f "$STATE_DIR/wallpaper-path" ]] && WP_TARGET="$(<"$STATE_DIR/wallpaper-path")"
if [[ -f "$WP_TARGET" ]] && [[ -x "$WAYBAR_DIR/scripts/set-wallpaper.sh" ]]; then
  if ! (command -v awww >/dev/null 2>&1 && awww query >/dev/null 2>&1) \
    && ! (command -v swww >/dev/null 2>&1 && swww query >/dev/null 2>&1) \
    && ! pgrep -x hyprpaper >/dev/null 2>&1 \
    && ! pgrep -x swaybg >/dev/null 2>&1; then
    setsid -f "$WAYBAR_DIR/scripts/set-wallpaper.sh" "$WP_TARGET" >/dev/null 2>&1
  fi
fi

if command -v dbus-update-activation-environment >/dev/null 2>&1; then
  dbus-update-activation-environment --systemd PATH WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE >/dev/null 2>&1 || true
fi

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  systemctl --user import-environment PATH WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE >/dev/null 2>&1 || true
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
command -v eww >/dev/null 2>&1 && supervise "eww daemon --force-wayland --no-daemonize"
sleep 0.4
command -v waybar >/dev/null 2>&1 && supervise "waybar -c $WAYBAR_DIR/active-config.jsonc -s $WAYBAR_DIR/active-style.css"
QS_BIN="$(command -v qs 2>/dev/null || command -v quickshell 2>/dev/null || true)"
[[ -n "$QS_BIN" ]] && [[ -f "$HOME/.config/launcher/shell.qml" ]] && supervise "$QS_BIN -n -p $HOME/.config/launcher"
[[ -n "$QS_BIN" ]] && [[ -f "$HOME/.config/dock/shell.qml" ]] && supervise "$QS_BIN -n -p $HOME/.config/dock"
if [[ -x "$REPO_DIR/core/target/release/milkywayd" ]]; then
  supervise "$REPO_DIR/core/target/release/milkywayd --serve"
else
  supervise "python3 $REPO_DIR/scripts/milkywayd.py --serve"
fi
supervise "python3 $HOME/.config/eww/scripts/media-daemon.py"
supervise "python3 $HOME/.config/eww/scripts/clock-daemon.py"
supervise "python3 $HOME/.config/eww/scripts/notif-watcher.py"
supervise "python3 $WAYBAR_DIR/scripts/hypr-ipc-watcher.py"
