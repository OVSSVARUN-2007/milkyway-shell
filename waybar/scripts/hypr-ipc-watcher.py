#!/usr/bin/env python3
"""hypr-ipc-watcher.py — Hyprland socket2 listener for fullscreen bar auto-hide, multi-monitor island,
submap updates, unpinned popup workspace auto-close, and automatic wallpaper palette sync."""

import json
import os
import re
import shutil
import socket
import signal
import subprocess
import time
from pathlib import Path

STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
EWW_SCRIPTS = Path.home() / ".config" / "eww" / "scripts"
WAYBAR_SCRIPTS = Path.home() / ".config" / "waybar" / "scripts"
THEME_FILE = STATE_DIR / "theme"
FOCUSED_MON_FILE = STATE_DIR / "focused-monitor"
SUBMAP_FILE = STATE_DIR / "submap"
WP_MODE_FILE = STATE_DIR / "wallpaper-mode"
WP_PATH_FILE = STATE_DIR / "wallpaper-path"

BAR_HIDDEN = False
STOP = False


def read_text(path: Path, default: str = "") -> str:
    try:
        return path.read_text(encoding="utf-8").strip()
    except Exception:
        return default


def get_focused_monitor_state():
    try:
        mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL))
        active = next((m for m in mons if m.get("focused")), mons[0] if mons else None)
        if not active:
            return "", False
        mon_id = str(active.get("id", 0))
        ws_id = active.get("activeWorkspace", {}).get("id")
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
        is_fs = any(
            c.get("workspace", {}).get("id") == ws_id and int(c.get("fullscreen", 0) or 0) != 0
            for c in clients
        )
        return mon_id, is_fs
    except Exception:
        return "", False


def set_bar_hidden(hide: bool):
    global BAR_HIDDEN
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
    mon, is_fs = get_focused_monitor_state()
    prev_mon = read_text(FOCUSED_MON_FILE, "")
    if mon:
        FOCUSED_MON_FILE.write_text(mon, encoding="utf-8")

    set_bar_hidden(is_fs)

    if not is_fs and mon and mon != prev_mon and read_text(THEME_FILE, "floating-islands") not in ("minimal-flat", "flat-blue"):
        if shutil.which("eww"):
            wins = subprocess.run(["eww", "active-windows"], capture_output=True, text=True).stdout
            if "dynamic_island" in wins:
                subprocess.run(["eww", "close", "dynamic_island"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.run(["eww", "open", "dynamic_island", "--screen", mon], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def detect_wallpaper() -> str:
    if shutil.which("swww"):
        try:
            out = subprocess.check_output(["swww", "query"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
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
    last_wp_check = time.time()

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
                        if time.time() - last_wp_check >= 5.0:
                            last_wp_check = time.time()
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
                        elif ev in ("fullscreen", "focusedmon", "activewindow", "monitoradded", "monitorremoved"):
                            sync_focus_and_fullscreen()
        except Exception:
            time.sleep(1.0)


if __name__ == "__main__":
    main()
