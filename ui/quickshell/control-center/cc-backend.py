#!/usr/bin/env python3
"""Unified system-owner adapter for Milkyway v8 Quickshell Control Center, Notifications & Media."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True

REPO_DIR = Path(__file__).resolve().parents[3]
SCRIPTS_DIR = REPO_DIR / "scripts"
EWW_SCRIPTS = REPO_DIR / "eww" / "scripts"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell"

if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

try:
    import bus_client as _bus
except Exception:
    _bus = None

OTP_RE = re.compile(r"\b(?:OTP|code|pin|verification)\D{0,12}(\d{4,8})\b|\b(\d{6})\b", re.I)
URL_RE = re.compile(r"https?://[^\s<>\"')]+", re.I)


def run_out(cmd: list[str], timeout: float = 1.5) -> str:
    try:
        return subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True, timeout=timeout).strip()
    except Exception:
        return ""


def get_connectivity() -> dict:
    wifi_on = False
    ssid = ""
    if shutil.which("nmcli"):
        wifi_on = run_out(["nmcli", "radio", "wifi"]).lower() == "enabled"
        active = run_out(["nmcli", "-t", "-f", "TYPE,NAME", "connection", "show", "--active"])
        for line in active.splitlines():
            if line.startswith("802-11-wireless:"):
                ssid = line.split(":", 1)[1].strip()
                break
    bt_on = False
    bt_dev = ""
    if shutil.which("bluetoothctl"):
        info = run_out(["bluetoothctl", "show"])
        bt_on = "Powered: yes" in info
        devs = run_out(["bluetoothctl", "devices", "Connected"])
        if devs:
            parts = devs.splitlines()[0].split(None, 2)
            bt_dev = parts[2] if len(parts) > 2 else parts[-1]
    return {"wifiEnabled": wifi_on, "ssid": ssid, "btEnabled": bt_on, "btDevice": bt_dev}


def get_audio() -> dict:
    vol = 50
    muted = False
    mic_muted = False
    sink_desc = "Default Output"
    if shutil.which("wpctl"):
        raw = run_out(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
        m = re.search(r"Volume:\s*([0-9.]+)", raw)
        if m:
            vol = max(0, min(150, int(round(float(m.group(1)) * 100))))
        muted = "[MUTED]" in raw
        mraw = run_out(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"])
        mic_muted = "[MUTED]" in mraw
    elif shutil.which("pamixer"):
        v = run_out(["pamixer", "--get-volume"])
        if v.isdigit():
            vol = int(v)
        muted = run_out(["pamixer", "--get-mute"]) == "true"

    if shutil.which("pactl"):
        def_sink = run_out(["pactl", "get-default-sink"])
        if def_sink:
            sinks_raw = run_out(["pactl", "-f", "json", "list", "sinks"])
            try:
                for s in json.loads(sinks_raw):
                    if s.get("name") == def_sink:
                        sink_desc = s.get("description") or def_sink
                        break
            except Exception:
                sink_desc = def_sink

    apps = []
    if shutil.which("pactl"):
        raw_si = run_out(["pactl", "-f", "json", "list", "sink-inputs"])
        try:
            for item in json.loads(raw_si)[:6]:
                props = item.get("properties", {}) or {}
                app_name = props.get("application.name") or props.get("media.name") or "App"
                vols = item.get("volume", {}) or {}
                pct = 100
                for vobj in vols.values():
                    vp = vobj.get("value_percent", "")
                    if vp.endswith("%") and vp[:-1].isdigit():
                        pct = int(vp[:-1])
                        break
                apps.append({"index": int(item.get("index", 0)), "name": str(app_name), "volume": pct, "muted": bool(item.get("mute", False))})
        except Exception:
            pass
    return {"volume": vol, "muted": muted, "micMuted": mic_muted, "sinkDesc": sink_desc, "apps": apps}


def get_display() -> dict:
    bright = 70
    if shutil.which("brightnessctl"):
        cur = run_out(["brightnessctl", "g"])
        mx = run_out(["brightnessctl", "m"])
        if cur.isdigit() and mx.isdigit() and int(mx) > 0:
            bright = max(1, min(100, int(round(int(cur) * 100.0 / int(mx)))))
    mon_label = "Display"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        try:
            mons = json.loads(run_out(["hyprctl", "monitors", "-j"]) or "[]")
            foc = next((m for m in mons if m.get("focused")), mons[0] if mons else None)
            if foc:
                mon_label = f"{foc.get('name', 'DP')} · {foc.get('width', 0)}x{foc.get('height', 0)}@{int(round(foc.get('refreshRate', 60)))}Hz"
        except Exception:
            pass
    night = bool(run_out(["pgrep", "-x", "hyprsunset"]))
    return {"brightness": bright, "monitorLabel": mon_label, "nightLight": night}


def get_performance_and_power() -> tuple[dict, dict]:
    telem = _bus.telemetry(history=False) if _bus else None
    state = _bus.get_state() if _bus else None
    if not isinstance(telem, dict) or not telem:
        telem = (state or {}).get("telemetry", {}) if isinstance(state, dict) else {}
    pwr = (state or {}).get("power", {}) if isinstance(state, dict) else {}
    if not isinstance(pwr, dict) or "present" not in pwr:
        rust_bin = REPO_DIR / "core" / "target" / "release" / "milkywayd"
        if rust_bin.is_file():
            try:
                res = json.loads(run_out([str(rust_bin), "--telemetry"], timeout=1.0) or "{}")
                telem = res.get("telemetry", telem)
                pwr = res.get("power", pwr)
            except Exception:
                pass
    profile = run_out(["powerprofilesctl", "get"]) or "balanced"
    if isinstance(pwr, dict):
        pwr = dict(pwr)
        pwr["profile"] = profile
    return (telem if isinstance(telem, dict) else {}), (pwr if isinstance(pwr, dict) else {})


def get_focus() -> dict:
    dnd = False
    if os.environ.get("DBUS_SESSION_BUS_ADDRESS") and shutil.which("swaync-client"):
        dnd = run_out(["swaync-client", "-D"], timeout=0.4) == "true"
    caffeine_pid = Path("/tmp/waybar-shell-caffeine.pid")
    caffeine = False
    if caffeine_pid.exists():
        try:
            os.kill(int(caffeine_pid.read_text().strip()), 0)
            caffeine = True
        except Exception:
            caffeine = False
    rec = bool(run_out(["pgrep", "-x", "wf-recorder"]) or run_out(["pgrep", "-x", "wl-screenrec"]))
    priv_file = CACHE_DIR / "meeting-privacy"
    privacy = priv_file.exists() and priv_file.read_text(encoding="utf-8", errors="ignore").strip() in ("1", "true", "on", "manual")
    return {"dnd": dnd, "caffeine": caffeine, "recording": rec, "privacy": privacy}


def get_notifications() -> dict:
    dnd = get_focus()["dnd"]
    hist_p = CACHE_DIR / "notifications.json"
    items = []
    try:
        raw = json.loads(hist_p.read_text(encoding="utf-8")) if hist_p.exists() else []
        if isinstance(raw, list):
            for it in raw[:30]:
                if not isinstance(it, dict):
                    continue
                body = str(it.get("body", ""))
                summary = str(it.get("summary", ""))
                txt = f"{summary} {body}"
                otp_m = OTP_RE.search(txt)
                url_m = URL_RE.search(txt)
                items.append({
                    "id": str(it.get("id", "")),
                    "app": str(it.get("app", "System")),
                    "summary": summary,
                    "body": body,
                    "urgency": str(it.get("urgency", "normal")),
                    "time": str(it.get("time", "")),
                    "otp": (otp_m.group(1) or otp_m.group(2)) if otp_m else "",
                    "url": url_m.group(0) if url_m else "",
                })
    except Exception:
        pass
    return {"count": len(items), "dnd": dnd, "items": items}


def get_media() -> dict:
    if not shutil.which("playerctl"):
        return {"active": False, "title": "Nothing Playing", "artist": "", "status": "Stopped", "position": 0, "duration": 1, "artUrl": ""}
    status = run_out(["playerctl", "status"]) or "Stopped"
    title = run_out(["playerctl", "metadata", "xesam:title"]) or "Nothing Playing"
    artist = run_out(["playerctl", "metadata", "xesam:artist"]) or ""
    art = run_out(["playerctl", "metadata", "mpris:artUrl"]) or ""
    pos_s = run_out(["playerctl", "position"])
    len_us = run_out(["playerctl", "metadata", "mpris:length"])
    try:
        pos = int(float(pos_s or 0))
    except Exception:
        pos = 0
    try:
        dur = max(1, int(float(len_us or 1_000_000) / 1_000_000))
    except Exception:
        dur = 1
    return {
        "active": status in ("Playing", "Paused") and title != "Nothing Playing",
        "title": title,
        "artist": artist,
        "status": status,
        "playing": status == "Playing",
        "position": pos,
        "duration": dur,
        "artUrl": art,
    }


def handle_action(args: list[str]) -> dict:
    if not args:
        return {"ok": False, "error": "missing action"}
    act = args[0]
    val = args[1] if len(args) > 1 else ""
    extra = args[2] if len(args) > 2 else ""

    if act == "set-volume" and val:
        pct = max(0, min(150, int(float(val))))
        if shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{pct}%"], check=False)
    elif act == "toggle-mute":
        if shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)
    elif act == "toggle-mic-mute":
        if shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], check=False)
    elif act == "set-app-volume" and val and extra:
        subprocess.run(["pactl", "set-sink-input-volume", str(int(val)), f"{max(0, min(150, int(float(extra))))}%"], check=False)
    elif act == "set-brightness" and val and shutil.which("brightnessctl"):
        subprocess.run(["brightnessctl", "s", f"{max(1, min(100, int(float(val))))}%"], check=False)
    elif act == "toggle-wifi" and shutil.which("nmcli"):
        cur = run_out(["nmcli", "radio", "wifi"]).lower() == "enabled"
        subprocess.run(["nmcli", "radio", "wifi", "off" if cur else "on"], check=False)
    elif act == "toggle-bt" and shutil.which("bluetoothctl"):
        cur = "Powered: yes" in run_out(["bluetoothctl", "show"])
        subprocess.run(["bluetoothctl", "power", "off" if cur else "on"], check=False)
    elif act == "set-power-profile" and val in ("power-saver", "balanced", "performance") and shutil.which("powerprofilesctl"):
        subprocess.run(["powerprofilesctl", "set", val], check=False)
    elif act == "toggle-dnd":
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--toggle-dnd"], check=False)
    elif act == "toggle-caffeine":
        subprocess.run([str(EWW_SCRIPTS / "quicksettings.sh"), "--toggle-caffeine"], check=False)
    elif act == "toggle-privacy":
        subprocess.run([str(EWW_SCRIPTS / "privacy.sh"), "--toggle-meeting"], check=False)
    elif act == "toggle-night-light":
        subprocess.run([str(EWW_SCRIPTS / "quicksettings.sh"), "--toggle-night-light"], check=False)
    elif act == "toggle-record":
        subprocess.run([str(EWW_SCRIPTS / "quicksettings.sh"), "--toggle-record"], check=False)
    elif act == "clear-notifs":
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--clear"], check=False)
    elif act == "dismiss-notif" and val:
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--dismiss", val], check=False)
    elif act == "copy" and val and shutil.which("wl-copy"):
        subprocess.Popen(["wl-copy"], stdin=subprocess.PIPE).communicate(val.encode("utf-8"))
    elif act == "open-url" and val.startswith(("http://", "https://")) and shutil.which("xdg-open"):
        subprocess.Popen(["xdg-open", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "media-play-pause" and shutil.which("playerctl"):
        subprocess.run(["playerctl", "play-pause"], check=False)
    elif act == "media-next" and shutil.which("playerctl"):
        subprocess.run(["playerctl", "next"], check=False)
    elif act == "media-prev" and shutil.which("playerctl"):
        subprocess.run(["playerctl", "previous"], check=False)
    elif act == "media-seek" and val and shutil.which("playerctl"):
        subprocess.run(["playerctl", "position", str(max(0, int(float(val))))], check=False)
    else:
        return {"ok": False, "error": f"unknown action {act}"}
    return {"ok": True, "action": act}


def build_snapshot() -> dict:
    telem, power = get_performance_and_power()
    return {
        "ts": time.time(),
        "connectivity": get_connectivity(),
        "audio": get_audio(),
        "display": get_display(),
        "performance": telem,
        "power": power,
        "focus": get_focus(),
        "notifications": get_notifications(),
        "media": get_media(),
    }


def main() -> None:
    args = sys.argv[1:]
    cmd = args[0] if args else "--snapshot"
    if cmd == "--snapshot":
        print(json.dumps(build_snapshot(), ensure_ascii=False))
    elif cmd == "--action":
        res = handle_action(args[1:])
        print(json.dumps(res, ensure_ascii=False))
    else:
        print("Usage: cc-backend.py [--snapshot | --action <name> [args...]]", file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
