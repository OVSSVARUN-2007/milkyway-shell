#!/usr/bin/env python3
"""BlueZ 5 D-Bus Agent, Discovery Worker, Connection Manager & PipeWire Codec helper."""

from __future__ import annotations

import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

try:
    import dbus
    import dbus.mainloop.glib
    import dbus.service
    from gi.repository import GLib
    DBUS_AVAILABLE = True
except Exception:
    dbus = None  # type: ignore
    GLib = None  # type: ignore
    DBUS_AVAILABLE = False

STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache"))) / "waybar-shell"
BT_STATE_JSON = STATE_DIR / "bt-state.json"
BT_BUSY_FILE = STATE_DIR / "bt-busy.json"
BT_MSG_FILE = STATE_DIR / "bt-msg.json"
BT_SCAN_PID = STATE_DIR / "bt-scan.pid"
BT_SHOW_UNNAMED_FLAG = STATE_DIR / "bt-show-unnamed"

AGENT_PATH = "/org/milkyway/bt_agent"
A2DP_SINK_UUID = "0000110b-0000-1000-8000-00805f9b34fb"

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


def atomic_write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)


def set_busy(mac: str = "", action: str = "") -> None:
    m = mac.strip().upper()
    if not m:
        atomic_write_json(BT_BUSY_FILE, {})
    else:
        atomic_write_json(BT_BUSY_FILE, {"mac": m, "action": action.strip(), "ts": time.time()})


def set_msg(msg: str = "", err: str = "", failed_mac: str = "", err_kind: str = "") -> None:
    atomic_write_json(
        BT_MSG_FILE,
        {
            "msg": msg,
            "err": err,
            "failed_mac": failed_mac.strip().upper(),
            "err_kind": err_kind,
            "ts": time.time(),
        },
    )


def notify(urgency: str, title: str, body: str) -> None:
    if shutil.which("notify-send"):
        subprocess.Popen(
            ["notify-send", "-u", urgency, "-a", "Bluetooth", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )


def map_icon(icon_name: str, dev_class: int = 0) -> tuple[str, str]:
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


def rssi_info(rssi: int | None) -> tuple[int | None, str, int]:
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


def friendly_profile_label(prof_id: str) -> tuple[str, str]:
    p = prof_id.lower()
    if "a2dp" in p:
        if "ldac" in p:
            return ("a2dp", "HiFi · LDAC")
        if "aptx_hd" in p:
            return ("a2dp", "HiFi · aptX HD")
        if "aptx_ll" in p:
            return ("a2dp", "HiFi · aptX LL")
        if "aptx" in p:
            return ("a2dp", "HiFi · aptX")
        if "aac" in p:
            return ("a2dp", "HiFi · AAC")
        if "sbc_xq" in p:
            return ("a2dp", "HiFi · SBC-XQ")
        return ("a2dp", "HiFi · SBC")
    if "headset" in p or "handsfree" in p:
        if "msbc" in p:
            return ("hfp", "Mic · mSBC")
        if "cvsd" in p:
            return ("hfp", "Mic · CVSD")
        return ("hfp", "Call · HFP")
    return ("other", prof_id)


def read_bluez_audio_meta() -> dict[str, dict[str, Any]]:
    meta: dict[str, dict[str, Any]] = {}
    if not shutil.which("pactl"):
        return meta
    try:
        cards = json.loads(
            subprocess.check_output(["pactl", "-f", "json", "list", "cards"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
        )
        sinks = json.loads(
            subprocess.check_output(["pactl", "-f", "json", "list", "sinks"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
        )
        default_sink = ""
        try:
            default_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL, timeout=1.0).strip()
        except Exception:
            pass

        codec_by_mac: dict[str, str] = {}
        sink_by_mac: dict[str, str] = {}
        for sk in sinks:
            sname = str(sk.get("name", ""))
            m = re.search(r"([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})", sname)
            if not m:
                continue
            mac = m.group(1).replace("_", ":").upper()
            sink_by_mac[mac] = sname
            c = sk.get("properties", {}).get("api.bluez5.codec") or ""
            if c:
                codec_by_mac[mac] = str(c).upper().replace("_", "-")

        for card in cards:
            cname = str(card.get("name", ""))
            m = re.search(r"bluez_card\.([0-9A-Fa-f_]{17})", cname)
            if not m:
                continue
            mac = m.group(1).replace("_", ":").upper()
            ap = str(card.get("active_profile", ""))
            profs = card.get("profiles", {}) or {}
            a2dp_profs = [k for k in profs if "a2dp" in k and profs[k].get("available", "yes") != "no"]
            hfp_profs = [k for k in profs if ("headset" in k or "handsfree" in k) and profs[k].get("available", "yes") != "no"]
            if not a2dp_profs:
                a2dp_profs = [k for k in profs if "a2dp" in k]
            if not hfp_profs:
                hfp_profs = [k for k in profs if ("headset" in k or "handsfree" in k)]

            profile_items = []
            for pid in a2dp_profs + hfp_profs:
                kind, lbl = friendly_profile_label(pid)
                profile_items.append({"id": pid, "label": lbl, "kind": kind, "active": pid == ap})

            mode = "Mic" if ("headset" in ap or "handsfree" in ap) else ("HiFi" if "a2dp" in ap else "")
            sname = sink_by_mac.get(mac, "")
            meta[mac] = {
                "codec": codec_by_mac.get(mac, ""),
                "mode": mode,
                "active_profile": ap,
                "can_switch": bool(hfp_profs and a2dp_profs),
                "card": cname,
                "a2dp": next(iter(a2dp_profs), ""),
                "hfp": next(iter(hfp_profs), ""),
                "profiles": a2dp_profs + hfp_profs,
                "profile_items": profile_items,
                "sink_name": sname,
                "is_default_sink": bool(sname and default_sink and sname == default_sink),
            }
    except Exception:
        pass
    return meta


def is_pid_alive(pid: int) -> bool:
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def get_scan_worker_pid() -> int:
    try:
        p = int(BT_SCAN_PID.read_text(encoding="utf-8").strip())
        if is_pid_alive(p):
            return p
    except Exception:
        pass
    return 0


def build_snapshot(bus: dbus.SystemBus | None = None, show_unnamed: bool = False) -> dict[str, Any]:
    if not show_unnamed and BT_SHOW_UNNAMED_FLAG.is_file():
        show_unnamed = True

    busy_mac = ""
    busy_action = ""
    try:
        b = json.loads(BT_BUSY_FILE.read_text(encoding="utf-8"))
        if time.time() - float(b.get("ts", 0)) < 25:
            busy_mac = str(b.get("mac", "")).upper()
            busy_action = str(b.get("action", ""))
    except Exception:
        pass

    status_msg = ""
    error_msg = ""
    failed_mac = ""
    err_kind = ""
    try:
        m_obj = json.loads(BT_MSG_FILE.read_text(encoding="utf-8"))
        ttl = 18 if m_obj.get("err") else 9
        if time.time() - float(m_obj.get("ts", 0)) < ttl:
            status_msg = str(m_obj.get("msg", ""))
            error_msg = str(m_obj.get("err", ""))
            failed_mac = str(m_obj.get("failed_mac", "")).upper()
            err_kind = str(m_obj.get("err_kind", ""))
    except Exception:
        pass

    out: dict[str, Any] = {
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
        "failed_mac": failed_mac,
        "err_kind": err_kind,
        "show_unnamed": show_unnamed,
        "devices": [],
        "list_h": 44,
        "ts": int(time.time()),
    }

    raw_devices: list[dict[str, Any]] = []
    try:
        sys_bus = bus or dbus.SystemBus()
        mgr = dbus.Interface(sys_bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
        objs = mgr.GetManagedObjects()
        adapter_found = False
        for _, ifaces in objs.items():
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
                uuids = [str(u).lower() for u in (dv.get("UUIDs") or [])]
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
                    "is_audio": any(u.startswith(("0000110b", "0000111e", "0000110d", "0000110a")) for u in uuids)
                    or str(dv.get("Icon") or "").startswith("audio"),
                })
    except Exception:
        pass

    if out["powered"] and not out["scanning"] and get_scan_worker_pid() > 0:
        out["scanning"] = True

    audio_meta = read_bluez_audio_meta() if out["powered"] else {}
    devices_out: list[dict[str, Any]] = []
    for d in raw_devices:
        mac = d["mac"]
        name = d["name"].strip()
        if not mac:
            continue
        is_anon_mac = bool(re.fullmatch(r"[0-9A-Fa-f:-]{17}", name))
        if not show_unnamed and not d["paired"] and not d["connected"] and is_anon_mac:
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
            "is_audio": d["is_audio"],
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
            "profile_items": am.get("profile_items", []),
            "sink_name": am.get("sink_name", ""),
            "is_default_sink": bool(am.get("is_default_sink", False)),
        })

    devices_out.sort(
        key=lambda x: (
            not x["connected"],
            not x["paired"],
            not x["is_audio"],
            -(x["rssi"] if x["rssi"] is not None else -999),
            x["name"].lower(),
        )
    )
    out["devices"] = devices_out[:28]
    out["list_h"] = max(44, min(240, len(out["devices"]) * 48)) if out["devices"] else 44

    try:
        atomic_write_json(BT_STATE_JSON, out)
    except Exception:
        pass
    return out


def sync_eww(snap: dict[str, Any]) -> None:
    if not shutil.which("eww"):
        return
    chk = subprocess.run(["pgrep", "-x", "eww(-wayland|-x11)?"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if chk.returncode != 0:
        return
    subprocess.run(
        [
            "eww",
            "update",
            f"bt_powered={str(snap['powered']).lower()}",
            f"bt_scanning={str(snap['scanning']).lower()}",
            f"bt_discoverable={str(snap['discoverable']).lower()}",
            f"bt_list_h={snap['list_h']}",
            f"bt_devices_json={json.dumps(snap['devices'], ensure_ascii=False)}",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def find_adapter_and_device(bus: dbus.SystemBus, mac: str = "") -> tuple[str | None, dict[str, Any], str | None, dict[str, Any]]:
    mgr = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    objs = mgr.GetManagedObjects()
    adapter_path: str | None = None
    adapter_props: dict[str, Any] = {}
    dev_path: str | None = None
    dev_props: dict[str, Any] = {}
    target = mac.strip().upper()
    for p, ifaces in objs.items():
        if "org.bluez.Adapter1" in ifaces and adapter_path is None:
            adapter_path = str(p)
            adapter_props = dict(ifaces["org.bluez.Adapter1"])
        if target and "org.bluez.Device1" in ifaces:
            dv = ifaces["org.bluez.Device1"]
            if str(dv.get("Address", "")).upper() == target:
                dev_path = str(p)
                dev_props = dict(dv)
    return adapter_path, adapter_props, dev_path, dev_props


def unblock_rfkill() -> tuple[bool, str]:
    if not shutil.which("rfkill"):
        return True, ""
    try:
        out = subprocess.check_output(["rfkill", "list", "bluetooth"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
        if re.search(r"Hard blocked:\s*yes", out, re.I):
            return False, "Hardware Bluetooth kill switch is enabled"
        if re.search(r"Soft blocked:\s*yes", out, re.I):
            subprocess.run(["rfkill", "unblock", "bluetooth"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            time.sleep(0.25)
    except Exception:
        pass
    return True, ""


def ensure_powered(bus: dbus.SystemBus) -> tuple[str | None, str]:
    ok, err = unblock_rfkill()
    if not ok:
        return None, err
    adapter_path, ad_props, _, _ = find_adapter_and_device(bus)
    if not adapter_path:
        return None, "No Bluetooth controller found"
    if not bool(ad_props.get("Powered", False)):
        props = dbus.Interface(bus.get_object("org.bluez", adapter_path), "org.freedesktop.DBus.Properties")
        props.Set("org.bluez.Adapter1", "Powered", dbus.Boolean(True))
        for _ in range(20):
            time.sleep(0.1)
            _, ad_props, _, _ = find_adapter_and_device(bus)
            if bool(ad_props.get("Powered", False)):
                break
    return adapter_path, ""


def stop_discovery_clean(bus: dbus.SystemBus, adapter_path: str | None = None) -> None:
    wpid = get_scan_worker_pid()
    if wpid > 0:
        try:
            os.kill(wpid, signal.SIGTERM)
            for _ in range(15):
                if not is_pid_alive(wpid):
                    break
                time.sleep(0.08)
        except OSError:
            pass
    try:
        BT_SCAN_PID.unlink(missing_ok=True)
    except Exception:
        pass
    if not adapter_path:
        adapter_path, ad_props, _, _ = find_adapter_and_device(bus)
    else:
        _, ad_props, _, _ = find_adapter_and_device(bus)
    if adapter_path and bool(ad_props.get("Discovering", False)):
        adapter = dbus.Interface(bus.get_object("org.bluez", adapter_path), "org.bluez.Adapter1")
        try:
            adapter.StopDiscovery()
            time.sleep(0.22)
        except dbus.DBusException:
            # Another process may own discovery lock; fallback CLI try
            if shutil.which("bluetoothctl"):
                subprocess.run(["bluetoothctl", "scan", "off"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=1.5, check=False)
                time.sleep(0.18)


if DBUS_AVAILABLE:
    class MilkywayAgent(dbus.service.Object):
        """Non-blocking BlueZ Agent1 supporting SSP, DisplayPasskey, Service Auth, and Auto-Trust."""

        def __init__(self, bus: dbus.SystemBus, path: str, dev_name: str = "Device") -> None:
            super().__init__(bus, path)
            self.sys_bus = bus
            self.dev_name = dev_name

        def _trust_dev(self, device: str) -> None:
            try:
                props = dbus.Interface(self.sys_bus.get_object("org.bluez", device), "org.freedesktop.DBus.Properties")
                props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
            except Exception:
                pass

        @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
        def Release(self) -> None:
            pass

        @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
        def AuthorizeService(self, device: str, uuid: str) -> None:
            self._trust_dev(device)

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="s")
        def RequestPinCode(self, device: str) -> str:
            self._trust_dev(device)
            set_msg(f"Sending PIN 0000 to {self.dev_name}…", "")
            return "0000"

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u")
        def RequestPasskey(self, device: str) -> Any:
            self._trust_dev(device)
            return dbus.UInt32(0)

        @dbus.service.method("org.bluez.Agent1", in_signature="ouq", out_signature="")
        def DisplayPasskey(self, device: str, passkey: int, entered: int) -> None:
            set_msg(f"Passkey {passkey:06d} for {self.dev_name}", "")
            sync_eww(build_snapshot(self.sys_bus))

        @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
        def DisplayPinCode(self, device: str, pincode: str) -> None:
            set_msg(f"PIN {pincode} for {self.dev_name}", "")
            sync_eww(build_snapshot(self.sys_bus))

        @dbus.service.method("org.bluez.Agent1", in_signature="ou", out_signature="")
        def RequestConfirmation(self, device: str, passkey: int) -> None:
            self._trust_dev(device)
            set_msg(f"Confirming passkey {passkey:06d} with {self.dev_name}…", "")
            sync_eww(build_snapshot(self.sys_bus))

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="")
        def RequestAuthorization(self, device: str) -> None:
            self._trust_dev(device)

        @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
        def Cancel(self) -> None:
            pass
else:
    MilkywayAgent = None  # type: ignore


def register_agent(bus: dbus.SystemBus, dev_name: str) -> tuple[dbus.Interface | None, MilkywayAgent | None]:
    try:
        agent = MilkywayAgent(bus, AGENT_PATH, dev_name=dev_name)
        mgr = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1")
        for cap in ("KeyboardDisplay", "DisplayYesNo", "NoInputNoOutput"):
            try:
                mgr.RegisterAgent(AGENT_PATH, cap)
                try:
                    mgr.RequestDefaultAgent(AGENT_PATH)
                except Exception:
                    pass
                return mgr, agent
            except dbus.DBusException:
                continue
    except Exception:
        pass
    return None, None


def unregister_agent(mgr: dbus.Interface | None, agent: MilkywayAgent | None) -> None:
    if mgr is not None:
        try:
            mgr.UnregisterAgent(AGENT_PATH)
        except Exception:
            pass
    if agent is not None:
        try:
            agent.remove_from_connection()
        except Exception:
            pass


def dbus_async_call(fn, *args, timeout_sec: float = 20.0) -> tuple[bool, str, str]:
    """Run an async python-dbus method on GLib.MainLoop so our Agent1 stays responsive!"""
    loop = GLib.MainLoop()
    result: dict[str, Any] = {"ok": False, "err_name": "", "err_msg": ""}

    def on_reply(*_r: Any) -> None:
        result["ok"] = True
        if loop.is_running():
            loop.quit()

    def on_error(exc: dbus.DBusException) -> None:
        result["ok"] = False
        result["err_name"] = str(exc.get_dbus_name() or "")
        result["err_msg"] = str(exc.get_dbus_message() or exc)
        if loop.is_running():
            loop.quit()

    def on_timeout() -> bool:
        result["ok"] = False
        result["err_name"] = "org.milkyway.Error.Timeout"
        result["err_msg"] = f"Timed out after {int(timeout_sec)}s"
        if loop.is_running():
            loop.quit()
        return False

    fn(*args, reply_handler=on_reply, error_handler=on_error, timeout=timeout_sec)
    tid = GLib.timeout_add(int(timeout_sec * 1000) + 500, on_timeout)
    loop.run()
    GLib.source_remove(tid)
    return bool(result["ok"]), str(result["err_name"]), str(result["err_msg"])


def human_bt_error(dev_name: str, err_name: str, err_msg: str, was_paired: bool) -> tuple[str, str]:
    low = f"{err_name} {err_msg}".lower()
    if "authentication" in low or "rejected" in low or "canceled" in low or "permission denied" in low:
        if was_paired:
            return (f"{dev_name} rejected key — click Re-pair", "auth_key")
        return (f"Pairing rejected for {dev_name} — put device in pairing mode", "pairing")
    if "page-timeout" in low or "host is down" in low or "timeout" in low or "unavailable" in low:
        return (f"{dev_name} is offline or out of range", "unreachable")
    if "profile-unavailable" in low:
        return (f"{dev_name} audio profile unavailable — try Re-pair", "auth_key")
    if "connection-refused" in low or "connectionattemptfailed" in low or "failed" in low:
        if was_paired:
            return (f"{dev_name} refused connection — wake device or try Re-pair", "auth_key")
        return (f"Could not connect to {dev_name} (ensure pairing mode is on)", "pairing")
    return (f"Could not connect to {dev_name}", "auth_key" if was_paired else "pairing")


def refresh_audio_after_bt() -> None:
    scripts_dir = Path(__file__).resolve().parent
    audio_sh = scripts_dir / "audio.sh"
    if audio_sh.is_file():
        subprocess.Popen(["bash", str(audio_sh), "--refresh"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def cmd_connect_flow(bus: dbus.SystemBus, mac: str, force_repair: bool = False) -> int:
    target = mac.strip().upper()
    if not target:
        return 1
    adapter_path, err = ensure_powered(bus)
    if err or not adapter_path:
        set_msg("", err or "No Bluetooth controller", target, "adapter")
        sync_eww(build_snapshot(bus))
        return 1

    # Pause scanning before Pair/Connect so radio inquiry doesn't collide with BR/EDR paging!
    stop_discovery_clean(bus, adapter_path)

    _, _, dev_path, dev_props = find_adapter_and_device(bus, target)
    dev_name = str(dev_props.get("Alias") or dev_props.get("Name") or target) if dev_props else target

    if force_repair and dev_path:
        set_busy(target, "repairing")
        set_msg(f"Resetting pairing for {dev_name}…", "")
        sync_eww(build_snapshot(bus))
        try:
            dev_iface = dbus.Interface(bus.get_object("org.bluez", dev_path), "org.bluez.Device1")
            if bool(dev_props.get("Connected", False)):
                dbus_async_call(dev_iface.Disconnect, timeout_sec=6.0)
            adapter_iface = dbus.Interface(bus.get_object("org.bluez", adapter_path), "org.bluez.Adapter1")
            adapter_iface.RemoveDevice(dev_path)
            time.sleep(0.4)
        except dbus.DBusException:
            pass
        dev_path = None
        dev_props = {}

    # If removed or missing, run brief focused discovery (max 8s) waiting for device to appear
    if not dev_path:
        set_busy(target, "scanning")
        set_msg(f"Searching for {dev_name} (keep it in pairing mode)…", "")
        sync_eww(build_snapshot(bus))
        adapter_iface = dbus.Interface(bus.get_object("org.bluez", adapter_path), "org.bluez.Adapter1")
        try:
            adapter_iface.StartDiscovery()
        except dbus.DBusException:
            pass
        deadline = time.time() + 8.0
        while time.time() < deadline:
            time.sleep(0.35)
            _, _, dev_path, dev_props = find_adapter_and_device(bus, target)
            if dev_path:
                # Allow 0.45s for inquiry response to populate Device Class / Name / UUIDs
                time.sleep(0.45)
                _, _, dev_path, dev_props = find_adapter_and_device(bus, target)
                break
        stop_discovery_clean(bus, adapter_path)
        if not dev_path:
            set_busy("", "")
            set_msg("", f"{dev_name} not found — put device in pairing mode and retry", target, "unreachable")
            sync_eww(build_snapshot(bus))
            return 1
        dev_name = str(dev_props.get("Alias") or dev_props.get("Name") or target)

    paired = bool(dev_props.get("Paired", False))
    trusted = bool(dev_props.get("Trusted", False))
    is_audio = any(
        str(u).lower().startswith(("0000110b", "0000111e", "0000110d"))
        for u in (dev_props.get("UUIDs") or [])
    ) or str(dev_props.get("Icon") or "").startswith("audio")

    mgr, agent = register_agent(bus, dev_name)
    try:
        dev_obj = bus.get_object("org.bluez", dev_path)
        dev_iface = dbus.Interface(dev_obj, "org.bluez.Device1")
        dev_props_iface = dbus.Interface(dev_obj, "org.freedesktop.DBus.Properties")

        if not paired:
            set_busy(target, "pairing")
            set_msg(f"Pairing with {dev_name}…", "")
            sync_eww(build_snapshot(bus))
            ok_p, en_p, em_p = dbus_async_call(dev_iface.Pair, timeout_sec=22.0)
            if not ok_p and "alreadyexists" not in en_p.lower():
                human_err, ekind = human_bt_error(dev_name, en_p, em_p, was_paired=False)
                set_busy("", "")
                set_msg("", human_err, target, ekind)
                notify("normal", "Pairing Failed", human_err)
                sync_eww(build_snapshot(bus))
                return 1
            paired = True

        if not trusted:
            try:
                dev_props_iface.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
            except dbus.DBusException:
                pass

        set_busy(target, "connecting")
        set_msg(f"Connecting to {dev_name}…", "")
        sync_eww(build_snapshot(bus))

        ok_c, en_c, em_c = dbus_async_call(dev_iface.Connect, timeout_sec=16.0)
        if not ok_c:
            # Brief retry for transient page collisions, or explicit A2DP profile fallback
            time.sleep(0.55)
            ok_c, en_c, em_c = dbus_async_call(dev_iface.Connect, timeout_sec=14.0)
            if not ok_c and is_audio:
                ok_p2, _, _ = dbus_async_call(dev_iface.ConnectProfile, A2DP_SINK_UUID, timeout_sec=10.0)
                if ok_p2:
                    ok_c = True

        # Verify connection actually stayed up (avoids false "Connected" when AVDTP/ACL drops with EACCES!)
        settled_conn = False
        if ok_c:
            for _ in range(10):
                time.sleep(0.15)
                try:
                    c_now = bool(dev_props_iface.Get("org.bluez.Device1", "Connected"))
                    r_now = bool(dev_props_iface.Get("org.bluez.Device1", "ServicesResolved"))
                    if c_now and r_now:
                        settled_conn = True
                        break
                    settled_conn = c_now
                except Exception:
                    break
            # Extra settle moment to ensure PipeWire AVDTP doesn't immediately bounce EACCES
            if settled_conn:
                time.sleep(0.45)
                try:
                    settled_conn = bool(dev_props_iface.Get("org.bluez.Device1", "Connected"))
                except Exception:
                    settled_conn = False

        set_busy("", "")
        if ok_c and settled_conn:
            set_msg(f"Connected to {dev_name}", "")
            notify("low", "Connected", dev_name)
            sync_eww(build_snapshot(bus))
            refresh_audio_after_bt()
            return 0

        # Wait briefly so BlueZ finishes tearing down any failed ACL attempt before snapshotting
        time.sleep(0.25)
        if not ok_c:
            human_err, ekind = human_bt_error(dev_name, en_c, em_c, was_paired=True)
        else:
            human_err = f"{dev_name} connected briefly then dropped audio link — try Re-pair"
            ekind = "auth_key"
        set_msg("", human_err, target, ekind)
        notify("normal", "Connection Failed", human_err)
        sync_eww(build_snapshot(bus))
        return 1
    finally:
        unregister_agent(mgr, agent)


def cmd_scan_worker(bus: dbus.SystemBus, duration: int) -> int:
    adapter_path, err = ensure_powered(bus)
    if err or not adapter_path:
        set_msg("", err or "No Bluetooth controller", "", "adapter")
        sync_eww(build_snapshot(bus))
        return 1

    STATE_DIR.mkdir(parents=True, exist_ok=True)
    BT_SCAN_PID.write_text(str(os.getpid()), encoding="utf-8")

    loop = GLib.MainLoop()
    adapter_iface = dbus.Interface(bus.get_object("org.bluez", adapter_path), "org.bluez.Adapter1")
    dirty_timer: dict[str, int] = {"id": 0}

    def flush_snapshot() -> bool:
        dirty_timer["id"] = 0
        sync_eww(build_snapshot(bus))
        return False

    def schedule_flush(*_args: Any) -> None:
        if dirty_timer["id"] == 0:
            dirty_timer["id"] = GLib.timeout_add(240, flush_snapshot)

    def cleanup_and_quit(*_args: Any) -> bool:
        try:
            adapter_iface.StopDiscovery()
        except Exception:
            pass
        try:
            if BT_SCAN_PID.is_file() and BT_SCAN_PID.read_text(encoding="utf-8").strip() == str(os.getpid()):
                BT_SCAN_PID.unlink(missing_ok=True)
        except Exception:
            pass
        if loop.is_running():
            loop.quit()
        return False

    signal.signal(signal.SIGTERM, lambda *_: GLib.idle_add(cleanup_and_quit))
    signal.signal(signal.SIGINT, lambda *_: GLib.idle_add(cleanup_and_quit))

    bus.add_signal_receiver(schedule_flush, dbus_interface="org.freedesktop.DBus.ObjectManager", signal_name="InterfacesAdded")
    bus.add_signal_receiver(schedule_flush, dbus_interface="org.freedesktop.DBus.ObjectManager", signal_name="InterfacesRemoved")
    bus.add_signal_receiver(schedule_flush, dbus_interface="org.freedesktop.DBus.Properties", signal_name="PropertiesChanged", path_keyword="path")

    set_msg(f"Scanning nearby devices ({duration}s)…", "")
    try:
        adapter_iface.StartDiscovery()
    except dbus.DBusException as exc:
        if "inprogress" not in str(exc.get_dbus_name() or "").lower():
            set_msg("", f"Scan failed: {exc.get_dbus_message() or exc}")
            BT_SCAN_PID.unlink(missing_ok=True)
            sync_eww(build_snapshot(bus))
            return 1

    sync_eww(build_snapshot(bus))
    GLib.timeout_add_seconds(max(3, min(45, duration)), cleanup_and_quit)
    loop.run()
    # Final post-scan refresh after StopDiscovery settles
    time.sleep(0.15)
    try:
        m = json.loads(BT_MSG_FILE.read_text(encoding="utf-8"))
        if "Scanning" in str(m.get("msg", "")):
            set_msg("", "")
    except Exception:
        pass
    sync_eww(build_snapshot(bus))
    return 0


def main() -> int:
    if not DBUS_AVAILABLE:
        return 2
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    try:
        bus = dbus.SystemBus()
    except Exception:
        return 2

    args = sys.argv[1:]
    cmd = args[0] if args else "dump"

    if cmd == "dump":
        show_unnamed = "--show-unnamed" in args
        snap = build_snapshot(bus, show_unnamed=show_unnamed)
        print(json.dumps(snap, ensure_ascii=False))
        return 0

    if cmd == "power" and len(args) >= 2:
        mode = args[1]
        if mode == "toggle":
            _, ad_props, _, _ = find_adapter_and_device(bus)
            mode = "off" if bool(ad_props.get("Powered", False)) else "on"
        if mode == "on":
            ap, err = ensure_powered(bus)
            if err or not ap:
                set_msg("", err or "No Bluetooth controller", "", "adapter")
            else:
                set_msg("Bluetooth powered on", "")
        else:
            stop_discovery_clean(bus)
            ap, ad_props, _, _ = find_adapter_and_device(bus)
            if ap:
                props = dbus.Interface(bus.get_object("org.bluez", ap), "org.freedesktop.DBus.Properties")
                try:
                    props.Set("org.bluez.Adapter1", "Discoverable", dbus.Boolean(False))
                except Exception:
                    pass
                props.Set("org.bluez.Adapter1", "Powered", dbus.Boolean(False))
            set_msg("Bluetooth powered off", "")
        sync_eww(build_snapshot(bus))
        return 0

    if cmd == "discoverable":
        ap, err = ensure_powered(bus)
        if err or not ap:
            set_msg("", err or "No Bluetooth controller", "", "adapter")
            sync_eww(build_snapshot(bus))
            return 1
        _, ad_props, _, _ = find_adapter_and_device(bus)
        cur = bool(ad_props.get("Discoverable", False))
        props = dbus.Interface(bus.get_object("org.bluez", ap), "org.freedesktop.DBus.Properties")
        if cur:
            props.Set("org.bluez.Adapter1", "Discoverable", dbus.Boolean(False))
            set_msg("Discoverable disabled", "")
        else:
            props.Set("org.bluez.Adapter1", "Pairable", dbus.Boolean(True))
            props.Set("org.bluez.Adapter1", "DiscoverableTimeout", dbus.UInt32(180))
            props.Set("org.bluez.Adapter1", "Discoverable", dbus.Boolean(True))
            set_msg("Visible to nearby devices (180s)", "")
        sync_eww(build_snapshot(bus))
        return 0

    if cmd == "scan-stop":
        stop_discovery_clean(bus)
        set_msg("", "")
        sync_eww(build_snapshot(bus))
        return 0

    if cmd == "scan":
        ap, ad_props, _, _ = find_adapter_and_device(bus)
        if get_scan_worker_pid() > 0:
            stop_discovery_clean(bus, ap)
            set_msg("", "")
            sync_eww(build_snapshot(bus))
            return 0
        if ap and bool(ad_props.get("Discovering", False)):
            try:
                adapter_iface = dbus.Interface(bus.get_object("org.bluez", ap), "org.bluez.Adapter1")
                adapter_iface.StopDiscovery()
                set_msg("", "")
                sync_eww(build_snapshot(bus))
                return 0
            except dbus.DBusException:
                # Discovery lock belongs to another process; attach our own scan-worker anyway
                pass
        ap, err = ensure_powered(bus)
        if err or not ap:
            set_msg("", err or "No Bluetooth controller", "", "adapter")
            sync_eww(build_snapshot(bus))
            return 1
        subprocess.Popen(
            [sys.executable, "-B", str(Path(__file__).resolve()), "scan-worker", "--duration", "15"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        for _ in range(10):
            time.sleep(0.08)
            if BT_SCAN_PID.is_file():
                break
        sync_eww(build_snapshot(bus))
        return 0

    if cmd == "scan-worker":
        dur = 15
        if "--duration" in args:
            try:
                dur = int(args[args.index("--duration") + 1])
            except Exception:
                dur = 15
        return cmd_scan_worker(bus, dur)

    if cmd in ("connect", "toggle-device") and len(args) >= 2:
        mac = args[1].strip().upper()
        _, _, dp, dv = find_adapter_and_device(bus, mac)
        if cmd == "toggle-device" and dp and bool(dv.get("Connected", False)):
            cmd = "disconnect"
        else:
            return cmd_connect_flow(bus, mac, force_repair=False)

    if cmd == "re-pair" and len(args) >= 2:
        return cmd_connect_flow(bus, args[1], force_repair=True)

    if cmd == "disconnect" and len(args) >= 2:
        mac = args[1].strip().upper()
        _, _, dp, dv = find_adapter_and_device(bus, mac)
        dev_name = str(dv.get("Alias") or dv.get("Name") or mac) if dv else mac
        if not dp:
            set_msg("", f"{dev_name} not found", mac)
            sync_eww(build_snapshot(bus))
            return 1
        set_busy(mac, "disconnecting")
        sync_eww(build_snapshot(bus))
        dev_iface = dbus.Interface(bus.get_object("org.bluez", dp), "org.bluez.Device1")
        ok_d, _, _ = dbus_async_call(dev_iface.Disconnect, timeout_sec=10.0)
        set_busy("", "")
        if ok_d:
            set_msg(f"Disconnected {dev_name}", "")
        else:
            set_msg("", f"Failed to disconnect {dev_name}", mac)
        sync_eww(build_snapshot(bus))
        refresh_audio_after_bt()
        return 0 if ok_d else 1

    if cmd == "trust" and len(args) >= 2:
        mac = args[1].strip().upper()
        _, _, dp, dv = find_adapter_and_device(bus, mac)
        if dp:
            dev_name = str(dv.get("Alias") or dv.get("Name") or mac)
            cur = bool(dv.get("Trusted", False))
            props = dbus.Interface(bus.get_object("org.bluez", dp), "org.freedesktop.DBus.Properties")
            props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(not cur))
            set_msg(f"{'Untrusted' if cur else 'Trusted'} {dev_name}", "")
            sync_eww(build_snapshot(bus))
        return 0

    if cmd == "forget" and len(args) >= 2:
        mac = args[1].strip().upper()
        ap, _, dp, dv = find_adapter_and_device(bus, mac)
        dev_name = str(dv.get("Alias") or dv.get("Name") or mac) if dv else mac
        if ap and dp:
            set_busy(mac, "removing")
            sync_eww(build_snapshot(bus))
            try:
                if bool(dv.get("Connected", False)):
                    dev_iface = dbus.Interface(bus.get_object("org.bluez", dp), "org.bluez.Device1")
                    dbus_async_call(dev_iface.Disconnect, timeout_sec=6.0)
                ad_iface = dbus.Interface(bus.get_object("org.bluez", ap), "org.bluez.Adapter1")
                ad_iface.RemoveDevice(dp)
                set_msg(f"Removed {dev_name}", "")
            except dbus.DBusException:
                set_msg("", f"Could not remove {dev_name}", mac)
            set_busy("", "")
            sync_eww(build_snapshot(bus))
            refresh_audio_after_bt()
        return 0

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
