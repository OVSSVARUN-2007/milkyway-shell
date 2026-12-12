#!/usr/bin/env bash
# media.sh — MPRIS media actions (play-pause, next, prev, debounced seek + Seek() fallback, like, sync-pos, follow player).

set -euo pipefail

export LC_ALL=C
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

get_player_duration() {
  local p="$1" dur="0" len_us=""
  [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1 && dur="$(jq -r '.duration // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
  if awk -v d="${dur:-0}" 'BEGIN{exit !(d+0 <= 0)}'; then
    len_us="$(playerctl -p "$p" metadata mpris:length 2>/dev/null || echo 0)"
    if [[ "$len_us" =~ ^[0-9]+$ ]] && (( len_us > 0 )); then
      dur="$(awk -v u="$len_us" 'BEGIN{printf "%.3f", u/1000000.0}')"
    fi
  fi
  printf '%s' "${dur:-0}"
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
  --apply-seek)
    token="${2:-}"
    player="${3:-}"
    target="${4:-0}"
    target_int="${5:-0}"
    pct="${6:-0}"
    pos_str="${7:-0:00}"
    sleep 0.14
    [[ -f "$SEEK_TOKEN_FILE" && "$(<"$SEEK_TOKEN_FILE")" == "$token" ]] || exit 0
    date +%s > "$SEEK_TS_FILE"

    if [[ -n "$player" ]]; then
      cur_pos="$(playerctl -p "$player" position 2>/dev/null || echo "")"
      playerctl -p "$player" position "$target" >/dev/null 2>&1 \
        || playerctl -p "$player" position "$target_int" >/dev/null 2>&1 \
        || true

      # Firefox / some browsers ignore MPRIS SetPosition() cleanly and only honor relative Seek(offset).
      # Verify whether position actually moved toward target; if not, fall back to relative +/- seek.
      if [[ -n "$cur_pos" ]]; then
        sleep 0.06
        new_pos="$(playerctl -p "$player" position 2>/dev/null || echo "")"
        if [[ -n "$new_pos" ]]; then
          rel_arg="$(awk -v cur="$cur_pos" -v np="$new_pos" -v tgt="$target" '
            BEGIN {
              moved = (np - cur); if (moved < 0) moved = -moved;
              want = (tgt - cur); if (want < 0) want = -want;
              if (want > 3.0 && moved < 1.5) {
                d = tgt - np;
                if (d >= 0.5) printf "%.2f+\n", d;
                else if (d <= -0.5) printf "%.2f-\n", -d;
              }
            }
          ')"
          if [[ -n "$rel_arg" ]]; then
            playerctl -p "$player" position "$rel_arg" >/dev/null 2>&1 || true
          fi
        fi
      fi
    fi

    if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      tmp_j="${STATE_JSON}.tmp.$$"
      if jq --argjson pos "$target" --argjson pct "$pct" --arg ps "$pos_str" \
        '.position = $pos | .progress = $pct | .position_str = $ps' "$STATE_JSON" > "$tmp_j" 2>/dev/null; then
        mv -f "$tmp_j" "$STATE_JSON" 2>/dev/null || rm -f "$tmp_j"
      else
        rm -f "$tmp_j"
      fi
    fi
    if [[ -f "$STATE_TSV" ]] && command -v awk >/dev/null 2>&1; then
      tmp_t="${STATE_TSV}.tmp.$$"
      if awk -F'\t' -v OFS='\t' -v ps="$pos_str" -v pct="$pct" '{$3=ps; $5=pct; print}' "$STATE_TSV" > "$tmp_t" 2>/dev/null; then
        mv -f "$tmp_t" "$STATE_TSV" 2>/dev/null || rm -f "$tmp_t"
      else
        rm -f "$tmp_t"
      fi
    fi
    if has_eww; then
      eww update media_position="$target_int" media_position_str="$pos_str" media_progress="$pct" >/dev/null 2>&1 || true
    fi
    ;;
  --seek)
    PCT_RAW="${2:-0}"
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="$(get_player_duration "$P")"
    # Never seek or overwrite timer to 0:00 if track duration is unavailable (e.g. stream / uninitialized player)
    if awk -v d="${DUR:-0}" 'BEGIN{exit !(d+0 <= 0)}'; then
      exit 0
    fi

    IFS=$'\t' read -r PCT_CLAMP TARGET TARGET_INT POS_STR < <(
      awk -v dur="$DUR" -v pct="${PCT_RAW:-0}" '
        BEGIN {
          p = pct + 0;
          if (p < 0) p = 0;
          if (p > 100) p = 100;
          d = dur + 0;
          t = d * p / 100.0;
          ti = int(t);
          m = int(ti / 60);
          s = ti % 60;
          printf "%.2f\t%.2f\t%d\t%d:%02d\n", p, t, ti, m, s;
        }
      '
    )

    date +%s > "$SEEK_TS_FILE"
    if has_eww; then
      eww update media_position="$TARGET_INT" media_position_str="$POS_STR" >/dev/null 2>&1 || true
    fi

    TOKEN="$(date +%s%N)-$$"
    printf '%s\n' "$TOKEN" > "$SEEK_TOKEN_FILE"
    setsid -f "$0" --apply-seek "$TOKEN" "$P" "$TARGET" "$TARGET_INT" "$PCT_CLAMP" "$POS_STR" >/dev/null 2>&1
    ;;
  --sync-pos)
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="$(get_player_duration "$P")"
    if awk -v d="${DUR:-0}" 'BEGIN{exit !(d+0 <= 0)}'; then
      exit 0
    fi
    POS_OUT="$(playerctl -p "$P" position 2>/dev/null || true)"
    [[ -n "$POS_OUT" ]] || exit 0
    IFS=$'\t' read -r POS_INT POS_STR PCT_STR < <(
      awk -v pos="$POS_OUT" -v dur="$DUR" '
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
