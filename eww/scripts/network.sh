#!/usr/bin/env bash
# network.sh — NetworkManager (nmcli) Wi-Fi/Ethernet status, scan, connect with password prompt, and nmcli monitor stream.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

get_net_json() {
  python3 - <<'PY'
import json, shutil, subprocess

out = {
    "wifi_enabled": False,
    "wifi_connected": False,
    "ssid": "",
    "signal": 0,
    "eth_connected": False,
    "eth_iface": "",
    "networks": [],
    "list_h": 38,
}
if not shutil.which("nmcli"):
    print(json.dumps(out))
    raise SystemExit

try:
    radio = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, stderr=subprocess.DEVNULL).strip()
    out["wifi_enabled"] = (radio == "enabled")
except Exception:
    pass

try:
    devs = subprocess.check_output(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"], text=True, stderr=subprocess.DEVNULL)
    for line in devs.splitlines():
        parts = line.split(":", 3)
        if len(parts) < 4:
            continue
        dev, typ, state, conn = parts
        if typ == "ethernet" and state == "connected":
            out["eth_connected"] = True
            out["eth_iface"] = conn or dev
        elif typ == "wifi" and state == "connected":
            out["wifi_connected"] = True
            out["ssid"] = conn
except Exception:
    pass

if out["wifi_enabled"]:
    try:
        saved_raw = subprocess.check_output(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"], text=True, stderr=subprocess.DEVNULL)
        saved = {line.split(":")[0] for line in saved_raw.splitlines() if ":802-11-wireless" in line}
    except Exception:
        saved = set()

    try:
        rows = subprocess.check_output(
            ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no"],
            text=True, stderr=subprocess.DEVNULL
        )
        seen = set()
        for line in rows.splitlines():
            parts = line.split(":")
            if len(parts) < 4:
                continue
            in_use, ssid, sig, sec = parts[0] == "*", parts[1], parts[2], parts[3]
            if not ssid or ssid in seen:
                continue
            seen.add(ssid)
            s_val = int(sig) if sig.isdigit() else 0
            if in_use:
                out["signal"] = s_val
            icon = "󰤨" if s_val >= 75 else "󰤥" if s_val >= 50 else "󰤢" if s_val >= 25 else "󰤟"
            out["networks"].append({
                "ssid": ssid,
                "signal": s_val,
                "icon": icon,
                "secured": bool(sec and sec != "--"),
                "active": in_use,
                "saved": (ssid in saved),
            })
        out["networks"].sort(key=lambda x: (not x["active"], -x["signal"]))
        out["networks"] = out["networks"][:10]
        out["list_h"] = max(36, min(180, len(out["networks"]) * 36)) if out["networks"] else 30
    except Exception:
        pass

print(json.dumps(out))
PY
}

emit_bar() {
  local data eth wifi_en wifi_conn ssid sig icon cls tip
  data="$(get_net_json)"
  eth="$(jq -r '.eth_connected' <<<"$data")"
  wifi_en="$(jq -r '.wifi_enabled' <<<"$data")"
  wifi_conn="$(jq -r '.wifi_connected' <<<"$data")"
  ssid="$(jq -r '.ssid' <<<"$data")"
  sig="$(jq -r '.signal' <<<"$data")"

  if [[ "$eth" == "true" ]]; then
    icon="󰈀"
    cls="connected"
    tip="Ethernet: $(jq -r '.eth_iface' <<<"$data")"
  elif [[ "$wifi_conn" == "true" ]]; then
    if [[ "$sig" -ge 75 ]]; then icon="󰤨"
    elif [[ "$sig" -ge 50 ]]; then icon="󰤥"
    elif [[ "$sig" -ge 25 ]]; then icon="󰤢"
    else icon="󰤟"
    fi
    cls="connected"
    tip="Wi-Fi: $ssid (${sig}%)"
  elif [[ "$wifi_en" == "true" ]]; then
    icon="󰤯"
    cls="disconnected"
    tip="Wi-Fi: Disconnected"
  else
    icon="󰤭"
    cls="disconnected"
    tip="Wi-Fi: Off"
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local data
  data="$(get_net_json)"
  eww update \
    wifi_enabled="$(jq -r '.wifi_enabled' <<<"$data")" \
    wifi_connected="$(jq -r '.wifi_connected' <<<"$data")" \
    wifi_ssid="$(jq -r '.ssid' <<<"$data")" \
    wifi_signal="$(jq -r '.signal' <<<"$data")" \
    eth_connected="$(jq -r '.eth_connected' <<<"$data")" \
    eth_iface="$(jq -r '.eth_iface' <<<"$data")" \
    wifi_list_h="$(jq -r '.list_h' <<<"$data")" \
    wifi_networks_json="$(jq -c '.networks' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    if ! command -v nmcli >/dev/null 2>&1; then
      echo '{"text":"󰤭","class":"disconnected","tooltip":"NetworkManager unavailable"}'
      sleep infinity
    fi
    emit_bar
    nmcli monitor 2>/dev/null | while IFS= read -r _; do
      emit_bar
      push_eww
    done
    ;;
  --refresh)
    nmcli device wifi rescan >/dev/null 2>&1 &
    push_eww
    ;;
  --toggle-wifi)
    if [[ "$(nmcli radio wifi 2>/dev/null || echo disabled)" == "enabled" ]]; then
      nmcli radio wifi off >/dev/null 2>&1 || true
    else
      nmcli radio wifi on >/dev/null 2>&1 || true
    fi
    sleep 0.4
    push_eww
    ;;
  --select)
    SSID="${2:-}"
    SECURED="${3:-false}"
    SAVED="${4:-false}"
    ACTIVE="${5:-false}"
    if [[ "$ACTIVE" == "true" ]]; then
      nmcli connection down id "$SSID" >/dev/null 2>&1 || true
      push_eww
    elif [[ "$SAVED" == "true" || "$SECURED" == "false" ]]; then
      eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
      nmcli device wifi connect "$SSID" >/dev/null 2>&1 || true
      push_eww
    else
      # Ask password inside the eww Wi-Fi popup
      eww update wifi_prompt_ssid="$SSID" wifi_password="" >/dev/null 2>&1 || true
    fi
    ;;
  --connect-password)
    SSID="${2:-}"
    PASS="${3:-}"
    if [[ -n "$SSID" && -n "$PASS" ]]; then
      nmcli device wifi connect "$SSID" password "$PASS" >/dev/null 2>&1 || notify-send -u normal "Wi-Fi" "Failed to connect to $SSID"
      eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
      push_eww
    fi
    ;;
  --cancel-prompt)
    eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
    ;;
  --settings)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      if command -v nm-connection-editor >/dev/null 2>&1; then
        nm-connection-editor >/dev/null 2>&1
      elif command -v kitty >/dev/null 2>&1; then
        kitty -e nmtui >/dev/null 2>&1
      fi
    ' >/dev/null 2>&1
    ;;
esac
