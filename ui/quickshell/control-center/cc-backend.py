#!/usr/bin/env python3
"""Unified system-owner adapter for Milkyway v9 Quickshell Control Center, Notifications & Media."""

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


def run_out(cmd: list[str], timeout: float = 1.4) -> str:
    try:
        return subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True, timeout=timeout).strip()
    except Exception:
        return ""


def get_connectivity() -> dict:
    wifi_on = False
    ssid = ""
    vpn_active = False
    vpn_name = ""
    wifi_list: list[dict] = []
    if shutil.which("nmcli"):
        wifi_on = run_out(["nmcli", "radio", "wifi"]).lower() == "enabled"
        active = run_out(["nmcli", "-t", "-f", "TYPE,NAME", "connection", "show", "--active"])
        for line in active.splitlines():
            parts = line.split(":", 1)
            if len(parts) < 2:
                continue
            ctype, cname = parts[0].strip(), parts[1].strip()
            if ctype == "802-11-wireless" and not ssid:
                ssid = cname
            elif ctype in ("vpn", "wireguard", "tun"):
                vpn_active = True
                vpn_name = cname
        if wifi_on:
            raw_nets = run_out(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL", "dev", "wifi", "list", "--rescan", "no"], timeout=1.0)
            seen_s: set[str] = set()
            for line in raw_nets.splitlines():
                ps = line.split(":", 2)
                if len(ps) < 3:
                    continue
                in_use, n_ssid, sig = ps[0].strip() == "*", ps[1].strip(), ps[2].strip()
                if not n_ssid or n_ssid in seen_s:
                    continue
                seen_s.add(n_ssid)
                wifi_list.append({"ssid": n_ssid, "signal": int(sig) if sig.isdigit() else 0, "active": in_use})
                if len(wifi_list) >= 6:
                    break
    if not vpn_active and shutil.which("tailscale"):
        ts = run_out(["tailscale", "status", "--json"], timeout=0.6)
        if ts:
            try:
                tso = json.loads(ts)
                if tso.get("BackendState") == "Running":
                    vpn_active = True
                    vpn_name = "Tailscale"
            except Exception:
                pass

    bt_on = False
    bt_dev = ""
    bt_scanning = False
    bt_discoverable = False
    bt_connected_cnt = 0
    bt_status_msg = ""
    bt_error_msg = ""
    bt_busy_mac = ""
    bt_busy_action = ""
    bt_failed_mac = ""
    bt_err_kind = ""
    bt_devices: list[dict] = []
    bt_sh = EWW_SCRIPTS / "bluetooth.sh"
    if bt_sh.is_file():
        try:
            bt_snap = json.loads(subprocess.check_output(["bash", str(bt_sh), "--dump-json"], text=True, stderr=subprocess.DEVNULL, timeout=2.5))
            if isinstance(bt_snap, dict):
                bt_on = bool(bt_snap.get("powered", False))
                bt_scanning = bool(bt_snap.get("scanning", False))
                bt_discoverable = bool(bt_snap.get("discoverable", False))
                bt_connected_cnt = int(bt_snap.get("connected_count", 0) or 0)
                bt_status_msg = str(bt_snap.get("status_msg") or "")
                bt_error_msg = str(bt_snap.get("error_msg") or "")
                bt_busy_mac = str(bt_snap.get("busy_mac") or "").upper()
                bt_busy_action = str(bt_snap.get("busy_action") or "")
                bt_failed_mac = str(bt_snap.get("failed_mac") or "").upper()
                bt_err_kind = str(bt_snap.get("err_kind") or "")
                for dv in (bt_snap.get("devices") or [])[:10]:
                    if dv.get("connected") and not bt_dev:
                        bat = str(dv.get("battery") or "")
                        bt_dev = f"{dv.get('name', '')} ({bat})" if bat else str(dv.get("name", ""))
                    bt_devices.append({
                        "mac": str(dv.get("mac") or ""),
                        "name": str(dv.get("name") or ""),
                        "icon": str(dv.get("icon") or "󰂯"),
                        "type": str(dv.get("type") or "Device"),
                        "connected": bool(dv.get("connected", False)),
                        "paired": bool(dv.get("paired", False)),
                        "battery": str(dv.get("battery") or ""),
                        "codec": str(dv.get("codec") or ""),
                        "mode": str(dv.get("mode") or ""),
                        "canSwitch": bool(dv.get("can_switch", False)),
                    })
        except Exception:
            pass
    if not bt_devices and shutil.which("bluetoothctl"):
        info = run_out(["bluetoothctl", "show"])
        bt_on = "Powered: yes" in info
        conn_raw = run_out(["bluetoothctl", "devices", "Connected"])
        conn_macs = set()
        for line in conn_raw.splitlines():
            parts = line.split(None, 2)
            if len(parts) >= 3:
                conn_macs.add(parts[1])
                if not bt_dev:
                    bt_dev = parts[2]
        if bt_on:
            paired = run_out(["bluetoothctl", "devices", "Paired"]) or conn_raw
            for line in paired.splitlines()[:6]:
                parts = line.split(None, 2)
                if len(parts) >= 3:
                    bt_devices.append({"mac": parts[1], "name": parts[2], "icon": "󰂯", "type": "Device", "connected": parts[1] in conn_macs, "paired": True, "battery": "", "codec": "", "mode": "", "canSwitch": False})
    return {
        "wifiEnabled": wifi_on,
        "ssid": ssid,
        "vpnActive": vpn_active,
        "vpnName": vpn_name,
        "wifiNetworks": wifi_list,
        "btEnabled": bt_on,
        "btScanning": bt_scanning,
        "btDiscoverable": bt_discoverable,
        "btConnectedCount": bt_connected_cnt,
        "btStatusMsg": bt_status_msg,
        "btErrorMsg": bt_error_msg,
        "btBusyMac": bt_busy_mac,
        "btBusyAction": bt_busy_action,
        "btFailedMac": bt_failed_mac,
        "btErrKind": bt_err_kind,
        "btDevice": bt_dev,
        "btDevices": bt_devices,
    }


def get_audio() -> dict:
    vol = 50
    muted = False
    mic_muted = False
    sink_desc = "Default Output"
    codec = ""
    sinks: list[dict] = []
    sources: list[dict] = []
    apps: list[dict] = []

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
        def_src = run_out(["pactl", "get-default-source"])
        sinks_raw = run_out(["pactl", "-f", "json", "list", "sinks"])
        try:
            for s in json.loads(sinks_raw):
                nm = str(s.get("name", ""))
                desc = str(s.get("description") or nm)
                active = (nm == def_sink)
                if active:
                    sink_desc = desc
                    props = s.get("properties") or {}
                    codec = str(props.get("api.bluez5.codec") or "").upper()
                sinks.append({"name": nm, "desc": desc, "active": active})
        except Exception:
            if def_sink:
                sink_desc = def_sink

        srcs_raw = run_out(["pactl", "-f", "json", "list", "sources"])
        try:
            for s in json.loads(srcs_raw):
                nm = str(s.get("name", ""))
                if ".monitor" in nm:
                    continue
                sources.append({"name": nm, "desc": str(s.get("description") or nm), "active": (nm == def_src)})
        except Exception:
            pass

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

    return {
        "volume": vol,
        "muted": muted,
        "micMuted": mic_muted,
        "sinkDesc": sink_desc,
        "codec": codec,
        "sinks": sinks[:6],
        "sources": sources[:6],
        "apps": apps,
    }


def get_display() -> dict:
    bright = 70
    if shutil.which("brightnessctl"):
        cur = run_out(["brightnessctl", "g"])
        mx = run_out(["brightnessctl", "m"])
        if cur.isdigit() and mx.isdigit() and int(mx) > 0:
            bright = max(1, min(100, int(round(int(cur) * 100.0 / int(mx)))))
    mon_label = "Display"
    monitors: list[dict] = []
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        try:
            mons = json.loads(run_out(["hyprctl", "monitors", "-j"]) or "[]")
            for m in mons:
                nm = str(m.get("name", "DP"))
                rr = f"{m.get('width', 0)}x{m.get('height', 0)}@{int(round(m.get('refreshRate', 60)))}Hz"
                monitors.append({
                    "name": nm,
                    "desc": str(m.get("description") or nm),
                    "resRate": rr,
                    "scale": round(float(m.get("scale", 1.0)), 2),
                    "focused": bool(m.get("focused")),
                })
            foc = next((m for m in monitors if m["focused"]), monitors[0] if monitors else None)
            if foc:
                mon_label = f"{foc['name']} · {foc['resRate']}"
        except Exception:
            pass
    night = bool(run_out(["pgrep", "-x", "hyprsunset"]))
    return {"brightness": bright, "monitorLabel": mon_label, "nightLight": night, "monitors": monitors}


def get_performance_and_power() -> tuple[dict, dict]:
    state = _bus.get_state() if _bus else None
    telem = (state or {}).get("telemetry", {}) if isinstance(state, dict) else {}
    if not isinstance(telem, dict) or not telem:
        telem = (_bus.telemetry(history=False) if _bus else None) or {}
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
    snooze_label = ""
    dnd_until_p = CACHE_DIR / "dnd-until"
    if dnd and dnd_until_p.is_file():
        try:
            rem = int(float(dnd_until_p.read_text().strip()) - time.time())
            if rem > 0:
                snooze_label = f"{max(1, (rem + 59) // 60)}m"
        except Exception:
            pass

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

    cam_active = False
    if shutil.which("fuser"):
        devs = list(Path("/dev").glob("video*"))
        if devs:
            cam_active = subprocess.run(["fuser", "-s", *(str(d) for d in devs)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    return {
        "dnd": dnd,
        "dndSnooze": snooze_label,
        "caffeine": caffeine,
        "recording": rec,
        "privacy": privacy,
        "cameraActive": cam_active,
    }


def get_notifications(focus: dict | None = None) -> dict:
    fstate = focus or get_focus()
    dnd = bool(fstate.get("dnd", False))
    shielded = bool(fstate.get("privacy", False))
    hist_p = CACHE_DIR / "notifications.json"
    muted_p = CACHE_DIR / "notif-muted-apps.json"
    muted_apps: list[str] = []
    try:
        if muted_p.is_file():
            muted_apps = [str(x).strip() for x in json.loads(muted_p.read_text(encoding="utf-8")) if str(x).strip()]
    except Exception:
        pass
    muted_set = {m.lower() for m in muted_apps}

    items: list[dict] = []
    groups_map: dict[str, dict] = {}
    try:
        raw = json.loads(hist_p.read_text(encoding="utf-8")) if hist_p.exists() else []
        if isinstance(raw, list):
            for it in raw[:40]:
                if not isinstance(it, dict):
                    continue
                app = str(it.get("app") or "System")
                is_muted = bool(it.get("muted")) or (app.lower() in muted_set and it.get("urgency") != "critical")
                raw_sum = str(it.get("summary", ""))
                raw_body = str(it.get("body", ""))
                if shielded:
                    summary = "Notification hidden (Privacy Active)"
                    body = ""
                    otp_val = ""
                    url_val = ""
                else:
                    summary = raw_sum
                    body = raw_body
                    txt = f"{raw_sum} {raw_body}"
                    otp_m = OTP_RE.search(txt)
                    url_m = URL_RE.search(txt)
                    otp_val = (otp_m.group(1) or otp_m.group(2)) if otp_m else ""
                    url_val = url_m.group(0) if url_m else ""
                entry = {
                    "id": str(it.get("id", "")),
                    "app": app,
                    "summary": summary,
                    "body": body,
                    "urgency": str(it.get("urgency", "normal")),
                    "time": str(it.get("time", "")),
                    "muted": is_muted,
                    "otp": otp_val,
                    "url": url_val,
                }
                items.append(entry)
                grp = groups_map.setdefault(app, {
                    "app": app,
                    "count": 0,
                    "muted": app.lower() in muted_set,
                    "latestTime": entry["time"],
                    "urgency": entry["urgency"],
                    "items": [],
                })
                grp["count"] += 1
                if entry["urgency"] == "critical":
                    grp["urgency"] = "critical"
                grp["items"].append(entry)
    except Exception:
        pass
    return {
        "count": len(items),
        "dnd": dnd,
        "dndSnooze": fstate.get("dndSnooze", ""),
        "shielded": shielded,
        "mutedApps": muted_apps,
        "groups": list(groups_map.values()),
        "items": items,
    }


def _player_icon(name: str) -> str:
    n = (name or "").lower()
    if "spotify" in n:
        return "󰓇"
    if "firefox" in n:
        return "󰈹"
    if "chrom" in n or "brave" in n:
        return "󰊯"
    if "vlc" in n:
        return "󰕼"
    if "mpv" in n:
        return "󰐌"
    return "󰎈"


def _active_mpris_player() -> str:
    followed_p = CACHE_DIR / "followed-player"
    avail = [p.strip() for p in run_out(["playerctl", "-l"]).splitlines() if p.strip()] if shutil.which("playerctl") else []
    if followed_p.is_file():
        f = followed_p.read_text(encoding="utf-8", errors="ignore").strip()
        if f and f in avail:
            return f
    for p in (Path("/tmp/media-pill-state.json"), Path("/tmp/waybar-shell-media.json")):
        if p.is_file():
            try:
                st = json.loads(p.read_text(encoding="utf-8"))
                cand = str(st.get("player_instance") or st.get("player") or "").strip()
                if cand and (not avail or cand in avail):
                    return cand
            except Exception:
                pass
    return avail[0] if avail else ""


def _find_player_sink_input(player_inst: str) -> tuple[int | None, int, bool]:
    """Match an active MPRIS player's PipeWire sink-input by PID or binary/app name."""
    pid = ""
    if player_inst and shutil.which("gdbus"):
        raw = run_out([
            "gdbus", "call", "--session",
            "--dest", f"org.mpris.MediaPlayer2.{player_inst}",
            "--object-path", "/org/freedesktop/DBus",
            "--method", "org.freedesktop.DBus.GetConnectionUnixProcessID",
            f"org.mpris.MediaPlayer2.{player_inst}",
        ], timeout=0.4)
        digits = "".join(c for c in raw if c.isdigit())
        if digits:
            pid = digits
    matched = None
    if shutil.which("pactl"):
        try:
            inputs = json.loads(run_out(["pactl", "-f", "json", "list", "sink-inputs"], timeout=0.6) or "[]")
            base_tok = (player_inst or "").lower().split(".")[0]
            for s in inputs:
                props = s.get("properties") or {}
                spid = str(props.get("application.process.id") or "")
                s_app = (str(props.get("application.name") or "") + " " + str(props.get("application.process.binary") or "")).lower()
                if pid and spid == pid:
                    matched = s
                    break
                if base_tok and (base_tok in s_app or ("chrom" in base_tok and "chrom" in s_app)):
                    matched = s
        except Exception:
            matched = None
    if matched is not None:
        idx = int(matched.get("index", 0))
        vols = list((matched.get("volume") or {}).values())
        vol = 100
        if vols:
            try:
                vol = int(str(vols[0].get("value_percent", "100%")).rstrip("%").strip())
            except Exception:
                vol = 100
        return idx, vol, bool(matched.get("mute"))
    return None, 100, False


def _sync_pill_state_fields(updates: dict) -> None:
    for dst in (Path("/tmp/waybar-shell-media.json"), Path("/tmp/media-pill-state.json")):
        if dst.is_file():
            try:
                obj = json.loads(dst.read_text(encoding="utf-8"))
                if isinstance(obj, dict):
                    obj.update(updates)
                    tmp = dst.with_suffix(".json.tmp")
                    tmp.write_text(json.dumps(obj, ensure_ascii=False), encoding="utf-8")
                    tmp.replace(dst)
            except Exception:
                pass


def get_media() -> dict:
    for p in (Path("/tmp/media-pill-state.json"), Path("/tmp/waybar-shell-media.json")):
        if p.is_file():
            try:
                st = json.loads(p.read_text(encoding="utf-8"))
                if isinstance(st, dict) and (st.get("title") or st.get("status")):
                    pos = int(float(st.get("position", 0) or 0))
                    dur = max(1, int(float(st.get("duration", 1) or 1)))
                    status = str(st.get("status", "Stopped"))
                    title = str(st.get("title") or "Nothing Playing")
                    rem = max(0, dur - pos)
                    players = st.get("players") or []
                    p_inst = str(st.get("player_instance") or st.get("player") or "")
                    app_idx, _, _ = _find_player_sink_input(p_inst) if p_inst else (None, 100, False)
                    raw_art = str(st.get("art") or "")
                    raw_url = str(st.get("artUrl") or st.get("art_url") or "")
                    chosen_art = ""
                    if raw_art and not raw_art.endswith("placeholder.png") and Path(raw_art).is_file():
                        chosen_art = "file://" + raw_art
                    elif raw_url:
                        if raw_url.startswith("file://"):
                            if Path(raw_url[7:]).is_file():
                                chosen_art = raw_url
                        else:
                            chosen_art = raw_url
                    return {
                        "active": bool(st.get("active", status in ("Playing", "Paused") and title != "Nothing Playing")),
                        "title": title,
                        "artist": str(st.get("artist") or ""),
                        "album": str(st.get("album") or ""),
                        "playerName": str(st.get("player_name") or st.get("player") or "Media"),
                        "playerInstance": p_inst,
                        "players": players if isinstance(players, list) else [],
                        "status": status,
                        "playing": status == "Playing",
                        "canSeek": bool(st.get("can_seek", dur > 1)),
                        "position": pos,
                        "duration": dur,
                        "positionStr": str(st.get("position_str") or f"{pos // 60}:{pos % 60:02d}"),
                        "durationStr": str(st.get("duration_str") or f"{dur // 60}:{dur % 60:02d}"),
                        "remainingStr": str(st.get("remaining_str") or f"-{rem // 60}:{rem % 60:02d}"),
                        "artUrl": chosen_art,
                        "shuffle": bool(st.get("shuffle", False)),
                        "loop": str(st.get("loop") or "None"),
                        "liked": bool(st.get("liked", False)),
                        "lyricsMode": str(st.get("lyrics_mode") or "none"),
                        "lyricPrev1": str(st.get("lyric_prev1") or ""),
                        "lyricsLine": str(st.get("lyric_curr") or st.get("lyric_line") or st.get("lyrics_current") or ""),
                        "lyricNext1": str(st.get("lyric_next1") or ""),
                        "accentColor": str(st.get("media_accent_primary") or ""),
                        "appVolume": int(st.get("app_volume", 100) or 100),
                        "appMuted": bool(st.get("app_muted", False)),
                        "appStreamMatched": app_idx is not None,
                    }
            except Exception:
                pass

    if not shutil.which("playerctl"):
        return {
            "active": False, "title": "Nothing Playing", "artist": "", "album": "",
            "playerName": "Media", "playerInstance": "", "players": [], "status": "Stopped",
            "playing": False, "canSeek": False, "position": 0, "duration": 1,
            "positionStr": "0:00", "durationStr": "0:00", "remainingStr": "-0:00",
            "artUrl": "", "shuffle": False, "loop": "None", "liked": False,
            "lyricsMode": "none", "lyricPrev1": "", "lyricsLine": "", "lyricNext1": "",
            "accentColor": "", "appVolume": 100, "appMuted": False, "appStreamMatched": False,
        }
    avail = [x.strip() for x in run_out(["playerctl", "-l"]).splitlines() if x.strip()]
    p_active = _active_mpris_player()
    status = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "status"]) or "Stopped"
    title = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "metadata", "xesam:title"]) or "Nothing Playing"
    artist = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "metadata", "xesam:artist"]) or ""
    album = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "metadata", "xesam:album"]) or ""
    art = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "metadata", "mpris:artUrl"]) or ""
    pos_s = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "position"])
    len_us = run_out(["playerctl", *( ["-p", p_active] if p_active else [] ), "metadata", "mpris:length"])
    try:
        pos = int(float(pos_s or 0))
    except Exception:
        pos = 0
    try:
        dur = max(1, int(float(len_us or 1_000_000) / 1_000_000))
    except Exception:
        dur = 1
    rem = max(0, dur - pos)
    players = [{"name": p, "icon": _player_icon(p), "active": (p == p_active)} for p in avail]
    app_idx, app_vol, app_muted = _find_player_sink_input(p_active) if p_active else (None, 100, False)
    return {
        "active": status in ("Playing", "Paused") and title != "Nothing Playing",
        "title": title,
        "artist": artist,
        "album": album,
        "playerName": p_active or "Media",
        "playerInstance": p_active,
        "players": players,
        "status": status,
        "playing": status == "Playing",
        "canSeek": dur > 1,
        "position": pos,
        "duration": dur,
        "positionStr": f"{pos // 60}:{pos % 60:02d}",
        "durationStr": f"{dur // 60}:{dur % 60:02d}",
        "remainingStr": f"-{rem // 60}:{rem % 60:02d}",
        "artUrl": art,
        "shuffle": False,
        "loop": "None",
        "liked": False,
        "lyricsMode": "none",
        "lyricPrev1": "",
        "lyricsLine": "",
        "lyricNext1": "",
        "accentColor": "",
        "appVolume": app_vol,
        "appMuted": app_muted,
        "appStreamMatched": app_idx is not None,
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
    elif act == "set-sink" and val and shutil.which("pactl"):
        subprocess.run(["pactl", "set-default-sink", val], check=False)
    elif act == "set-source" and val and shutil.which("pactl"):
        subprocess.run(["pactl", "set-default-source", val], check=False)
    elif act == "set-app-volume" and val and extra:
        subprocess.run(["pactl", "set-sink-input-volume", str(int(val)), f"{max(0, min(150, int(float(extra))))}%"], check=False)
    elif act == "set-brightness" and val and shutil.which("brightnessctl"):
        subprocess.run(["brightnessctl", "s", f"{max(1, min(100, int(float(val))))}%"], check=False)
    elif act == "toggle-wifi" and shutil.which("nmcli"):
        cur = run_out(["nmcli", "radio", "wifi"]).lower() == "enabled"
        subprocess.run(["nmcli", "radio", "wifi", "off" if cur else "on"], check=False)
    elif act == "connect-wifi" and val and shutil.which("nmcli"):
        subprocess.Popen(["nmcli", "dev", "wifi", "connect", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "toggle-bt":
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.run(["bash", str(bt_sh), "--toggle"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        elif shutil.which("bluetoothctl"):
            cur = "Powered: yes" in run_out(["bluetoothctl", "show"])
            subprocess.run(["bluetoothctl", "power", "off" if cur else "on"], check=False)
    elif act == "toggle-bt-device" and val:
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.Popen(["bash", str(bt_sh), "--toggle-device", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif shutil.which("bluetoothctl"):
            conn = val in run_out(["bluetoothctl", "devices", "Connected"])
            subprocess.Popen(["bluetoothctl", "disconnect" if conn else "connect", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "re-pair-bt-device" and val:
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.Popen(["bash", str(bt_sh), "--re-pair", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "scan-bt":
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.Popen(["bash", str(bt_sh), "--scan"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "toggle-bt-profile" and val:
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.Popen(["bash", str(bt_sh), "--toggle-profile", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "forget-bt-device" and val:
        bt_sh = EWW_SCRIPTS / "bluetooth.sh"
        if bt_sh.is_file():
            subprocess.run(["bash", str(bt_sh), "--forget", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    elif act == "open-bt-manager":
        pt = EWW_SCRIPTS / "popup-toggle.sh"
        if pt.is_file():
            subprocess.Popen(["bash", str(pt), "bluetooth"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "set-power-profile" and val in ("power-saver", "balanced", "performance") and shutil.which("powerprofilesctl"):
        subprocess.run(["powerprofilesctl", "set", val], check=False)
    elif act == "toggle-dnd":
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--toggle-dnd"], check=False)
    elif act == "snooze-dnd":
        mins = val if val.isdigit() else "15"
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--dnd-snooze", mins], check=False)
    elif act == "toggle-caffeine":
        subprocess.run([str(EWW_SCRIPTS / "quicksettings.sh"), "--toggle-caffeine"], check=False)
    elif act == "toggle-privacy":
        subprocess.run([str(EWW_SCRIPTS / "privacy.sh"), "--toggle-meeting"], check=False)
    elif act == "toggle-night-light":
        subprocess.run([str(EWW_SCRIPTS / "brightness.sh"), "--toggle-nightlight"], check=False)
    elif act == "toggle-record":
        subprocess.run([str(EWW_SCRIPTS / "quicksettings.sh"), "--toggle-record"], check=False)
    elif act == "clear-notifs":
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--clear-all"], check=False)
    elif act == "dismiss-notif" and val:
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--dismiss", val], check=False)
    elif act == "dismiss-app" and val:
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--dismiss-app", val], check=False)
    elif act == "mute-app" and val:
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--mute-app", val], check=False)
    elif act == "unmute-app" and val:
        subprocess.run([str(EWW_SCRIPTS / "notifications.sh"), "--unmute-app", val], check=False)
    elif act == "copy" and val and shutil.which("wl-copy"):
        subprocess.Popen(["wl-copy"], stdin=subprocess.PIPE).communicate(val.encode("utf-8"))
    elif act == "open-url" and val.startswith(("http://", "https://")) and shutil.which("xdg-open"):
        subprocess.Popen(["xdg-open", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "open-settings":
        subprocess.Popen([str(REPO_DIR / "settings" / "open-settings.sh"), val or "appearance"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "media-play-pause":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--play-pause"], check=False)
    elif act == "media-next":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--next"], check=False)
    elif act == "media-prev":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--prev"], check=False)
    elif act == "media-shuffle":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--shuffle"], check=False)
    elif act == "media-like":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--like"], check=False)
    elif act == "media-loop":
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--loop"], check=False)
    elif act == "media-nudge" and val:
        delta = int(float(val))
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--nudge", str(delta)], check=False)
    elif act == "media-follow" and val:
        subprocess.Popen([str(EWW_SCRIPTS / "media.sh"), "--follow", val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "media-seek" and val:
        sec = max(0.0, float(val))
        m_st = get_media()
        dur = max(1.0, float(m_st.get("duration") or 1.0))
        pct = max(0.0, min(100.0, (sec / dur) * 100.0))
        subprocess.run([str(EWW_SCRIPTS / "media.sh"), "--seek", f"{pct:.2f}"], check=False)
    elif act == "media-set-app-volume" and val:
        pct = max(0, min(120, int(float(val))))
        p_inst = _active_mpris_player()
        idx, _, cur_m = _find_player_sink_input(p_inst)
        if idx is not None and shutil.which("pactl"):
            subprocess.run(["pactl", "set-sink-input-volume", str(idx), f"{pct}%"], check=False)
            _sync_pill_state_fields({"app_volume": pct, "app_muted": cur_m})
        elif shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{pct}%"], check=False)
            _sync_pill_state_fields({"app_volume": pct})
    elif act == "media-toggle-app-mute":
        p_inst = _active_mpris_player()
        idx, cur_v, cur_m = _find_player_sink_input(p_inst)
        if idx is not None and shutil.which("pactl"):
            subprocess.run(["pactl", "set-sink-input-mute", str(idx), "toggle"], check=False)
            _sync_pill_state_fields({"app_volume": cur_v, "app_muted": not cur_m})
        elif shutil.which("wpctl"):
            subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)
            _sync_pill_state_fields({"app_muted": not cur_m})
    elif act == "media-launch" and val in ("spotify", "firefox", "vlc", "rhythmbox"):
        cmd_map = {
            "spotify": ["spotify"],
            "firefox": ["firefox", "--new-tab", "https://music.youtube.com"],
            "vlc": ["vlc"],
            "rhythmbox": ["rhythmbox"],
        }
        exe = cmd_map[val][0]
        if shutil.which(exe):
            subprocess.Popen(cmd_map[val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            return {"ok": False, "error": f"{exe} not installed"}
    elif act == "set-palette" and val:
        sw = CFG_DIR / "waybar" / "switch-theme.sh"
        if sw.is_file():
            subprocess.Popen(["bash", str(sw), "--palette", val, "--fixed"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "set-color-scheme" and val in ("auto", "light", "dark"):
        sc = EWW_SCRIPTS / "shell-config.py"
        if sc.is_file():
            subprocess.run([sys.executable, str(sc), "--set-json", "appearance.color_scheme", json.dumps(val)], check=False)
        sw = CFG_DIR / "waybar" / "switch-theme.sh"
        if sw.is_file():
            subprocess.Popen(["bash", str(sw), "meridian"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif act == "toggle-wallpaper-mode":
        wp_f = CACHE_DIR / "wallpaper-mode"
        cur = wp_f.is_file() and wp_f.read_text(encoding="utf-8", errors="ignore").strip() == "1"
        sw = CFG_DIR / "waybar" / "switch-theme.sh"
        if sw.is_file():
            flag = "--fixed" if cur else "--wallpaper"
            subprocess.Popen(["bash", str(sw), flag], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        return {"ok": False, "error": f"unknown action {act}"}
    return {"ok": True, "action": act}


CC_PALETTES = [
    {"id": "minimal-dark",  "label": "Carbon",      "accent": "#2DD4BF", "accent2": "#E5A95C", "bg": "#111317", "alt": "#181B21"},
    {"id": "style-default", "label": "Azure",       "accent": "#38BDF8", "accent2": "#818CF8", "bg": "#11151E", "alt": "#1A202D"},
    {"id": "catppuccin",    "label": "Catppuccin",  "accent": "#89B4FA", "accent2": "#94E2D5", "bg": "#181825", "alt": "#222334"},
    {"id": "rose-pine",     "label": "Rose Pine",   "accent": "#EBBCBA", "accent2": "#9CCFD8", "bg": "#191724", "alt": "#221F32"},
    {"id": "tokyo-night",   "label": "Tokyo Night", "accent": "#7AA2F7", "accent2": "#7DCFFF", "bg": "#1A1B26", "alt": "#222434"},
    {"id": "nord",          "label": "Nord",        "accent": "#88C0D0", "accent2": "#8FBCBB", "bg": "#2E3440", "alt": "#363D4C"},
    {"id": "gruvbox",       "label": "Gruvbox",     "accent": "#83A598", "accent2": "#FABD2F", "bg": "#282828", "alt": "#32302F"},
    {"id": "obsidian",      "label": "Obsidian",    "accent": "#E4E4E7", "accent2": "#A1A1AA", "bg": "#0C0C0F", "alt": "#141419"},
    {"id": "dracula",       "label": "Dracula",     "accent": "#BD93F9", "accent2": "#8BE9FD", "bg": "#282A36", "alt": "#323544"},
    {"id": "everforest",    "label": "Everforest",  "accent": "#A7C080", "accent2": "#83C092", "bg": "#272E33", "alt": "#313940"},
    {"id": "kanagawa",      "label": "Kanagawa",    "accent": "#7E9CD8", "accent2": "#DCA561", "bg": "#1F1F28", "alt": "#282834"},
    {"id": "synthwave",     "label": "Synthwave",   "accent": "#36F9F6", "accent2": "#FF7EDB", "bg": "#160F24", "alt": "#221738"},
]


def get_appearance() -> dict:
    pal = "minimal-dark"
    p_f = CACHE_DIR / "palette"
    if p_f.is_file():
        pal = p_f.read_text(encoding="utf-8", errors="ignore").strip() or "minimal-dark"
    wp_mode = (CACHE_DIR / "wallpaper-mode").is_file() and (CACHE_DIR / "wallpaper-mode").read_text(encoding="utf-8", errors="ignore").strip() == "1"
    scheme = "dark"
    cfg_f = CFG_DIR / "waybar-shell" / "config.json"
    if cfg_f.is_file():
        try:
            app = json.loads(cfg_f.read_text(encoding="utf-8")).get("appearance") or {}
            scheme = str(app.get("color_scheme") or "dark")
        except Exception:
            pass
    cur_meta = next((p for p in CC_PALETTES if p["id"] == pal), CC_PALETTES[0])
    return {
        "palette": pal,
        "paletteLabel": cur_meta["label"],
        "colorScheme": scheme,
        "wallpaperMode": wp_mode,
        "palettes": CC_PALETTES,
    }


def build_snapshot() -> dict:
    telem, power = get_performance_and_power()
    focus = get_focus()
    return {
        "ts": time.time(),
        "connectivity": get_connectivity(),
        "audio": get_audio(),
        "display": get_display(),
        "performance": telem,
        "power": power,
        "focus": focus,
        "notifications": get_notifications(focus),
        "media": get_media(),
        "appearance": get_appearance(),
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
