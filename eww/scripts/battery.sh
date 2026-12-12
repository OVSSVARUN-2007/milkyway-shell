#!/usr/bin/env bash
# battery.sh — Event-driven battery monitor (upower), power-profiles-daemon switcher, low-battery & charger transients.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
ALERT_STATE="$STATE_DIR/battery-alerts"
PREV_STATUS_FILE="$STATE_DIR/battery-prev-status"

get_battery_json() {
  python3 - <<'PY'
import json, shutil, subprocess
from pathlib import Path

out = {"present": False, "pct": 100, "state": "Unknown", "charging": False, "plugged": False, "time_left": "", "profile": "balanced", "health": "--", "cycles": "--", "power": "--", "limit": "--"}
bats = sorted(Path("/sys/class/power_supply").glob("BAT*"))
if not bats:
    print(json.dumps(out))
    raise SystemExit

# Check if any Mains or USB charger is online (covers BAT1="Not charging" at 99% or charge-limit)
ac_online = False
for psy in Path("/sys/class/power_supply").iterdir():
    if psy.name.startswith("BAT"):
        continue
    try:
        online_f = psy / "online"
        if online_f.exists() and online_f.read_text().strip() == "1":
            ac_online = True
            break
    except Exception:
        pass

out["present"] = True
out["plugged"] = ac_online
bat = bats[0]
try:
    out["pct"] = int((bat / "capacity").read_text().strip())
except Exception:
    pass
try:
    st = (bat / "status").read_text().strip()
    out["state"] = "Plugged In" if (ac_online and st == "Not charging") else st
    out["charging"] = ac_online or (st in ("Charging", "Full"))
except Exception:
    pass

try:
    ef = None
    ed = None
    for full_n, des_n in (("energy_full", "energy_full_design"), ("charge_full", "charge_full_design")):
        if (bat / full_n).exists() and (bat / des_n).exists():
            ef = int((bat / full_n).read_text().strip())
            ed = int((bat / des_n).read_text().strip())
            break
    if ef and ed and ed > 0:
        out["health"] = f"{min(100, max(1, round(100.0 * ef / ed)))}%"
    if (bat / "cycle_count").exists():
        cc = int((bat / "cycle_count").read_text().strip())
        if cc >= 0:
            out["cycles"] = str(cc)
    if (bat / "power_now").exists():
        pw = abs(int((bat / "power_now").read_text().strip())) / 1_000_000.0
        if pw > 0.05:
            out["power"] = f"{pw:.1f}W"
    elif (bat / "current_now").exists() and (bat / "voltage_now").exists():
        cur = abs(int((bat / "current_now").read_text().strip()))
        volt = abs(int((bat / "voltage_now").read_text().strip()))
        pw = (cur * volt) / 1e12
        if pw > 0.05:
            out["power"] = f"{pw:.1f}W"
    for cm in sorted(Path("/sys/bus/platform/drivers/ideapad_acpi").glob("VPC*/conservation_mode")):
        val = cm.read_text().strip()
        out["limit"] = "Conserv: On" if val == "1" else "Conserv: Off"
        break
    if out["limit"] == "--" and (bat / "charge_control_end_threshold").exists():
        out["limit"] = f"Limit: {(bat / 'charge_control_end_threshold').read_text().strip()}%"
except Exception:
    pass

if shutil.which("upower"):
    try:
        dev = subprocess.check_output(["upower", "-e"], text=True, stderr=subprocess.DEVNULL)
        bat_dev = next((l.strip() for l in dev.splitlines() if "BAT" in l), "")
        if bat_dev:
            info = subprocess.check_output(["upower", "-i", bat_dev], text=True, stderr=subprocess.DEVNULL)
            for line in info.splitlines():
                if "time to empty:" in line or "time to full:" in line:
                    out["time_left"] = line.split(":", 1)[1].strip()
                    break
    except Exception:
        pass

if shutil.which("powerprofilesctl"):
    try:
        out["profile"] = subprocess.check_output(["powerprofilesctl", "get"], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        pass

print(json.dumps(out))
PY
}

check_alerts() {
  local data pct state charging prev_state
  data="$(get_battery_json)"
  [[ "$(jq -r '.present' <<<"$data")" == "true" ]] || return 0
  pct="$(jq -r '.pct' <<<"$data")"
  state="$(jq -r '.state' <<<"$data")"
  charging="$(jq -r '.charging' <<<"$data")"

  prev_state=""
  [[ -f "$PREV_STATUS_FILE" ]] && prev_state="$(<"$PREV_STATUS_FILE")"
  echo "$state" > "$PREV_STATUS_FILE"

  # Charger plugged/unplugged transient
  if [[ -n "$prev_state" && "$prev_state" != "$state" ]]; then
    if [[ "$state" == "Charging" ]]; then
      "$SCRIPTS_DIR/transient.sh" charger "󰂄" "Charger Connected" "Charging (${pct}%)" "$pct" >/dev/null 2>&1 || true
      rm -f "$ALERT_STATE"
    elif [[ "$prev_state" == "Charging" && "$state" == "Discharging" ]]; then
      "$SCRIPTS_DIR/transient.sh" charger "󰁹" "Charger Disconnected" "On battery (${pct}%)" "$pct" >/dev/null 2>&1 || true
    fi
  fi

  # Low battery alerts once each per discharge cycle at 20% and 10%
  if [[ "$charging" != "true" ]]; then
    local alerted=""
    [[ -f "$ALERT_STATE" ]] && alerted="$(<"$ALERT_STATE")"
    if [[ "$pct" -le 10 && "$alerted" != *"10"* ]]; then
      echo "${alerted},10" > "$ALERT_STATE"
      notify-send -u critical -a Battery "Battery Critical (${pct}%)" "Plug in charger immediately." >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/transient.sh" low_battery "󰂃" "Battery Critical" "${pct}% remaining" "$pct" >/dev/null 2>&1 || true
    elif [[ "$pct" -le 20 && "$alerted" != *"20"* ]]; then
      echo "${alerted},20" > "$ALERT_STATE"
      notify-send -u normal -a Battery "Battery Low (${pct}%)" "Consider plugging in your charger." >/dev/null 2>&1 || true
      "$SCRIPTS_DIR/transient.sh" low_battery "󰁻" "Battery Low" "${pct}% remaining" "$pct" >/dev/null 2>&1 || true
    fi
  fi
}

emit_bar() {
  local data present pct charging state icon cls tip
  data="$(get_battery_json)"
  present="$(jq -r '.present' <<<"$data")"
  if [[ "$present" != "true" ]]; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  pct="$(jq -r '.pct' <<<"$data")"
  charging="$(jq -r '.charging' <<<"$data")"
  state="$(jq -r '.state' <<<"$data")"

  if [[ "$charging" == "true" ]]; then
    icon="󰂄"
    cls="charging"
  elif [[ "$pct" -le 10 ]]; then
    icon="󰂃"
    cls="critical"
  elif [[ "$pct" -le 20 ]]; then
    icon="󰁻"
    cls="warning"
  elif [[ "$pct" -ge 90 ]]; then
    icon="󰁹"
    cls="normal"
  elif [[ "$pct" -ge 65 ]]; then
    icon="󰂀"
    cls="normal"
  elif [[ "$pct" -ge 40 ]]; then
    icon="󰁾"
    cls="normal"
  else
    icon="󰁼"
    cls="normal"
  fi
  tip="$state: ${pct}% ($(jq -r '.time_left // ""' <<<"$data"))"
  jq -cn --arg text "$icon  ${pct}%" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  local data
  data="$(get_battery_json)"
  eww update \
    bat_pct="$(jq -r '.pct' <<<"$data")" \
    bat_state="$(jq -r '.state' <<<"$data")" \
    bat_charging="$(jq -r '.charging' <<<"$data")" \
    bat_time="$(jq -r '.time_left' <<<"$data")" \
    bat_profile="$(jq -r '.profile' <<<"$data")" \
    bat_health="$(jq -r '.health' <<<"$data")" \
    bat_cycles="$(jq -r '.cycles' <<<"$data")" \
    bat_power="$(jq -r '.power' <<<"$data")" \
    bat_limit="$(jq -r '.limit' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    emit_bar
    if command -v udevadm >/dev/null 2>&1; then
      udevadm monitor --udev --subsystem-match=power_supply 2>/dev/null | while IFS= read -r line; do
        if [[ "$line" == *"UDEV"* ]]; then
          check_alerts
          emit_bar
          push_eww
        fi
      done
    elif command -v upower >/dev/null 2>&1; then
      upower --monitor 2>/dev/null | while IFS= read -r line; do
        if [[ "$line" == *"device changed"* || "$line" == *"BAT"* || "$line" == *"AC"* ]]; then
          check_alerts
          emit_bar
          push_eww
        fi
      done
    else
      while true; do
        sleep 10
        check_alerts
        emit_bar
      done
    fi
    ;;
  --refresh)
    push_eww
    ;;
  --set-profile)
    PROF="${2:-balanced}"
    powerprofilesctl set "$PROF" >/dev/null 2>&1 || true
    push_eww
    ;;
  --cycle-profile)
    CUR="$(powerprofilesctl get 2>/dev/null || echo balanced)"
    case "$CUR" in
      power-saver) NEXT="balanced" ;;
      balanced) NEXT="performance" ;;
      *) NEXT="power-saver" ;;
    esac
    powerprofilesctl set "$NEXT" >/dev/null 2>&1 || true
    push_eww
    ;;
esac
