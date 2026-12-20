#!/usr/bin/env bash
# privacy.sh — Meeting & Screen-Share Privacy Guard, PipeWire hardware/share detection, auto-DND, and Hyprland no_screen_share redaction.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"

MEETING_FILE="$STATE_DIR/meeting-privacy"
AUTO_SHARE_FILE="$STATE_DIR/share-auto-privacy"
PREV_DND_FILE="$STATE_DIR/privacy-prev-dnd"
REVEAL_FILE="$STATE_DIR/privacy-reveal"
REDACTED_FILE="$STATE_DIR/redacted-windows.json"

[[ -f "$REDACTED_FILE" ]] || echo "[]" > "$REDACTED_FILE"

set_swaync_dnd() {
  local state="$1" # "true" or "false"
  command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1 || return 0
  if [[ "$state" == "true" ]]; then
    swaync-client -dn -sw >/dev/null 2>&1 || true
  else
    swaync-client -df -sw >/dev/null 2>&1 || true
  fi
}

get_swaync_dnd() {
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    local out
    out="$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)"
    [[ "$out" == "true" ]] && echo "true" || echo "false"
  else
    echo "false"
  fi
}

signal_notif_bar() {
  local pid_file="${XDG_RUNTIME_DIR:-/tmp}/waybar-notif-bar.pid"
  if [[ -f "$pid_file" ]]; then
    local pid
    pid="$(<"$pid_file")"
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill -USR1 "$pid" 2>/dev/null || true
    fi
  fi
}

probe_json() {
  python3 - "$SCRIPTS_DIR" "$STATE_DIR" <<'PY'
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

scripts_dir = Path(sys.argv[1])
state_dir = Path(sys.argv[2])

def read_bool_file(p: Path) -> bool:
    try:
        return p.read_text(encoding="utf-8").strip() in ("1", "true", "on", "manual")
    except Exception:
        return False

def load_cfg() -> dict:
    try:
        out = subprocess.check_output([str(scripts_dir / "shell-config.py")], text=True, stderr=subprocess.DEVNULL, timeout=2)
        return json.loads(out).get("privacy", {})
    except Exception:
        return {}

priv_cfg = load_cfg()
shield_enabled = bool(priv_cfg.get("shield_previews", True))
auto_on_share = bool(priv_cfg.get("auto_meeting_on_share", True))
auto_close = bool(priv_cfg.get("auto_close_popups", True))

manual_meeting = read_bool_file(state_dir / "meeting-privacy")
auto_share_active = read_bool_file(state_dir / "share-auto-privacy")
reveal_override = read_bool_file(state_dir / "privacy-reveal")

sharing = False
share_apps: list[str] = []
cam = False
cam_apps: list[str] = []
mic = False
mic_muted = False
mic_apps: list[str] = []
loopback_warning = False

# 1. Local screen recorders
for rec_bin in ("wf-recorder", "wl-screenrec"):
    if subprocess.run(["pgrep", "-x", rec_bin], stdout=subprocess.DEVNULL).returncode == 0:
        sharing = True
        if rec_bin not in share_apps:
            share_apps.append(rec_bin)

# 1b. Direct V4L2 /dev/video* open handle detection (catches native apps bypassing PipeWire V4L2)
if shutil.which("fuser"):
    vdevs = [str(p) for p in Path("/dev").glob("video*")]
    if vdevs:
        try:
            fp = subprocess.run(["fuser"] + vdevs, capture_output=True, text=True, timeout=1.5)
            pids = set(fp.stdout.split())
            if pids:
                cam = True
                for pid_s in list(pids)[:4]:
                    try:
                        cname = Path(f"/proc/{pid_s}/comm").read_text(encoding="utf-8").strip()
                        if cname and cname not in cam_apps:
                            cam_apps.append(cname)
                    except Exception:
                        pass
        except Exception:
            pass

# 2. PipeWire nodes & links for ScreenCast and Camera (V4L2)
if shutil.which("pw-dump"):
    try:
        objs = json.loads(subprocess.check_output(["pw-dump"], text=True, stderr=subprocess.DEVNULL, timeout=2))
        nodes = {}
        links = []
        clients = {}
        for o in objs:
            t = o.get("type")
            if t == "PipeWire:Interface:Node":
                nodes[o.get("id")] = o
            elif t == "PipeWire:Interface:Link":
                links.append(o)
            elif t == "PipeWire:Interface:Client":
                clients[o.get("id")] = o.get("info", {}).get("props", {})

        def friendly_node_app(node_obj: dict) -> str:
            props = node_obj.get("info", {}).get("props", {})
            cid = props.get("client.id")
            cprops = clients.get(cid, {}) if cid is not None else {}
            app = (
                props.get("application.name")
                or cprops.get("application.name")
                or props.get("application.process.binary")
                or cprops.get("application.process.binary")
                or props.get("media.name")
                or props.get("node.description")
                or props.get("node.name")
                or "App"
            )
            return str(app).strip()

        v4l2_node_ids = set()
        for nid, o in nodes.items():
            info = o.get("info", {})
            props = info.get("props", {})
            mc = str(props.get("media.class", ""))
            nname = str(props.get("node.name", ""))
            mname = str(props.get("media.name", ""))
            state = str(info.get("state", ""))

            if nname.startswith("v4l2_input") or "v4l2" in str(props.get("device.api", "")):
                v4l2_node_ids.add(nid)
                if state == "running":
                    cam = True

            if mc in ("Video/Source", "Stream/Input/Video") and not nname.startswith("v4l2_input"):
                is_xdph = (
                    "xdph" in nname.lower()
                    or "screencast" in nname.lower()
                    or "screencast" in mname.lower()
                    or "desktop-portal" in str(props.get("application.process.binary", "")).lower()
                )
                if is_xdph or state == "running":
                    if mc == "Stream/Input/Video" and state != "running":
                        continue
                    sharing = True
                    app = friendly_node_app(o)
                    if app and app not in share_apps and "portal" not in app.lower():
                        share_apps.append(app)
                    elif is_xdph and "Screen Share" not in share_apps and not share_apps:
                        share_apps.append("Screen Share")

        # Map linked clients when camera or xdph shares via links
        if cam or sharing:
            for lk in links:
                li = lk.get("info", {})
                out_nid = li.get("output-node-id")
                in_nid = li.get("input-node-id")
                if out_nid in v4l2_node_ids and in_nid in nodes:
                    app = friendly_node_app(nodes[in_nid])
                    if app and app not in cam_apps:
                        cam_apps.append(app)
    except Exception:
        pass

# Fallback V4L2 direct capture check (excluding pipewire/wireplumber)
if not cam and shutil.which("lsof"):
    try:
        devs = [str(p) for p in Path("/dev").glob("video*")]
        if devs:
            out = subprocess.check_output(["lsof", "-F", "c", "--", *devs], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
            for line in out.splitlines():
                if line.startswith("c"):
                    proc = line[1:].strip()
                    if proc and proc.lower() not in ("pipewire", "wireplumber", "xdg-desktop-por"):
                        cam = True
                        if proc not in cam_apps:
                            cam_apps.append(proc)
    except Exception:
        pass

# 3. Real Microphone Streams (excluding .monitor loopback & visualizers)
if shutil.which("pactl"):
    try:
        def_src = subprocess.check_output(["pactl", "get-default-source"], text=True, stderr=subprocess.DEVNULL, timeout=1.5).strip()
        sources = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sources"], text=True, stderr=subprocess.DEVNULL, timeout=1.5))
        src_by_idx = {}
        for s in sources:
            sname = str(s.get("name", ""))
            is_mon = (".monitor" in sname) or (s.get("monitor_source_name") is not None)
            src_by_idx[s.get("index")] = {"name": sname, "is_monitor": is_mon}
            if sname == def_src:
                mic_muted = bool(s.get("mute", False))
                if is_mon:
                    loopback_warning = True

        src_outputs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "source-outputs"], text=True, stderr=subprocess.DEVNULL, timeout=1.5))
        ignored = {"cava", "easyeffects", "pulseeffects", "pavucontrol", "peak detect"}
        for so in src_outputs:
            props = so.get("properties", {})
            raw_app = str(props.get("application.name") or props.get("media.name") or "")
            bin_name = str(props.get("application.process.binary") or "")
            check_low = f"{raw_app} {bin_name}".lower()
            if any(ig in check_low for ig in ignored):
                continue
            smeta = src_by_idx.get(so.get("source"), {})
            if smeta.get("is_monitor"):
                continue
            if "monitor" in str(props.get("media.name", "")).lower() and not raw_app:
                continue
            mic = True
            friendly = raw_app or bin_name or "App"
            if "webrtc" in raw_app.lower() and bin_name:
                friendly = bin_name.capitalize()
            if friendly not in mic_apps:
                mic_apps.append(friendly)
    except Exception:
        pass

# 4. Active window & redacted windows tracking
redacted_addrs = []
try:
    raw_red = json.loads((state_dir / "redacted-windows.json").read_text(encoding="utf-8"))
    if isinstance(raw_red, list):
        redacted_addrs = [str(x) for x in raw_red]
except Exception:
    redacted_addrs = []

redact_active = False
if shutil.which("hyprctl"):
    try:
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=1.5))
        live_addrs = {str(c.get("address", "")) for c in clients}
        cleaned = [a for a in redacted_addrs if a in live_addrs]
        if cleaned != redacted_addrs:
            redacted_addrs = cleaned
            (state_dir / "redacted-windows.json").write_text(json.dumps(redacted_addrs), encoding="utf-8")
        aw = json.loads(subprocess.check_output(["hyprctl", "activewindow", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=1.5))
        aw_addr = str(aw.get("address", ""))
        if aw_addr:
            prop = subprocess.check_output(["hyprctl", "getprop", f"address:{aw_addr}", "no_screen_share"], text=True, stderr=subprocess.DEVNULL, timeout=1.5).strip().lower()
            redact_active = (prop == "true")
            if redact_active and aw_addr not in redacted_addrs:
                redacted_addrs.append(aw_addr)
                (state_dir / "redacted-windows.json").write_text(json.dumps(redacted_addrs), encoding="utf-8")
            elif not redact_active and aw_addr in redacted_addrs:
                redacted_addrs = [a for a in redacted_addrs if a != aw_addr]
                (state_dir / "redacted-windows.json").write_text(json.dumps(redacted_addrs), encoding="utf-8")
    except Exception:
        pass

meeting_mode = manual_meeting or (auto_share_active and sharing)
shielded = (meeting_mode or sharing) and shield_enabled and not reveal_override

parts = []
if sharing:
    parts.append(f"Share ({', '.join(share_apps[:2])})" if share_apps else "Screen Share")
if cam:
    parts.append(f"Cam ({', '.join(cam_apps[:2])})" if cam_apps else "Camera")
if mic:
    parts.append(f"Mic ({'Muted' if mic_muted else 'Live'})")
if meeting_mode and not sharing:
    parts.append("Meeting Shield")

print(json.dumps({
    "sharing": sharing,
    "share_apps": share_apps,
    "cam": cam,
    "cam_apps": cam_apps,
    "mic": mic,
    "mic_muted": mic_muted,
    "mic_apps": mic_apps,
    "loopback_warning": loopback_warning,
    "manual_meeting": manual_meeting,
    "auto_share_active": auto_share_active,
    "meeting_mode": meeting_mode,
    "shielded": shielded,
    "reveal_override": reveal_override,
    "redact_active": redact_active,
    "redact_count": len(redacted_addrs),
    "auto_on_share": auto_on_share,
    "auto_close": auto_close,
    "summary": " · ".join(parts) if parts else "Idle",
}, ensure_ascii=False))
PY
}

push_eww() {
  local data
  data="${1:-$(probe_json)}"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  python3 - "$data" <<'PY'
import json, subprocess, sys
d = json.loads(sys.argv[1])
apps = []
for a in d.get("share_apps", []) + d.get("cam_apps", []) + d.get("mic_apps", []):
    if a not in apps:
        apps.append(a)
subprocess.Popen([
    "eww", "update",
    f"priv_meeting_mode={str(bool(d.get('meeting_mode'))).lower()}",
    f"priv_sharing={str(bool(d.get('sharing'))).lower()}",
    f"priv_cam={str(bool(d.get('cam'))).lower()}",
    f"priv_mic={str(bool(d.get('mic'))).lower()}",
    f"priv_mic_muted={str(bool(d.get('mic_muted'))).lower()}",
    f"priv_shielded={str(bool(d.get('shielded'))).lower()}",
    f"priv_redact_active={str(bool(d.get('redact_active'))).lower()}",
    f"priv_redact_count={int(d.get('redact_count', 0))}",
    f"priv_summary={d.get('summary', 'Idle')}",
    f"priv_call_apps={', '.join(apps)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

sync_auto() {
  local data sharing auto_on_share auto_close manual_meeting auto_active
  data="$(probe_json)"
  sharing="$(jq -r '.sharing' <<<"$data")"
  auto_on_share="$(jq -r '.auto_on_share' <<<"$data")"
  auto_close="$(jq -r '.auto_close' <<<"$data")"
  manual_meeting="$(jq -r '.manual_meeting' <<<"$data")"
  auto_active="$(jq -r '.auto_share_active' <<<"$data")"

  if [[ "$sharing" == "true" && "$auto_on_share" == "true" && "$auto_active" != "true" ]]; then
    echo "1" > "$AUTO_SHARE_FILE"
    rm -f "$REVEAL_FILE"
    if [[ "$manual_meeting" != "true" ]]; then
      get_swaync_dnd > "$PREV_DND_FILE"
      set_swaync_dnd "true"
    fi
    if [[ "$auto_close" == "true" ]]; then
      "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    fi
    "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
    data="$(probe_json)"
  elif [[ "$sharing" != "true" && "$auto_active" == "true" ]]; then
    rm -f "$AUTO_SHARE_FILE" "$REVEAL_FILE"
    if [[ "$manual_meeting" != "true" ]]; then
      local prev="false"
      [[ -f "$PREV_DND_FILE" ]] && prev="$(<"$PREV_DND_FILE")"
      rm -f "$PREV_DND_FILE"
      set_swaync_dnd "$prev"
    fi
    "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
    data="$(probe_json)"
  fi

  push_eww "$data"
  printf '%s\n' "$data"
}

toggle_window_redact() {
  local addr="${1:-}"
  if [[ -z "$addr" ]]; then
    addr="$(hyprctl activewindow -j 2>/dev/null | jq -r '.address // empty' || true)"
  fi
  [[ -n "$addr" ]] || exit 0

  local cur next_val
  cur="$(hyprctl getprop "address:$addr" no_screen_share 2>/dev/null || echo false)"
  if [[ "$cur" == "true" ]]; then
    next_val="0"
  else
    next_val="1"
  fi

  local res
  res="$(hyprctl eval "hl.dispatch(hl.dsp.window.set_prop({ prop = 'no_screen_share', value = '${next_val}', window = 'address:${addr}' }))" 2>/dev/null || true)"
  if [[ "$res" != "ok" ]]; then
    hyprctl setprop "address:$addr" no_screen_share "$next_val" >/dev/null 2>&1 || true
  fi

  local after
  after="$(hyprctl getprop "address:$addr" no_screen_share 2>/dev/null || echo false)"
  python3 - "$REDACTED_FILE" "$addr" "$after" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
addr = sys.argv[2]
on = sys.argv[3].strip().lower() == "true"
try:
    arr = json.loads(p.read_text(encoding="utf-8"))
    if not isinstance(arr, list):
        arr = []
except Exception:
    arr = []
if on and addr not in arr:
    arr.append(addr)
elif not on:
    arr = [x for x in arr if x != addr]
p.write_text(json.dumps(arr), encoding="utf-8")
PY

  local data
  data="$(probe_json)"
  push_eww "$data"
  "$SCRIPTS_DIR/overview.sh" --refresh >/dev/null 2>&1 || true
  echo "$after"
}

sync_hypr_rules() {
  local enabled
  enabled="$("$SCRIPTS_DIR/shell-config.py" --get privacy.redact_sensitive_apps 2>/dev/null || echo true)"
  [[ "$enabled" == "true" ]] || return 0
  command -v hyprctl >/dev/null 2>&1 || return 0
  python3 - "$SCRIPTS_DIR" <<'PY'
import json, re, subprocess, sys
scripts_dir = sys.argv[1]
try:
    apps = json.loads(subprocess.check_output([f"{scripts_dir}/shell-config.py", "--get", "privacy.redact_apps"], text=True))
    if not isinstance(apps, list):
        apps = []
except Exception:
    apps = []
escaped = [re.escape(str(a)) if ".*" not in str(a) else str(a) for a in apps if str(a).strip()]
regex = "^(" + "|".join(escaped) + ")$" if escaped else "^__nevermatch__$"
lua = f"""
  hl.window_rule({{
    name = "milkyway-privacy-secrets",
    match = {{ class = {json.dumps(regex)} }},
    no_screen_share = true,
  }})
  hl.window_rule({{
    name = "milkyway-privacy-tagged",
    match = {{ tag = "^private$" }},
    no_screen_share = true,
  }})
"""
subprocess.run(["hyprctl", "eval", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

edit_redact_apps() {
  local op="$1"
  local cls="${2:-}"
  if [[ "$op" == "add-active" ]]; then
    cls="$(hyprctl activewindow -j 2>/dev/null | jq -r '.class // .initialClass // empty' || true)"
  fi
  cls="$(echo "$cls" | tr -d '\r\n' | xargs)"
  [[ -n "$cls" ]] || return 0
  python3 - "$SCRIPTS_DIR" "$op" "$cls" <<'PY'
import json, subprocess, sys
sdir, op, cls = sys.argv[1:4]
apps = json.loads(subprocess.check_output([f"{sdir}/shell-config.py", "--get", "privacy.redact_apps"], text=True))
if not isinstance(apps, list):
    apps = []
if op in ("add", "add-active") and cls not in apps:
    apps.append(cls)
elif op == "del":
    apps = [a for a in apps if a != cls]
subprocess.run([f"{sdir}/shell-config.py", "--set-json", "privacy.redact_apps", json.dumps(apps)], stdout=subprocess.DEVNULL)
PY
  sync_hypr_rules
  "$SCRIPTS_DIR/settings-ui.sh" --refresh >/dev/null 2>&1 || true
}

case "${1:-}" in
  --status-json|--probe)
    probe_json
    ;;
  --refresh)
    sync_auto >/dev/null
    ;;
  --sync-rules)
    sync_hypr_rules
    ;;
  --is-sharing)
    data="$(probe_json)"
    [[ "$(jq -r '.sharing or .meeting_mode' <<<"$data")" == "true" ]] && exit 0 || exit 1
    ;;
  --bar-pill)
    data="$(sync_auto)"
    python3 - "$data" <<'PY'
import html, json, sys

d = json.loads(sys.argv[1])
sharing = d.get("sharing", False)
cam = d.get("cam", False)
mic = d.get("mic", False)
mic_muted = d.get("mic_muted", False)
meeting = d.get("meeting_mode", False)
loopback = d.get("loopback_warning", False)
redacts = int(d.get("redact_count", 0))

if not (sharing or cam or mic or meeting or (loopback and (mic or sharing))):
    raise SystemExit(0)

if loopback and (mic or sharing):
    text = "⚠ Mic Loopback"
    cls = "privacy-warn"
elif sharing:
    if mic:
        text = "󰍹  Sharing · 󰍭 Muted" if mic_muted else "󰍹  Sharing · 󰍬 Live"
    elif meeting:
        text = "󰍹  Sharing · 󰒙 Shield"
    else:
        text = "󰍹  Sharing"
    cls = "privacy-share"
elif cam:
    if mic:
        text = "󰄀  Cam · 󰍭 Muted" if mic_muted else "󰄀  Cam · 󰍬 Live"
    else:
        text = "󰄀  Cam Active"
    cls = "privacy-cam"
elif mic:
    if mic_muted:
        text = "󰍭  Mic Muted"
        cls = "privacy-muted"
    else:
        text = "󰍬  Mic Live"
        cls = "privacy-mic"
else:
    text = "󰒙  Meeting Shield"
    cls = "privacy-shield"

lines = ["<b>Meeting &amp; Share Privacy</b>"]
if sharing:
    apps = ", ".join(d.get("share_apps") or ["Screen Share"])
    lines.append(f"󰍹 Sharing: <b>{html.escape(apps)}</b>")
if cam:
    apps = ", ".join(d.get("cam_apps") or ["Active"])
    lines.append(f"󰄀 Camera: <b>{html.escape(apps)}</b>")
if mic:
    apps = ", ".join(d.get("mic_apps") or ["Active"])
    state = "Muted" if mic_muted else "Live"
    lines.append(f"󰍬 Microphone ({state}): <b>{html.escape(apps)}</b>")
if loopback:
    lines.append("<span color='#f38ba8'>⚠ Default source is a monitor loopback! Open Audio -> Fix Call Audio</span>")
lines.append(f"󰒙 Meeting Shield (DND + Redact): <b>{'On' if meeting else 'Off'}</b>")
if redacts > 0:
    lines.append(f"󰈉 Redacted Windows: <b>{redacts}</b>")
lines.append("")
lines.append("<span alpha='70%'>Left: Meeting Shield · Right: Mute Mic · Middle: Hide Window</span>")

print(json.dumps({"text": text, "class": cls, "tooltip": "\n".join(lines)}, ensure_ascii=False))
PY
    ;;
  --toggle-meeting)
    if [[ -f "$MEETING_FILE" && "$(<"$MEETING_FILE")" == "manual" ]]; then
      rm -f "$MEETING_FILE" "$REVEAL_FILE"
      local_prev="false"
      [[ -f "$PREV_DND_FILE" ]] && local_prev="$(<"$PREV_DND_FILE")"
      rm -f "$PREV_DND_FILE"
      # Only restore DND if screen share isn't actively holding auto-privacy
      if [[ ! -f "$AUTO_SHARE_FILE" ]]; then
        set_swaync_dnd "$local_prev"
      fi
    else
      if [[ ! -f "$PREV_DND_FILE" ]]; then
        get_swaync_dnd > "$PREV_DND_FILE"
      fi
      echo "manual" > "$MEETING_FILE"
      rm -f "$REVEAL_FILE"
      set_swaync_dnd "true"
      "$SCRIPTS_DIR/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    fi
    "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
    sync_auto >/dev/null
    ;;
  --meeting-on)
    if [[ ! -f "$MEETING_FILE" || "$(<"$MEETING_FILE")" != "manual" ]]; then
      if [[ ! -f "$PREV_DND_FILE" ]]; then
        get_swaync_dnd > "$PREV_DND_FILE"
      fi
      echo "manual" > "$MEETING_FILE"
      rm -f "$REVEAL_FILE"
      set_swaync_dnd "true"
      "$SCRIPTS_DIR/notifications.sh" --refresh >/dev/null 2>&1 || true
      sync_auto >/dev/null
    fi
    ;;
  --toggle-reveal)
    if [[ -f "$REVEAL_FILE" ]]; then
      rm -f "$REVEAL_FILE"
    else
      echo "1" > "$REVEAL_FILE"
    fi
    data="$(probe_json)"
    push_eww "$data"
    ;;
  --redact-active)
    toggle_window_redact ""
    ;;
  --redact-window)
    toggle_window_redact "${2:-}"
    ;;
  --add-active-app)
    edit_redact_apps add-active ""
    ;;
  --add-redact-app)
    edit_redact_apps add "${2:-}"
    ;;
  --del-redact-app)
    edit_redact_apps del "${2:-}"
    ;;
esac
