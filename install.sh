#!/usr/bin/env bash
# install.sh — One-command installer for Milkyway Shell (Waybar + Eww + Quickshell + Rofi + Lockscreen + systemd units).

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
TS="$(date +%Y%m%d-%H%M%S)"
WITH_DEPS=0

for arg in "$@"; do
  case "$arg" in
    --with-deps) WITH_DEPS=1 ;;
    -h|--help)
      cat <<EOF
Usage: ./install.sh [--with-deps]

Options:
  --with-deps   Run ./install-deps.sh first (pacman + AUR packages)
EOF
      exit 0
      ;;
  esac
done

if [[ "$WITH_DEPS" -eq 1 ]]; then
  "$REPO_DIR/install-deps.sh"
fi

backup_if_real() {
  local target="$1"
  if [[ -e "$target" && ! -L "$target" ]]; then
    mv "$target" "${target}.bak-${TS}"
    echo "Backed up existing $target -> ${target}.bak-${TS}"
  fi
}

mkdir -p "$CFG_DIR/hypr" "$CFG_DIR/systemd/user"

for pair in \
  "waybar:$CFG_DIR/waybar" \
  "eww:$CFG_DIR/eww" \
  "lock:$CFG_DIR/lock" \
  "launcher:$CFG_DIR/launcher" \
  "rofi:$CFG_DIR/rofi" \
  "wlogout:$CFG_DIR/wlogout" \
  "swaync:$CFG_DIR/swaync" \
  "hypr/waybar-eww.conf:$CFG_DIR/hypr/waybar-eww.conf"; do
  src="$REPO_DIR/${pair%%:*}"
  dst="${pair##*:}"
  backup_if_real "$dst"
  ln -sfn "$src" "$dst"
done

for unit in "$REPO_DIR"/systemd/user/*.service "$REPO_DIR"/systemd/user/*.target; do
  [[ -e "$unit" ]] || continue
  ln -sfn "$unit" "$CFG_DIR/systemd/user/$(basename "$unit")"
done

# Ensure default config.json exists without overwriting user customizations
python3 "$REPO_DIR/eww/scripts/shell-config.py" >/dev/null 2>&1 || true

# Apply bundled default Milkyway wallpaper if user hasn't set one yet
STATE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
if [[ ! -f "$STATE_CACHE/wallpaper-path" ]] && [[ -x "$CFG_DIR/waybar/scripts/set-wallpaper.sh" ]]; then
  "$CFG_DIR/waybar/scripts/set-wallpaper.sh" "$REPO_DIR/assets/wallpapers/milkyway-default.jpg" >/dev/null 2>&1 || true
fi

# Apply default theme and lockscreen configuration if active files are missing
if [[ ! -L "$CFG_DIR/waybar/active-config.jsonc" ]]; then
  "$CFG_DIR/waybar/switch-theme.sh" minimal-flat --palette catppuccin --popup-style minimal --fixed >/dev/null 2>&1 || true
else
  "$CFG_DIR/waybar/scripts/generate-colors.sh" >/dev/null 2>&1 || true
fi
[[ -x "$CFG_DIR/lock/scripts/apply-config.sh" ]] && "$CFG_DIR/lock/scripts/apply-config.sh" >/dev/null 2>&1 || true

# Auto-add source line to hyprland.conf when present and not already included
HYPR_CONF="$CFG_DIR/hypr/hyprland.conf"
if [[ -f "$HYPR_CONF" ]] && ! grep -q "waybar-eww.conf" "$HYPR_CONF"; then
  printf '\n# Waybar + Eww Shell\nsource = ~/.config/hypr/waybar-eww.conf\n' >> "$HYPR_CONF"
  echo "Added source = ~/.config/hypr/waybar-eww.conf to $HYPR_CONF"
fi

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  systemctl --user enable --now waybar-shell.target >/dev/null 2>&1 || true
fi

echo "Milkyway Shell installed cleanly."
