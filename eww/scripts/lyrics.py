#!/usr/bin/env python3
"""lyrics.py — Async LRCLIB lyrics fetcher, disk cache, and timestamp matcher."""

import hashlib
import json
import os
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path

CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell" / "lyrics"
CACHE_DIR.mkdir(parents=True, exist_ok=True)

LRC_LINE_RE = re.compile(r"^\[(\d{1,3}):(\d{2})(?:\.(\d{1,3}))?\](.*)$")


def track_key(title: str, artist: str, album: str) -> str:
    raw = f"{title.strip().lower()}|{artist.strip().lower()}|{album.strip().lower()}"
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:24]


def parse_lrc(synced_text: str):
    lines = []
    for raw in synced_text.splitlines():
        m = LRC_LINE_RE.match(raw.strip())
        if not m:
            continue
        mins = int(m.group(1))
        secs = int(m.group(2))
        frac_str = m.group(3) or "0"
        frac = int(frac_str) / (10 ** len(frac_str))
        text = m.group(4).strip()
        if text:
            lines.append({"t": round(mins * 60 + secs + frac, 2), "text": text})
    lines.sort(key=lambda x: x["t"])
    return lines


def http_get_json(url: str, timeout: float = 6.0):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "waybar-arch-shell/1.0 (https://github.com/OVSSVARUN-2007/waybar-arch-V)"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            return None
        return json.loads(resp.read().decode("utf-8"))


def fetch_and_cache(title: str, artist: str, album: str, duration: float):
    if not title.strip():
        return {"mode": "none", "lines": []}

    cache_file = CACHE_DIR / f"{track_key(title, artist, album)}.json"
    if cache_file.exists():
        try:
            return json.loads(cache_file.read_text(encoding="utf-8"))
        except Exception:
            pass

    params = {
        "track_name": title.strip(),
        "artist_name": artist.strip(),
        "album_name": album.strip(),
    }
    if duration > 0:
        params["duration"] = str(int(round(duration)))

    data = None
    try:
        qs = urllib.parse.urlencode({k: v for k, v in params.items() if v})
        data = http_get_json(f"https://lrclib.net/api/get?{qs}")
    except Exception:
        data = None

    if not data:
        try:
            q = urllib.parse.urlencode({"q": f"{title} {artist}".strip()})
            results = http_get_json(f"https://lrclib.net/api/search?{q}")
            if isinstance(results, list) and results:
                data = results[0]
        except Exception:
            data = None

    result = {"mode": "none", "lines": []}
    if isinstance(data, dict):
        synced = data.get("syncedLyrics") or ""
        plain = data.get("plainLyrics") or ""
        if synced.strip():
            parsed = parse_lrc(synced)
            if parsed:
                result = {"mode": "synced", "lines": parsed}
        if result["mode"] == "none" and plain.strip():
            plain_lines = [line.strip() for line in plain.splitlines() if line.strip()]
            if plain_lines:
                result = {"mode": "plain", "lines": plain_lines[:40]}

    try:
        cache_file.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
    except Exception:
        pass
    return result


def get_window(cache_data: dict, position: float):
    mode = cache_data.get("mode", "none")
    lines = cache_data.get("lines", [])
    if mode == "none" or not lines:
        return {"mode": "none", "prev2": "", "prev1": "", "curr": "", "next1": "", "next2": ""}

    if mode == "plain":
        return {
            "mode": "plain",
            "prev2": "",
            "prev1": "",
            "curr": "\n".join(lines[:12]),
            "next1": "",
            "next2": "",
        }

    idx = 0
    for i, item in enumerate(lines):
        if item["t"] <= position + 0.25:
            idx = i
        else:
            break

    def at(k):
        return lines[k]["text"] if 0 <= k < len(lines) else ""

    return {
        "mode": "synced",
        "prev2": at(idx - 2),
        "prev1": at(idx - 1),
        "curr": at(idx),
        "next1": at(idx + 1),
        "next2": at(idx + 2),
    }


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "--fetch":
        title = sys.argv[2] if len(sys.argv) > 2 else ""
        artist = sys.argv[3] if len(sys.argv) > 3 else ""
        album = sys.argv[4] if len(sys.argv) > 4 else ""
        dur = float(sys.argv[5]) if len(sys.argv) > 5 else 0.0
        res = fetch_and_cache(title, artist, album, dur)
        print(json.dumps({"mode": res["mode"], "count": len(res["lines"])}))
    elif cmd == "--window":
        title = sys.argv[2] if len(sys.argv) > 2 else ""
        artist = sys.argv[3] if len(sys.argv) > 3 else ""
        album = sys.argv[4] if len(sys.argv) > 4 else ""
        pos = float(sys.argv[5]) if len(sys.argv) > 5 else 0.0
        cache_file = CACHE_DIR / f"{track_key(title, artist, album)}.json"
        if cache_file.exists():
            data = json.loads(cache_file.read_text(encoding="utf-8"))
        else:
            data = {"mode": "none", "lines": []}
        print(json.dumps(get_window(data, pos), ensure_ascii=False))


if __name__ == "__main__":
    main()
