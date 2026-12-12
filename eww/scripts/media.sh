#!/usr/bin/env bash
# media.sh — MPRIS media actions (play-pause, next, prev, debounced seek, like, sync-pos, follow player).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
STATE_JSON="/tmp/waybar-shell-media.json"
STATE_TSV="/tmp/waybar-shell-media.tsv"
FOLLOWED_FILE="$STATE_DIR/followed-player"
LIKES_FILE="$STATE_DIR/likes.json"
SEEK_TOKEN_FILE="$STATE_DIR/media-seek-token"
SEEK_TS_FILE="$STATE_DIR/media-seek-ts"
mkdir -p "$STATE_DIR"

EWW_PROC_RE='eww(-wayland|-x11)?'

has_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x "$EWW_PROC_RE" >/dev/null 2>&1
}

active_player() {
  local avail f exact p
  avail="$(playerctl -l 2>/dev/null || true)"
  if [[ -f "$FOLLOWED_FILE" ]]; then
    f="$(<"$FOLLOWED_FILE")"
    if [[ -n "$f" ]] && grep -Fxq "$f" <<<"$avail"; then
      echo "$f"
      return 0
    fi
  fi
  if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
    exact="$(jq -r '(.players[]? | select(.active) | .name) // empty' "$STATE_JSON" 2>/dev/null | head -n1 || true)"
    if [[ -n "$exact" ]] && grep -Fxq "$exact" <<<"$avail"; then
      echo "$exact"
      return 0
    fi
    p="$(jq -r '.player // empty' "$STATE_JSON" 2>/dev/null || true)"
    if [[ -n "$p" ]]; then
      echo "$p"
      return 0
    fi
  fi
  head -n1 <<<"$avail" || true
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
    PCT_RAW="${2:-0}"
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="0"
    [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1 && DUR="$(jq -r '.duration // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
    if awk -v d="$DUR" 'BEGIN{exit !(d+0 <= 0)}'; then
      LEN_US="$(playerctl -p "$P" metadata mpris:length 2>/dev/null || echo 0)"
      [[ "$LEN_US" =~ ^[0-9]+$ ]] && (( LEN_US > 0 )) && DUR="$(awk -v u="$LEN_US" 'BEGIN{printf "%.3f", u/1000000.0}')"
    fi
    IFS=$'\t' read -r PCT_CLAMP TARGET TARGET_INT POS_STR < <(
      awk -v dur="${DUR:-0}" -v pct="${PCT_RAW:-0}" '
        BEGIN {
          p = pct + 0;
          if (p < 0) p = 0;
          if (p > 100) p = 100;
          d = dur + 0;
          t = (d > 0) ? (d * p / 100.0) : 0.0;
          ti = int(t);
          m = int(ti / 60);
          s = ti % 60;
          printf "%.2f\t%.2f\t%d\t%d:%02d\n", p, t, ti, m, s;
        }
      '
    )

    date +%s > "$SEEK_TS_FILE"
    if has_eww; then
      eww update media_position="$TARGET_INT" media_position_str="$POS_STR" media_progress="$PCT_CLAMP" >/dev/null 2>&1 || true
    fi

    # Debounce MPRIS D-Bus seek so dragging the slider sends only the settled target position
    TOKEN="$(date +%s%N)-$$"
    printf '%s\n' "$TOKEN" > "$SEEK_TOKEN_FILE"
    setsid -f bash -c '
      token="$1"; token_file="$2"; ts_file="$3"; player="$4"; target="$5"; pct="$6"; pos_str="$7"; state_json="$8"; state_tsv="$9"
      sleep 0.12
      [[ -f "$token_file" && "$(<"$token_file")" == "$token" ]] || exit 0
      date +%s > "$ts_file"
      playerctl -p "$player" position "$target" >/dev/null 2>&1 || true
      if [[ -f "$state_json" ]] && command -v jq >/dev/null 2>&1; then
        tmp="${state_json}.tmp.$$"
        if jq --argjson pos "$target" --argjson pct "$pct" --arg ps "$pos_str" \
          ".position = \$pos | .progress = \$pct | .position_str = \$ps" "$state_json" > "$tmp" 2>/dev/null; then
          mv -f "$tmp" "$state_json" 2>/dev/null || rm -f "$tmp"
        else
          rm -f "$tmp"
        fi
      fi
      if [[ -f "$state_tsv" ]] && command -v awk >/dev/null 2>&1; then
        tmp_t="${state_tsv}.tmp.$$"
        awk -F"\t" -v OFS="\t" -v ps="$pos_str" -v pct="$pct" "{$3=ps; $5=pct; print}" "$state_tsv" > "$tmp_t" 2>/dev/null && mv -f "$tmp_t" "$state_tsv" 2>/dev/null || rm -f "$tmp_t"
      fi
    ' _ "$TOKEN" "$SEEK_TOKEN_FILE" "$SEEK_TS_FILE" "$P" "$TARGET" "$PCT_CLAMP" "$POS_STR" "$STATE_JSON" "$STATE_TSV" >/dev/null 2>&1
    ;;
  --sync-pos)
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="0"
    [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1 && DUR="$(jq -r '.duration // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
    POS_OUT="$(playerctl -p "$P" position 2>/dev/null || echo 0)"
    IFS=$'\t' read -r POS_INT POS_STR PCT_STR < <(
      awk -v pos="${POS_OUT:-0}" -v dur="${DUR:-0}" '
        BEGIN {
          po = pos + 0; if (po < 0) po = 0;
          pi = int(po); m = int(pi / 60); s = pi % 60;
          du = dur + 0;
          pct = (du > 0) ? (po / du * 100.0) : 0.0;
          if (pct < 0) pct = 0; if (pct > 100) pct = 100;
          printf "%d\t%d:%02d\t%.2f\n", pi, m, s, pct;
        }
      '
    )
    has_eww && eww update media_position="$POS_INT" media_position_str="$POS_STR" media_progress="$PCT_STR" >/dev/null 2>&1 || true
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
      systemctl --user restart waybar-media.service >/dev/null 2>&1 || pkill -f "media-daemon.py" || true
    fi
    eww close player_switcher >/dev/null 2>&1 || true
    ;;
  --refresh)
    pkill -RTMIN+9 -x waybar >/dev/null 2>&1 || true
    ;;
esac
