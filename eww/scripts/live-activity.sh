#!/usr/bin/env bash
# live-activity.sh — Zero-Python iOS Live Activity pill (Recording, Timer/Pomodoro/Stopwatch, Privacy, Charging).

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
CLOCK_FILE="$STATE_DIR/clock-state.json"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"

emit() {
  # 1. Screen Recording
  if [[ -f "$REC_PID_FILE" ]]; then
    local rpid
    rpid="$(<"$REC_PID_FILE")"
    if [[ -n "$rpid" ]] && kill -0 "$rpid" 2>/dev/null; then
      echo '{"text":"󰑊  REC","class":"recording","tooltip":"Live Activity: Recording (click to stop)"}'
      return
    fi
  fi
  if pgrep -x wf-recorder >/dev/null 2>&1 || pgrep -x wl-screenrec >/dev/null 2>&1; then
    echo '{"text":"󰑊  REC","class":"recording","tooltip":"Live Activity: Recording (click to stop)"}'
    return
  fi

  # 2. Active Timer / Pomodoro / Stopwatch (only invokes jq when something is running)
  if [[ -f "$CLOCK_FILE" ]] && grep -q '"running": *true' "$CLOCK_FILE" 2>/dev/null && command -v jq >/dev/null 2>&1; then
    local out
    out="$(jq -cn --slurpfile st "$CLOCK_FILE" '
      ($st[0]) as $s |
      if ($s.timer.running // false) then
        (($s.timer.remaining // 0 | floor) | if . < 0 then 0 else . end) as $sec |
        {text: ("󰔛  " + (($sec/60|floor|tostring|if length<2 then "0"+. else . end)) + ":" + (($sec%60|tostring|if length<2 then "0"+. else . end))), class: "timer", tooltip: "Live Activity: Timer running"}
      elif ($s.pomodoro.running // false) then
        (($s.pomodoro.remaining // 0 | floor) | if . < 0 then 0 else . end) as $sec |
        (if ($s.pomodoro.phase == "focus") then "Focus" else "Break" end) as $ph |
        {text: ("󱎫  " + $ph + " " + (($sec/60|floor|tostring|if length<2 then "0"+. else . end)) + ":" + (($sec%60|tostring|if length<2 then "0"+. else . end))), class: "pomodoro", tooltip: ("Live Activity: Pomodoro " + $ph)}
      elif ($s.stopwatch.running // false) then
        (($s.stopwatch.elapsed // 0 | floor) | if . < 0 then 0 else . end) as $sec |
        {text: ("󰄉  " + (($sec/60|floor|tostring|if length<2 then "0"+. else . end)) + ":" + (($sec%60|tostring|if length<2 then "0"+. else . end))), class: "stopwatch", tooltip: "Live Activity: Stopwatch running"}
      else empty end
    ' 2>/dev/null || true)"
    if [[ -n "$out" ]]; then
      echo "$out"
      return
    fi
  fi

  # 3. Privacy indicators (Microphone active excluding cava/monitors)
  if command -v pactl >/dev/null 2>&1; then
    local mic_cnt
    mic_cnt="$(pactl list short source-outputs 2>/dev/null | grep -Ecv 'cava|peak' || true)"
    if [[ "${mic_cnt:-0}" -gt 0 ]]; then
      echo '{"text":"󰍬  Mic","class":"privacy-mic","tooltip":"Microphone in active use"}'
      return
    fi
  fi

  # 4. Fast Charging indicator (only while AC online & < 99%)
  local ac_online=0 psy
  for psy in /sys/class/power_supply/*; do
    [[ "${psy##*/}" == BAT* ]] && continue
    if [[ -f "$psy/online" && "$(<"$psy/online")" == "1" ]]; then
      ac_online=1
      break
    fi
  done

  for bat in /sys/class/power_supply/BAT*; do
    [[ -d "$bat" ]] || break
    local status="Discharging" pct=100
    [[ -f "$bat/status" ]] && status="$(<"$bat/status")"
    [[ -f "$bat/capacity" ]] && pct="$(<"$bat/capacity")"
    if [[ ("$status" == "Charging" || "$ac_online" == "1") && "$pct" -lt 99 ]]; then
      printf '{"text":"󰂄  Charging %s%%","class":"charging","tooltip":"Live Activity: Charging (%s%%)"}\n' "$pct" "$pct"
      return
    fi
    break
  done

  echo '{"text":"","class":"hidden"}'
}

case "${1:-}" in
  --click)
    if pgrep -x wf-recorder >/dev/null 2>&1 || pgrep -x wl-screenrec >/dev/null 2>&1 || [[ -f "$REC_PID_FILE" ]]; then
      exec "$(dirname "$0")/quicksettings.sh" --toggle-record
    fi
    if [[ -f "$CLOCK_FILE" ]] && grep -q '"running": *true' "$CLOCK_FILE" 2>/dev/null; then
      exec "$(dirname "$0")/popup-toggle.sh" clock
    fi
    for psy in /sys/class/power_supply/*; do
      [[ "${psy##*/}" == BAT* ]] && continue
      if [[ -f "$psy/online" && "$(<"$psy/online")" == "1" ]]; then
        exec "$(dirname "$0")/popup-toggle.sh" battery
      fi
    done
    for bat in /sys/class/power_supply/BAT*; do
      if [[ -f "$bat/status" && "$(<"$bat/status")" == "Charging" ]]; then
        exec "$(dirname "$0")/popup-toggle.sh" battery
      fi
      break
    done
    exec "$(dirname "$0")/popup-toggle.sh" clock
    ;;
  *)
    emit
    ;;
esac
