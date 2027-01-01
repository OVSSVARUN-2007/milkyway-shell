#!/usr/bin/env bash
# reload.sh — Hot-reloads Waybar CSS and eww styles/windows without dropping state; supports --watch.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
EWW_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eww"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"

reload_once() {
  local priv_dir="${XDG_RUNTIME_DIR:-$STATE_DIR}/waybar-shell"
  mkdir -p "$priv_dir" && chmod 700 "$priv_dir" 2>/dev/null || true
  (
    flock -w 2 9 || return 0
    if pgrep -x waybar >/dev/null 2>&1; then
      pkill -SIGUSR2 -x waybar || true
    fi
    if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
      eww reload >/dev/null 2>&1 || true
    fi
  ) 9>"$priv_dir/reload.lock"
}

if [[ "${1:-}" == "--watch" ]]; then
  echo "Watching Waybar and eww style/config files for changes..."
  if command -v inotifywait >/dev/null 2>&1; then
    while inotifywait -qq -r -e close_write,modify,create,move \
      "$WAYBAR_DIR/colors.css" \
      "$WAYBAR_DIR/themes" \
      "$EWW_DIR/eww.scss" \
      "$EWW_DIR/colors.scss" \
      "$EWW_DIR/eww.yuck" \
      "$EWW_DIR/windows"; do
      reload_once
    done
  else
    # Fallback polling watcher when inotify-tools is not installed
    LAST_SIG=""
    while true; do
      CUR_SIG="$(find "$WAYBAR_DIR" "$EWW_DIR" -maxdepth 3 \( -name '*.css' -o -name '*.scss' -o -name '*.yuck' \) -printf '%T@ %p\n' 2>/dev/null | sort | md5sum)"
      if [[ -n "$LAST_SIG" && "$CUR_SIG" != "$LAST_SIG" ]]; then
        reload_once
      fi
      LAST_SIG="$CUR_SIG"
      sleep 2
    done
  fi
else
  reload_once
fi
