#!/usr/bin/env bash
# bluetooth.sh — bluetoothctl power toggle, paired devices with battery %, connect/disconnect, and scan.

set -euo pipefail

get_bt_json() {
  python3 - <<'PY'
import json, re, shutil, subprocess

out = {"powered": False, "has_adapter": False, "connected_count": 0, "devices": []}
if not shutil.which("bluetoothctl"):
    print(json.dumps(out))
    raise SystemExit

try:
    show = subprocess.check_output(["bluetoothctl", "show"], text=True, stderr=subprocess.DEVNULL, timeout=3)
    if "Controller" in show:
        out["has_adapter"] = True
    out["powered"] = "Powered: yes" in show
except Exception:
    print(json.dumps(out))
    raise SystemExit

if out["powered"]:
    try:
        devs = subprocess.check_output(["bluetoothctl", "devices", "Paired"], text=True, stderr=subprocess.DEVNULL, timeout=3)
        if not devs.strip():
            devs = subprocess.check_output(["bluetoothctl", "devices"], text=True, stderr=subprocess.DEVNULL, timeout=3)
        for line in devs.splitlines():
            m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s+(.+)$", line.strip())
            if not m:
                continue
            mac, name = m.group(1), m.group(2)
            info = subprocess.check_output(["bluetoothctl", "info", mac], text=True, stderr=subprocess.DEVNULL, timeout=2)
            conn = "Connected: yes" in info
            bat = ""
            bm = re.search(r"Battery Percentage:.*\((\d+)\)", info)
            if bm:
                bat = f"{bm.group(1)}%"
            if conn:
                out["connected_count"] += 1
            out["devices"].append({
                "mac": mac,
                "name": name,
                "connected": conn,
                "battery": bat,
            })
        out["devices"].sort(key=lambda d: (not d["connected"], d["name"].lower()))
    except Exception:
        pass

print(json.dumps(out))
PY
}

emit_bar() {
  local data has_ad powered cnt icon cls tip
  data="$(get_bt_json)"
  has_ad="$(jq -r '.has_adapter' <<<"$data")"
  if [[ "$has_ad" != "true" ]]; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  powered="$(jq -r '.powered' <<<"$data")"
  cnt="$(jq -r '.connected_count' <<<"$data")"
  if [[ "$powered" != "true" ]]; then
    icon="󰂲"
    cls="off"
    tip="Bluetooth: Off"
  elif [[ "$cnt" -gt 0 ]]; then
    icon="󰂱"
    cls="connected"
    tip="$(jq -r '[.devices[] | select(.connected) | .name + (if .battery != "" then " (" + .battery + ")" else "" end)] | join(", ")' <<<"$data")"
  else
    icon="󰂯"
    cls="on"
    tip="Bluetooth: On (no device connected)"
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local data
  data="$(get_bt_json)"
  eww update \
    bt_powered="$(jq -r '.powered' <<<"$data")" \
    bt_devices_json="$(jq -c '.devices' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    emit_bar
    while true; do
      sleep 4
      emit_bar
    done
    ;;
  --refresh)
    push_eww
    ;;
  --toggle)
    if bluetoothctl show 2>/dev/null | grep -q "Powered: yes"; then
      bluetoothctl power off >/dev/null 2>&1 || true
    else
      bluetoothctl power on >/dev/null 2>&1 || true
    fi
    sleep 0.3
    push_eww
    ;;
  --toggle-device)
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      if bluetoothctl info "$MAC" 2>/dev/null | grep -q "Connected: yes"; then
        bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true
      else
        bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
      fi
      sleep 0.4
      push_eww
    fi
    ;;
  --scan)
    eww update bt_scanning=true >/dev/null 2>&1 || true
    (
      bluetoothctl --timeout 8 scan on >/dev/null 2>&1 || true
      eww update bt_scanning=false >/dev/null 2>&1 || true
      push_eww
    ) &
    ;;
esac
