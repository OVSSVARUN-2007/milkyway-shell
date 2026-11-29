#!/usr/bin/env bash
# media-bar.sh — Shared Waybar helper for Dynamic Island and Minimal media pills.
# For --bars/--island-bars, streams smooth 20 FPS cava waveforms while Playing with zero per-frame forks.

set -euo pipefail

MODE="${1:---title}"
STATE_JSON="/tmp/waybar-shell-media.json"

if [[ "$MODE" == "--bars" || "$MODE" == "--island-bars" ]]; then
  exec python3 - "$STATE_JSON" <<'PY'
import json, math, shutil, signal, subprocess, sys, threading, time
from pathlib import Path

state_file = Path(sys.argv[1])
GLYPHS = "▁▂▃▄▅▆▇█"
LAST_OUT = None
WAKE_EVT = threading.Event()

def handle_sig(*_):
    WAKE_EVT.set()

signal.signal(signal.SIGRTMIN + 9, handle_sig)

def emit_line(obj):
    global LAST_OUT
    line = json.dumps(obj, separators=(",", ":"), ensure_ascii=False)
    if line != LAST_OUT:
        print(line, flush=True)
        LAST_OUT = line

def read_media():
    try:
        if state_file.exists():
            d = json.loads(state_file.read_text(encoding="utf-8"))
            return bool(d.get("active")), d.get("status", "Paused")
    except Exception:
        pass
    return False, "Paused"

def main():
    has_cava = shutil.which("cava") is not None
    conf_path = Path("/tmp/waybar-shell-cava-bar.conf")
    conf_path.write_text(
        "[general]\nframerate = 24\nbars = 6\nsensitivity = 160\n"
        "[input]\nmethod = pulse\nsource = auto\n"
        "[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\n"
        "ascii_max_range = 7\nbar_delimiter = 59\nframe_delimiter = 10\n"
        "[smoothing]\nmonstercat = 1.5\nwaves = 1\nnoise_reduction = 86\n",
        encoding="utf-8",
    )

    smooth = [2.0] * 6
    phase = 0.0

    while True:
        WAKE_EVT.clear()
        active, status = read_media()
        if not active:
            emit_line({"text": "", "class": "hidden"})
            WAKE_EVT.wait(1.5)
            continue
        if status != "Playing":
            emit_line({"text": "▁▂▃▂▁▁", "class": "paused"})
            WAKE_EVT.wait(0.8)
            continue

        if has_cava:
            proc = subprocess.Popen(
                ["cava", "-p", str(conf_path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            try:
                assert proc.stdout is not None
                last_check = time.time()
                for raw in proc.stdout:
                    now = time.time()
                    if WAKE_EVT.is_set() or (now - last_check) >= 0.4:
                        WAKE_EVT.clear()
                        last_check = now
                        a, st = read_media()
                        if not a or st != "Playing":
                            break
                    parts = [p for p in raw.strip().split(";") if p]
                    if len(parts) < 6:
                        continue
                    vals = [min(7.0, max(0.0, float(parts[i]))) for i in range(6)]
                    if max(vals) <= 1.0:
                        phase += 0.28
                        vals = [1.2 + 3.4 * (0.5 + 0.5 * math.sin(phase + i * 0.72)) for i in range(6)]
                    else:
                        vals = [min(7.0, 1.0 + v * 1.15) for v in vals]
                    chars = []
                    for i in range(6):
                        smooth[i] = 0.38 * vals[i] + 0.62 * smooth[i]
                        idx = min(7, max(0, int(round(smooth[i]))))
                        chars.append(GLYPHS[idx])
                    emit_line({"text": "".join(chars), "class": "playing"})
            finally:
                proc.terminate()
                try:
                    proc.wait(timeout=1)
                except Exception:
                    proc.kill()
        else:
            phase += 0.30
            vals = [1 + 3.0 * (0.5 + 0.5 * math.sin(phase + i * 0.72)) for i in range(6)]
            chars = []
            for i in range(6):
                smooth[i] = 0.45 * vals[i] + 0.55 * smooth[i]
                chars.append(GLYPHS[min(7, max(0, int(round(smooth[i]))))])
            emit_line({"text": "".join(chars), "class": "playing"})
            WAKE_EVT.wait(0.05)

if __name__ == "__main__":
    main()
PY
fi

emit() {
  if [[ ! -f "$STATE_JSON" ]] || ! command -v jq >/dev/null 2>&1; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  local active title artist status
  active="$(jq -r '.active // false' "$STATE_JSON" 2>/dev/null || echo false)"
  if [[ "$active" != "true" ]]; then
    echo '{"text":"","class":"hidden"}'
    return
  fi
  title="$(jq -r '.title // ""' "$STATE_JSON" 2>/dev/null || echo "")"
  artist="$(jq -r '.artist // ""' "$STATE_JSON" 2>/dev/null || echo "")"
  status="$(jq -r '.status // "Paused"' "$STATE_JSON" 2>/dev/null || echo "Paused")"
  local cls
  cls="$(echo "$status" | tr '[:upper:]' '[:lower:]')"

  case "$MODE" in
    --title)
      local short="$title"
      [[ ${#short} -gt 20 ]] && short="${short:0:19}…"
      jq -cn --arg text "$short" --arg cls "$cls" --arg tip "$title — $artist" \
        '{text: $text, class: $cls, tooltip: $tip}'
      ;;
    --island-title)
      local combined="$title"
      [[ -n "$artist" ]] && combined="$title — $artist"
      [[ ${#combined} -gt 16 ]] && combined="${combined:0:15}…"
      jq -cn --arg text "$combined" --arg cls "$cls" --arg tip "$title — $artist" \
        '{text: $text, class: $cls, tooltip: $tip}'
      ;;
    --island-prev)
      echo "{\"text\":\"󰒮\",\"class\":\"$cls\",\"tooltip\":\"Previous\"}"
      ;;
    --island-play)
      local ico="󰐊"
      [[ "$status" == "Playing" ]] && ico="󰏤"
      echo "{\"text\":\"$ico\",\"class\":\"$cls\",\"tooltip\":\"Play / Pause\"}"
      ;;
    --island-next)
      echo "{\"text\":\"󰒭\",\"class\":\"$cls\",\"tooltip\":\"Next\"}"
      ;;
  esac
}

trap 'emit' RTMIN+9

emit
while true; do
  sleep 5 &
  wait $! || true
  emit
done
