#!/usr/bin/env python3
"""hypr-ipc-watcher.py — Hyprland socket2 listener for fullscreen bar auto-hide, multi-monitor island,
submap updates, unpinned popup workspace auto-close, auto idle inhibition (fullscreen/media), and wallpaper sync."""

import atexit
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

REPO_SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
if str(REPO_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(REPO_SCRIPTS))
try:
    import bus_client as _bus
except Exception:
    _bus = None

STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
CFG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
EWW_SCRIPTS = Path.home() / ".config" / "eww" / "scripts"
WAYBAR_SCRIPTS = Path.home() / ".config" / "waybar" / "scripts"
THEME_FILE = STATE_DIR / "theme"
FOCUSED_MON_FILE = STATE_DIR / "focused-monitor"
SUBMAP_FILE = STATE_DIR / "submap"
WP_MODE_FILE = STATE_DIR / "wallpaper-mode"
WP_PATH_FILE = STATE_DIR / "wallpaper-path"

BAR_HIDDEN = False
_WAYBAR_PID = ""
STOP = False
INHIBIT_PROC = None
LAST_FS_ANY = False
LAST_MEDIA_PLAYING = False
_CFG_MTIME = -1.0
_CFG_IDLE = {"inhibit_on_fullscreen": True, "inhibit_on_media": True}


def current_waybar_pid() -> str:
    try:
        out = subprocess.check_output(["pgrep", "-xo", "waybar"], text=True, stderr=subprocess.DEVNULL).strip()
        return out.splitlines()[0].strip() if out else ""
    except Exception:
        return ""


def read_text(path: Path, default: str = "") -> str:
    try:
        return path.read_text(encoding="utf-8").strip()
    except Exception:
        return default


def get_idle_cfg() -> dict:
    global _CFG_MTIME, _CFG_IDLE
    try:
        st = CFG_FILE.stat()
        if st.st_mtime != _CFG_MTIME:
            _CFG_MTIME = st.st_mtime
            idle_sec = json.loads(CFG_FILE.read_text(encoding="utf-8")).get("idle", {})
            _CFG_IDLE = {
                "inhibit_on_fullscreen": bool(idle_sec.get("inhibit_on_fullscreen", True)),
                "inhibit_on_media": bool(idle_sec.get("inhibit_on_media", True)),
            }
    except Exception:
        pass
    return _CFG_IDLE


def update_idle_inhibitor():
    """Hold a single systemd-inhibit --what=idle lock only while fullscreen or media playback requires it."""
    global INHIBIT_PROC
    cfg = get_idle_cfg()
    want = (cfg["inhibit_on_fullscreen"] and LAST_FS_ANY) or (cfg["inhibit_on_media"] and LAST_MEDIA_PLAYING)
    alive = INHIBIT_PROC is not None and INHIBIT_PROC.poll() is None

    if want and not alive:
        if shutil.which("systemd-inhibit"):
            try:
                INHIBIT_PROC = subprocess.Popen(
                    [
                        "systemd-inhibit",
                        "--what=idle",
                        "--who=waybar-shell",
                        "--why=Fullscreen app or media playback active",
                        "sleep",
                        "infinity",
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except Exception:
                INHIBIT_PROC = None
    elif not want and alive:
        release_idle_inhibitor()


def release_idle_inhibitor():
    global INHIBIT_PROC
    if INHIBIT_PROC is not None:
        try:
            INHIBIT_PROC.terminate()
            INHIBIT_PROC.wait(timeout=1.0)
        except Exception:
            try:
                INHIBIT_PROC.kill()
            except Exception:
                pass
        INHIBIT_PROC = None


atexit.register(release_idle_inhibitor)


def get_focused_monitor_state():
    try:
        mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL))
        active = next((m for m in mons if m.get("focused")), mons[0] if mons else None)
        if not active:
            return "", False, False
        mon_id = str(active.get("id", 0))
        ws_id = active.get("activeWorkspace", {}).get("id")
        vis_ws = {m.get("activeWorkspace", {}).get("id") for m in mons}
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
        is_fs_focused = any(
            c.get("workspace", {}).get("id") == ws_id and int(c.get("fullscreen", 0) or 0) != 0
            for c in clients
        )
        is_fs_any = any(
            c.get("workspace", {}).get("id") in vis_ws and int(c.get("fullscreen", 0) or 0) != 0
            for c in clients
        )
        return mon_id, is_fs_focused, is_fs_any
    except Exception:
        return "", False, False


def set_bar_hidden(hide: bool):
    global BAR_HIDDEN, _WAYBAR_PID
    wb_pid = current_waybar_pid()
    if wb_pid and wb_pid != _WAYBAR_PID:
        # Waybar restarted since our last toggle; its initial mapped state is visible.
        BAR_HIDDEN = False
        _WAYBAR_PID = wb_pid
    if hide == BAR_HIDDEN:
        return
    BAR_HIDDEN = hide
    if hide:
        subprocess.run([str(EWW_SCRIPTS / "popup-toggle.sh"), "--close-all"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["eww", "close", "dynamic_island"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def sync_focus_and_fullscreen():
    global LAST_FS_ANY
    mon, is_fs, is_fs_any = get_focused_monitor_state()
    LAST_FS_ANY = is_fs_any
    update_idle_inhibitor()

    prev_mon = read_text(FOCUSED_MON_FILE, "")
    if mon:
        FOCUSED_MON_FILE.write_text(mon, encoding="utf-8")

    set_bar_hidden(is_fs)
    if _bus is not None:
        _bus.publish("hypr", {"monitor": mon or prev_mon, "fullscreen": is_fs, "fullscreen_any": is_fs_any, "media_inhibit": LAST_MEDIA_PLAYING})

    if not is_fs and mon and mon != prev_mon and read_text(THEME_FILE, "floating-islands") not in ("minimal-flat", "flat-blue"):
        if shutil.which("eww"):
            wins = subprocess.run(["eww", "active-windows"], capture_output=True, text=True).stdout
            if "dynamic_island" in wins:
                subprocess.run(["eww", "close", "dynamic_island"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.run(["eww", "open", "dynamic_island", "--screen", mon], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def check_media_idle_inhibit():
    global LAST_MEDIA_PLAYING
    if not get_idle_cfg()["inhibit_on_media"] or not shutil.which("playerctl"):
        if LAST_MEDIA_PLAYING:
            LAST_MEDIA_PLAYING = False
            update_idle_inhibitor()
        return
    try:
        out = subprocess.check_output(["playerctl", "-a", "status"], text=True, stderr=subprocess.DEVNULL, timeout=1.0)
        playing = any(line.strip() == "Playing" for line in out.splitlines())
    except Exception:
        playing = False
    if playing != LAST_MEDIA_PLAYING:
        LAST_MEDIA_PLAYING = playing
        update_idle_inhibitor()


def detect_wallpaper() -> str:
    for backend in ("awww", "swww"):
        if shutil.which(backend):
            try:
                out = subprocess.check_output([backend, "query"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
                m = re.search(r"currently displaying: image:\s*(.+)$", out, re.M)
                if m and Path(m.group(1).strip()).is_file():
                    return m.group(1).strip()
            except Exception:
                pass
    try:
        loaded = subprocess.check_output(["hyprctl", "hyprpaper", "listloaded"], text=True, stderr=subprocess.DEVNULL, timeout=1.5).splitlines()
        for line in loaded:
            cand = line.strip()
            if cand and Path(cand).is_file():
                return cand
    except Exception:
        pass
    conf = Path.home() / ".config" / "hypr" / "hyprpaper.conf"
    if conf.is_file():
        m = re.search(r"^\s*path\s*=\s*(.+)$", conf.read_text(encoding="utf-8", errors="ignore"), re.M)
        if m:
            p = os.path.expanduser(m.group(1).strip())
            if Path(p).is_file():
                return p
    return ""


def check_wallpaper_sync():
    if read_text(WP_MODE_FILE, "0") != "1":
        return
    wp = detect_wallpaper()
    if wp and wp != read_text(WP_PATH_FILE, ""):
        hook = WAYBAR_SCRIPTS / "wallpaper-hook.sh"
        if hook.is_file():
            subprocess.Popen([str(hook), wp], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    global STOP
    def handle_sig(*_):
        global STOP
        STOP = True
        release_idle_inhibitor()
        raise SystemExit(0)
    signal.signal(signal.SIGTERM, handle_sig)
    signal.signal(signal.SIGINT, handle_sig)

    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    sock_path = Path(runtime) / "hypr" / sig / ".socket2.sock"

    if not sig or not sock_path.exists():
        while not STOP:
            time.sleep(10)
        return

    sync_focus_and_fullscreen()
    check_media_idle_inhibit()
    last_periodic_check = time.time()

    try:
        while not STOP:
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                    s.settimeout(1.0)
                    s.connect(str(sock_path))
                    buf = ""
                    while not STOP:
                        try:
                            chunk = s.recv(4096)
                        except socket.timeout:
                            if time.time() - last_periodic_check >= 5.0:
                                last_periodic_check = time.time()
                                check_media_idle_inhibit()
                                check_wallpaper_sync()
                            continue
                        if not chunk:
                            break
                        buf += chunk.decode("utf-8", errors="ignore")
                        while "\n" in buf:
                            line, buf = buf.split("\n", 1)
                            ev, _, payload = line.partition(">>")
                            if ev == "submap":
                                SUBMAP_FILE.write_text("" if payload == "reset" else payload, encoding="utf-8")
                                subprocess.run(["pkill", "-RTMIN+12", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                            elif ev == "workspace":
                                subprocess.Popen([str(EWW_SCRIPTS / "popup-toggle.sh"), "--workspace-change"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                                sync_focus_and_fullscreen()
                            elif ev in ("monitoradded", "monitoraddedv2", "monitorremoved"):
                                subprocess.Popen([str(EWW_SCRIPTS / "popup-toggle.sh"), "--close-all"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                                sync_focus_and_fullscreen()
                                subprocess.Popen([str(EWW_SCRIPTS / "dock.sh"), "--refresh"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                                if _bus is not None:
                                    _bus.publish("hypr", {"event": ev, "payload": payload})
                            elif ev in ("fullscreen", "focusedmon", "activewindow"):
                                sync_focus_and_fullscreen()
            except Exception:
                time.sleep(1.0)
    finally:
        release_idle_inhibitor()


if __name__ == "__main__":
    main()
