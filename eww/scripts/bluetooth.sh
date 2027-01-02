#!/usr/bin/env bash
# bluetooth.sh — Fast D-Bus BlueZ manager: rfkill unblock, live scan, pairing/trust/forget, RSSI, battery & PipeWire codec/profile control.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BT_DBUS="$SCRIPTS_DIR/bt-dbus.py"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
BT_STATE_JSON="$STATE_DIR/bt-state.json"
BT_BUSY_FILE="$STATE_DIR/bt-busy.json"
BT_MSG_FILE="$STATE_DIR/bt-msg.json"
BT_SHOW_UNNAMED_FLAG="$STATE_DIR/bt-show-unnamed"

try_dbus() {
  [[ -f "$BT_DBUS" ]] && command -v python3 >/dev/null 2>&1 || return 2
  local rc=0
  python3 -B "$BT_DBUS" "$@" || rc=$?
  return "$rc"
}

set_busy() {
  local mac="${1:-}" act="${2:-}"
  python3 - "$BT_BUSY_FILE" "$mac" "$act" <<'PY'
import json, sys, time
from pathlib import Path
p = Path(sys.argv[1])
mac, act = sys.argv[2].strip(), sys.argv[3].strip()
if not mac:
    p.write_text("{}", encoding="utf-8")
else:
    p.write_text(json.dumps({"mac": mac.upper(), "action": act, "ts": time.time()}), encoding="utf-8")
PY
}

set_msg() {
  local msg="${1:-}" err="${2:-}"
  python3 - "$BT_MSG_FILE" "$msg" "$err" <<'PY'
import json, sys, time
from pathlib import Path
p = Path(sys.argv[1])
p.write_text(json.dumps({"msg": sys.argv[2], "err": sys.argv[3], "ts": time.time()}, ensure_ascii=False), encoding="utf-8")
PY
}

ensure_rfkill_unblocked() {
  if command -v rfkill >/dev/null 2>&1; then
    if rfkill list bluetooth 2>/dev/null | grep -qi "Hard blocked: yes"; then
      set_msg "" "Hardware Bluetooth kill switch is enabled"
      command -v notify-send >/dev/null 2>&1 && notify-send -u critical -a "Bluetooth" "Bluetooth Blocked" "Hardware Bluetooth kill switch is enabled." >/dev/null 2>&1 || true
      return 1
    fi
    if rfkill list bluetooth 2>/dev/null | grep -qi "Soft blocked: yes"; then
      rfkill unblock bluetooth >/dev/null 2>&1 || true
      sleep 0.25
    fi
  fi
  return 0
}

get_bt_json() {
  python3 - "$BT_STATE_JSON" "$BT_BUSY_FILE" "$BT_MSG_FILE" <<'PY'
import json, re, shutil, subprocess, sys, time
from pathlib import Path

state_p, busy_p, msg_p = [Path(x) for x in sys.argv[1:4]]

ICON_MAP = {
    "audio-headphones": ("󰋋", "Headphones"),
    "audio-headset": ("󰋎", "Headset"),
    "audio-card": ("󰓃", "Audio"),
    "audio-speakers": ("󰓃", "Speaker"),
    "input-keyboard": ("󰌌", "Keyboard"),
    "input-mouse": ("󰍽", "Mouse"),
    "input-gaming": ("󰊖", "Gamepad"),
    "input-tablet": ("󰓶", "Tablet"),
    "phone": ("󰄜", "Phone"),
    "computer": ("󰍹", "Computer"),
    "video-display": ("󰍹", "Display"),
    "multimedia-player": ("󰓃", "Media"),
}

def map_icon(icon_name: str, dev_class: int = 0):
    ic = str(icon_name or "").strip().lower()
    if ic in ICON_MAP:
        return ICON_MAP[ic]
    major = (dev_class >> 8) & 0x1F if dev_class else 0
    if major == 4:
        return ("󰋋", "Audio")
    if major == 5:
        return ("󰌌", "Input")
    if major == 2:
        return ("󰄜", "Phone")
    if major == 1:
        return ("󰍹", "Computer")
    return ("󰂯", "Device")

def rssi_info(rssi):
    if rssi is None:
        return (None, "", 0)
    try:
        r = int(rssi)
    except Exception:
        return (None, "", 0)
    pct = max(0, min(100, (r + 100) * 2))
    if r >= -58:
        lbl = "Strong"
    elif r >= -74:
        lbl = "Good"
    elif r >= -86:
        lbl = "Fair"
    else:
        lbl = "Weak"
    return (r, lbl, pct)

def read_bluez_audio_meta():
    meta = {}
    if not shutil.which("pactl"):
        return meta
    try:
        cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        codec_by_mac = {}
        for sk in sinks:
            sname = str(sk.get("name", ""))
            m = re.search(r"([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})", sname)
            if m:
                mac = m.group(1).replace("_", ":").upper()
                c = sk.get("properties", {}).get("api.bluez5.codec") or ""
                if c:
                    codec_by_mac[mac] = c.upper().replace("_", "-")
        for card in cards:
            cname = str(card.get("name", ""))
            m = re.search(r"bluez_card\.([0-9A-Fa-f_]{17})", cname)
            if not m:
                continue
            mac = m.group(1).replace("_", ":").upper()
            ap = str(card.get("active_profile", ""))
            profs = card.get("profiles", {}) or {}
            a2dp_profs = [k for k in profs if "a2dp" in k]
            hfp_profs = [k for k in profs if "headset" in k]
            mode = "Mic" if "headset" in ap else ("HiFi" if "a2dp" in ap else "")
            meta[mac] = {
                "codec": codec_by_mac.get(mac, ""),
                "mode": mode,
                "active_profile": ap,
                "can_switch": bool(hfp_profs and a2dp_profs),
                "card": cname,
                "a2dp": next(iter(a2dp_profs), ""),
                "hfp": next(iter(hfp_profs), ""),
                "profiles": a2dp_profs + hfp_profs,
            }
    except Exception:
        pass
    return meta

busy_mac = ""
busy_action = ""
try:
    b = json.loads(busy_p.read_text(encoding="utf-8"))
    if time.time() - float(b.get("ts", 0)) < 15:
        busy_mac = str(b.get("mac", "")).upper()
        busy_action = str(b.get("action", ""))
except Exception:
    pass

status_msg = ""
error_msg = ""
try:
    m_obj = json.loads(msg_p.read_text(encoding="utf-8"))
    if time.time() - float(m_obj.get("ts", 0)) < 9:
        status_msg = str(m_obj.get("msg", ""))
        error_msg = str(m_obj.get("err", ""))
except Exception:
    pass

out = {
    "has_adapter": False,
    "powered": False,
    "discoverable": False,
    "pairable": False,
    "scanning": False,
    "adapter_name": "Bluetooth",
    "adapter_address": "",
    "connected_count": 0,
    "paired_count": 0,
    "nearby_count": 0,
    "busy_mac": busy_mac,
    "busy_action": busy_action,
    "status_msg": status_msg,
    "error_msg": error_msg,
    "devices": [],
    "list_h": 38,
    "ts": int(time.time()),
}

raw_devices = []
used_dbus = False

try:
    import dbus
    bus = dbus.SystemBus()
    mgr = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    objs = mgr.GetManagedObjects()
    adapter_found = False
    for path, ifaces in objs.items():
        if "org.bluez.Adapter1" in ifaces and not adapter_found:
            ad = ifaces["org.bluez.Adapter1"]
            adapter_found = True
            out["has_adapter"] = True
            out["powered"] = bool(ad.get("Powered", False))
            out["discoverable"] = bool(ad.get("Discoverable", False))
            out["pairable"] = bool(ad.get("Pairable", False))
            out["scanning"] = bool(ad.get("Discovering", False))
            out["adapter_name"] = str(ad.get("Alias") or ad.get("Name") or "Bluetooth")
            out["adapter_address"] = str(ad.get("Address") or "")
        if "org.bluez.Device1" in ifaces:
            dv = ifaces["org.bluez.Device1"]
            bat_iface = ifaces.get("org.bluez.Battery1") or {}
            bat_pct = int(bat_iface["Percentage"]) if "Percentage" in bat_iface else -1
            raw_devices.append({
                "mac": str(dv.get("Address", "")).upper(),
                "name": str(dv.get("Alias") or dv.get("Name") or dv.get("Address", "")),
                "raw_name": str(dv.get("Name") or ""),
                "icon_key": str(dv.get("Icon") or ""),
                "dev_class": int(dv.get("Class", 0) or 0),
                "connected": bool(dv.get("Connected", False)),
                "paired": bool(dv.get("Paired", False)),
                "trusted": bool(dv.get("Trusted", False)),
                "blocked": bool(dv.get("Blocked", False)),
                "rssi": int(dv["RSSI"]) if "RSSI" in dv else None,
                "battery_num": bat_pct,
            })
    used_dbus = True
except Exception:
    pass

if not used_dbus and shutil.which("bluetoothctl"):
    try:
        show = subprocess.check_output(["bluetoothctl", "show"], text=True, stderr=subprocess.DEVNULL, timeout=3)
        if "Controller" in show:
            out["has_adapter"] = True
        out["powered"] = "Powered: yes" in show
        out["discoverable"] = "Discoverable: yes" in show
        out["pairable"] = "Pairable: yes" in show
        out["scanning"] = "Discovering: yes" in show
        am_name = re.search(r"^\s*Alias:\s*(.+)$", show, flags=re.M)
        if am_name:
            out["adapter_name"] = am_name.group(1).strip()
        if out["powered"]:
            devs = subprocess.check_output(["bluetoothctl", "devices"], text=True, stderr=subprocess.DEVNULL, timeout=3)
            for line in devs.splitlines():
                m = re.match(r"Device\s+([0-9A-Fa-f:]{17})\s+(.+)$", line.strip())
                if not m:
                    continue
                mac, name = m.group(1).upper(), m.group(2).strip()
                info = subprocess.check_output(["bluetoothctl", "info", mac], text=True, stderr=subprocess.DEVNULL, timeout=2)
                bm = re.search(r"Battery Percentage:.*\((\d+)\)", info)
                rm = re.search(r"RSSI:\s*0x[0-9a-fA-F]+\s*\((-?\d+)\)", info) or re.search(r"RSSI:\s*(-?\d+)", info)
                im = re.search(r"^\s*Icon:\s*(.+)$", info, flags=re.M)
                raw_devices.append({
                    "mac": mac,
                    "name": name,
                    "raw_name": name,
                    "icon_key": im.group(1).strip() if im else "",
                    "dev_class": 0,
                    "connected": "Connected: yes" in info,
                    "paired": "Paired: yes" in info,
                    "trusted": "Trusted: yes" in info,
                    "blocked": "Blocked: yes" in info,
                    "rssi": int(rm.group(1)) if rm else None,
                    "battery_num": int(bm.group(1)) if bm else -1,
                })
    except Exception:
        pass

audio_meta = read_bluez_audio_meta() if out["powered"] else {}
devices_out = []
for d in raw_devices:
    mac = d["mac"]
    name = d["name"].strip()
    if not mac:
        continue
    # Hide anonymous BLE beacons unless paired or connected
    if not d["paired"] and not d["connected"] and re.fullmatch(r"[0-9A-Fa-f:-]{17}", name):
        continue
    if d["connected"]:
        out["connected_count"] += 1
    if d["paired"]:
        out["paired_count"] += 1
    else:
        out["nearby_count"] += 1
    glyph, dtype = map_icon(d["icon_key"], d["dev_class"])
    rssi_val, sig_lbl, sig_pct = rssi_info(d["rssi"])
    bat_num = d["battery_num"]
    bat_str = f"{bat_num}%" if bat_num >= 0 else ""
    am = audio_meta.get(mac, {}) if d["connected"] else {}
    devices_out.append({
        "mac": mac,
        "name": name,
        "icon": glyph,
        "type": dtype,
        "connected": d["connected"],
        "paired": d["paired"],
        "trusted": d["trusted"],
        "blocked": d["blocked"],
        "rssi": rssi_val,
        "signal_label": sig_lbl,
        "signal_pct": sig_pct,
        "battery": bat_str,
        "battery_num": bat_num,
        "codec": am.get("codec", ""),
        "mode": am.get("mode", ""),
        "active_profile": am.get("active_profile", ""),
        "can_switch": bool(am.get("can_switch", False)),
        "profiles": am.get("profiles", []),
    })

devices_out.sort(key=lambda x: (
    not x["connected"],
    not x["paired"],
    -(x["rssi"] if x["rssi"] is not None else -999),
    x["name"].lower(),
))
out["devices"] = devices_out[:24]
out["list_h"] = max(44, min(240, len(out["devices"]) * 48)) if out["devices"] else 44

try:
    state_p.parent.mkdir(parents=True, exist_ok=True)
    state_p.write_text(json.dumps(out, ensure_ascii=False), encoding="utf-8")
except Exception:
    pass

print(json.dumps(out, ensure_ascii=False))
PY
}

push_eww() {
  local data
  data="$(get_bt_json)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update \
    bt_powered="$(jq -r '.powered' <<<"$data")" \
    bt_scanning="$(jq -r '.scanning' <<<"$data")" \
    bt_discoverable="$(jq -r '.discoverable' <<<"$data")" \
    bt_list_h="$(jq -r '.list_h' <<<"$data")" \
    bt_devices_json="$(jq -c '.devices' <<<"$data")" >/dev/null 2>&1 || true
}

emit_bar() {
  local data has_ad powered scanning cnt icon cls tip
  data="$(get_bt_json)"
  has_ad="$(jq -r '.has_adapter' <<<"$data")"
  if [[ "$has_ad" != "true" ]]; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  powered="$(jq -r '.powered' <<<"$data")"
  scanning="$(jq -r '.scanning' <<<"$data")"
  cnt="$(jq -r '.connected_count' <<<"$data")"
  if [[ "$powered" != "true" ]]; then
    icon="󰂲"
    cls="off"
    tip=$'Bluetooth: Off\nLeft: Open Manager · Middle: Turn On'
  elif [[ "$scanning" == "true" ]]; then
    icon="󰂰"
    cls="scanning"
    tip=$'Bluetooth: Scanning nearby devices…\nLeft: Open Manager · Right: Stop Scan'
  elif [[ "$cnt" -gt 0 ]]; then
    icon="󰂱"
    cls="connected"
    tip="$(jq -r '[.devices[] | select(.connected) | .icon + " " + .name + (if .battery != "" then " (" + .battery + ")" else "" end) + (if .codec != "" then " [" + .codec + (if .mode != "" then " · " + .mode else "" end) + "]" else "" end)] | join("\n")' <<<"$data")"
    tip+=$'\n\nLeft: Bluetooth Manager · Right: Quick Scan · Middle: Power Off'
  else
    icon="󰂯"
    cls="on"
    tip=$'Bluetooth: On (No device connected)\nLeft: Bluetooth Manager · Right: Quick Scan · Middle: Power Off'
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

bt_power_set() {
  local on_flag="$1"
  if [[ "$on_flag" == "on" ]]; then
    ensure_rfkill_unblocked || return 1
    bluetoothctl power on >/dev/null 2>&1 || true
    set_msg "Bluetooth powered on" ""
  else
    bluetoothctl scan off >/dev/null 2>&1 || true
    bluetoothctl discoverable off >/dev/null 2>&1 || true
    bluetoothctl power off >/dev/null 2>&1 || true
    set_msg "Bluetooth powered off" ""
  fi
}

bt_device_op() {
  local mac="${1:-}" mode="${2:-toggle}"
  [[ -n "$mac" ]] || return 0
  ensure_rfkill_unblocked || { push_eww >/dev/null; return 1; }
  bluetoothctl power on >/dev/null 2>&1 || true
  local info conn paired trusted dev_name
  info="$(bluetoothctl info "$mac" 2>/dev/null || true)"
  conn="$(grep -q "Connected: yes" <<<"$info" && echo 1 || echo 0)"
  paired="$(grep -q "Paired: yes" <<<"$info" && echo 1 || echo 0)"
  trusted="$(grep -q "Trusted: yes" <<<"$info" && echo 1 || echo 0)"
  dev_name="$(awk -F': ' '/^\s*Alias:/{print $2; exit}' <<<"$info")"
  [[ -n "$dev_name" ]] || dev_name="$mac"

  if [[ "$mode" == "disconnect" || ( "$mode" == "toggle" && "$conn" -eq 1 ) ]]; then
    set_busy "$mac" "disconnecting"
    push_eww >/dev/null
    local out
    if out="$(timeout 10 bluetoothctl disconnect "$mac" 2>&1)"; then
      set_msg "Disconnected $dev_name" ""
    else
      set_msg "" "Failed to disconnect $dev_name"
    fi
    set_busy "" ""
    push_eww >/dev/null
    "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    return 0
  fi

  if [[ "$paired" -eq 0 ]]; then
    set_busy "$mac" "pairing"
    set_msg "Pairing with $dev_name…" ""
    push_eww >/dev/null
    local pair_out
    pair_out="$(timeout 16 bluetoothctl --agent NoInputNoOutput pair "$mac" 2>&1 || true)"
    if grep -qiE "Failed|AuthenticationFailed|not available|canceled" <<<"$pair_out"; then
      set_busy "" ""
      set_msg "" "Pairing failed for $dev_name (put device in pairing mode)"
      command -v notify-send >/dev/null 2>&1 && notify-send -u normal -a "Bluetooth" "Pairing failed" "$dev_name — make sure pairing mode is active." >/dev/null 2>&1 || true
      push_eww >/dev/null
      return 1
    fi
    bluetoothctl trust "$mac" >/dev/null 2>&1 || true
  elif [[ "$trusted" -eq 0 ]]; then
    bluetoothctl trust "$mac" >/dev/null 2>&1 || true
  fi

  set_busy "$mac" "connecting"
  set_msg "Connecting to $dev_name…" ""
  push_eww >/dev/null
  local conn_out
  conn_out="$(timeout 14 bluetoothctl connect "$mac" 2>&1 || true)"
  set_busy "" ""
  if grep -qi "Connection successful" <<<"$conn_out" || bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
    set_msg "Connected to $dev_name" ""
    command -v notify-send >/dev/null 2>&1 && notify-send -u low -a "Bluetooth" "Connected" "$dev_name" >/dev/null 2>&1 || true
  else
    local reason="Could not connect to $dev_name"
    if grep -qi "br-connection-page-timeout\|Page Timeout" <<<"$conn_out"; then
      reason="$dev_name not responding — ensure it is powered on & nearby"
    elif grep -qi "br-connection-profile-unavailable" <<<"$conn_out"; then
      reason="$dev_name audio profile unavailable — try Forget & re-pair"
    fi
    set_msg "" "$reason"
    command -v notify-send >/dev/null 2>&1 && notify-send -u normal -a "Bluetooth" "Connection Failed" "$reason" >/dev/null 2>&1 || true
  fi
  push_eww >/dev/null
  "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    SLEEP_PID=""
    trap '[ -n "${SLEEP_PID:-}" ] && kill "$SLEEP_PID" 2>/dev/null || true; exit 0' PIPE TERM INT
    emit_bar
    while true; do
      sleep 4 &
      SLEEP_PID=$!
      wait "$SLEEP_PID" 2>/dev/null || exit 0
      SLEEP_PID=""
      emit_bar || exit 0
    done
    ;;
  --dump-json)
    rc=0
    try_dbus dump || rc=$?
    if [[ "$rc" -eq 2 ]]; then
      get_bt_json
    else
      exit "$rc"
    fi
    ;;
  --refresh)
    rc=0
    try_dbus dump >/dev/null || rc=$?
    if [[ "$rc" -eq 2 ]]; then
      push_eww >/dev/null
    else
      command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 && push_eww >/dev/null || true
      exit "$rc"
    fi
    ;;
  --clear-msg)
    set_msg "" ""
    try_dbus dump >/dev/null || true
    push_eww >/dev/null
    ;;
  --toggle-unnamed)
    if [[ -f "$BT_SHOW_UNNAMED_FLAG" ]]; then
      rm -f "$BT_SHOW_UNNAMED_FLAG"
    else
      : > "$BT_SHOW_UNNAMED_FLAG"
    fi
    try_dbus dump >/dev/null || push_eww >/dev/null
    ;;
  --toggle)
    rc=0
    try_dbus power toggle || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    if bluetoothctl show 2>/dev/null | grep -q "Powered: yes"; then
      bt_power_set off
    else
      bt_power_set on
    fi
    sleep 0.25
    push_eww >/dev/null
    ;;
  --discoverable)
    rc=0
    try_dbus discoverable || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    ensure_rfkill_unblocked || { push_eww >/dev/null; exit 0; }
    bluetoothctl power on >/dev/null 2>&1 || true
    if bluetoothctl show 2>/dev/null | grep -q "Discoverable: yes"; then
      bluetoothctl discoverable off >/dev/null 2>&1 || true
      set_msg "Discoverable disabled" ""
    else
      bluetoothctl pairable on >/dev/null 2>&1 || true
      bluetoothctl discoverable on >/dev/null 2>&1 || true
      set_msg "Visible to nearby devices (180s)" ""
    fi
    push_eww >/dev/null
    ;;
  --toggle-device)
    rc=0
    try_dbus toggle-device "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    bt_device_op "${2:-}" toggle
    ;;
  --connect)
    rc=0
    try_dbus connect "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    bt_device_op "${2:-}" connect
    ;;
  --disconnect)
    rc=0
    try_dbus disconnect "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    bt_device_op "${2:-}" disconnect
    ;;
  --re-pair)
    rc=0
    try_dbus re-pair "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true
      bluetoothctl remove "$MAC" >/dev/null 2>&1 || true
      bluetoothctl --timeout 5 scan on >/dev/null 2>&1 || true
      bt_device_op "$MAC" connect
    fi
    ;;
  --trust)
    rc=0
    try_dbus trust "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      if bluetoothctl info "$MAC" 2>/dev/null | grep -q "Trusted: yes"; then
        bluetoothctl untrust "$MAC" >/dev/null 2>&1 || true
        set_msg "Untrusted $MAC" ""
      else
        bluetoothctl trust "$MAC" >/dev/null 2>&1 || true
        set_msg "Trusted $MAC" ""
      fi
      push_eww >/dev/null
    fi
    ;;
  --forget)
    rc=0
    try_dbus forget "${2:-}" || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      bluetoothctl disconnect "$MAC" >/dev/null 2>&1 || true
      bluetoothctl remove "$MAC" >/dev/null 2>&1 || true
      set_msg "Removed paired device" ""
      push_eww >/dev/null
      "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    fi
    ;;
  --toggle-profile)
    MAC="${2:-}"
    if [[ -n "$MAC" ]]; then
      python3 - "$MAC" "$SCRIPTS_DIR" <<'PY'
import json, subprocess, sys, time
mac = sys.argv[1].replace(":", "_").upper()
scripts_dir = sys.argv[2]
cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
for card in cards:
    cname = card.get("name", "")
    if mac in cname.upper():
        ap = str(card.get("active_profile", ""))
        profs = list((card.get("profiles") or {}).keys())
        if "a2dp" in ap:
            target = next((k for k in profs if "headset" in k and "msbc" in k), "") or next((k for k in profs if "headset" in k), "")
            to_hfp = True
        else:
            target = (
                next((k for k in profs if "a2dp-sink-ldac" in k), "")
                or next((k for k in profs if "a2dp-sink-aptx" in k), "")
                or next((k for k in profs if "a2dp-sink-aac" in k), "")
                or next((k for k in profs if "a2dp-sink-sbc_xq" in k), "")
                or next((k for k in profs if "a2dp" in k), "")
            )
            to_hfp = False
        if target:
            subprocess.run(["pactl", "set-card-profile", cname, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(10):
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
      set_msg "Switched Bluetooth audio profile" ""
      push_eww >/dev/null
      "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    fi
    ;;
  --set-default-audio)
    MAC="${2:-}"
    if [[ -n "$MAC" ]] && command -v pactl >/dev/null 2>&1; then
      python3 - "$MAC" "$SCRIPTS_DIR" <<'PY'
import json, subprocess, sys
mac = sys.argv[1].replace(":", "_").upper()
scripts_dir = sys.argv[2]
try:
    sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
    bt_sink = next((s.get("name", "") for s in sinks if mac in str(s.get("name", "")).upper()), "")
    if bt_sink:
        subprocess.run([f"{scripts_dir}/audio.sh", "--set-sink", bt_sink], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
except Exception:
    pass
PY
      set_msg "Switched system audio output" ""
      try_dbus dump >/dev/null || push_eww >/dev/null
      "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    fi
    ;;
  --set-profile)
    MAC="${2:-}"
    PROF="${3:-}"
    if [[ -n "$MAC" && -n "$PROF" ]]; then
      python3 - "$MAC" "$PROF" "$SCRIPTS_DIR" <<'PY'
import json, subprocess, sys, time
mac = sys.argv[1].replace(":", "_").upper()
target = sys.argv[2]
scripts_dir = sys.argv[3]
cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
for card in cards:
    cname = card.get("name", "")
    if mac in cname.upper() and target in (card.get("profiles") or {}):
        subprocess.run(["pactl", "set-card-profile", cname, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(8):
            time.sleep(0.15)
            sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
            bt_sink = next((s.get("name", "") for s in sinks if mac in str(s.get("name", "")).upper()), "")
            if bt_sink:
                subprocess.run([f"{scripts_dir}/audio.sh", "--set-sink", bt_sink], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                break
        break
PY
      set_msg "Updated Bluetooth audio profile" ""
      try_dbus dump >/dev/null || push_eww >/dev/null
      "$SCRIPTS_DIR/audio.sh" --refresh >/dev/null 2>&1 || true
    fi
    ;;
  --scan-stop)
    rc=0
    try_dbus scan-stop || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    bluetoothctl scan off >/dev/null 2>&1 || true
    rm -f "$STATE_DIR/bt-scan.pid" 2>/dev/null || true
    set_msg "" ""
    push_eww >/dev/null
    ;;
  --scan)
    rc=0
    try_dbus scan || rc=$?
    if [[ "$rc" -ne 2 ]]; then exit "$rc"; fi
    if bluetoothctl show 2>/dev/null | grep -q "Discovering: yes"; then
      bluetoothctl scan off >/dev/null 2>&1 || true
      set_msg "" ""
      push_eww >/dev/null
      exit 0
    fi
    ensure_rfkill_unblocked || { push_eww >/dev/null; exit 0; }
    set_msg "Scanning nearby devices (10s)…" ""
    eww update bt_scanning=true >/dev/null 2>&1 || true
    setsid -f bash -c '
      SC_DIR="$1"
      ST_DIR="$2"
      bluetoothctl power on >/dev/null 2>&1 || true
      "$SC_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
      bluetoothctl --timeout 10 scan on >/dev/null 2>&1 &
      SCAN_PID=$!
      echo "$SCAN_PID" > "$ST_DIR/bt-scan.pid"
      for _ in 1 2 3 4 5 6 7 8; do
        kill -0 "$SCAN_PID" 2>/dev/null || break
        sleep 1.2
        "$SC_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
      done
      wait "$SCAN_PID" 2>/dev/null || true
      rm -f "$ST_DIR/bt-scan.pid" 2>/dev/null || true
      eww update bt_scanning=false >/dev/null 2>&1 || true
      "$SC_DIR/bluetooth.sh" --refresh >/dev/null 2>&1 || true
    ' _ "$SCRIPTS_DIR" "$STATE_DIR" >/dev/null 2>&1
    ;;
esac
