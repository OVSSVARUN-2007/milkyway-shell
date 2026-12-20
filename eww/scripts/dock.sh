#!/usr/bin/env bash
# dock.sh — Optional bottom floating dock showing live Hyprland running apps & workspace switcher.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_CFG="$SCRIPTS_DIR/shell-config.py"

refresh_dock() {
  local enabled="false"
  enabled="$(python3 "$SHELL_CFG" --get dock.enabled 2>/dev/null || echo false)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  if [[ "$enabled" != "true" ]]; then
    eww update dock_enabled=false >/dev/null 2>&1 || true
    eww close dock_bar >/dev/null 2>&1 || true
    return 0
  fi

  local items="[]"
  if command -v hyprctl >/dev/null 2>&1; then
    items="$(python3 - <<'PY'
import json, subprocess
try:
    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
except Exception:
    clients = []
seen = set()
out = []
glyphs = {
    "kitty": "", "alacritty": "", "foot": "", "ghostty": "",
    "firefox": "󰈹", "google-chrome": "", "chromium": "", "brave": "󰖟",
    "code": "󰨞", "antigravity": "󰨞", "discord": "󰙯", "spotify": "󰓇",
    "thunar": "󰉋", "dolphin": "󰉋", "nautilus": "󰉋",
}
for c in clients:
    cls = str(c.get("class") or c.get("initialClass") or "").strip()
    if not cls or cls.lower() in seen:
        continue
    seen.add(cls.lower())
    icon = "󰣆"
    for k, g in glyphs.items():
        if k in cls.lower():
            icon = g
            break
    out.append({
        "cls": cls[:16],
        "addr": str(c.get("address") or ""),
        "icon": icon,
        "ws": str(c.get("workspace", {}).get("name") or "?"),
    })
    if len(out) >= 12:
        break
print(json.dumps(out))
PY
)"
  fi

  eww update dock_enabled=true dock_apps_json="$items" >/dev/null 2>&1 || true
  if ! eww active-windows 2>/dev/null | grep -q "dock_bar"; then
    eww open dock_bar >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  --refresh)
    refresh_dock
    ;;
  --toggle)
    python3 "$SHELL_CFG" --toggle dock.enabled >/dev/null 2>&1 || true
    refresh_dock
    ;;
  --focus)
    ADDR="${2:-}"
    [[ -n "$ADDR" ]] && command -v hyprctl >/dev/null 2>&1 && hyprctl dispatch focuswindow "address:$ADDR" >/dev/null 2>&1 || true
    ;;
esac
