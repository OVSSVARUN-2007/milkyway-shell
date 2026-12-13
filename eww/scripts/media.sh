#!/usr/bin/env bash
# media.sh — MPRIS media actions (play-pause, next, prev, debounced seek + Seek() fallback, like, sync-pos, follow player).

set -euo pipefail

export LC_ALL=C
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
STATE_JSON="/tmp/waybar-shell-media.json"
PILL_STATE_JSON="/tmp/media-pill-state.json"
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

# Format seconds + remaining string + percentage cleanly with hour support.
calc_seek_fields() {
  local dur="$1" target="$2"
  awk -v dur="$dur" -v tgt="$target" '
    BEGIN {
      d = dur + 0; t = tgt + 0;
      if (t < 0) t = 0;
      if (d > 0 && t > d) t = d;
      ti = int(t + 0.5);
      pct = (d > 0) ? (t / d * 100.0) : 0.0;
      if (pct < 0) pct = 0; if (pct > 100) pct = 100;
      rem = int((d > t ? d - t : 0) + 0.5);
      if (ti >= 3600) ps = sprintf("%d:%02d:%02d", int(ti/3600), int((ti%3600)/60), ti%60);
      else ps = sprintf("%d:%02d", int(ti/60), ti%60);
      if (rem >= 3600) rs = sprintf("-%d:%02d:%02d", int(rem/3600), int((rem%3600)/60), rem%60);
      else rs = sprintf("-%d:%02d", int(rem/60), rem%60);
      printf "%.2f\t%.2f\t%d\t%s\t%s\n", pct, t, ti, ps, rs;
    }
  '
}

schedule_seek() {
  local player="$1" pct="$2" target="$3" target_int="$4" pos_str="$5" rem_str="$6" push_prog="${7:-0}"
  date +%s > "$SEEK_TS_FILE"
  if has_eww; then
    if [[ "$push_prog" -eq 1 ]]; then
      eww update media_position="$target_int" media_position_str="$pos_str" media_remaining_str="$rem_str" media_progress="$pct" >/dev/null 2>&1 || true
    else
      eww update media_position="$target_int" media_position_str="$pos_str" media_remaining_str="$rem_str" >/dev/null 2>&1 || true
    fi
  fi
  local token
  token="$(date +%s%N)-$$"
  printf '%s\n' "$token" > "$SEEK_TOKEN_FILE"
  setsid -f "$0" --apply-seek "$token" "$player" "$target" "$target_int" "$pct" "$pos_str" "$rem_str" >/dev/null 2>&1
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
  --shuffle)
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    playerctl -p "$P" shuffle Toggle >/dev/null 2>&1 || true
    NEW_S="$(playerctl -p "$P" shuffle 2>/dev/null || echo Off)"
    S_BOOL="false"
    [[ "${NEW_S,,}" == "on" || "${NEW_S,,}" == "true" ]] && S_BOOL="true"
    has_eww && eww update media_shuffle="$S_BOOL" >/dev/null 2>&1 || true
    ;;
  --loop)
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    CUR_L="$(playerctl -p "$P" loop 2>/dev/null || echo None)"
    case "$CUR_L" in
      None)     NEXT_L="Playlist" ;;
      Playlist) NEXT_L="Track" ;;
      *)        NEXT_L="None" ;;
    esac
    playerctl -p "$P" loop "$NEXT_L" >/dev/null 2>&1 || true
    ACT_L="$(playerctl -p "$P" loop 2>/dev/null || echo "$NEXT_L")"
    has_eww && eww update media_loop="$ACT_L" >/dev/null 2>&1 || true
    ;;
  --apply-seek)
    token="${2:-}"
    player="${3:-}"
    target="${4:-0}"
    target_int="${5:-0}"
    pct="${6:-0}"
    pos_str="${7:-0:00}"
    rem_str="${8:--0:00}"
    sleep 0.20
    [[ -f "$SEEK_TOKEN_FILE" && "$(<"$SEEK_TOKEN_FILE")" == "$token" ]] || exit 0
    date +%s > "$SEEK_TS_FILE"

    if [[ -n "$player" ]]; then
      cur_pos="$(playerctl -p "$player" position 2>/dev/null || echo "")"
      seek_done=0
      if playerctl -p "$player" position "$target" >/dev/null 2>&1 || playerctl -p "$player" position "$target_int" >/dev/null 2>&1; then
        sleep 0.06
        new_pos="$(playerctl -p "$player" position 2>/dev/null || echo "")"
        if [[ -z "$cur_pos" || -z "$new_pos" ]] || awk -v c="$cur_pos" -v n="$new_pos" -v t="$target" 'BEGIN{exit !((t-c<2 && c-t<2) || (n-c>0.8 || c-n>0.8))}'; then
          seek_done=1
        fi
      fi
      # Fallback to relative Seek(offset) if absolute SetPosition returned 0 without moving playback
      if [[ "$seek_done" -eq 0 && -n "$cur_pos" ]]; then
        rel_arg="$(awk -v cur="$cur_pos" -v tgt="$target" '
          BEGIN {
            d = tgt - cur;
            if (d >= 0.5) printf "%.2f+\n", d;
            else if (d <= -0.5) printf "%.2f-\n", -d;
          }
        ')"
        [[ -n "$rel_arg" ]] && playerctl -p "$player" position "$rel_arg" >/dev/null 2>&1 || true
      fi
    fi
    date +%s > "$SEEK_TS_FILE"

    if [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      tmp_j="${STATE_JSON}.tmp.$$"
      if jq --argjson pos "$target" --argjson pct "$pct" --arg ps "$pos_str" --arg rs "$rem_str" \
        '.position = $pos | .progress = $pct | .position_str = $ps | .remaining_str = $rs' "$STATE_JSON" > "$tmp_j" 2>/dev/null; then
        cp -f "$tmp_j" "$PILL_STATE_JSON" 2>/dev/null || true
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
      eww update media_position="$target_int" media_position_str="$pos_str" media_remaining_str="$rem_str" media_progress="$pct" >/dev/null 2>&1 || true
    fi
    ;;
  --seek)
    PCT_RAW="${2:-0}"
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="$(get_player_duration "$P")"
    if awk -v d="${DUR:-0}" 'BEGIN{exit !(d+0 <= 0)}'; then
      exit 0
    fi
    TARGET="$(awk -v d="$DUR" -v p="$PCT_RAW" 'BEGIN{p+=0; if(p<0)p=0; if(p>100)p=100; printf "%.2f", (d+0)*p/100.0}')"
    IFS=$'\t' read -r PCT_CLAMP TARGET TARGET_INT POS_STR REM_STR < <(calc_seek_fields "$DUR" "$TARGET")
    schedule_seek "$P" "$PCT_CLAMP" "$TARGET" "$TARGET_INT" "$POS_STR" "$REM_STR" 0
    ;;
  --nudge)
    DELTA="${2:-0}"
    P="$(active_player)"
    [[ -n "$P" ]] || exit 0
    DUR="$(get_player_duration "$P")"
    if awk -v d="${DUR:-0}" 'BEGIN{exit !(d+0 <= 0)}'; then
      exit 0
    fi
    CUR_POS="$(playerctl -p "$P" position 2>/dev/null || echo "")"
    if [[ -z "$CUR_POS" || $(awk -v p="${CUR_POS:-0}" 'BEGIN{print (p+0<=0.05)?1:0}') -eq 1 ]] && [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      CUR_POS="$(jq -r '.position // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
    fi
    TARGET="$(awk -v cur="${CUR_POS:-0}" -v d="${DELTA:-0}" -v dur="$DUR" 'BEGIN{t=cur+d; if(t<0)t=0; if(dur>0 && t>dur)t=dur; printf "%.2f", t}')"
    IFS=$'\t' read -r PCT_CLAMP TARGET TARGET_INT POS_STR REM_STR < <(calc_seek_fields "$DUR" "$TARGET")
    schedule_seek "$P" "$PCT_CLAMP" "$TARGET" "$TARGET_INT" "$POS_STR" "$REM_STR" 1
    ;;
  --nudge-scroll)
    if [[ "${2:-}" == "up" ]]; then
      exec "$0" --nudge 5
    elif [[ "${2:-}" == "down" ]]; then
      exec "$0" --nudge -5
    fi
    ;;
  --toggle-remaining)
    has_eww || exit 0
    CUR="$(eww get media_show_remaining 2>/dev/null || echo false)"
    if [[ "$CUR" == "true" ]]; then
      eww update media_show_remaining=false >/dev/null 2>&1 || true
    else
      eww update media_show_remaining=true >/dev/null 2>&1 || true
    fi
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
    # If player reports 0 while STATE_JSON already tracks a non-zero position (e.g. Firefox MPRIS), keep STATE_JSON pos
    if awk -v po="$POS_OUT" 'BEGIN{exit !(po+0 <= 0.05)}' && [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      JSON_POS="$(jq -r '.position // 0' "$STATE_JSON" 2>/dev/null || echo 0)"
      awk -v jp="$JSON_POS" 'BEGIN{exit !(jp+0 > 1.0)}' && POS_OUT="$JSON_POS"
    fi
    IFS=$'\t' read -r PCT_STR _TARGET POS_INT POS_STR REM_STR < <(calc_seek_fields "$DUR" "$POS_OUT")
    has_eww && eww update media_position="$POS_INT" media_position_str="$POS_STR" media_remaining_str="$REM_STR" media_progress="$PCT_STR" >/dev/null 2>&1 || true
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
raw_st = json.dumps(st, ensure_ascii=False)
for dst in (state_p, pathlib.Path("/tmp/media-pill-state.json")):
    tmp = dst.with_suffix(".tmp")
    tmp.write_text(raw_st, encoding="utf-8")
    tmp.replace(dst)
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
