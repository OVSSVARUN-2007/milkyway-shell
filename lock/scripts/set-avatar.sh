#!/usr/bin/env bash
# set-avatar.sh — Interactive picker and processor for ~/.face lockscreen user avatar.

set -euo pipefail

_SA_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=lib.sh
source "$_SA_DIR/lib.sh"
LOCK_DIR="$(cd "$_SA_DIR/.." && pwd)"
AVATAR_DST="$HOME/.face"
BACKUP_FILE="$HOME/.face.bak"
EWW_SETTINGS="$HOME/.config/eww/scripts/settings-ui.sh"

notify_user() {
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -u normal "Milkyway Lockscreen" "$1" >/dev/null 2>&1 || true
  fi
}

refresh_consumers() {
  if [[ -x "$EWW_SETTINGS" ]]; then
    "$EWW_SETTINGS" --refresh >/dev/null 2>&1 || true
  fi
  if [[ -x "$LOCK_DIR/scripts/render-hyprlock" ]]; then
    "$LOCK_DIR/scripts/render-hyprlock" >/dev/null 2>&1 || true
  fi
}

pick_image() {
  if command -v eww >/dev/null 2>&1; then
    "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
  fi

  local start_dir="$HOME/Pictures"
  [[ -d "$start_dir" ]] || start_dir="$HOME"

  if command -v zenity >/dev/null 2>&1; then
    zenity --file-selection \
      --title="Select Lockscreen User Image" \
      --filename="$start_dir/" \
      --file-filter="Image files (*.png *.jpg *.jpeg *.webp *.bmp) | *.png *.jpg *.jpeg *.webp *.bmp *.PNG *.JPG *.JPEG *.WEBP" \
      --file-filter="All files | *" 2>/dev/null || true
    return 0
  fi

  local fd_bin
  fd_bin="$(resolve_fd)"
  if [[ -n "$fd_bin" ]] && command -v rofi >/dev/null 2>&1; then
    "$fd_bin" -t f -e png -e jpg -e jpeg -e webp -e bmp . "$HOME" 2>/dev/null \
      | rofi -dmenu -i -p "Select User Image" || true
    return 0
  fi

  return 1
}

apply_avatar() {
  local src="${1/#\~/$HOME}"
  if [[ ! -f "$src" ]]; then
    echo "Image not found: $src" >&2
    exit 1
  fi

  if [[ -f "$AVATAR_DST" && ! -f "$BACKUP_FILE" ]]; then
    cp -f "$AVATAR_DST" "$BACKUP_FILE" 2>/dev/null || true
  fi

  local tmp="${AVATAR_DST}.tmp" magick_bin
  magick_bin="$(resolve_magick)"
  if [[ -n "$magick_bin" ]]; then
    "$magick_bin" "$src" -auto-orient -resize "512x512^" -gravity center -extent 512x512 -strip "png:${tmp}"
  else
    cp -f "$src" "$tmp"
  fi
  mv -f "$tmp" "$AVATAR_DST"
  chmod 644 "$AVATAR_DST"

  refresh_consumers
  notify_user "User image updated ($(basename "$src"))"
  echo "Updated lockscreen user image: $AVATAR_DST (from $src)"
}

case "${1:-}" in
  --help|-h)
    cat <<EOF
Usage: set-avatar.sh [--pick | --path <image> | --reset | --clear | --status]
EOF
    exit 0
    ;;
  --status)
    if [[ -f "$AVATAR_DST" ]]; then
      echo "set"
    else
      echo "unset"
    fi
    exit 0
    ;;
  --reset)
    if [[ -f "$BACKUP_FILE" ]]; then
      mv -f "$BACKUP_FILE" "$AVATAR_DST"
      refresh_consumers
      notify_user "Restored previous user image"
      echo "Restored $BACKUP_FILE -> $AVATAR_DST"
    else
      rm -f "$AVATAR_DST"
      refresh_consumers
      notify_user "Cleared user image (using default initials)"
      echo "Cleared $AVATAR_DST"
    fi
    exit 0
    ;;
  --clear)
    rm -f "$AVATAR_DST"
    refresh_consumers
    notify_user "Cleared user image (using default initials)"
    echo "Cleared $AVATAR_DST"
    exit 0
    ;;
  --path)
    [[ -n "${2:-}" ]] || { echo "Missing image path after --path" >&2; exit 1; }
    apply_avatar "$2"
    exit 0
    ;;
  --pick|"")
    chosen="$(pick_image || true)"
    [[ -n "$chosen" ]] || exit 0
    apply_avatar "$chosen"
    exit 0
    ;;
  *)
    apply_avatar "$1"
    exit 0
    ;;
esac
