#!/usr/bin/env bash
# sysperf.sh — CPU, Memory, Swap stats + rolling SVG sparklines for Theme A & Theme B.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
HIST_FILE="/tmp/waybar-shell-perf-history.json"
CPU_STAT_FILE="/tmp/waybar-shell-cpu-prev"
CPU_SVG="/tmp/waybar-shell-cpu-spark.svg"
RAM_SVG="/tmp/waybar-shell-ram-spark.svg"

collect_json() {
  python3 - "$STATE_DIR" "$HIST_FILE" "$CPU_STAT_FILE" "$CPU_SVG" "$RAM_SVG" <<'PY'
import json, sys, time
from pathlib import Path

state_dir = Path(sys.argv[1])
hist_file = Path(sys.argv[2])
cpu_prev_file = Path(sys.argv[3])
cpu_svg = Path(sys.argv[4])
ram_svg = Path(sys.argv[5])

# CPU percentage from /proc/stat delta
with open("/proc/stat") as f:
    parts = [int(x) for x in f.readline().split()[1:8]]
total = sum(parts)
idle = parts[3] + parts[4]
cpu_pct = 0
if cpu_prev_file.exists():
    try:
        pt, pi = map(int, cpu_prev_file.read_text().split())
        dt = max(1, total - pt)
        di = idle - pi
        cpu_pct = max(0, min(100, int(round(100.0 * (dt - di) / dt))))
    except Exception:
        pass
cpu_prev_file.write_text(f"{total} {idle}")

# Memory & Swap from /proc/meminfo
mem = {}
with open("/proc/meminfo") as f:
    for line in f:
        k, v = line.split(":", 1)
        mem[k] = int(v.strip().split()[0])  # KiB

mem_total_kib = mem.get("MemTotal", 1)
mem_avail_kib = mem.get("MemAvailable", mem.get("MemFree", 0))
mem_used_kib = max(0, mem_total_kib - mem_avail_kib)
ram_pct = int(round(100.0 * mem_used_kib / mem_total_kib))

swap_total_kib = mem.get("SwapTotal", 0)
swap_free_kib = mem.get("SwapFree", 0)
swap_used_kib = max(0, swap_total_kib - swap_free_kib)
swap_pct = int(round(100.0 * swap_used_kib / swap_total_kib)) if swap_total_kib > 0 else 0

gib = 1024 * 1024
mem_str = f"{mem_used_kib / gib:.1f} / {mem_total_kib / gib:.1f} GiB ({ram_pct}%)"
swap_str = f"{swap_used_kib / gib:.1f} / {swap_total_kib / gib:.1f} GiB ({swap_pct}%)" if swap_total_kib > 0 else "0.0 / 0.0 GiB (0%)"

# Update rolling sparkline history (24 points)
try:
    hist = json.loads(hist_file.read_text())
except Exception:
    hist = {"cpu": [], "ram": []}
hist["cpu"] = (hist.get("cpu", []) + [cpu_pct])[-24:]
hist["ram"] = (hist.get("ram", []) + [ram_pct])[-24:]
hist_file.write_text(json.dumps(hist))

# Theme accent for sparkline stroke
theme = "floating-purple"
if (state_dir / "theme").exists():
    theme = (state_dir / "theme").read_text().strip()
stroke = "#637bff" if theme == "flat-blue" else "#a855f7"
fill_rgb = "79, 107, 255" if theme == "flat-blue" else "168, 85, 247"

def write_spark(vals, out_path: Path):
    w, h = 136, 36
    if len(vals) < 2:
        vals = [vals[0] if vals else 0, vals[0] if vals else 0]
    step = w / (len(vals) - 1)
    pts = []
    for i, v in enumerate(vals):
        x = round(i * step, 1)
        y = round(h - 3 - (max(0, min(100, v)) / 100.0) * (h - 7), 1)
        pts.append((x, y))
    poly = " ".join(f"{x},{y}" for x, y in pts)
    area = f"0,{h} " + poly + f" {w},{h}"
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="rgb({fill_rgb})" stop-opacity="0.38"/>
      <stop offset="100%" stop-color="rgb({fill_rgb})" stop-opacity="0.02"/>
    </linearGradient>
  </defs>
  <polygon points="{area}" fill="url(#g)"/>
  <polyline points="{poly}" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
</svg>'''
    out_path.write_text(svg, encoding="utf-8")

write_spark(hist["cpu"], cpu_svg)
write_spark(hist["ram"], ram_svg)

print(json.dumps({
    "cpu_pct": cpu_pct,
    "ram_pct": ram_pct,
    "swap_pct": swap_pct,
    "mem_str": mem_str,
    "swap_str": swap_str,
    "cpu_svg": str(cpu_svg),
    "ram_svg": str(ram_svg),
}))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  eww update \
    perf_cpu_pct="$(jq -r '.cpu_pct' <<<"$data")" \
    perf_ram_pct="$(jq -r '.ram_pct' <<<"$data")" \
    perf_swap_pct="$(jq -r '.swap_pct' <<<"$data")" \
    perf_mem_str="$(jq -r '.mem_str' <<<"$data")" \
    perf_swap_str="$(jq -r '.swap_str' <<<"$data")" \
    perf_cpu_svg="$(jq -r '.cpu_svg' <<<"$data")" \
    perf_ram_svg="$(jq -r '.ram_svg' <<<"$data")" >/dev/null 2>&1 || true
}

DATA="$(collect_json)"
case "${1:-}" in
  --bar-cpu)
    jq -cn --arg text "$(jq -r '.cpu_pct' <<<"$DATA")" --arg tip "CPU: $(jq -r '.cpu_pct' <<<"$DATA")%" '{text: $text, tooltip: $tip}'
    ;;
  --bar-ram)
    jq -cn --arg text "$(jq -r '.ram_pct' <<<"$DATA")" --arg tip "Memory: $(jq -r '.mem_str' <<<"$DATA")" '{text: $text, tooltip: $tip}'
    ;;
  --bar-icon)
    jq -cn --arg tip "System Performance — CPU $(jq -r '.cpu_pct' <<<"$DATA")% · RAM $(jq -r '.ram_pct' <<<"$DATA")%" '{text: "󰍛", tooltip: $tip}'
    ;;
  --refresh)
    push_eww "$DATA"
    ;;
esac
