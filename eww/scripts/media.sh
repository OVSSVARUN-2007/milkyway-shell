#!/usr/bin/env bash
# media.sh — MPRIS media actions (play-pause, next, prev, seek, like, follow player).

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
STATE_JSON="/tmp/waybar-shell-media.json"
FOLLOWED_FILE="$STATE_DIR/followed-player"
LIKES_FILE="$STATE_DIR/likes.json"
mkdir -p "$STATE_DIR"

active_player() {
  if [[ -f "$FOLLOWED_FILE" ]]; then
    local f
    f="$(<"$FOLLOWED_FILE")"
    if [[ -n "$f" ]] && playerctl -l 2>/dev/null | grep -Fxq "$f"; then
      echo "$f"
      return 0
    fi
  fi
  if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
    local p
    p="$(jq -r '.player // empty' "$STATE_JSON" 2>/dev/null || true)"
    if [[ -n "$p" ]]; then
      echo "$p"
      return 0
    fi
  fi
  playerctl -l 2>/dev/null | head -n1 || true
}

run_pctl() {
  local p
  p="$(active_player)"
  if [[ -n "$p" ]]; then
    playerctl -p "$p" "$@" >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  --play-pause)
    run_pctl play-pause
    ;;
  --next)
    run_pctl next
    ;;
  --prev)
    run_pctl previous
    ;;
  --seek)
    PCT="${2:-0}"
    DUR="$(jq -r '.duration // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
    IFS=$'\t' read -r TARGET POS_STR < <(
      python3 - "$DUR" "$PCT" <<'PY' 2>/dev/null || echo "0	0:00"
import sys
dur = float(sys.argv[1] or 0)
pct = max(0.0, min(100.0, float(sys.argv[2] or 0)))
t = round(dur * pct / 100.0, 2) if dur > 0 else 0.0
s = max(0, int(t))
print(f"{t}\t{s // 60}:{s % 60:02d}")
PY
    )
    run_pctl position "$TARGET"
    if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
      eww update media_position="${TARGET%.*}" media_position_str="$POS_STR" media_progress="$PCT" >/dev/null 2>&1 || true
    fi
    ;;
  --like)
    python3 - "$STATE_JSON" "$LIKES_FILE" <<'PY'
import json, pathlib, subprocess, sys
state_p, likes_p = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
if not state_p.exists():
    sys.exit(0)
st = json.loads(state_p.read_text(encoding="utf-8"))
sig = f"{st.get('title','')}|{st.get('artist','')}|{st.get('album','')}"
if sig == "||":
    sys.exit(0)
try:
    likes = set(json.loads(likes_p.read_text(encoding="utf-8")))
except Exception:
    likes = set()
if sig in likes:
    likes.remove(sig)
    liked = False
else:
    likes.add(sig)
    liked = True
likes_p.write_text(json.dumps(sorted(likes)), encoding="utf-8")
st["liked"] = liked
state_p.write_text(json.dumps(st, ensure_ascii=False), encoding="utf-8")
subprocess.run(["eww", "update", f"media_liked={'true' if liked else 'false'}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
# Attempt native MPRIS / player rating if supported (e.g. via D-Bus TrackList/Player or mpris rating)
player = st.get("player", "")
if player:
    bus = f"org.mpris.MediaPlayer2.{player}"
    subprocess.run(
        ["gdbus", "call", "--session", "--dest", bus, "--object-path", "/org/mpris/MediaPlayer2",
         "--method", "org.freedesktop.DBus.Properties.Set", "org.mpris.MediaPlayer2.Player",
         "Rating", f"<double {1.0 if liked else 0.0}>"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )
PY
    ;;
  --follow)
    PLAYER="${2:-}"
    if [[ -n "$PLAYER" ]]; then
      echo "$PLAYER" > "$FOLLOWED_FILE"
      # Restart media-daemon or let it pick up followed player cleanly
      systemctl --user restart waybar-media.service >/dev/null 2>&1 || pkill -f "media-daemon.py" || true
    fi
    eww close player_switcher >/dev/null 2>&1 || true
    ;;
  --refresh)
    pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true
    ;;
esac
