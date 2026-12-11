#!/usr/bin/env bash
# updates.sh — Arch/AUR package update checker (3h cache) + 1-click terminal upgrade launcher.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CACHE_FILE="$STATE_DIR/updates.json"

fetch_updates() {
  python3 - "$CACHE_FILE" "${1:-0}" <<'PY'
import json, shutil, subprocess, sys, time
from pathlib import Path

cache_file = Path(sys.argv[1])
force = sys.argv[2] == "1"

if not force and cache_file.exists():
    try:
        d = json.loads(cache_file.read_text(encoding="utf-8"))
        if (time.time() - d.get("ts", 0)) < 10800:
            print(json.dumps(d))
            raise SystemExit
    except Exception:
        pass

repo_pkgs, aur_pkgs = [], []
if shutil.which("checkupdates"):
    try:
        out = subprocess.check_output(["checkupdates"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
    except Exception:
        pass

if shutil.which("yay"):
    try:
        out = subprocess.check_output(["yay", "-Qua"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        aur_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
    except Exception:
        pass
elif shutil.which("paru"):
    try:
        out = subprocess.check_output(["paru", "-Qua"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        aur_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
    except Exception:
        pass

total = len(repo_pkgs) + len(aur_pkgs)
preview = (repo_pkgs + aur_pkgs)[:8]
res = {
    "ts": time.time(),
    "count": total,
    "repo": len(repo_pkgs),
    "aur": len(aur_pkgs),
    "preview": preview,
}
cache_file.write_text(json.dumps(res), encoding="utf-8")
print(json.dumps(res))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  eww update updates_count="$(jq -r '.count' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    DATA="$(fetch_updates 0)"
    CNT="$(jq -r '.count' <<<"$DATA")"
    push_eww "$DATA"
    if [[ "$CNT" -gt 0 ]]; then
      TIP="$(jq -r '("Updates: " + (.repo|tostring) + " repo, " + (.aur|tostring) + " AUR\n" + (.preview | join("\n")))' <<<"$DATA" 2>/dev/null || echo "Updates: $CNT")"
      jq -cn --arg text "󰏗 $CNT" --arg tip "$TIP" '{text: $text, class: "pending", tooltip: $tip}' 2>/dev/null || true
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
  --json)
    fetch_updates 0
    ;;
  --refresh)
    DATA="$(fetch_updates 1)"
    push_eww "$DATA"
    pgrep -x waybar >/dev/null 2>&1 && pkill -RTMIN+11 -x waybar >/dev/null 2>&1 || true
    ;;
  --run)
    rm -f "$CACHE_FILE"
    setsid -f bash -c '
      ~/.config/eww/scripts/popup-toggle.sh --close-all >/dev/null 2>&1 || true
      CMD="sudo pacman -Syu"
      if command -v yay >/dev/null 2>&1; then CMD="yay -Syu"
      elif command -v paru >/dev/null 2>&1; then CMD="paru -Syu"; fi
      for term in kitty alacritty foot wezterm ghostty gnome-terminal xfce4-terminal; do
        if command -v "$term" >/dev/null 2>&1; then
          case "$term" in
            kitty|foot|wezterm|ghostty) exec "$term" sh -c "$CMD; ~/.config/eww/scripts/updates.sh --refresh" ;;
            alacritty|gnome-terminal|xfce4-terminal) exec "$term" -e sh -c "$CMD; ~/.config/eww/scripts/updates.sh --refresh" ;;
          esac
        fi
      done
    ' >/dev/null 2>&1
    ;;
esac
