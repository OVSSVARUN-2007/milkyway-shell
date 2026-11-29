#!/usr/bin/env bash
# sysperf.sh — Live CPU/RAM/Swap/Temp/Disk/Network stats, alternating SVG sparklines, and top processes.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
HIST_FILE="/tmp/waybar-shell-perf-history.json"
CPU_STAT_FILE="/tmp/waybar-shell-cpu-prev"
NET_STAT_FILE="/tmp/waybar-shell-net-prev"
TICK_FILE="/tmp/waybar-shell-perf-tick"
WATCH_PID_FILE="/tmp/waybar-shell-sysperf-watch.pid"

collect_json() {
  python3 - "$STATE_DIR" "$HIST_FILE" "$CPU_STAT_FILE" "$NET_STAT_FILE" "$TICK_FILE" <<'PY'
import json, shutil, subprocess, sys, time
from pathlib import Path

state_dir = Path(sys.argv[1])
hist_file = Path(sys.argv[2])
cpu_prev_file = Path(sys.argv[3])
net_prev_file = Path(sys.argv[4])
tick_file = Path(sys.argv[5])

# Alternating suffix (0/1) forces GTK3 image widget to reload SVG every tick
try:
    tick = (int(tick_file.read_text().strip()) + 1) % 2
except Exception:
    tick = 0
tick_file.write_text(str(tick))
cpu_svg = Path(f"/tmp/waybar-shell-cpu-spark-{tick}.svg")
ram_svg = Path(f"/tmp/waybar-shell-ram-spark-{tick}.svg")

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

# CPU temperature (x86_pkg_temp or first thermal_zone)
temp_str = "--°C"
try:
    zones = sorted(Path("/sys/class/thermal").glob("thermal_zone*"))
    chosen = None
    for z in zones:
        tname = (z / "type").read_text().strip().lower()
        if any(k in tname for k in ("x86_pkg", "cpu", "core", "acpitz")):
            chosen = z
            if "x86_pkg" in tname:
                break
    if chosen is None and zones:
        chosen = zones[0]
    if chosen:
        mc = int((chosen / "temp").read_text().strip())
        temp_str = f"{round(mc / 1000)}°C"
except Exception:
    pass

# Memory & Swap from /proc/meminfo
mem = {}
with open("/proc/meminfo") as f:
    for line in f:
        k, v = line.split(":", 1)
        mem[k] = int(v.strip().split()[0])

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

# Disk / usage
du = shutil.disk_usage("/")
disk_pct = int(round(100.0 * du.used / du.total))
disk_str = f"{du.used / (1024**3):.0f} / {du.total / (1024**3):.0f} GiB ({disk_pct}%)"

# Network throughput from /proc/net/dev
rx_bytes = tx_bytes = 0
with open("/proc/net/dev") as f:
    for line in f.readlines()[2:]:
        iface, rest = line.split(":", 1)
        if iface.strip() == "lo":
            continue
        cols = rest.split()
        if len(cols) >= 9:
            rx_bytes += int(cols[0])
            tx_bytes += int(cols[8])

now = time.time()
rx_rate = tx_rate = 0.0
if net_prev_file.exists():
    try:
        pt, prx, ptx = map(float, net_prev_file.read_text().split())
        dt = max(0.2, now - pt)
        rx_rate = max(0.0, (rx_bytes - prx) / dt)
        tx_rate = max(0.0, (tx_bytes - ptx) / dt)
    except Exception:
        pass
net_prev_file.write_text(f"{now} {rx_bytes} {tx_bytes}")

def fmt_rate(bps):
    if bps >= 1024 * 1024:
        return f"{bps / (1024*1024):.1f} MB/s"
    return f"{bps / 1024:.0f} KB/s"

# Rolling sparkline history (24 points)
try:
    hist = json.loads(hist_file.read_text())
except Exception:
    hist = {"cpu": [], "ram": []}
hist["cpu"] = (hist.get("cpu", []) + [cpu_pct])[-24:]
hist["ram"] = (hist.get("ram", []) + [ram_pct])[-24:]
hist_file.write_text(json.dumps(hist))

theme = "floating-islands"
if (state_dir / "theme").exists():
    theme = (state_dir / "theme").read_text().strip()
PALETTES = {
    "glassmorphism": ("#89b4fa", "137, 180, 250"),
    "liquid-glass": ("#ebbcba", "235, 188, 186"),
    "floating-islands": ("#a855f7", "168, 85, 247"),
    "floating-purple": ("#a855f7", "168, 85, 247"),
    "neumorphism": ("#88c0d0", "136, 192, 208"),
    "cyberpunk-neon": ("#00f0ff", "0, 240, 255"),
    "minimal-flat": ("#83a598", "131, 165, 152"),
    "flat-blue": ("#83a598", "131, 165, 152"),
    "dock-center": ("#cba6f7", "203, 166, 247"),
}
stroke, fill_rgb = PALETTES.get(theme, ("#a855f7", "168, 85, 247"))

def write_spark(vals, out_path: Path):
    w, h = 144, 40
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
      <stop offset="0%" stop-color="rgb({fill_rgb})" stop-opacity="0.42"/>
      <stop offset="100%" stop-color="rgb({fill_rgb})" stop-opacity="0.02"/>
    </linearGradient>
  </defs>
  <polygon points="{area}" fill="url(#g)"/>
  <polyline points="{poly}" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
</svg>'''
    out_path.write_text(svg, encoding="utf-8")

write_spark(hist["cpu"], cpu_svg)
write_spark(hist["ram"], ram_svg)

# Top 5 processes by CPU%
procs = []
try:
    ps_out = subprocess.check_output(
        ["ps", "-eo", "pid,comm,%cpu,%mem", "--sort=-%cpu", "--no-headers"],
        text=True, stderr=subprocess.DEVNULL
    )
    for line in ps_out.splitlines()[:5]:
        cols = line.split(None, 3)
        if len(cols) == 4:
            procs.append({"pid": cols[0], "name": cols[1][:16], "cpu": f"{cols[2]}%", "mem": f"{cols[3]}%"})
except Exception:
    pass

print(json.dumps({
    "cpu_pct": cpu_pct,
    "ram_pct": ram_pct,
    "swap_pct": swap_pct,
    "disk_pct": disk_pct,
    "temp": temp_str,
    "mem_str": mem_str,
    "swap_str": swap_str,
    "disk_str": disk_str,
    "net_down": fmt_rate(rx_rate),
    "net_up": fmt_rate(tx_rate),
    "cpu_svg": str(cpu_svg),
    "ram_svg": str(ram_svg),
    "procs": procs,
}))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 || return 0
  eww update \
    perf_cpu_pct="$(jq -r '.cpu_pct' <<<"$data")" \
    perf_ram_pct="$(jq -r '.ram_pct' <<<"$data")" \
    perf_swap_pct="$(jq -r '.swap_pct' <<<"$data")" \
    perf_disk_pct="$(jq -r '.disk_pct' <<<"$data")" \
    perf_temp="$(jq -r '.temp' <<<"$data")" \
    perf_mem_str="$(jq -r '.mem_str' <<<"$data")" \
    perf_swap_str="$(jq -r '.swap_str' <<<"$data")" \
    perf_disk_str="$(jq -r '.disk_str' <<<"$data")" \
    perf_net_down="$(jq -r '.net_down' <<<"$data")" \
    perf_net_up="$(jq -r '.net_up' <<<"$data")" \
    perf_cpu_svg="$(jq -r '.cpu_svg' <<<"$data")" \
    perf_ram_svg="$(jq -r '.ram_svg' <<<"$data")" \
    perf_procs_json="$(jq -c '.procs' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar-cpu)
    DATA="$(collect_json)"
    jq -cn --arg text "$(jq -r '.cpu_pct' <<<"$DATA")" --arg tip "CPU: $(jq -r '.cpu_pct' <<<"$DATA")% ($(jq -r '.temp' <<<"$DATA"))" '{text: $text, tooltip: $tip}'
    ;;
  --bar-ram)
    DATA="$(collect_json)"
    jq -cn --arg text "$(jq -r '.ram_pct' <<<"$DATA")" --arg tip "Memory: $(jq -r '.mem_str' <<<"$DATA")" '{text: $text, tooltip: $tip}'
    ;;
  --bar-icon)
    DATA="$(collect_json)"
    jq -cn --arg tip "System Performance — CPU $(jq -r '.cpu_pct' <<<"$DATA")% · RAM $(jq -r '.ram_pct' <<<"$DATA")%" '{text: "󰍛", tooltip: $tip}'
    ;;
  --tab)
    eww update perf_tab="${2:-overview}" >/dev/null 2>&1 || true
    ;;
  --refresh)
    DATA="$(collect_json)"
    push_eww "$DATA"
    ;;
  --watch)
    if [[ -f "$WATCH_PID_FILE" ]] && kill -0 "$(<"$WATCH_PID_FILE")" 2>/dev/null; then
      exit 0
    fi
    echo $$ > "$WATCH_PID_FILE"
    trap 'rm -f "$WATCH_PID_FILE"' EXIT
    while [[ -f "$ACTIVE_POPUP_FILE" && "$(<"$ACTIVE_POPUP_FILE")" == "sysperf_popup" ]]; do
      DATA="$(collect_json)"
      push_eww "$DATA"
      sleep 1
    done
    ;;
esac
