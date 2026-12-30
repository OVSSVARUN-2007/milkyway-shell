#!/usr/bin/env bash
# dock.sh — macOS Floating Dock controller (Quickshell primary + Eww fallback).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_CFG="$SCRIPTS_DIR/shell-config.py"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

refresh_dock() {
  local enabled="true" icon_size="40" backend="quickshell"
  enabled="$(python3 "$SHELL_CFG" --get dock.enabled 2>/dev/null || echo true)"
  icon_size="$(python3 "$SHELL_CFG" --get dock.icon_size 2>/dev/null || echo 40)"
  backend="$(python3 "$SHELL_CFG" --get ui.popup_backend 2>/dev/null || echo quickshell)"

  local items="[]"
  if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    items="$(python3 - <<'PY'
import json, subprocess
try:
    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
except Exception:
    clients = []
seen = set()
out = []
glyphs = {
    "kitty": "", "alacritty": "", "foot": "", "ghostty": "", "wezterm": "",
    "firefox": "󰈹", "google-chrome": "", "chromium": "", "brave": "󰖟", "zen": "󰈹",
    "code": "󰨞", "antigravity": "󰨞", "discord": "󰙯", "spotify": "󰓇",
    "thunar": "󰉋", "dolphin": "󰉋", "nautilus": "󰉋", "obsidian": "󱓧",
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

  # Atomic Quickshell dock state file
  python3 - "$STATE_DIR/dock-state.json" "$enabled" "$icon_size" "$items" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
tmp = p.with_suffix(".tmp")
payload = {
    "enabled": sys.argv[2].lower() == "true",
    "icon_size": int(sys.argv[3]) if sys.argv[3].isdigit() else 40,
    "apps": json.loads(sys.argv[4]),
}
tmp.write_text(json.dumps(payload), encoding="utf-8")
tmp.replace(p)
PY

  # Ensure Quickshell dock daemon is active when enabled & Quickshell backend selected
  if [[ "$enabled" == "true" && "$backend" != "eww" ]] && command -v qs >/dev/null 2>&1; then
    local qs_dock="$HOME/.config/dock/shell.qml"
    [[ -f "$qs_dock" ]] || qs_dock="$(cd "$SCRIPTS_DIR/../.." && pwd)/ui/quickshell/dock/shell.qml"
    if [[ -f "$qs_dock" ]] && ! pgrep -f "qs .*-p .*dock" >/dev/null 2>&1; then
      setsid -f qs -n -p "$(dirname "$qs_dock")" >/dev/null 2>&1 || true
    fi
  fi

  # Keep legacy Eww dock_bar synced only if eww backend or already active
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  if [[ "$enabled" != "true" || "$backend" != "eww" ]]; then
    eww update dock_enabled=false >/dev/null 2>&1 || true
    eww close dock_bar >/dev/null 2>&1 || true
    return 0
  fi

  eww update dock_enabled=true dock_apps_json="$items" >/dev/null 2>&1 || true
  if ! eww active-windows 2>/dev/null | grep -q "dock_bar"; then
    eww open dock_bar >/dev/null 2>&1 || true
  fi
}

launch_app() {
  case "${1:-}" in
    launcher) "$HOME/.config/waybar/scripts/launcher.sh" >/dev/null 2>&1 & ;;
    overview) "$SCRIPTS_DIR/popup-toggle.sh" overview >/dev/null 2>&1 & ;;
    settings) milkyway settings >/dev/null 2>&1 & ;;
    files)
      for fm in thunar dolphin nautilus pcmanfm; do
        if command -v "$fm" >/dev/null 2>&1; then setsid -f "$fm" "$HOME" >/dev/null 2>&1; return 0; fi
      done
      setsid -f xdg-open "$HOME" >/dev/null 2>&1 || true
      ;;
    terminal)
      for t in kitty ghostty foot alacritty wezterm gnome-terminal; do
        if command -v "$t" >/dev/null 2>&1; then setsid -f "$t" >/dev/null 2>&1; return 0; fi
      done
      ;;
    browser)
      for b in firefox chromium google-chrome brave zen-browser; do
        if command -v "$b" >/dev/null 2>&1; then setsid -f "$b" >/dev/null 2>&1; return 0; fi
      done
      ;;
    editor)
      for e in antigravity code codium nvim; do
        if command -v "$e" >/dev/null 2>&1; then setsid -f "$e" >/dev/null 2>&1; return 0; fi
      done
      ;;
  esac
}

case "${1:-}" in
  --refresh)
    refresh_dock
    ;;
  --toggle)
    python3 "$SHELL_CFG" --toggle dock.enabled >/dev/null 2>&1 || true
    refresh_dock
    ;;
  --launch)
    launch_app "${2:-}"
    ;;
  --focus)
    ADDR="${2:-}"
    [[ -n "$ADDR" ]] && command -v hyprctl >/dev/null 2>&1 && hyprctl dispatch focuswindow "address:$ADDR" >/dev/null 2>&1 || true
    ;;
esac
