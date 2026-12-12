#!/usr/bin/env bash
# uninstall.sh — Cleanly stops waybar-shell services and unlinks symlinks pointing to this repo.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
RESTORE=0

for arg in "$@"; do
  case "$arg" in
    --restore) RESTORE=1 ;;
    -h|--help)
      cat <<EOF
Usage: ./uninstall.sh [--restore]

Stops and disables waybar-shell systemd user units and removes only symlinks
pointing into this repository. Personal settings in ~/.config/waybar-shell/
and caches in ~/.cache/waybar-shell/ are preserved.

Options:
  --restore   Restore the newest *.bak-* backup directory/file if one exists
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

echo "Stopping and disabling waybar-shell user units..."
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now waybar-shell.target >/dev/null 2>&1 || true
  for unit in "$REPO_DIR"/systemd/user/*.service "$REPO_DIR"/systemd/user/*.target; do
    [[ -e "$unit" ]] || continue
    name="$(basename "$unit")"
    systemctl --user stop "$name" >/dev/null 2>&1 || true
    systemctl --user disable "$name" >/dev/null 2>&1 || true
  done
fi

unlink_if_repo() {
  local dst="$1"
  if [[ -L "$dst" ]]; then
    local resolved
    resolved="$(readlink -f "$dst" || true)"
    if [[ "$resolved" == "$REPO_DIR"* ]]; then
      rm -f "$dst"
      echo "Removed symlink: $dst"
      if [[ "$RESTORE" -eq 1 ]]; then
        local latest
        latest="$(ls -1dt "${dst}.bak-"* 2>/dev/null | head -n1 || true)"
        if [[ -n "$latest" && -e "$latest" ]]; then
          mv "$latest" "$dst"
          echo "Restored backup: $latest -> $dst"
        fi
      fi
    else
      echo "Skipped non-repo symlink: $dst -> $resolved"
    fi
  fi
}

for target in \
  "$CFG_DIR/waybar" \
  "$CFG_DIR/eww" \
  "$CFG_DIR/lock" \
  "$CFG_DIR/launcher" \
  "$CFG_DIR/rofi" \
  "$CFG_DIR/settings" \
  "$CFG_DIR/wlogout" \
  "$CFG_DIR/swaync" \
  "$CFG_DIR/hypr/waybar-eww.conf" \
  "$CFG_DIR/hypr/milkyway-shell.conf" \
  "${XDG_DATA_HOME:-$HOME/.local/share}/applications/milkyway-settings.desktop" \
  "$HOME/.local/bin/milkyway"; do
  unlink_if_repo "$target"
done
if [[ -L "$CFG_DIR/milkyway-shell" && "$(readlink -f "$CFG_DIR/milkyway-shell" || true)" == "$(readlink -f "$CFG_DIR/waybar-shell" || true)" ]]; then
  rm -f "$CFG_DIR/milkyway-shell"
  echo "Removed alias: $CFG_DIR/milkyway-shell"
fi

for unit in "$REPO_DIR"/systemd/user/*.service "$REPO_DIR"/systemd/user/*.target; do
  [[ -e "$unit" ]] || continue
  unlink_if_repo "$CFG_DIR/systemd/user/$(basename "$unit")"
done

HYPR_CONF="$CFG_DIR/hypr/hyprland.conf"
if [[ -f "$HYPR_CONF" ]] && grep -q "waybar-eww.conf" "$HYPR_CONF"; then
  python3 - "$HYPR_CONF" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
lines = p.read_text().splitlines(keepends=True)
out = []
for i, line in enumerate(lines):
    s = line.strip()
    if s == "# Waybar + Eww Shell" and i + 1 < len(lines) and "waybar-eww.conf" in lines[i + 1]:
        continue
    if "waybar-eww.conf" in line and s.startswith("source"):
        continue
    out.append(line)
p.write_text("".join(out))
PY
  echo "Removed waybar-eww.conf source line from $HYPR_CONF"
fi

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
fi

echo
echo "Uninstall complete."
echo "Preserved user config: $CFG_DIR/waybar-shell/"
echo "Preserved cache:       $HOME/.cache/waybar-shell/"
