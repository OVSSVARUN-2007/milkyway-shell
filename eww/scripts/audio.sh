#!/usr/bin/env bash
# audio.sh — PipeWire/PulseAudio control via pactl/wpctl, output sink switcher, and pactl-subscribe bar stream.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

get_audio_json() {
  python3 - <<'PY'
import json, subprocess

def icon_for_sink(s):
    desc = (s.get("description") or "").lower()
    port = (s.get("active_port") or "").lower()
    name = (s.get("name") or "").lower()
    if "bluez" in name or "bluetooth" in desc:
        return "󰂰"
    if "headphone" in port or "headset" in desc or "headphone" in desc:
        return "󰋋"
    if "hdmi" in desc or "displayport" in desc:
        return "󰡁"
    return "󰓃"

out = {"vol": 0, "muted": False, "mic_vol": 0, "mic_muted": False, "sinks": [], "sink_name": ""}
try:
    def_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL).strip()
    def_src = subprocess.check_output(["pactl", "get-default-source"], text=True, stderr=subprocess.DEVNULL).strip()
    sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
    for s in sinks:
        vols = s.get("volume", {})
        pct = 0
        for ch in vols.values():
            vp = str(ch.get("value_percent", "0%")).rstrip("%")
            if vp.isdigit():
                pct = int(vp)
                break
        is_def = (s.get("name") == def_sink)
        out["sinks"].append({
            "name": s.get("name", ""),
            "desc": s.get("description", s.get("name", "Audio Output")),
            "icon": icon_for_sink(s),
            "active": is_def,
        })
        if is_def:
            out["vol"] = pct
            out["muted"] = bool(s.get("mute", False))
            out["sink_name"] = s.get("description", "")
    for src in sources:
        if src.get("name") == def_src:
            vols = src.get("volume", {})
            for ch in vols.values():
                vp = str(ch.get("value_percent", "0%")).rstrip("%")
                if vp.isdigit():
                    out["mic_vol"] = int(vp)
                    break
            out["mic_muted"] = bool(src.get("mute", False))
            break
except Exception:
    pass
print(json.dumps(out))
PY
}

emit_bar() {
  local data vol muted sink icon cls
  data="$(get_audio_json)"
  vol="$(jq -r '.vol' <<<"$data")"
  muted="$(jq -r '.muted' <<<"$data")"
  sink="$(jq -r '.sink_name' <<<"$data")"
  if [[ "$muted" == "true" ]]; then
    icon="󰝟"
    cls="muted"
  elif [[ "$vol" -ge 65 ]]; then
    icon="󰕾"
    cls="high"
  elif [[ "$vol" -ge 25 ]]; then
    icon="󰖀"
    cls="medium"
  else
    icon="󰕿"
    cls="low"
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "${sink:-Volume}: ${vol}%" \
    '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local data
  data="$(get_audio_json)"
  eww update \
    audio_vol="$(jq -r '.vol' <<<"$data")" \
    audio_muted="$(jq -r '.muted' <<<"$data")" \
    audio_mic_vol="$(jq -r '.mic_vol' <<<"$data")" \
    audio_mic_muted="$(jq -r '.mic_muted' <<<"$data")" \
    audio_sinks_json="$(jq -c '.sinks' <<<"$data")" >/dev/null 2>&1 || true
}

notify_transient() {
  local data vol muted icon
  data="$(get_audio_json)"
  vol="$(jq -r '.vol' <<<"$data")"
  muted="$(jq -r '.muted' <<<"$data")"
  if [[ "$muted" == "true" ]]; then
    icon="󰝟"
  elif [[ "$vol" -ge 65 ]]; then
    icon="󰕾"
  else
    icon="󰖀"
  fi
  "$SCRIPTS_DIR/transient.sh" volume "$icon" "Volume" "${vol}%" "$vol" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    if ! command -v pactl >/dev/null 2>&1; then
      echo '{"text":"󰝟","class":"muted","tooltip":"Audio unavailable"}'
      sleep infinity
    fi
    emit_bar
    pactl subscribe 2>/dev/null | while IFS= read -r ev; do
      if [[ "$ev" == *"sink"* || "$ev" == *"source"* || "$ev" == *"server"* ]]; then
        emit_bar
        push_eww
      fi
    done
    ;;
  --refresh)
    push_eww
    ;;
  --set)
    VAL="${2:-50}"
    pactl set-sink-volume @DEFAULT_SINK@ "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    notify_transient
    ;;
  --step)
    STEP="${2:-+5}"
    if [[ "$STEP" == +* ]]; then
      wpctl set-volume -l 1.2 @DEFAULT_AUDIO_SINK@ "${STEP#+}%+" >/dev/null 2>&1 || pactl set-sink-volume @DEFAULT_SINK@ "${STEP}%" >/dev/null 2>&1 || true
    else
      wpctl set-volume @DEFAULT_AUDIO_SINK@ "${STEP#-}%-" >/dev/null 2>&1 || pactl set-sink-volume @DEFAULT_SINK@ "${STEP}%" >/dev/null 2>&1 || true
    fi
    push_eww
    notify_transient
    ;;
  --scroll)
    DIR="${2:-up}"
    if [[ "$DIR" == "up" ]]; then
      "$0" --step +5
    else
      "$0" --step -5
    fi
    ;;
  --toggle-mute)
    pactl set-sink-mute @DEFAULT_SINK@ toggle >/dev/null 2>&1 || true
    push_eww
    notify_transient
    ;;
  --mic-set)
    VAL="${2:-50}"
    pactl set-source-volume @DEFAULT_SOURCE@ "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    ;;
  --mic-mute)
    pactl set-source-mute @DEFAULT_SOURCE@ toggle >/dev/null 2>&1 || true
    push_eww
    ;;
  --set-sink)
    SINK="${2:-}"
    if [[ -n "$SINK" ]]; then
      pactl set-default-sink "$SINK" >/dev/null 2>&1 || true
      while read -r inp _; do
        pactl move-sink-input "$inp" "$SINK" >/dev/null 2>&1 || true
      done < <(pactl list short sink-inputs 2>/dev/null || true)
      push_eww
    fi
    ;;
esac
