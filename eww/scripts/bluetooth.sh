#!/usr/bin/env bash
# bluetooth.sh — bluetoothctl power toggle, paired & discovered devices, codec/battery/profile info & live scan.

set -euo pipefail

get_bt_json() {
  python3 - <<'PY'
import json, re, shutil, subprocess

def read_bluez_audio_meta():
    meta = {}
    try:
        cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        codec_by_mac = {}
        for sk in sinks:
            sname = sk.get("name", "")
            m = re.search(r"([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})", sname)
            if m:
                mac = m.group(1).replace("_", ":").upper()
                c = sk.get("properties", {}).get("api.bluez5.codec") or ""
                if c:
                    codec_by_mac[mac] = c.upper().replace("_", "-")
        for card in cards:
            cname = card.get("name", "")
            m = re.search(r"bluez_card\.([0-9A-Fa-f_]{17})", cname)
            if not m:
                continue
            mac = m.group(1).replace("_", ":").upper()
            ap = card.get("active_profile", "")
            profs = card.get("profiles", {})
            has_hfp = any("headset" in k for k in profs)
            has_a2dp = any("a2dp" in k for k in profs)
            mode = "Mic" if "headset" in ap else ("HiFi" if "a2dp" in ap else "")
            a2dp_profs = [k for k in profs if "a2dp" in k]
            hfp_profs = [k for k in profs if "headset" in k]
            meta[mac] = {
                "codec": codec_by_mac.get(mac, ""),
                "mode": mode,
                "can_switch": bool(hfp_profs and a2dp_profs),
                "card": cname,
                "a2dp": next(iter(a2dp_profs), ""),
                "hfp": next(iter(hfp_profs), ""),
                "profiles": a2dp_profs + hfp_profs,
            }
    except Exception:
        pass
    return meta

out = {"powered": False, "has_adapter": False, "connected_count": 0, "devices": [], "list_h": 38}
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
    audio_meta = read_bluez_audio_meta()
    try:
        devs = subprocess.check_output(["bluetoothctl", "devices"], text=True, stderr=subprocess.DEVNULL, timeout=3)
        for line in devs.splitlines():
            m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s+(.+)$", line.strip())
            if not m:
                continue
            mac, name = m.group(1), m.group(2)
            info = subprocess.check_output(["bluetoothctl", "info", mac], text=True, stderr=subprocess.DEVNULL, timeout=2)
            conn = "Connected: yes" in info
            paired = "Paired: yes" in info
            if not paired and re.fullmatch(r"[0-9A-Fa-f:-]{17}", name.strip()):
                continue
            bat = ""
            bm = re.search(r"Battery Percentage:.*\((\d+)\)", info)
            if bm:
                bat = f"{bm.group(1)}%"
            if conn:
                out["connected_count"] += 1
            am = audio_meta.get(mac.upper(), {}) if conn else {}
            out["devices"].append({
                "mac": mac,
                "name": name,
                "connected": conn,
                "paired": paired,
                "battery": bat,
                "codec": am.get("codec", ""),
                "mode": am.get("mode", ""),
                "can_switch": bool(am.get("can_switch", False)),
                "profiles": am.get("profiles", []),
            })
        out["devices"].sort(key=lambda d: (not d["connected"], not d["paired"], d["name"].lower()))
        out["devices"] = out["devices"][:12]
        out["list_h"] = max(38, min(200, len(out["devices"]) * 44)) if out["devices"] else 30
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
    tip="$(jq -r '[.devices[] | select(.connected) | .name + (if .battery != "" then " (" + .battery + ")" else "" end) + (if .codec != "" then " [" + .codec + "]" else "" end)] | join(", ")' <<<"$data")"
  else
    icon="󰂯"
    cls="on"
    tip="Bluetooth: On (no device connected)"
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  local data
  data="$(get_bt_json)"
  eww update \
    bt_powered="$(jq -r '.powered' <<<"$data")" \
    bt_list_h="$(jq -r '.list_h' <<<"$data")" \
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
      setsid -f bash -c '
        MAC="$1"
        INFO="$(bluetoothctl info "$MAC" 2>/dev/null || true)"
        if grep -q "Connected: yes" <<<"$INFO"; then
          bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true
        elif grep -q "Paired: yes" <<<"$INFO"; then
          bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
        else
          bluetoothctl pair "$MAC" >/dev/null 2>&1 || true
          bluetoothctl trust "$MAC" >/dev/null 2>&1 || true
          bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
        fi
        "'"$0"'" --refresh
      ' _ "$MAC" >/dev/null 2>&1
    fi
    ;;
  --toggle-profile)
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
      python3 - "$MAC" "$SCRIPTS_DIR" <<'PY'
import json, subprocess, sys, time
mac = sys.argv[1].replace(":", "_").upper()
scripts_dir = sys.argv[2]
cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
for card in cards:
    cname = card.get("name", "")
    if mac in cname.upper():
        ap = str(card.get("active_profile", ""))
        profs = list(card.get("profiles", {}).keys())
        if "a2dp" in ap:
            # Prefer wideband mSBC speech over narrowband CVSD for video calls
            target = next((k for k in profs if "headset" in k and "msbc" in k), "") or next((k for k in profs if "headset" in k), "")
            to_hfp = True
        else:
            target = next((k for k in profs if "a2dp" in k), "")
            to_hfp = False
        if target:
            subprocess.run(["pactl", "set-card-profile", cname, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(8):
                time.sleep(0.2)
                sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
                bt_sink = next((s.get("name", "") for s in sinks if mac in str(s.get("name", "")).upper()), "")
                if bt_sink:
                    subprocess.run([f"{scripts_dir}/audio.sh", "--set-sink", bt_sink], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    break
            if to_hfp:
                sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
                bt_src = next((s.get("name", "") for s in sources if mac in str(s.get("name", "")).upper() and ".monitor" not in str(s.get("name", ""))), "")
                if bt_src:
                    subprocess.run([f"{scripts_dir}/audio.sh", "--set-source", bt_src], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        break
PY
      push_eww
      "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    fi
    ;;
  --set-profile)
    MAC="${2:-}"
    PROF="${3:-}"
    if [[ -n "$MAC" && -n "$PROF" ]]; then
      python3 - "$MAC" "$PROF" <<'PY'
import json, subprocess, sys
mac = sys.argv[1].replace(":", "_").upper()
target = sys.argv[2]
cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
for card in cards:
    cname = card.get("name", "")
    if mac in cname.upper() and target in (card.get("profiles") or {}):
        subprocess.run(["pactl", "set-card-profile", cname, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        break
PY
      push_eww
    fi
    ;;
  --scan)
    eww update bt_scanning=true >/dev/null 2>&1 || true
    setsid -f bash -c '
      bluetoothctl power on >/dev/null 2>&1 || true
      bluetoothctl --timeout 8 scan on >/dev/null 2>&1 &
      SCAN_PID=$!
      sleep 8
      kill "$SCAN_PID" >/dev/null 2>&1 || true
      eww update bt_scanning=false >/dev/null 2>&1 || true
      "'"$0"'" --refresh
    ' >/dev/null 2>&1
    ;;
esac
