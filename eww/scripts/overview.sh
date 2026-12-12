#!/usr/bin/env bash
# overview.sh — Hyprland workspace & open window switcher popup backend.

set -euo pipefail

push_eww() {
  local data
  data="$(python3 - <<'PY'
import json, subprocess

def icon_for_cls(c: str):
    k = c.lower()
    if any(x in k for x in ("chrom", "brave")):
        return ""
    if "firefox" in k or "zen" in k:
        return "󰈹"
    if any(x in k for x in ("kitty", "alacritty", "foot", "wezterm", "terminal", "ghostty")):
        return ""
    if any(x in k for x in ("code", "antigravity", "cursor", "nvim")):
        return "󰨞"
    if "discord" in k or "vesktop" in k:
        return "󰙯"
    if "spotify" in k:
        return "󰓇"
    if any(x in k for x in ("thunar", "nautilus", "dolphin", "files")):
        return "󰉋"
    return "󰖯"

wins = []
try:
    import os
    from pathlib import Path
    red_file = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell" / "redacted-windows.json"
    try:
        red_set = set(json.loads(red_file.read_text(encoding="utf-8")))
    except Exception:
        red_set = set()
    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
    active = json.loads(subprocess.check_output(["hyprctl", "activewindow", "-j"], text=True, stderr=subprocess.DEVNULL))
    active_addr = active.get("address", "")
    for c in clients:
        ws = c.get("workspace", {}).get("id", 0)
        if ws <= 0:
            continue
        cls = c.get("class") or c.get("initialClass") or "App"
        title = c.get("title") or cls
        addr = c.get("address", "")
        wins.append({
            "addr": addr,
            "ws": ws,
            "cls": cls[:16],
            "title": (title[:28] + "…") if len(title) > 29 else title,
            "icon": icon_for_cls(cls),
            "focused": addr == active_addr,
            "redacted": addr in red_set,
        })
    wins.sort(key=lambda w: (w["ws"], not w["focused"], w["cls"].lower()))
except Exception:
    pass
print(json.dumps(wins, ensure_ascii=False))
PY
)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update overview_wins_json="$data" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --refresh)
    push_eww
    ;;
  --focus)
    ADDR="${2:-}"
    if [[ -n "$ADDR" ]]; then
      hyprctl dispatch focuswindow "address:$ADDR" >/dev/null 2>&1 || true
      push_eww
    fi
    ;;
  --close)
    ADDR="${2:-}"
    if [[ -n "$ADDR" ]]; then
      hyprctl dispatch closewindow "address:$ADDR" >/dev/null 2>&1 || true
      sleep 0.15
      push_eww
    fi
    ;;
esac
