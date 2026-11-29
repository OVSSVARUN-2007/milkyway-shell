#!/usr/bin/env python3
"""hypr-ipc-watcher.py — Event-driven Hyprland IPC watcher for fullscreen hiding and multi-monitor focus tracking."""

import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

EWW_SCRIPTS = Path.home() / ".config" / "eww" / "scripts"
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)
FOCUSED_MON_FILE = STATE_DIR / "focused-monitor"
THEME_FILE = STATE_DIR / "theme"

STOP = False
BAR_HIDDEN = False


def read_text(p: Path, default: str = "") -> str:
    try:
        return p.read_text(encoding="utf-8").strip()
    except Exception:
        return default


def get_focused_monitor_state():
    """Return (monitor_name, is_fullscreen) via hyprctl."""
    try:
        mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL))
        focused = next((m for m in mons if m.get("focused")), mons[0] if mons else None)
        if not focused:
            return "", False
        mon_id = str(focused.get("id", 0))
        ws_id = focused.get("activeWorkspace", {}).get("id")
        # Check if active workspace has a fullscreen window
        workspaces = json.loads(subprocess.check_output(["hyprctl", "workspaces", "-j"], text=True, stderr=subprocess.DEVNULL))
        ws = next((w for w in workspaces if w.get("id") == ws_id), None)
        is_fs = bool(ws and ws.get("hasfullscreen"))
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
        subprocess.run(["eww", "close", "dynamic_island", "island_backdrop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        subprocess.run(["pkill", "-SIGUSR1", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        # Re-open dynamic island on focused monitor if island-pill style & media active
        if read_text(THEME_FILE, "floating-islands") not in ("minimal-flat", "flat-blue"):
            try:
                st = json.loads(Path("/tmp/waybar-shell-media.json").read_text())
                if st.get("active"):
                    mon = read_text(FOCUSED_MON_FILE, "")
                    cmd = ["eww", "open", "dynamic_island"]
                    if mon:
                        cmd.extend(["--screen", mon])
                    subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except Exception:
                pass


def sync_focus_and_fullscreen():
    mon, is_fs = get_focused_monitor_state()
    prev_mon = read_text(FOCUSED_MON_FILE, "")
    if mon:
        FOCUSED_MON_FILE.write_text(mon, encoding="utf-8")

    set_bar_hidden(is_fs)

    # Move dynamic island to newly focused monitor when focus changes
    if not is_fs and mon and mon != prev_mon and read_text(THEME_FILE, "floating-islands") not in ("minimal-flat", "flat-blue"):
        if shutil.which("eww"):
            wins = subprocess.run(["eww", "active-windows"], capture_output=True, text=True).stdout
            if "dynamic_island" in wins:
                subprocess.run(["eww", "close", "dynamic_island"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                subprocess.run(["eww", "open", "dynamic_island", "--screen", mon], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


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
        # Dormant wait if not running inside Hyprland
        while not STOP:
            time.sleep(10)
        return

    sync_focus_and_fullscreen()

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
                        continue
                    if not chunk:
                        break
                    buf += chunk.decode("utf-8", errors="ignore")
                    while "\n" in buf:
                        line, buf = buf.split("\n", 1)
                        ev = line.split(">>", 1)[0]
                        if ev in ("fullscreen", "focusedmon", "workspace", "activewindow", "monitoradded", "monitorremoved"):
                            sync_focus_and_fullscreen()
        except Exception:
            time.sleep(1.0)


if __name__ == "__main__":
    main()
