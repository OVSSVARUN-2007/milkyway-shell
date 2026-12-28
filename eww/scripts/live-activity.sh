#!/usr/bin/env bash
# live-activity.sh — iOS Live Activity pill (Recording, Meeting/Screen-Share/Cam/Mic Privacy, Timer/Pomodoro/Stopwatch, Charging).

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
CLOCK_FILE="$STATE_DIR/clock-state.json"
REC_PID_FILE="/tmp/waybar-shell-rec.pid"

emit() {
  # 1. Screen Recording (fast PID/proc check first)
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

  # 2. Fast-path Privacy check: zero Python spawn when idle; only invoke privacy.sh if meeting flag, recorder/OBS, or /dev/video* is actively opened
  local priv_out=""
  if [[ -f "$STATE_DIR/meeting-privacy" ]] && grep -qxE '1|true|on|manual' "$STATE_DIR/meeting-privacy" 2>/dev/null; then
    priv_out="$("$SCRIPTS_DIR/privacy.sh" --bar-pill 2>/dev/null || true)"
  elif pgrep -x obs >/dev/null 2>&1; then
    priv_out="$("$SCRIPTS_DIR/privacy.sh" --bar-pill 2>/dev/null || true)"
  elif command -v fuser >/dev/null 2>&1 && fuser -s /dev/video* >/dev/null 2>&1; then
    priv_out="$("$SCRIPTS_DIR/privacy.sh" --bar-pill 2>/dev/null || true)"
  fi
  if [[ -n "$priv_out" && "$priv_out" != *'"hidden"'* ]]; then
    echo "$priv_out"
    return
  fi

  # 3. Active Timer / Pomodoro / Stopwatch (only invokes jq when something is running)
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
      exec "$SCRIPTS_DIR/quicksettings.sh" --toggle-record
    fi
    if [[ -n "$("$SCRIPTS_DIR/privacy.sh" --bar-pill 2>/dev/null || true)" ]]; then
      exec "$SCRIPTS_DIR/privacy.sh" --toggle-meeting
    fi
    if [[ -f "$CLOCK_FILE" ]] && grep -q '"running": *true' "$CLOCK_FILE" 2>/dev/null; then
      exec "$SCRIPTS_DIR/popup-toggle.sh" clock
    fi
    for psy in /sys/class/power_supply/*; do
      [[ "${psy##*/}" == BAT* ]] && continue
      if [[ -f "$psy/online" && "$(<"$psy/online")" == "1" ]]; then
        exec "$SCRIPTS_DIR/popup-toggle.sh" battery
      fi
    done
    for bat in /sys/class/power_supply/BAT*; do
      if [[ -f "$bat/status" && "$(<"$bat/status")" == "Charging" ]]; then
        exec "$SCRIPTS_DIR/popup-toggle.sh" battery
      fi
      break
    done
    exec "$SCRIPTS_DIR/popup-toggle.sh" clock
    ;;
  *)
    emit
    ;;
esac
