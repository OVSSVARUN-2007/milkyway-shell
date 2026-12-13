#!/usr/bin/env bash
# audio.sh — PipeWire/PulseAudio control, sink & mic source switchers, call/playback stream mixers, call-audio repair, and debounced pactl-subscribe bar stream.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
NC_MOD_FILE="$STATE_DIR/noise-cancel-mod"
NC_PREV_SRC_FILE="$STATE_DIR/noise-cancel-prev-src"
BT_AUTO_HFP_FILE="$STATE_DIR/bt-auto-hfp-card"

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

def icon_for_source(s):
    desc = (s.get("description") or "").lower()
    port = (s.get("active_port") or "").lower()
    name = (s.get("name") or "").lower()
    if "bluez" in name or "bluetooth" in desc:
        return "󰂰"
    if "headset" in port or "headset" in desc or "headphone" in desc:
        return "󰋎"
    if "usb" in name or "usb" in desc:
        return "󰍬"
    return "󰍬"

def icon_for_app(name: str):
    n = name.lower()
    if any(k in n for k in ("chrom", "firefox", "brave", "zen")):
        return "󰈹"
    if "spotify" in n:
        return "󰓇"
    if any(k in n for k in ("discord", "vesktop", "zoom", "teams", "slack", "meet")):
        return "󰙯"
    if any(k in n for k in ("obs", "wf-recorder", "wl-screenrec")):
        return "󰑊"
    if any(k in n for k in ("mpv", "vlc", "celluloid")):
        return "󰕼"
    return "󰎆"

def resolve_app_name(props: dict, default_label: str = "App Stream") -> str:
    app = str(props.get("application.name") or "").strip()
    binary = str(props.get("application.process.binary") or "").strip()
    media = str(props.get("media.name") or "").strip()
    low = f"{app} {binary} {media}".lower()
    if any(k in low for k in ("cava", "pulseeffects", "easyeffects", "pavucontrol", "peak detect")):
        return ""
    if ("webrtc" in app.lower() or "alsa plug-in" in app.lower() or not app) and binary:
        b = binary.lower()
        if "chrome" in b and "chromium" not in b:
            return "Google Chrome"
        if "chromium" in b:
            return "Chromium"
        if "firefox" in b:
            return "Firefox"
        return binary.capitalize()
    return app or media or binary or default_label

def extract_vol(vol_dict):
    for ch in (vol_dict or {}).values():
        vp = str(ch.get("value_percent", "0%")).rstrip("%")
        if vp.isdigit():
            return int(vp)
    return 0

out = {
    "vol": 0,
    "muted": False,
    "mic_vol": 0,
    "mic_muted": False,
    "sinks": [],
    "sources": [],
    "apps": [],
    "call_apps": [],
    "sink_name": "",
    "source_name": "",
    "loopback_warn": False,
    "bt_call_can_switch": False,
    "bt_call_mac": "",
    "bt_call_mode": "",
    "noise_cancel": False,
}
try:
    def_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL).strip()
    def_src = subprocess.check_output(["pactl", "get-default-source"], text=True, stderr=subprocess.DEVNULL).strip()
    sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
    src_by_idx = {}

    for s in sinks:
        pct = extract_vol(s.get("volume", {}))
        sname = str(s.get("name", ""))
        is_def = (sname == def_sink)
        if sname == "milkyway_aec_sink" and not is_def:
            continue
        out["sinks"].append({
            "name": sname,
            "desc": s.get("description", sname or "Audio Output"),
            "icon": icon_for_sink(s),
            "active": is_def,
        })
        if is_def:
            out["vol"] = pct
            out["muted"] = bool(s.get("mute", False))
            out["sink_name"] = s.get("description", "")

    for src in sources:
        sname = str(src.get("name", ""))
        if sname == "milkyway_clean_mic":
            out["noise_cancel"] = True
        is_mon = (".monitor" in sname) or (src.get("monitor_source_name") is not None)
        src_by_idx[src.get("index")] = is_mon
        is_def = (sname == def_src)
        desc = "Clean Mic (Echo/Noise Cancel)" if sname == "milkyway_clean_mic" else src.get("description", sname or "Microphone")
        if is_def:
            out["mic_vol"] = extract_vol(src.get("volume", {}))
            out["mic_muted"] = bool(src.get("mute", False))
            out["source_name"] = desc
            if is_mon:
                out["loopback_warn"] = True
        if is_mon:
            continue
        out["sources"].append({
            "name": sname,
            "desc": desc,
            "icon": "󰵅" if sname == "milkyway_clean_mic" else icon_for_source(src),
            "active": is_def,
        })

    try:
        import os
        from pathlib import Path
        cfg_p = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
        pinned_map = json.loads(cfg_p.read_text(encoding="utf-8")).get("audio", {}).get("pinned_apps", {}) if cfg_p.exists() else {}
    except Exception:
        pinned_map = {}

    try:
        inputs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sink-inputs"], text=True, stderr=subprocess.DEVNULL))
        for inp in inputs:
            props = inp.get("properties", {})
            app_name = resolve_app_name(props, "Playback")
            if not app_name:
                continue
            out["apps"].append({
                "index": inp.get("index"),
                "name": app_name,
                "icon": icon_for_app(app_name),
                "vol": extract_vol(inp.get("volume", {})),
                "muted": bool(inp.get("mute", False)),
                "pinned": bool(pinned_map.get(app_name.lower(), {}).get("sink")),
            })
    except Exception:
        pass

    try:
        src_outs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL))
        for so in src_outs:
            if src_by_idx.get(so.get("source"), False):
                continue
            props = so.get("properties", {})
            app_name = resolve_app_name(props, "Call Mic")
            if not app_name:
                continue
            out["call_apps"].append({
                "index": so.get("index"),
                "name": app_name,
                "icon": icon_for_app(app_name),
                "vol": extract_vol(so.get("volume", {})),
                "muted": bool(so.get("mute", False)),
                "pinned": bool(pinned_map.get(app_name.lower(), {}).get("source")),
            })
    except Exception:
        pass

    try:
        cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
        for card in cards:
            cname = str(card.get("name", ""))
            if not cname.startswith("bluez_card."):
                continue
            profs = card.get("profiles", {})
            ap = str(card.get("active_profile", ""))
            if any("headset" in k for k in profs) and any("a2dp" in k for k in profs):
                mac = cname.replace("bluez_card.", "").replace("_", ":").upper()
                out["bt_call_can_switch"] = True
                out["bt_call_mac"] = mac
                out["bt_call_mode"] = "Mic" if "headset" in ap else "HiFi"
                break
    except Exception:
        pass
except Exception:
    pass

print(json.dumps(out, ensure_ascii=False))
PY
}

push_eww() {
  local data="${1:-}"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  [[ -n "$data" ]] || data="$(get_audio_json)"
  python3 - "$data" <<'PY'
import json, subprocess, sys
d = json.loads(sys.argv[1])
subprocess.Popen([
    "eww", "update",
    f"audio_vol={int(d.get('vol', 0))}",
    f"audio_muted={str(bool(d.get('muted', False))).lower()}",
    f"audio_mic_vol={int(d.get('mic_vol', 0))}",
    f"audio_mic_muted={str(bool(d.get('mic_muted', False))).lower()}",
    f"audio_source_name={d.get('source_name', '')}",
    f"audio_loopback_warn={str(bool(d.get('loopback_warn', False))).lower()}",
    f"audio_bt_can_switch={str(bool(d.get('bt_call_can_switch', False))).lower()}",
    f"audio_bt_mac={d.get('bt_call_mac', '')}",
    f"audio_bt_mode={d.get('bt_call_mode', '')}",
    f"audio_noise_cancel={str(bool(d.get('noise_cancel', False))).lower()}",
    f"audio_sinks_json={json.dumps(d.get('sinks', []), ensure_ascii=False)}",
    f"audio_sources_json={json.dumps(d.get('sources', []), ensure_ascii=False)}",
    f"audio_apps_json={json.dumps(d.get('apps', []), ensure_ascii=False)}",
    f"audio_call_apps_json={json.dumps(d.get('call_apps', []), ensure_ascii=False)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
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

set_sink_and_move() {
  local sink="${1:-}"
  [[ -n "$sink" ]] || return 0
  pactl set-default-sink "$sink" >/dev/null 2>&1 || true
  while read -r inp _; do
    [[ -n "${inp:-}" ]] && pactl move-sink-input "$inp" "$sink" >/dev/null 2>&1 || true
  done < <(pactl list short sink-inputs 2>/dev/null || true)
}

set_source_and_move() {
  local src="${1:-}"
  [[ -n "$src" ]] || return 0
  # Prevent accidentally setting a speaker monitor as the default call microphone
  if [[ "$src" == *".monitor"* ]]; then
    return 1
  fi
  pactl set-default-source "$src" >/dev/null 2>&1 || true
  python3 - "$src" <<'PY'
import json, subprocess, sys
target = sys.argv[1]
try:
    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
    mon_idxs = {s.get("index") for s in sources if ".monitor" in str(s.get("name", "")) or s.get("monitor_source_name") is not None}
    outs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL))
    for so in outs:
        if so.get("source") in mon_idxs:
            continue
        props = so.get("properties", {})
        low = f"{props.get('application.name', '')} {props.get('application.process.binary', '')}".lower()
        if any(k in low for k in ("cava", "easyeffects", "pulseeffects", "peak detect")):
            continue
        subprocess.run(["pactl", "move-source-output", str(so.get("index")), target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
except Exception:
    pass
PY
}

fix_call_audio() {
  local msg
  msg="$(python3 - "$SCRIPTS_DIR" <<'PY'
import json, subprocess, sys, time

scripts_dir = sys.argv[1]
actions = []

def run_q(cmd):
    return subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode

try:
    def_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL).strip()
    def_src = subprocess.check_output(["pactl", "get-default-source"], text=True, stderr=subprocess.DEVNULL).strip()
    sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
    cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
    src_outs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL))
    sink_ins = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sink-inputs"], text=True, stderr=subprocess.DEVNULL))

    # 1. If a call stream is active and BT headset is stuck on A2DP (no mic), switch it to wideband headset mic
    call_active = False
    for so in src_outs:
        props = so.get("properties", {})
        low = f"{props.get('application.name', '')} {props.get('application.process.binary', '')}".lower()
        if not any(k in low for k in ("cava", "easyeffects", "pulseeffects", "peak detect")):
            call_active = True
            break

    if call_active:
        for card in cards:
            cname = str(card.get("name", ""))
            if not cname.startswith("bluez_card."):
                continue
            ap = str(card.get("active_profile", ""))
            profs = list(card.get("profiles", {}).keys())
            hfp = next((k for k in profs if "msbc" in k), "") or next((k for k in profs if "headset" in k), "")
            if "a2dp" in ap and hfp:
                run_q(["pactl", "set-card-profile", cname, hfp])
                actions.append("Switched BT headset to Call Mic (HFP)")
                try:
                    from pathlib import Path
                    import os
                    st_dir = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
                    (st_dir / "bt-auto-hfp-card").write_text(cname, encoding="utf-8")
                except Exception:
                    pass
                for _ in range(8):
                    time.sleep(0.2)
                    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
                    sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL))
                    if any("bluez_input" in str(s.get("name", "")) for s in sources):
                        break
                def_sink = next((s.get("name") for s in sinks if "bluez_output" in str(s.get("name", ""))), def_sink)
                def_src = next((s.get("name") for s in sources if "bluez_input" in str(s.get("name", "")) and ".monitor" not in str(s.get("name", ""))), def_src)
                if def_sink:
                    run_q(["pactl", "set-default-sink", def_sink])
                if def_src:
                    run_q(["pactl", "set-default-source", def_src])
                break

    # 2. Repair accidental .monitor loopback default source
    real_sources = [s for s in sources if ".monitor" not in str(s.get("name", "")) and s.get("monitor_source_name") is None]
    if (".monitor" in def_src or not any(s.get("name") == def_src for s in real_sources)) and real_sources:
        chosen = next((s for s in real_sources if "bluez_input" in str(s.get("name", ""))), None)
        if not chosen:
            chosen = next((s for s in real_sources if "usb" in str(s.get("name", "")).lower()), real_sources[0])
        def_src = chosen.get("name", "")
        run_q(["pactl", "set-default-source", def_src])
        actions.append(f"Fixed mic loopback -> {chosen.get('description', def_src)}")

    # 3. Clamp clipped mic gain (>100%) to 100%
    for s in real_sources:
        if s.get("name") == def_src:
            for ch in (s.get("volume") or {}).values():
                vp = str(ch.get("value_percent", "0%")).rstrip("%")
                if vp.isdigit() and int(vp) > 100:
                    run_q(["pactl", "set-source-volume", def_src, "100%"])
                    actions.append("Normalized mic gain to 100%")
                    break

    # 4. Route all active call streams onto current default source/sink and unclip >100% stream gain
    mon_idxs = {s.get("index") for s in sources if ".monitor" in str(s.get("name", "")) or s.get("monitor_source_name") is not None}
    moved_in = 0
    for so in src_outs:
        if so.get("source") in mon_idxs:
            continue
        props = so.get("properties", {})
        low = f"{props.get('application.name', '')} {props.get('application.process.binary', '')}".lower()
        if any(k in low for k in ("cava", "easyeffects", "pulseeffects", "peak detect")):
            continue
        idx = str(so.get("index"))
        if def_src and ".monitor" not in def_src:
            if run_q(["pactl", "move-source-output", idx, def_src]) == 0:
                moved_in += 1
        for ch in (so.get("volume") or {}).values():
            vp = str(ch.get("value_percent", "0%")).rstrip("%")
            if vp.isdigit() and int(vp) > 100:
                run_q(["pactl", "set-source-output-volume", idx, "100%"])
                break

    moved_out = 0
    for si in sink_ins:
        props = si.get("properties", {})
        low = f"{props.get('application.name', '')} {props.get('application.process.binary', '')}".lower()
        if any(k in low for k in ("cava", "easyeffects", "pulseeffects")):
            continue
        if def_sink and run_q(["pactl", "move-sink-input", str(si.get("index")), def_sink]) == 0:
            moved_out += 1

    if moved_in or moved_out:
        actions.append(f"Synced {moved_in} mic / {moved_out} playback streams")
except Exception as e:
    actions.append(f"Error: {e}")

print(" · ".join(actions) if actions else "Call audio devices & streams already aligned")
PY
)"
  push_eww
  "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -u low "Call Audio" "$msg" >/dev/null 2>&1 || true
  fi
}

toggle_noise_cancel() {
  if [[ -f "$NC_MOD_FILE" ]] && pactl list short sources 2>/dev/null | grep -q "milkyway_clean_mic"; then
    local mid prev_src
    mid="$(<"$NC_MOD_FILE")"
    prev_src=""
    [[ -f "$NC_PREV_SRC_FILE" ]] && prev_src="$(<"$NC_PREV_SRC_FILE")"
    [[ "$mid" =~ ^[0-9]+$ ]] && pactl unload-module "$mid" >/dev/null 2>&1 || true
    rm -f "$NC_MOD_FILE" "$NC_PREV_SRC_FILE"
    if [[ -n "$prev_src" ]] && pactl list short sources 2>/dev/null | awk '{print $2}' | grep -Fxq "$prev_src"; then
      set_source_and_move "$prev_src" || true
    fi
  else
    local cur_src mod_id
    cur_src="$(pactl get-default-source 2>/dev/null || true)"
    [[ -n "$cur_src" && "$cur_src" != *".monitor"* && "$cur_src" != "milkyway_clean_mic" ]] && echo "$cur_src" > "$NC_PREV_SRC_FILE"
    mod_id="$(pactl load-module module-echo-cancel source_name=milkyway_clean_mic sink_name=milkyway_aec_sink aec_method=webrtc aec_args="noise_suppression=1 voice_detection=1" 2>/dev/null || true)"
    if [[ "$mod_id" =~ ^[0-9]+$ ]]; then
      echo "$mod_id" > "$NC_MOD_FILE"
      sleep 0.15
      set_source_and_move "milkyway_clean_mic" || true
    fi
  fi
  push_eww
  "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
}

bt_auto_restore() {
  [[ -f "$BT_AUTO_HFP_FILE" ]] || return 0
  local enabled
  enabled="$("$SCRIPTS_DIR/shell-config.py" --get privacy.bt_auto_restore 2>/dev/null || echo true)"
  [[ "$enabled" == "true" ]] || return 0
  sleep 4
  [[ -f "$BT_AUTO_HFP_FILE" ]] || return 0
  local cname call_cnt
  cname="$(<"$BT_AUTO_HFP_FILE")"
  call_cnt="$(python3 - <<'PY'
import json, subprocess
try:
    sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL))
    mon_idxs = {s.get("index") for s in sources if ".monitor" in str(s.get("name", "")) or s.get("monitor_source_name") is not None}
    outs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL))
    cnt = 0
    for so in outs:
        if so.get("source") in mon_idxs:
            continue
        p = so.get("properties", {})
        low = f"{p.get('application.name','')} {p.get('application.process.binary','')}".lower()
        if not any(k in low for k in ("cava", "easyeffects", "pulseeffects", "peak detect")):
            cnt += 1
    print(cnt)
except Exception:
    print(0)
PY
)"
  if [[ "${call_cnt:-0}" -eq 0 ]]; then
    python3 - "$cname" <<'PY'
import json, subprocess, sys
cname = sys.argv[1]
try:
    cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL))
    for card in cards:
        if card.get("name") == cname and "headset" in str(card.get("active_profile", "")):
            a2dp = next((k for k in card.get("profiles", {}) if "a2dp" in k), "")
            if a2dp:
                subprocess.run(["pactl", "set-card-profile", cname, a2dp], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            break
except Exception:
    pass
PY
    rm -f "$BT_AUTO_HFP_FILE"
    push_eww
  fi
}

case "${1:-}" in
  --bar)
    exec python3 - "$0" "$SCRIPTS_DIR" <<'PY'
import json
import os
import queue
import shutil
import signal
import subprocess
import sys
import threading
import time

AUDIO_SH = sys.argv[1]
SCRIPTS_DIR = sys.argv[2]
STOP = threading.Event()
EV_Q: queue.Queue = queue.Queue()

signal.signal(signal.SIGTERM, lambda *_: (STOP.set(), EV_Q.put("stop")))
signal.signal(signal.SIGINT, lambda *_: (STOP.set(), EV_Q.put("stop")))

if not shutil.which("pactl"):
    print('{"text":"󰝟","class":"muted","tooltip":"Audio unavailable"}', flush=True)
    while not STOP.is_set():
        STOP.wait(10)
    raise SystemExit(0)


def fast_snapshot() -> dict:
    # Single compact pactl query (no nested bash/jq spawns)
    out = {
        "vol": 0, "muted": False, "mic_vol": 0, "mic_muted": False,
        "sinks": [], "sources": [], "apps": [], "call_apps": [],
        "sink_name": "", "source_name": "", "loopback_warn": False,
        "bt_call_can_switch": False, "bt_call_mac": "", "bt_call_mode": "", "noise_cancel": False,
    }
    try:
        def icon_for_sink(s):
            desc = (s.get("description") or "").lower()
            port = (s.get("active_port") or "").lower()
            name = (s.get("name") or "").lower()
            if "bluez" in name or "bluetooth" in desc: return "󰂰"
            if "headphone" in port or "headset" in desc or "headphone" in desc: return "󰋋"
            if "hdmi" in desc or "displayport" in desc: return "󰡁"
            return "󰓃"

        def icon_for_source(s):
            desc = (s.get("description") or "").lower()
            port = (s.get("active_port") or "").lower()
            name = (s.get("name") or "").lower()
            if "bluez" in name or "bluetooth" in desc: return "󰂰"
            if "headset" in port or "headset" in desc or "headphone" in desc: return "󰋎"
            return "󰍬"

        def icon_for_app(name: str):
            n = name.lower()
            if any(k in n for k in ("chrom", "firefox", "brave", "zen")): return "󰈹"
            if "spotify" in n: return "󰓇"
            if any(k in n for k in ("discord", "vesktop", "zoom", "teams", "slack", "meet")): return "󰙯"
            if any(k in n for k in ("obs", "wf-recorder", "wl-screenrec")): return "󰑊"
            if any(k in n for k in ("mpv", "vlc", "celluloid")): return "󰕼"
            return "󰎆"

        def resolve_app(props: dict, fallback: str):
            app = str(props.get("application.name") or "").strip()
            binary = str(props.get("application.process.binary") or "").strip()
            media = str(props.get("media.name") or "").strip()
            low = f"{app} {binary} {media}".lower()
            if any(k in low for k in ("cava", "pulseeffects", "easyeffects", "pavucontrol", "peak detect")):
                return ""
            if ("webrtc" in app.lower() or "alsa plug-in" in app.lower() or not app) and binary:
                b = binary.lower()
                if "chrome" in b and "chromium" not in b: return "Google Chrome"
                if "chromium" in b: return "Chromium"
                if "firefox" in b: return "Firefox"
                return binary.capitalize()
            return app or media or binary or fallback

        def extract_vol(vol_dict):
            for ch in (vol_dict or {}).values():
                vp = str(ch.get("value_percent", "0%")).rstrip("%")
                if vp.isdigit():
                    return int(vp)
            return 0

        def_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
        def_src = subprocess.check_output(["pactl", "get-default-source"], text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
        sinks = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        src_by_idx = {}

        for s in sinks:
            pct = extract_vol(s.get("volume", {}))
            sname = str(s.get("name", ""))
            is_def = sname == def_sink
            if sname == "milkyway_aec_sink" and not is_def:
                continue
            out["sinks"].append({"name": sname, "desc": s.get("description", sname or "Audio Output"), "icon": icon_for_sink(s), "active": is_def})
            if is_def:
                out["vol"] = pct
                out["muted"] = bool(s.get("mute", False))
                out["sink_name"] = s.get("description", "")

        for src in sources:
            sname = str(src.get("name", ""))
            if sname == "milkyway_clean_mic":
                out["noise_cancel"] = True
            is_mon = (".monitor" in sname) or (src.get("monitor_source_name") is not None)
            src_by_idx[src.get("index")] = is_mon
            is_def = sname == def_src
            desc = "Clean Mic (Echo/Noise Cancel)" if sname == "milkyway_clean_mic" else src.get("description", sname or "Microphone")
            if is_def:
                out["mic_vol"] = extract_vol(src.get("volume", {}))
                out["mic_muted"] = bool(src.get("mute", False))
                out["source_name"] = desc
                if is_mon:
                    out["loopback_warn"] = True
            if is_mon:
                continue
            out["sources"].append({"name": sname, "desc": desc, "icon": "󰵅" if sname == "milkyway_clean_mic" else icon_for_source(src), "active": is_def})

        for cmd, key, fallback, is_source in (
            (["pactl", "-f", "json", "list", "sink-inputs"], "apps", "Playback", False),
            (["pactl", "-f", "json", "list", "source-outputs"], "call_apps", "Call Mic", True),
        ):
            try:
                rows = json.loads(subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=2))
                for row in rows:
                    if is_source and src_by_idx.get(row.get("source"), False):
                        continue
                    name = resolve_app(row.get("properties", {}), fallback)
                    if not name:
                        continue
                    out[key].append({"index": row.get("index"), "name": name, "icon": icon_for_app(name), "vol": extract_vol(row.get("volume", {})), "muted": bool(row.get("mute", False))})
            except Exception:
                pass
        try:
            cards = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL, timeout=2))
            for card in cards:
                cname = str(card.get("name", ""))
                if not cname.startswith("bluez_card."):
                    continue
                profs = card.get("profiles", {})
                ap = str(card.get("active_profile", ""))
                if any("headset" in k for k in profs) and any("a2dp" in k for k in profs):
                    out["bt_call_can_switch"] = True
                    out["bt_call_mac"] = cname.replace("bluez_card.", "").replace("_", ":").upper()
                    out["bt_call_mode"] = "Mic" if "headset" in ap else "HiFi"
                    break
        except Exception:
            pass
    except Exception:
        pass
    return out


def emit_and_sync():
    d = fast_snapshot()
    vol = int(d["vol"])
    muted = bool(d["muted"])
    if muted:
        icon, cls = "󰝟", "muted"
    elif vol >= 65:
        icon, cls = "󰕾", "high"
    elif vol >= 25:
        icon, cls = "󰖀", "medium"
    else:
        icon, cls = "󰕿", "low"
    mic_state = "Muted" if d["mic_muted"] else f"{d['mic_vol']}%"
    tip = f"{d['sink_name'] or 'Volume'}: {vol}%\nMic: {mic_state}\nLeft: Audio & Call Devices · Right: Mute Mic · Middle: Mute Output"
    print(json.dumps({"text": icon, "class": cls, "tooltip": tip}, ensure_ascii=False), flush=True)

    if shutil.which("eww") and subprocess.run(["pgrep", "-x", "eww(-wayland|-x11)?"], stdout=subprocess.DEVNULL).returncode == 0:
        subprocess.Popen([
            "eww", "update",
            f"audio_vol={vol}",
            f"audio_muted={str(muted).lower()}",
            f"audio_mic_vol={int(d['mic_vol'])}",
            f"audio_mic_muted={str(bool(d['mic_muted'])).lower()}",
            f"audio_source_name={d['source_name']}",
            f"audio_loopback_warn={str(bool(d['loopback_warn'])).lower()}",
            f"audio_bt_can_switch={str(bool(d['bt_call_can_switch'])).lower()}",
            f"audio_bt_mac={d['bt_call_mac']}",
            f"audio_bt_mode={d['bt_call_mode']}",
            f"audio_noise_cancel={str(bool(d['noise_cancel'])).lower()}",
            f"audio_sinks_json={json.dumps(d['sinks'], ensure_ascii=False)}",
            f"audio_sources_json={json.dumps(d['sources'], ensure_ascii=False)}",
            f"audio_apps_json={json.dumps(d['apps'], ensure_ascii=False)}",
            f"audio_call_apps_json={json.dumps(d['call_apps'], ensure_ascii=False)}",
        ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    state_hfp = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "waybar-shell", "bt-auto-hfp-card")
    if os.path.isfile(state_hfp) and not d["call_apps"]:
        subprocess.Popen([AUDIO_SH, "--bt-auto-restore"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # Apply persistent per-app sink/source pins when matching streams appear
    if d["apps"] or d["call_apps"]:
        try:
            cfg_p = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "waybar-shell", "config.json")
            if os.path.isfile(cfg_p):
                pins = json.loads(open(cfg_p, encoding="utf-8").read()).get("audio", {}).get("pinned_apps", {})
                sink_names = {s["name"] for s in d["sinks"]}
                src_names = {s["name"] for s in d["sources"]}
                for app_row in d["apps"]:
                    ps = pins.get(app_row["name"].lower(), {}).get("sink", "")
                    if ps and ps in sink_names:
                        subprocess.Popen(["pactl", "move-sink-input", str(app_row["index"]), ps], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                for call_row in d["call_apps"]:
                    psrc = pins.get(call_row["name"].lower(), {}).get("source", "")
                    if psrc and psrc in src_names:
                        subprocess.Popen(["pactl", "move-source-output", str(call_row["index"]), psrc], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception:
            pass


def reader():
    while not STOP.is_set():
        proc = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
        try:
            assert proc.stdout is not None
            for ev in proc.stdout:
                if STOP.is_set():
                    break
                if any(k in ev for k in ("'sink'", "'source'", "sink #", "source #", "sink-input", "source-output", "server", "card")):
                    EV_Q.put("ev")
        except Exception:
            pass
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=1)
            except Exception:
                proc.kill()
        if not STOP.is_set():
            STOP.wait(1.5)


emit_and_sync()
threading.Thread(target=reader, daemon=True).start()
while not STOP.is_set():
    item = EV_Q.get()
    if item == "stop":
        break
    # Debounce WebRTC AGC / multi-stream PipeWire bursts (85ms window)
    deadline = time.monotonic() + 0.085
    while True:
        rem = deadline - time.monotonic()
        if rem <= 0:
            break
        try:
            nx = EV_Q.get(timeout=rem)
            if nx == "stop":
                STOP.set()
                break
        except queue.Empty:
            break
    if not STOP.is_set():
        emit_and_sync()
PY
    ;;
  --refresh)
    push_eww
    ;;
  --set)
    VAL="${2:-50}"
    VAL="$(( VAL < 0 ? 0 : (VAL > 120 ? 120 : VAL) ))"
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
    VAL="$(( VAL < 0 ? 0 : (VAL > 100 ? 100 : VAL) ))"
    pactl set-source-volume @DEFAULT_SOURCE@ "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    ;;
  --mic-mute)
    pactl set-source-mute @DEFAULT_SOURCE@ toggle >/dev/null 2>&1 || true
    push_eww
    "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
    ;;
  --app-vol)
    IDX="${2:-}"
    VAL="${3:-50}"
    VAL="$(( VAL < 0 ? 0 : (VAL > 120 ? 120 : VAL) ))"
    [[ -n "$IDX" ]] && pactl set-sink-input-volume "$IDX" "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    ;;
  --app-mute)
    IDX="${2:-}"
    [[ -n "$IDX" ]] && pactl set-sink-input-mute "$IDX" toggle >/dev/null 2>&1 || true
    push_eww
    ;;
  --player-set|--player-step|--player-scroll|--player-mute)
    ACT="$1"
    VAL="${2:-}"
    if [[ "$ACT" == "--player-scroll" ]]; then
      ACT="--player-step"
      if [[ "$VAL" == "up" ]]; then VAL="+5"; else VAL="-5"; fi
    fi
    IFS=$'\t' read -r P_IDX P_VOL P_MUTED < <(
      python3 - <<'PY' 2>/dev/null || printf '\t\t\n'
import json, pathlib, subprocess

media_p = pathlib.Path("/tmp/waybar-shell-media.json")
player = ""
if media_p.exists():
    try:
        player = str(json.loads(media_p.read_text(encoding="utf-8")).get("player") or "").lower()
    except Exception:
        pass
pid = ""
if player:
    try:
        out = subprocess.check_output(
            ["gdbus", "call", "--session", "--dest", f"org.mpris.MediaPlayer2.{player}",
             "--object-path", "/org/freedesktop/DBus", "--method", "org.freedesktop.DBus.GetConnectionUnixProcessID",
             f"org.mpris.MediaPlayer2.{player}"],
            text=True, stderr=subprocess.DEVNULL, timeout=0.6
        )
        digits = "".join(c for c in out if c.isdigit())
        if digits:
            pid = digits
    except Exception:
        pass
try:
    inputs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sink-inputs"], text=True, stderr=subprocess.DEVNULL))
except Exception:
    inputs = []

base_tok = player.split(".")[0]
matched = None
for s in inputs:
    props = s.get("properties") or {}
    spid = str(props.get("application.process.id") or "")
    s_app = (str(props.get("application.name") or "") + " " + str(props.get("application.process.binary") or "")).lower()
    if pid and spid == pid:
        matched = s
        break
    if base_tok and (base_tok in s_app or ("chrom" in base_tok and "chrom" in s_app)):
        matched = s
if matched is None:
    print("\t\t")
else:
    vols = list((matched.get("volume") or {}).values())
    pct = 50
    if vols:
        try:
            pct = int(str(vols[0].get("value_percent", "50%")).rstrip("%").strip())
        except Exception:
            pct = 50
    print(f"{matched.get('index', '')}\t{pct}\t{'true' if matched.get('mute') else 'false'}")
PY
    )
    if [[ -n "$P_IDX" ]]; then
      if [[ "$ACT" == "--player-set" ]]; then
        V="${VAL%.*}"
        V="$(( V < 0 ? 0 : (V > 120 ? 120 : V) ))"
        pactl set-sink-input-volume "$P_IDX" "${V}%" >/dev/null 2>&1 || true
      elif [[ "$ACT" == "--player-step" ]]; then
        CUR_V="${P_VOL:-50}"
        STEP_NUM="${VAL#+}"
        V="$(( CUR_V + STEP_NUM ))"
        V="$(( V < 0 ? 0 : (V > 120 ? 120 : V) ))"
        pactl set-sink-input-volume "$P_IDX" "${V}%" >/dev/null 2>&1 || true
      elif [[ "$ACT" == "--player-mute" ]]; then
        pactl set-sink-input-mute "$P_IDX" toggle >/dev/null 2>&1 || true
      fi
      # Read back updated per-app stream level for Eww + /tmp/media-pill-state.json
      IFS=$'\t' read -r NEW_VOL NEW_MUTED < <(
        python3 - "$P_IDX" <<'PY' 2>/dev/null || printf '50\tfalse\n'
import json, pathlib, subprocess, sys
idx = int(sys.argv[1])
inputs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sink-inputs"], text=True, stderr=subprocess.DEVNULL))
vol, muted = 50, False
for s in inputs:
    if s.get("index") == idx:
        vols = list((s.get("volume") or {}).values())
        if vols:
            vol = int(str(vols[0].get("value_percent", "50%")).rstrip("%").strip())
        muted = bool(s.get("mute"))
        break
for p in (pathlib.Path("/tmp/media-pill-state.json"), pathlib.Path("/tmp/waybar-shell-media.json")):
    if p.exists():
        try:
            d = json.loads(p.read_text(encoding="utf-8"))
            d["app_volume"] = vol
            d["app_muted"] = muted
            tmp = p.with_suffix(".tmp")
            tmp.write_text(json.dumps(d, ensure_ascii=False), encoding="utf-8")
            tmp.replace(p)
        except Exception:
            pass
print(f"{vol}\t{'true' if muted else 'false'}")
PY
      )
      command -v eww >/dev/null 2>&1 && eww update app_volume="$NEW_VOL" app_muted="$NEW_MUTED" >/dev/null 2>&1 || true
      push_eww
    else
      # Graceful fallback to default sink when player has no active PipeWire stream
      case "$ACT" in
        --player-set)  exec "$0" --set "$VAL" ;;
        --player-step) exec "$0" --step "$VAL" ;;
        --player-mute) exec "$0" --toggle-mute ;;
      esac
    fi
    ;;
  --mic-app-vol)
    IDX="${2:-}"
    VAL="${3:-100}"
    VAL="$(( VAL < 0 ? 0 : (VAL > 100 ? 100 : VAL) ))"
    [[ -n "$IDX" ]] && pactl set-source-output-volume "$IDX" "${VAL}%" >/dev/null 2>&1 || true
    push_eww
    ;;
  --mic-app-mute)
    IDX="${2:-}"
    [[ -n "$IDX" ]] && pactl set-source-output-mute "$IDX" toggle >/dev/null 2>&1 || true
    push_eww
    ;;
  --set-sink)
    set_sink_and_move "${2:-}"
    push_eww
    ;;
  --set-source)
    set_source_and_move "${2:-}" || true
    push_eww
    "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
    ;;
  --fix-call-audio)
    fix_call_audio
    ;;
  --toggle-noise-cancel)
    toggle_noise_cancel
    ;;
  --bt-auto-restore)
    bt_auto_restore
    ;;
  --toggle-pin-app|--toggle-pin-call)
    MODE="${1#--toggle-pin-}" # app | call
    APP="${2:-}"
    if [[ -n "$APP" ]]; then
      python3 - "$SCRIPTS_DIR" "$MODE" "$APP" <<'PY'
import json, subprocess, sys
sdir, mode, app = sys.argv[1:4]
key = app.strip().lower()
sc = f"{sdir}/shell-config.py"
pins = json.loads(subprocess.check_output([sc, "--get", "audio.pinned_apps"], text=True) or "{}")
if not isinstance(pins, dict):
    pins = {}
entry = pins.get(key, {})
if not isinstance(entry, dict):
    entry = {}
field = "sink" if mode == "app" else "source"
if entry.get(field):
    entry.pop(field, None)
else:
    cmd = ["pactl", "get-default-sink" if mode == "app" else "get-default-source"]
    val = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL).strip()
    if val and not (mode == "call" and ".monitor" in val):
        entry[field] = val
if entry:
    pins[key] = entry
else:
    pins.pop(key, None)
subprocess.run([sc, "--set-json", "audio.pinned_apps", json.dumps(pins)], stdout=subprocess.DEVNULL)
PY
      push_eww
    fi
    ;;
esac
