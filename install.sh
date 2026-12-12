#!/usr/bin/env bash
# install.sh — One-command installer for Milkyway Shell (Waybar + Eww + Quickshell + Rofi + Lockscreen + systemd units).

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
TS="$(date +%Y%m%d-%H%M%S)"
WITH_DEPS=0
MODE="install"
ARCHIVE_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-deps) WITH_DEPS=1; shift ;;
    --version)
      cat "$REPO_DIR/VERSION" 2>/dev/null || echo "6.0.1"
      exit 0
      ;;
    --export)
      MODE="export"
      if [[ $# -gt 1 && "${2:-}" != --* ]]; then
        ARCHIVE_PATH="$2"
        shift 2
      else
        shift
      fi
      ;;
    --import)
      MODE="import"
      ARCHIVE_PATH="${2:-}"
      shift $(( $# > 1 ? 2 : 1 ))
      ;;
    -h|--help)
      cat <<EOF
Usage: ./install.sh [--with-deps | --export [file.tar.gz] | --import <file.tar.gz> | --version]

Options:
  --with-deps           Run ./install-deps.sh first (Arch/Omarchy, Fedora, Debian/Ubuntu, openSUSE, Void, Alpine, NixOS)
  --export [PATH]       Export Milkyway Shell config, tasks, notes, theme & ~/.face snapshot
  --import <PATH>       Restore an exported snapshot tarball and reload shell theme
  --version             Print installed Milkyway Shell version
EOF
      exit 0
      ;;
    *) shift ;;
  esac
done

STATE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/waybar-shell"

if [[ "$MODE" == "export" ]]; then
  OUT_DIR="$HOME/Milkyway-Shell-Backups"
  mkdir -p "$OUT_DIR"
  DEST="${ARCHIVE_PATH:-$OUT_DIR/milkyway-backup-${TS}.tar.gz}"
  TMP_STAGE="$(mktemp -d)"
  trap 'rm -rf "$TMP_STAGE"' EXIT
  mkdir -p "$TMP_STAGE/config/waybar-shell" "$TMP_STAGE/cache/waybar-shell" "$TMP_STAGE/data/waybar-shell"
  [[ -f "$CFG_DIR/waybar-shell/config.json" ]] && cp -f "$CFG_DIR/waybar-shell/config.json" "$TMP_STAGE/config/waybar-shell/"
  for f in theme palette popup-style wallpaper-mode wallpaper-path tasks.json local-events.json; do
    [[ -f "$STATE_CACHE/$f" ]] && cp -f "$STATE_CACHE/$f" "$TMP_STAGE/cache/waybar-shell/"
  done
  for f in notes.json bookmarks.json; do
    [[ -f "$DATA_DIR/$f" ]] && cp -f "$DATA_DIR/$f" "$TMP_STAGE/data/waybar-shell/"
  done
  [[ -f "$HOME/.face" ]] && cp -Lf "$HOME/.face" "$TMP_STAGE/face.png"
  [[ -f "$REPO_DIR/VERSION" ]] && cp -f "$REPO_DIR/VERSION" "$TMP_STAGE/VERSION"
  tar -czf "$DEST" -C "$TMP_STAGE" .
  echo "Snapshot exported -> $DEST"
  exit 0
fi

if [[ "$MODE" == "import" ]]; then
  if [[ -z "$ARCHIVE_PATH" || ! -f "$ARCHIVE_PATH" ]]; then
    echo "Usage: ./install.sh --import <snapshot.tar.gz>" >&2
    exit 1
  fi
  TMP_STAGE="$(mktemp -d)"
  trap 'rm -rf "$TMP_STAGE"' EXIT
  tar -xzf "$ARCHIVE_PATH" -C "$TMP_STAGE"
  mkdir -p "$CFG_DIR/waybar-shell" "$STATE_CACHE" "$DATA_DIR"
  [[ -f "$TMP_STAGE/config/waybar-shell/config.json" ]] && cp -f "$TMP_STAGE/config/waybar-shell/config.json" "$CFG_DIR/waybar-shell/"
  [[ -d "$TMP_STAGE/cache/waybar-shell" ]] && cp -rf "$TMP_STAGE/cache/waybar-shell/." "$STATE_CACHE/"
  [[ -d "$TMP_STAGE/data/waybar-shell" ]] && cp -rf "$TMP_STAGE/data/waybar-shell/." "$DATA_DIR/"
  [[ -f "$TMP_STAGE/face.png" ]] && cp -f "$TMP_STAGE/face.png" "$HOME/.face"
  [[ -x "$CFG_DIR/waybar/scripts/generate-colors.sh" ]] && "$CFG_DIR/waybar/scripts/generate-colors.sh" >/dev/null 2>&1 || true
  [[ -x "$CFG_DIR/lock/scripts/apply-config.sh" ]] && "$CFG_DIR/lock/scripts/apply-config.sh" >/dev/null 2>&1 || true
  echo "Snapshot imported cleanly from $ARCHIVE_PATH"
  exit 0
fi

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

mkdir -p "$CFG_DIR/hypr" "$CFG_DIR/systemd/user" "$HOME/.local/bin"

ln -sfn "$REPO_DIR/scripts/milkyway" "$HOME/.local/bin/milkyway"
ln -sfn "$REPO_DIR/hypr/waybar-eww.conf" "$CFG_DIR/hypr/milkyway-shell.conf"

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
if [[ ! -e "$CFG_DIR/milkyway-shell" ]]; then
  ln -sfn "$CFG_DIR/waybar-shell" "$CFG_DIR/milkyway-shell"
fi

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

# On Debian/Ubuntu where fd is packaged as fdfind, expose fd in ~/.local/bin if missing
if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
  ln -sfn "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi

# Auto-add source line to hyprland.conf when present and not already included (skip if hyprland.lua is primary)
HYPR_CONF="$CFG_DIR/hypr/hyprland.conf"
HYPR_LUA="$CFG_DIR/hypr/hyprland.lua"
if [[ -f "$HYPR_LUA" ]]; then
  if ! grep -q "start-shell\.sh" "$HYPR_LUA"; then
    echo "Note: $HYPR_LUA detected without start-shell.sh — add ~/.config/waybar/scripts/start-shell.sh to hl.on(\"hyprland.start\")."
  fi
elif [[ -f "$HYPR_CONF" ]] && ! grep -qE "waybar-eww\.conf|milkyway-shell\.conf" "$HYPR_CONF"; then
  printf '\n# Milkyway Shell\nsource = ~/.config/hypr/waybar-eww.conf\n' >> "$HYPR_CONF"
  echo "Added source = ~/.config/hypr/waybar-eww.conf to $HYPR_CONF"
fi

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  systemctl --user enable --now waybar-shell.target >/dev/null 2>&1 || true
else
  echo "Note: systemd user session not active (e.g. Void/Alpine/OpenRC). Ensure ~/.config/waybar/scripts/start-shell.sh starts with Hyprland."
fi

DISTRO_MSG=""
[[ -x "$CFG_DIR/waybar/scripts/distro-logo.sh" ]] && DISTRO_MSG="$("$CFG_DIR/waybar/scripts/distro-logo.sh" --info 2>/dev/null || true)"
echo "Milkyway Shell installed cleanly.${DISTRO_MSG:+ ($DISTRO_MSG)}"
