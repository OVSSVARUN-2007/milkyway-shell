#!/usr/bin/env python3
"""media-daemon.py — Event-driven MPRIS media follower, art/lyrics coordinator, and 1s expanded-only position updater."""

import json
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

EWW_SCRIPTS = Path(__file__).resolve().parent
REPO_SCRIPTS = Path(__file__).resolve().parents[2] / "scripts"
if str(REPO_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(REPO_SCRIPTS))
try:
    import bus_client as _bus
except Exception:
    _bus = None
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
STATE_DIR.mkdir(parents=True, exist_ok=True)

STATE_JSON = Path("/tmp/waybar-shell-media.json")
MEDIA_PILL_STATE = Path("/tmp/media-pill-state.json")
STATE_TSV = Path("/tmp/waybar-shell-media.tsv")
ISLAND_CSS = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar" / "island-state.css"
FOLLOWED_FILE = STATE_DIR / "followed-player"
LIKES_FILE = STATE_DIR / "likes.json"
ART_COLORS_JSON = STATE_DIR / "art-colors.json"
THEME_FILE = STATE_DIR / "theme"
ISLAND_STATE_FILE = STATE_DIR / "island-state"
ACTIVE_POPUP_FILE = STATE_DIR / "active-popup"
QS_POPOVER_FILE = STATE_DIR / "qs-popover.json"
SEEK_TS_FILE = STATE_DIR / "media-seek-ts"

FMT = "{{playerName}}\x1f{{status}}\x1f{{title}}\x1f{{artist}}\x1f{{album}}\x1f{{mpris:artUrl}}\x1f{{mpris:length}}\x1f{{xesam:url}}"

lock = threading.Lock()
current_state = {
    "active": False,
    "player": "",
    "player_instance": "",
    "status": "Stopped",
    "title": "",
    "artist": "",
    "album": "",
    "url": "",
    "art_url": "",
    "art": str(STATE_DIR / "art" / "placeholder.png"),
    "duration": 0.0,
    "position": 0.0,
    "pos_updated_at": 0.0,
    "app_volume": 100,
    "app_muted": False,
    "media_accent_primary": "#2dd4bf",
    "media_accent_secondary": "#e5a95c",
    "lyrics_mode": "none",
    "lyric_prev1": "",
    "lyric_curr": "",
    "lyric_next1": "",
    "players": [],
    "liked": False,
}
last_track_sig = ""
last_css_state = None
stop_event = threading.Event()


def has_eww_daemon() -> bool:
    return shutil.which("eww") is not None and subprocess.run(
        ["pgrep", "-x", "eww(-wayland|-x11)?"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    ).returncode == 0


def read_text(path: Path, default: str = "") -> str:
    try:
        return path.read_text(encoding="utf-8").strip()
    except Exception:
        return default


def fmt_time(sec: float) -> str:
    s = max(0, int(sec))
    if s >= 3600:
        return f"{s // 3600}:{(s % 3600) // 60:02d}:{s % 60:02d}"
    return f"{s // 60}:{s % 60:02d}"


def fmt_remaining(pos: float, dur: float) -> str:
    if dur <= 0:
        return "-0:00"
    return f"-{fmt_time(max(0.0, dur - pos))}"


_can_seek_cache: dict[str, bool] = {}


def check_can_seek(player_inst: str, track_sig: str, dur: float) -> bool:
    if dur <= 0 or not player_inst:
        return False
    key = f"{player_inst}|{track_sig}"
    if key in _can_seek_cache:
        return _can_seek_cache[key]
    res = True
    if shutil.which("gdbus"):
        try:
            out = subprocess.check_output(
                [
                    "gdbus", "call", "--session",
                    "--dest", f"org.mpris.MediaPlayer2.{player_inst}",
                    "--object-path", "/org/mpris/MediaPlayer2",
                    "--method", "org.freedesktop.DBus.Properties.Get",
                    "org.mpris.MediaPlayer2.Player", "CanSeek",
                ],
                text=True, stderr=subprocess.DEVNULL, timeout=1.0,
            ).strip().lower()
            if "false" in out:
                res = False
        except Exception:
            pass
    if len(_can_seek_cache) > 24:
        _can_seek_cache.clear()
    _can_seek_cache[key] = res
    return res


def read_shuffle_loop(player_inst: str) -> tuple[bool, str]:
    shuf = False
    loop = "None"
    if not player_inst:
        return shuf, loop
    try:
        s_out = subprocess.check_output(
            ["playerctl", "-p", player_inst, "shuffle"], text=True, stderr=subprocess.DEVNULL, timeout=0.6
        ).strip().lower()
        shuf = s_out in ("on", "true", "1")
    except Exception:
        pass
    try:
        l_out = subprocess.check_output(
            ["playerctl", "-p", player_inst, "loop"], text=True, stderr=subprocess.DEVNULL, timeout=0.6
        ).strip()
        if l_out in ("None", "Track", "Playlist"):
            loop = l_out
    except Exception:
        pass
    return shuf, loop


_marquee_tick = 0


def marquee_window(text: str, width: int, playing: bool, offset: int = 0) -> str:
    if not text:
        return ""
    if len(text) <= width:
        return text
    if not playing:
        return text[: max(1, width - 1)] + "…"
    padded = f"{text}   •   {text}"
    cycle = len(text) + 7
    idx = offset % cycle
    return padded[idx : idx + width]


def read_art_colors() -> tuple[str, str]:
    try:
        d = json.loads(ART_COLORS_JSON.read_text(encoding="utf-8"))
        return str(d.get("primary") or "#38bdf8"), str(d.get("secondary") or "#a855f7")
    except Exception:
        return "#38bdf8", "#a855f7"


_app_audio_cache = {"ts": 0.0, "player": "", "vol": 100, "muted": False}


def query_app_audio(player_inst: str, force: bool = False) -> tuple[int, bool]:
    now = time.time()
    if not force and _app_audio_cache["player"] == player_inst and (now - _app_audio_cache["ts"]) < 2.0:
        return _app_audio_cache["vol"], _app_audio_cache["muted"]
    vol, muted = 100, False
    pid = ""
    if player_inst and shutil.which("gdbus"):
        try:
            out = subprocess.check_output(
                [
                    "gdbus", "call", "--session",
                    "--dest", f"org.mpris.MediaPlayer2.{player_inst}",
                    "--object-path", "/org/freedesktop/DBus",
                    "--method", "org.freedesktop.DBus.GetConnectionUnixProcessID",
                    f"org.mpris.MediaPlayer2.{player_inst}",
                ],
                text=True, stderr=subprocess.DEVNULL, timeout=0.4,
            )
            digits = "".join(c for c in out if c.isdigit())
            if digits:
                pid = digits
        except Exception:
            pass
    matched = None
    if shutil.which("pactl"):
        try:
            inputs = json.loads(subprocess.check_output(["pactl", "-f", "json", "list", "sink-inputs"], text=True, stderr=subprocess.DEVNULL, timeout=0.6))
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
        vols = list((matched.get("volume") or {}).values())
        if vols:
            try:
                vol = int(str(vols[0].get("value_percent", "100%")).rstrip("%").strip())
            except Exception:
                vol = 100
        muted = bool(matched.get("mute"))
    elif shutil.which("wpctl"):
        try:
            wout = subprocess.check_output(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], text=True, stderr=subprocess.DEVNULL, timeout=0.5)
            for tok in wout.split():
                if tok.replace(".", "", 1).isdigit():
                    vol = int(round(float(tok) * 100))
                    break
            muted = "[MUTED]" in wout
        except Exception:
            pass
    _app_audio_cache.update({"ts": now, "player": player_inst, "vol": vol, "muted": muted})
    return vol, muted


def player_icon(name: str) -> str:
    n = name.lower()
    if "spotify" in n:
        return "󰓇"
    if "firefox" in n:
        return "󰈹"
    if "chrom" in n or "brave" in n:
        return ""
    if "vlc" in n:
        return "󰕼"
    if "mpv" in n:
        return ""
    return "󰎇"


def load_likes() -> set:
    try:
        return set(json.loads(LIKES_FILE.read_text(encoding="utf-8")))
    except Exception:
        return set()


def get_players() -> list:
    try:
        out = subprocess.check_output(["playerctl", "-l"], text=True, stderr=subprocess.DEVNULL)
        return [p.strip() for p in out.splitlines() if p.strip()]
    except Exception:
        return []


def any_active_player() -> bool:
    """Return True if at least one player is Playing or Paused with metadata."""
    try:
        out = subprocess.check_output(
            ["playerctl", "-a", "metadata", "--format", "{{status}}\x1f{{title}}"],
            text=True,
            stderr=subprocess.DEVNULL,
        )
        for line in out.splitlines():
            parts = line.split("\x1f", 1)
            st = parts[0].strip() if parts else ""
            title = parts[1].strip() if len(parts) > 1 else ""
            if st in ("Playing", "Paused") or title:
                return True
    except Exception:
        pass
    return False


def is_position_needed() -> bool:
    st = read_text(ISLAND_STATE_FILE, "pill")
    pop = read_text(ACTIVE_POPUP_FILE, "")
    if st == "expanded" or pop in ("media", "media_popup", "dynamic_island", "standby_overlay"):
        return True
    if QS_POPOVER_FILE.is_file():
        try:
            q = json.loads(QS_POPOVER_FILE.read_text(encoding="utf-8"))
            if isinstance(q, dict) and q.get("open") and q.get("tab") == "media":
                return True
        except Exception:
            pass
    return False


def eww_update(pairs: dict):
    if not has_eww_daemon():
        return
    args = ["eww", "update"]
    for k, v in pairs.items():
        if isinstance(v, bool):
            args.append(f"{k}={'true' if v else 'false'}")
        elif isinstance(v, (int, float)):
            args.append(f"{k}={v}")
        else:
            args.append(f"{k}={v}")
    subprocess.run(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def ensure_island_visibility(active: bool):
    """Sync media state with eww; pill now lives inside Waybar while expanded card opens on click."""
    if not has_eww_daemon():
        return
    if not active:
        island_state = read_text(ISLAND_STATE_FILE, "hidden")
        if island_state == "expanded":
            ISLAND_STATE_FILE.write_text("hidden", encoding="utf-8")
            eww_update({"island_state": "hidden"})
            wins = subprocess.run(["eww", "active-windows"], capture_output=True, text=True).stdout
            if "dynamic_island" in wins:
                subprocess.run(["eww", "close", "dynamic_island"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def render_waybar_island_css(active: bool, theme: str) -> str:
    """Return theme-aware #island-pill / #flat-media CSS for Waybar."""
    if not active:
        return (
            "/* Managed automatically by media-daemon.py */\n"
            "#island-pill,\n"
            "#flat-media {\n"
            "  background: transparent;\n"
            "  border: none;\n"
            "  box-shadow: none;\n"
            "  padding: 0;\n"
            "  margin: 0;\n"
            "}\n"
        )
    flat_css = (
        "#flat-media {\n"
        "  background: @ui_surface_alt;\n"
        "  border: 1px solid @ui_border;\n"
        "  border-radius: 5px;\n"
        "  padding: 1px 8px 1px 3px;\n"
        "  margin: 4px 0 4px 10px;\n"
        "}\n"
        if theme in ("meridian", "minimal-flat", "flat-blue", "minimal-solid")
        else (
            "#flat-media {\n"
            "  background: @surface_alt;\n"
            "  border: 1px solid @border_active;\n"
            "  border-radius: 6px;\n"
            "  padding: 1px 8px 1px 3px;\n"
            "  margin: 4px 4px;\n"
            "}\n"
        )
    )
    if theme == "cyberpunk-neon":
        island_css = (
            "#island-pill {\n"
            "  background: linear-gradient(175deg, @liquid_sheen 0%, @surface_alt 42%, @water_depth 100%);\n"
            "  border-top: 1.5px solid @liquid_rim;\n"
            "  border-left: 1px solid @border_active;\n"
            "  border-right: 1px solid @border_active;\n"
            "  border-bottom: 1px solid @border_active;\n"
            "  border-radius: 3px;\n"
            "  box-shadow: inset 0 1px 0 @glass_highlight, 0 0 10px @liquid_glow;\n"
            "  padding: 2px 9px 2px 4px;\n"
            "  margin: 2px 4px;\n"
            "}\n"
        )
    elif theme == "neumorphism":
        island_css = (
            "#island-pill {\n"
            "  background: linear-gradient(175deg, @liquid_sheen 0%, @bar_bg 42%, @water_depth 100%);\n"
            "  border-top: 1px solid @liquid_rim;\n"
            "  border-radius: 14px;\n"
            "  box-shadow: inset 2px 2px 4px @neu_dark, inset -1px -1px 3px @neu_light, 0 0 10px @liquid_glow;\n"
            "  padding: 2px 10px 2px 4px;\n"
            "  margin: 2px 4px;\n"
            "}\n"
        )
    elif theme in ("floating-islands", "floating-purple"):
        island_css = (
            "#island-pill {\n"
            "  background: linear-gradient(175deg, @liquid_sheen 0%, @bar_bg 36%, @water_depth 100%);\n"
            "  border-top: 1.5px solid @liquid_rim;\n"
            "  border-left: 1px solid @water_rim;\n"
            "  border-right: 1px solid @water_rim;\n"
            "  border-bottom: 1px solid @border_subtle;\n"
            "  border-radius: 999px;\n"
            "  box-shadow: inset 0 1px 0 @glass_highlight, inset 0 -1px 0 @water_sheen, 0 0 14px @liquid_glow;\n"
            "  padding: 2px 10px 2px 4px;\n"
            "  margin: 2px 0;\n"
            "}\n"
        )
    else:
        island_css = (
            "#island-pill {\n"
            "  background: linear-gradient(175deg, @liquid_sheen 0%, @surface_alt 38%, @water_depth 100%);\n"
            "  border-top: 1.5px solid @liquid_rim;\n"
            "  border-left: 1px solid @water_rim;\n"
            "  border-right: 1px solid @water_rim;\n"
            "  border-bottom: 1px solid @border_subtle;\n"
            "  border-radius: 999px;\n"
            "  box-shadow: inset 0 1px 0 @glass_highlight, inset 0 -1px 0 @water_sheen, 0 0 12px @liquid_glow;\n"
            "  padding: 2px 10px 2px 4px;\n"
            "  margin: 2px 6px;\n"
            "}\n"
        )
    return "/* Managed automatically by media-daemon.py */\n" + island_css + flat_css


def sync_waybar_island_css(active: bool, reload_waybar: bool = True):
    global last_css_state
    theme = read_text(THEME_FILE, "minimal-flat")
    target_state = (bool(active), theme)
    if last_css_state == target_state:
        return
    last_css_state = target_state
    ISLAND_CSS.write_text(render_waybar_island_css(bool(active), theme), encoding="utf-8")
    if reload_waybar:
        subprocess.run(["pkill", "-SIGUSR2", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def _clean_tsv(val: str) -> str:
    return (val or "").replace("\t", " ").replace("\n", " ").replace("\r", "")


def write_state_file(state: dict, notify_waybar: bool = True):
    dur = float(state.get("duration") or 0.0)
    pos = float(state.get("position") or 0.0)
    pct = round((pos / dur) * 100.0, 2) if dur > 0 else 0.0
    enriched = dict(state)
    enriched["progress"] = pct
    enriched["position_str"] = fmt_time(pos)
    enriched["duration_str"] = fmt_time(dur)
    enriched["remaining_str"] = fmt_remaining(pos, dur)
    c1, c2 = read_art_colors()
    enriched["media_accent_primary"] = c1
    enriched["media_accent_secondary"] = c2

    payload_json = json.dumps(enriched, ensure_ascii=False)
    for dst_path in (STATE_JSON, MEDIA_PILL_STATE):
        tmp_json = dst_path.with_suffix(".json.tmp")
        tmp_json.write_text(payload_json, encoding="utf-8")
        tmp_json.replace(dst_path)
    if _bus is not None:
        _bus.publish("media", enriched)

    tsv_line = "\t".join([
        "true" if enriched.get("active") else "false",
        _clean_tsv(enriched.get("status", "Stopped")),
        enriched["position_str"],
        enriched["duration_str"],
        str(pct),
        _clean_tsv(enriched.get("title", "")),
        _clean_tsv(enriched.get("artist", "")),
    ]) + "\n"
    tmp_tsv = STATE_TSV.with_suffix(".tsv.tmp")
    tmp_tsv.write_text(tsv_line, encoding="utf-8")
    tmp_tsv.replace(STATE_TSV)

    theme = read_text(THEME_FILE, "minimal-flat")
    changed = last_css_state != (bool(state.get("active")), theme)
    sync_waybar_island_css(bool(state.get("active")))
    if changed:
        time.sleep(0.12)
    if notify_waybar or changed:
        subprocess.run(["pkill", "-RTMIN+9", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-RTMIN+8", "-x", "waybar"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def sync_lyrics_window(state: dict):
    if state["active"] and state["title"]:
        try:
            out = subprocess.check_output(
                [
                    str(EWW_SCRIPTS / "lyrics.py"),
                    "--window",
                    state["title"],
                    state["artist"],
                    state["album"],
                    str(state["position"]),
                ],
                text=True,
                stderr=subprocess.DEVNULL,
            )
            win = json.loads(out)
            curr_line = win.get("curr", "")
            prev_line = win.get("prev1", "")
            next_line = win.get("next1", "")
            lmode = win.get("mode", "none")
            state["lyrics_mode"] = lmode
            state["lyric_prev1"] = prev_line
            state["lyric_curr"] = curr_line
            state["lyric_next1"] = next_line
            eww_update(
                {
                    "lyrics_mode": lmode,
                    "lyric_prev2": win.get("prev2", ""),
                    "lyric_prev1": prev_line,
                    "lyric_curr": curr_line,
                    "lyric_next1": next_line,
                    "lyric_next2": win.get("next2", ""),
                }
            )
        except Exception:
            pass
    else:
        state["lyrics_mode"] = "none"
        state["lyric_prev1"] = ""
        state["lyric_curr"] = ""
        state["lyric_next1"] = ""
        eww_update({"lyrics_mode": "none", "lyric_curr": ""})


def async_track_assets(title: str, artist: str, album: str, art_url: str, duration: float):
    def worker():
        if art_url.startswith("file://"):
            p = Path(art_url[7:])
            if not p.exists():
                time.sleep(0.3)
        track_sig = f"{title}|{artist}|{album}"
        art_proc = subprocess.run(
            [str(EWW_SCRIPTS / "media-art.sh"), art_url, track_sig],
            capture_output=True,
            text=True,
        )
        art_path = art_proc.stdout.strip()
        with lock:
            if art_path:
                current_state["art"] = art_path
            c1, c2 = read_art_colors()
            current_state["media_accent_primary"] = c1
            current_state["media_accent_secondary"] = c2
            eww_update({
                "media_accent_primary": c1,
                "media_accent_secondary": c2,
            })
            write_state_file(current_state)
        subprocess.run(
            [str(EWW_SCRIPTS / "lyrics.py"), "--fetch", title, artist, album, str(duration)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        with lock:
            sync_lyrics_window(current_state)

    threading.Thread(target=worker, daemon=True).start()


def resolve_instance(base_player: str, players: list) -> str:
    """Resolve exact playerctl -l instance (e.g. firefox.instance_1_52) for accurate position queries."""
    if not base_player or not players:
        return base_player
    if base_player in players:
        return base_player
    for p in players:
        if p.startswith(base_player + ".") or base_player.startswith(p + "."):
            return p
    return base_player


def pick_best_snapshot():
    """Return prioritized MPRIS metadata line (followed -> Playing -> Paused) with exact instance, or None."""
    players = get_players()
    if not players:
        return None
    followed = read_text(FOLLOWED_FILE, "")
    ordered = []
    if followed and followed in players:
        ordered.append(followed)
    for p in players:
        if p not in ordered:
            ordered.append(p)

    playing_cand = None
    paused_cand = None
    for inst in ordered:
        try:
            ln = subprocess.check_output(
                ["playerctl", "-p", inst, "metadata", "--format", FMT],
                text=True,
                stderr=subprocess.DEVNULL,
            ).strip()
        except Exception:
            continue
        if not ln:
            continue
        parts = ln.split("\x1f")
        if len(parts) < 7:
            continue
        p, st, title = parts[0].strip(), parts[1].strip(), parts[2].strip()
        tagged = f"{inst}\x1f" + "\x1f".join(parts[1:])
        if followed and (inst == followed or p == followed):
            if st in ("Playing", "Paused") or title:
                return tagged
        if st == "Playing" and playing_cand is None:
            playing_cand = tagged
        elif (st == "Paused" or title) and paused_cand is None:
            paused_cand = tagged
    return playing_cand or paused_cand


def apply_line(line: str, force_best: bool = True):
    global last_track_sig
    if force_best:
        best = pick_best_snapshot()
        if best:
            line = best
    parts = line.rstrip("\n").split("\x1f")
    if len(parts) < 7:
        return
    player, status, title, artist, album, art_url, length_us = parts[:7]
    track_url = parts[7] if len(parts) > 7 else ""
    players = get_players()
    player_inst = resolve_instance(player, players)
    followed = read_text(FOLLOWED_FILE, "")
    if followed and followed not in players:
        FOLLOWED_FILE.unlink(missing_ok=True)

    try:
        dur = int(length_us) / 1_000_000.0 if length_us.strip() else 0.0
    except ValueError:
        dur = 0.0

    pos = None
    if player_inst:
        try:
            pos_out = subprocess.check_output(
                ["playerctl", "-p", player_inst, "position"], text=True, stderr=subprocess.DEVNULL
            ).strip()
            if pos_out:
                pos = float(pos_out)
        except Exception:
            pos = None

    track_sig = f"{title}|{artist}|{album}"
    likes = load_likes()
    liked = track_sig in likes
    player_items = [
        {"name": p, "icon": player_icon(p), "active": (p == player_inst or p == player or p.startswith(player + ".") or player.startswith(p + "."))} for p in players
    ]

    try:
        seek_ts = float(read_text(SEEK_TS_FILE, "0") or 0)
    except Exception:
        seek_ts = 0.0
    now_t = time.time()
    in_seek_holdoff = (now_t - seek_ts) < 3.5

    if not title and players and in_seek_holdoff:
        return

    with lock:
        same_track = track_sig == last_track_sig and bool(track_sig.strip("|"))
        if dur <= 0 and same_track and float(current_state.get("duration") or 0.0) > 0:
            dur = float(current_state["duration"])
        prev_pos = float(current_state.get("position") or 0.0)
        prev_ts = float(current_state.get("pos_updated_at") or now_t)
        if in_seek_holdoff and same_track:
            try:
                st_disk = json.loads(STATE_JSON.read_text(encoding="utf-8"))
                pos = float(st_disk.get("position") or prev_pos)
            except Exception:
                pos = prev_pos
        elif pos is None or (pos <= 0.05 and same_track and prev_pos > 1.0):
            # Keep/advance software position when browser MPRIS temporarily omits or zeros Position
            if status == "Playing" and same_track and prev_pos > 0.0:
                dt = max(0.0, min(5.0, now_t - prev_ts))
                pos = min(dur, prev_pos + dt) if dur > 0 else (prev_pos + dt)
            elif same_track:
                pos = prev_pos
            else:
                pos = 0.0
        is_active = bool(players and title and (status != "Stopped" or bool(title)))
        can_seek = check_can_seek(player_inst or player, track_sig, dur) if is_active else False
        shuffle_on, loop_mode = read_shuffle_loop(player_inst or player) if is_active else (False, "None")
        app_vol, app_mut = query_app_audio(player_inst or player) if is_active else (100, False)
        c1, c2 = read_art_colors()
        prev_status = current_state.get("status")
        prev_active = current_state.get("active")
        current_state.update(
            {
                "active": is_active,
                "player": player_inst or player,
                "player_instance": player_inst,
                "status": status or "Stopped",
                "title": title,
                "artist": artist,
                "album": album,
                "url": track_url,
                "art_url": art_url,
                "duration": dur,
                "position": pos,
                "pos_updated_at": now_t,
                "can_seek": can_seek,
                "shuffle": shuffle_on,
                "loop": loop_mode,
                "app_volume": app_vol,
                "app_muted": app_mut,
                "media_accent_primary": c1,
                "media_accent_secondary": c2,
                "players": player_items,
                "liked": liked,
            }
        )
        pct = round((pos / dur) * 100.0, 2) if dur > 0 else 0.0
        display = f"{title} — {artist}" if artist else title
        is_playing = current_state["status"] == "Playing"
        eww_update(
            {
                "media_active": current_state["active"],
                "media_player": player,
                "media_status": current_state["status"],
                "media_title": title or "Nothing Playing",
                "media_artist": artist or "",
                "media_album": album or "",
                "media_title_scroll": marquee_window(title or "Nothing Playing", 24, is_playing, _marquee_tick),
                "media_artist_scroll": marquee_window(f"{artist} · {album}" if (artist and album) else (artist or album), 28, is_playing, _marquee_tick),
                "media_display": display or "Nothing Playing",
                "media_duration": int(round(dur)),
                "media_duration_str": fmt_time(dur),
                "media_remaining_str": fmt_remaining(pos, dur),
                "media_can_seek": can_seek,
                "media_shuffle": shuffle_on,
                "media_loop": loop_mode,
                "app_volume": app_vol,
                "app_muted": app_mut,
                "media_accent_primary": c1,
                "media_accent_secondary": c2,
                "media_position": int(pos),
                "media_position_str": fmt_time(pos),
                "media_progress": pct,
                "media_liked": liked,
                "media_players_json": json.dumps(player_items),
                "media_player_count": len(players),
            }
        )
        notify = (track_sig != last_track_sig) or (prev_status != current_state["status"]) or (prev_active != is_active)
        write_state_file(current_state, notify_waybar=notify)
        ensure_island_visibility(current_state["active"])

    if current_state["active"] and track_sig != last_track_sig:
        last_track_sig = track_sig
        async_track_assets(title, artist, album, art_url, dur)


def set_inactive():
    global last_track_sig
    last_track_sig = ""
    Path("/tmp/waybar-shell-island-thumb.png").unlink(missing_ok=True)
    Path("/tmp/waybar-shell-flat-art.png").unlink(missing_ok=True)
    with lock:
        current_state.update(
            {
                "active": False,
                "player": "",
                "status": "Stopped",
                "title": "",
                "artist": "",
                "album": "",
                "duration": 0.0,
                "position": 0.0,
                "players": [],
                "liked": False,
            }
        )
        eww_update(
            {
                "media_active": False,
                "media_status": "Stopped",
                "media_title": "",
                "media_artist": "",
                "media_album": "",
                "media_title_scroll": "Nothing Playing",
                "media_artist_scroll": "",
                "media_display": "",
                "media_remaining_str": "-0:00",
                "media_can_seek": False,
                "media_shuffle": False,
                "media_loop": "None",
                "media_player_count": 0,
                "media_players_json": "[]",
                "lyrics_mode": "none",
            }
        )
        write_state_file(current_state)
        ensure_island_visibility(False)


def position_loop():
    """Poll position every 1s while Playing and reconcile background player changes smoothly."""
    global _marquee_tick
    miss_count = 0
    while not stop_event.is_set():
        with lock:
            is_playing = current_state["active"] and current_state["status"] == "Playing"
        time.sleep(1.0 if is_playing else 2.0)
        best = pick_best_snapshot()
        if best is None:
            try:
                seek_ts = float(read_text(SEEK_TS_FILE, "0") or 0)
            except Exception:
                seek_ts = 0.0
            if (time.time() - seek_ts) < 3.5 and get_players():
                continue
            miss_count += 1
            if miss_count < 2 and get_players():
                continue
            with lock:
                was_active = current_state["active"]
            if was_active:
                set_inactive()
            miss_count = 0
            continue
        miss_count = 0

        parts = best.split("\x1f")
        if len(parts) < 7:
            continue
        b_player, b_status, b_title, b_artist, b_album = parts[0], parts[1], parts[2], parts[3], parts[4]
        b_sig = f"{b_title}|{b_artist}|{b_album}"

        with lock:
            cur_player = current_state["player"]
            cur_status = current_state["status"]
            cur_sig = f"{current_state['title']}|{current_state['artist']}|{current_state['album']}"
            dur = float(current_state["duration"] or 0.0)

        # If another player started in background, track changed, or status flipped, apply full metadata snapshot
        if b_sig != cur_sig or b_player != cur_player or b_status != cur_status or (dur <= 0 and parts[6].strip()):
            apply_line(best, force_best=False)
            continue

        if b_status != "Playing" or not b_player:
            continue

        pos = None
        try:
            pos_out = subprocess.check_output(
                ["playerctl", "-p", b_player, "position"], text=True, stderr=subprocess.DEVNULL
            ).strip()
            if pos_out:
                pos = float(pos_out)
        except Exception:
            pos = None

        if dur <= 0:
            try:
                len_out = subprocess.check_output(
                    ["playerctl", "-p", b_player, "metadata", "mpris:length"], text=True, stderr=subprocess.DEVNULL
                ).strip()
                if len_out:
                    dur = int(len_out) / 1_000_000.0
            except Exception:
                pass

        now_t = time.time()
        try:
            seek_ts = float(read_text(SEEK_TS_FILE, "0") or 0)
        except Exception:
            seek_ts = 0.0
        if (now_t - seek_ts) < 3.5:
            continue

        with lock:
            prev_pos = float(current_state.get("position") or 0.0)
            prev_ts = float(current_state.get("pos_updated_at") or now_t)
            if pos is None or (pos <= 0.05 and prev_pos > 1.0):
                dt = max(0.0, min(5.0, now_t - prev_ts))
                pos = min(dur, prev_pos + dt) if dur > 0 else (prev_pos + dt)
            pct = round((pos / dur) * 100.0, 2) if dur > 0 else 0.0
            current_state["duration"] = dur
            current_state["position"] = pos
            current_state["pos_updated_at"] = now_t
            write_state_file(current_state, notify_waybar=False)
            if is_position_needed():
                _marquee_tick += 1
                app_vol, app_mut = query_app_audio(current_state.get("player", ""))
                current_state["app_volume"] = app_vol
                current_state["app_muted"] = app_mut
                title_s = current_state.get("title") or "Nothing Playing"
                art_s = current_state.get("artist") or ""
                alb_s = current_state.get("album") or ""
                sub_s = f"{art_s} · {alb_s}" if (art_s and alb_s) else (art_s or alb_s)
                sync_lyrics_window(current_state)
                eww_update(
                    {
                        "media_duration": int(round(dur)),
                        "media_duration_str": fmt_time(dur),
                        "media_remaining_str": fmt_remaining(pos, dur),
                        "media_can_seek": bool(current_state.get("can_seek", dur > 0)),
                        "media_title_scroll": marquee_window(title_s, 24, True, _marquee_tick),
                        "media_artist_scroll": marquee_window(sub_s, 28, True, _marquee_tick),
                        "app_volume": app_vol,
                        "app_muted": app_mut,
                        "media_position": int(pos),
                        "media_position_str": fmt_time(pos),
                        "media_progress": pct,
                    }
                )
                write_state_file(current_state, notify_waybar=False)


def main():
    if shutil.which("playerctl") is None:
        set_inactive()
        while not stop_event.is_set():
            time.sleep(10)
        return

    signal.signal(signal.SIGTERM, lambda *_: stop_event.set())
    signal.signal(signal.SIGINT, lambda *_: stop_event.set())

    threading.Thread(target=position_loop, daemon=True).start()

    while not stop_event.is_set():
        players = get_players()
        if not players or not any_active_player():
            set_inactive()
            time.sleep(2.0)
            continue

        followed = read_text(FOLLOWED_FILE, "")
        cmd = ["playerctl"]
        if followed and followed in players:
            cmd.extend(["-p", followed])
        else:
            cmd.append("-a")
        cmd.extend(["--follow", "metadata", "--format", FMT])

        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        try:
            assert proc.stdout is not None
            for line in proc.stdout:
                if stop_event.is_set():
                    break
                if line.strip():
                    apply_line(line)
                elif not any_active_player():
                    set_inactive()
                    break
        finally:
            proc.terminate()
            proc.wait()
        if not any_active_player():
            set_inactive()
        time.sleep(1.5)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--sync-css":
        active = False
        try:
            if STATE_JSON.exists():
                active = bool(json.loads(STATE_JSON.read_text(encoding="utf-8")).get("active"))
        except Exception:
            active = False
        sync_waybar_island_css(active, reload_waybar=False)
    else:
        main()
