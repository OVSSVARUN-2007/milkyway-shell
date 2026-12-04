#!/usr/bin/env bash
# install-deps.sh — Lists and installs missing pacman and AUR dependencies for the Waybar + eww shell.

set -euo pipefail

PACMAN_PKGS=(
  waybar
  hyprlock
  hypridle
  swaync
  rofi
  cava
  playerctl
  brightnessctl
  grim
  slurp
  wf-recorder
  hyprsunset
  networkmanager
  bluez
  bluez-utils
  power-profiles-daemon
  matugen
  python-pillow
  imagemagick
  jq
  socat
  curl
  bc
  pamixer
  libpulse
  pipewire-pulse
  wireplumber
  inotify-tools
  wl-clipboard
  cliphist
  fd
  fzf
  libqalculate
  noto-fonts-emoji
  inter-font
  ttf-jetbrains-mono-nerd
  khal
)

AUR_PKGS=(
  eww
  wlogout
  quickshell
)

echo "Installing official repository packages via pacman..."
sudo pacman -S --needed "${PACMAN_PKGS[@]}"

if command -v yay >/dev/null 2>&1; then
  echo "Installing AUR packages via yay..."
  yay -S --needed "${AUR_PKGS[@]}"
elif command -v paru >/dev/null 2>&1; then
  echo "Installing AUR packages via paru..."
  paru -S --needed "${AUR_PKGS[@]}"
else
  echo "No AUR helper (yay/paru) found. Install manually: ${AUR_PKGS[*]}" >&2
  exit 1
fi
