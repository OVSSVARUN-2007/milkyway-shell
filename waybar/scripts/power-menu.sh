#!/usr/bin/env bash
# power-menu.sh — Opens wlogout or a themed rofi power menu with lock, logout, suspend, reboot, shutdown.

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# Close any open eww popup before showing power menu
if command -v eww >/dev/null 2>&1; then
  ~/.config/eww/scripts/popup-toggle.sh --close-all >/dev/null 2>&1 || true
fi

if command -v wlogout >/dev/null 2>&1; then
  exec wlogout -p layer-shell
fi

CHOICE=$(printf "󰌾  Lock\n󰀄  Change Lock User Image\n󰍃  Logout\n󰤄  Suspend\n󰜉  Reboot\n⏻  Shutdown" \
  | rofi -dmenu -i -p "Power" -theme-str 'window { width: 290px; } listview { lines: 6; }') || exit 0

case "$CHOICE" in
  *User*)
    setsid -f "$HOME/.config/lock/scripts/set-avatar.sh" >/dev/null 2>&1
    ;;
  *Lock*)
    if [[ -x "$HOME/.config/lock/lock.sh" ]]; then
      "$HOME/.config/lock/lock.sh"
    else
      loginctl lock-session
    fi
    ;;
  *Logout*)
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
      hyprctl dispatch exit
    else
      loginctl terminate-user "$USER"
    fi
    ;;
  *Suspend*)
    systemctl suspend
    ;;
  *Reboot*)
    systemctl reboot
    ;;
  *Shutdown*)
    systemctl poweroff
    ;;
esac
