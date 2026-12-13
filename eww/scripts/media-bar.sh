#!/usr/bin/env bash
# media-bar.sh — Ultra-low-RAM Waybar media pill helper.
# Title/control modes run once on RTMIN+9 (0 MB idle). Wave mode uses lightweight cava|awk (~1 MB) only when Playing.

set -euo pipefail

MODE="${1:---title}"
STATE_JSON="/tmp/waybar-shell-media.json"
STATE_TSV="/tmp/waybar-shell-media.tsv"
CAVA_BAR_CONF="/tmp/waybar-shell-cava-bar.conf"

if [[ "$MODE" == "--title-stream" || "$MODE" == "--island-title-stream" ]]; then
  IS_ISLAND=0
  [[ "$MODE" == "--island-title-stream" ]] && IS_ISLAND=1
  MAX_W=18
  [[ "$IS_ISLAND" -eq 1 ]] && MAX_W=16
  OFFSET=0
  LAST_SIG=""
  LAST_JSON=""

  json_esc() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\t'/ }"
    s="${s//$'\n'/ }"
    s="${s//$'\r'/ }"
    printf '%s' "$s"
  }

  trap 'exit 0' TERM INT
  while true; do
    active="false" status="Stopped" pos_str="0:00" dur_str="0:00" title="" artist=""
    if [[ -f "$STATE_TSV" ]]; then
      IFS=$'\t' read -r active status pos_str dur_str _pct title artist < "$STATE_TSV" || true
    elif [[ -f "$STATE_JSON" ]] && command -v jq >/dev/null 2>&1; then
      IFS=$'\t' read -r active status pos_str dur_str title artist < <(
        jq -r '[(.active//false|tostring),(.status//"Stopped"),(.position_str//"0:00"),(.duration_str//"0:00"),(.title//""),(.artist//"")] | @tsv' "$STATE_JSON" 2>/dev/null || printf 'false\tStopped\t0:00\t0:00\t\t\n'
      )
    fi

    if [[ "$active" != "true" || -z "$title" ]]; then
      OUT='{"text":"","class":"hidden"}'
      if [[ "$OUT" != "$LAST_JSON" ]]; then
        printf '%s\n' "$OUT"
        LAST_JSON="$OUT"
      fi
      OFFSET=0
      LAST_SIG=""
      sleep 1 &
      wait $! || true
      continue
    fi

    full="$title"
    [[ "$IS_ISLAND" -eq 1 && -n "$artist" ]] && full="$title — $artist"
    sig="$title|$artist|$status"
    if [[ "$sig" != "$LAST_SIG" ]]; then
      OFFSET=0
      LAST_SIG="$sig"
    fi

    # Compact pill when paused (shorter title, static), expanded scrolling text when playing
    cur_max="$MAX_W"
    [[ "$status" != "Playing" ]] && cur_max=11

    len=${#full}
    if [[ "$len" -gt "$cur_max" ]]; then
      if [[ "$status" == "Playing" ]]; then
        padded="$full   •   $full"
        win="${padded:$OFFSET:$cur_max}"
        cycle=$((len + 7))
        OFFSET=$(( (OFFSET + 1) % cycle ))
      else
        win="${full:0:$((cur_max - 1))}…"
      fi
    else
      win="$full"
    fi

    tip="$title"
    [[ -n "$artist" ]] && tip="$title — $artist"
    [[ "$dur_str" != "0:00" ]] && tip="$tip ($pos_str / $dur_str)"

    cls="${status,,}"
    OUT="{\"text\":\"$(json_esc "$win")\",\"class\":\"$(json_esc "$cls")\",\"tooltip\":\"$(json_esc "$tip")\"}"
    if [[ "$OUT" != "$LAST_JSON" ]]; then
      printf '%s\n' "$OUT"
      LAST_JSON="$OUT"
    fi
    if [[ "$status" == "Playing" ]]; then
      sleep 0.35 &
    else
      sleep 1 &
    fi
    wait $! || true
  done
fi

if [[ "$MODE" == "--bars" || "$MODE" == "--island-bars" ]]; then
  cat > "$CAVA_BAR_CONF" <<'EOF'
[general]
framerate = 24
bars = 6
sensitivity = 160

[input]
method = pulse
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
bar_delimiter = 59
frame_delimiter = 10

[smoothing]
monstercat = 1.5
waves = 1
noise_reduction = 86
EOF

  WAKE=0
  trap 'WAKE=1' RTMIN+9

  while true; do
    WAKE=0
    if [[ ! -f "$STATE_JSON" ]] || ! grep -q '"active": true' "$STATE_JSON" 2>/dev/null; then
      echo '{"text":"","class":"hidden"}'
      sleep 2 &
      wait $! || true
      continue
    fi

    if ! grep -q '"status": "Playing"' "$STATE_JSON" 2>/dev/null; then
      # Compact pill when paused: hide reactive waveform bars until playback resumes
      echo '{"text":"","class":"hidden"}'
      sleep 1.5 &
      wait $! || true
      continue
    fi

    if command -v cava >/dev/null 2>&1; then
      cava -p "$CAVA_BAR_CONF" 2>/dev/null | awk -F';' '
        BEGIN {
          g[0]="▁"; g[1]="▂"; g[2]="▃"; g[3]="▄"; g[4]="▅"; g[5]="▆"; g[6]="▇"; g[7]="█";
          for (i=1; i<=6; i++) s[i]=2.0;
          phase=0.0; prev="";
        }
        {
          if (NF < 6) next;
          maxv=0;
          for (i=1; i<=6; i++) {
            v = ($i + 0);
            if (v > maxv) maxv = v;
          }
          phase += 0.28;
          txt="";
          for (i=1; i<=6; i++) {
            v = ($i + 0);
            if (maxv <= 1) {
              target = 1.2 + 3.2 * (0.5 + 0.5 * sin(phase + i * 0.72));
            } else {
              target = 1.0 + v * 1.15;
              if (target > 7.0) target = 7.0;
            }
            s[i] = 0.38 * target + 0.62 * s[i];
            idx = int(s[i] + 0.5);
            if (idx < 0) idx = 0;
            if (idx > 7) idx = 7;
            txt = txt g[idx];
          }
          if (txt != prev) {
            printf "{\"text\":\"%s\",\"class\":\"playing\"}\n", txt;
            fflush();
            prev = txt;
          }
        }
      ' &
      PIPE_PID=$!

      while kill -0 "$PIPE_PID" 2>/dev/null; do
        if [[ "$WAKE" -eq 1 ]] || ! grep -q '"status": "Playing"' "$STATE_JSON" 2>/dev/null; then
          pkill -P "$PIPE_PID" -x cava >/dev/null 2>&1 || pkill -P $$ -x cava >/dev/null 2>&1 || true
          kill "$PIPE_PID" >/dev/null 2>&1 || true
          break
        fi
        sleep 0.5 &
        wait $! || true
      done
      wait "$PIPE_PID" 2>/dev/null || true
    else
      echo '{"text":"▂▄▆▅▃▂","class":"playing"}'
      sleep 1 &
      wait $! || true
    fi
  done
fi

# Single-shot emit for title and controls (driven by Waybar signal=9, 0 MB idle)
if [[ ! -f "$STATE_JSON" ]] || ! command -v jq >/dev/null 2>&1; then
  echo '{"text":"","class":"hidden"}'
  exit 0
fi

IFS=$'\t' read -r active status title artist _ < <(
  jq -r '((.active // false | tostring) + "\t" + (.status // "Paused") + "\t" + (.title // "") + "\t" + (.artist // "") + "\t_")' "$STATE_JSON" 2>/dev/null || printf 'false\tPaused\t\t\t_\n'
)

if [[ "$active" != "true" ]]; then
  echo '{"text":"","class":"hidden"}'
  exit 0
fi

cls="${status,,}"
case "$MODE" in
  --title)
    short="$title"
    [[ ${#short} -gt 20 ]] && short="${short:0:19}…"
    jq -cn --arg text "$short" --arg cls "$cls" --arg tip "$title — $artist" \
      '{text: $text, class: $cls, tooltip: $tip}' 2>/dev/null || true
    ;;
  --island-title)
    combined="$title"
    [[ -n "$artist" ]] && combined="$title — $artist"
    [[ ${#combined} -gt 16 ]] && combined="${combined:0:15}…"
    jq -cn --arg text "$combined" --arg cls "$cls" --arg tip "$title — $artist" \
      '{text: $text, class: $cls, tooltip: $tip}' 2>/dev/null || true
    ;;
  --island-prev)
    if [[ "$status" == "Playing" ]]; then
      echo "{\"text\":\"󰒮\",\"class\":\"$cls\",\"tooltip\":\"Previous\"}"
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
  --island-play)
    ico="󰐊"
    [[ "$status" == "Playing" ]] && ico="󰏤"
    echo "{\"text\":\"$ico\",\"class\":\"$cls\",\"tooltip\":\"Play / Pause\"}"
    ;;
  --island-next)
    if [[ "$status" == "Playing" ]]; then
      echo "{\"text\":\"󰒭\",\"class\":\"$cls\",\"tooltip\":\"Next\"}"
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
esac
