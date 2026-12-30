#!/usr/bin/env bash
# sysperf.sh — Accurate CPU/RAM/Swap/Temp/Disk/Network/Processes stats & SVG sparklines.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
ACTIVE_POPUP_FILE="$STATE_DIR/active-popup"
HIST_FILE="/tmp/waybar-shell-perf-history.json"
CPU_BAR_STAT_FILE="/tmp/waybar-shell-cpu-bar-prev"
CPU_POPUP_STAT_FILE="/tmp/waybar-shell-cpu-popup-prev"
NET_POPUP_STAT_FILE="/tmp/waybar-shell-net-popup-prev"
PROC_POPUP_STAT_FILE="/tmp/waybar-shell-proc-popup-prev"
TICK_FILE="/tmp/waybar-shell-perf-tick"
WATCH_PID_FILE="/tmp/waybar-shell-sysperf-watch.pid"
PROC_SORT_FILE="$STATE_DIR/perf-proc-sort"
[[ -f "$PROC_SORT_FILE" ]] || echo "cpu" > "$PROC_SORT_FILE"

collect_bar_json() {
  local mode="$1"
  python3 - "$mode" "$CPU_BAR_STAT_FILE" <<'PY'
import json, sys, time
from pathlib import Path

mode = sys.argv[1]
cpu_prev_file = Path(sys.argv[2])

def read_cpu_sample():
    with open("/proc/stat", encoding="utf-8") as f:
        # user, nice, system, idle, iowait, irq, softirq, steal
        parts = [int(x) for x in f.readline().split()[1:9]]
    total = sum(parts)
    idle = parts[3] + parts[4]
    return total, idle

def get_cpu_pct():
    now = time.time()
    total, idle = read_cpu_sample()
    prev = None
    if cpu_prev_file.exists():
        try:
            pts = cpu_prev_file.read_text(encoding="utf-8").split()
            if len(pts) == 3:
                pt, pi, ptime = int(pts[0]), int(pts[1]), float(pts[2])
                if 0.15 <= (now - ptime) <= 15.0 and total > pt:
                    prev = (pt, pi)
        except Exception:
            prev = None
    if prev is None:
        time.sleep(0.15)
        t2, i2 = read_cpu_sample()
        dt = max(1, t2 - total)
        di = max(0, i2 - idle)
        cpu_prev_file.write_text(f"{t2} {i2} {time.time():.3f}", encoding="utf-8")
        return max(0, min(100, int(round(100.0 * (dt - di) / dt))))
    dt = max(1, total - prev[0])
    di = max(0, idle - prev[1])
    cpu_prev_file.write_text(f"{total} {idle} {now:.3f}", encoding="utf-8")
    return max(0, min(100, int(round(100.0 * (dt - di) / dt))))

def get_temp_str():
    try:
        zones = sorted(Path("/sys/class/thermal").glob("thermal_zone*"))
        chosen = None
        for z in zones:
            tname = (z / "type").read_text(encoding="utf-8").strip().lower()
            if any(k in tname for k in ("x86_pkg", "k10temp", "zenpower", "tcpu", "cpu", "core", "acpitz")):
                chosen = z
                if "x86_pkg" in tname or "k10temp" in tname or "tcpu" in tname:
                    break
        if chosen is None and zones:
            chosen = zones[0]
        if chosen:
            mc = int((chosen / "temp").read_text(encoding="utf-8").strip())
            return f"{round(mc / 1000)}°C"
    except Exception:
        pass
    return "--°C"

def get_mem_info():
    mem = {}
    with open("/proc/meminfo", encoding="utf-8") as f:
        for line in f:
            k, v = line.split(":", 1)
            mem[k] = int(v.strip().split()[0])
    total_kib = mem.get("MemTotal", 1)
    avail_kib = mem.get("MemAvailable", mem.get("MemFree", 0))
    used_kib = max(0, total_kib - avail_kib)
    pct = max(0, min(100, int(round(100.0 * used_kib / total_kib))))
    gib = 1024 * 1024
    return {
        "ram_pct": pct,
        "used_gib": f"{used_kib / gib:.1f}",
        "total_gib": f"{total_kib / gib:.1f}",
        "avail_gib": f"{avail_kib / gib:.1f}",
    }

out = {}
if mode in ("cpu", "icon"):
    out["cpu_pct"] = get_cpu_pct()
    out["temp"] = get_temp_str()
if mode in ("ram", "icon"):
    out.update(get_mem_info())
print(json.dumps(out))
PY
}

collect_json() {
  local proc_sort="cpu"
  [[ -f "$PROC_SORT_FILE" ]] && proc_sort="$(<"$PROC_SORT_FILE")"
  [[ "$proc_sort" == "mem" ]] || proc_sort="cpu"
  python3 - "$STATE_DIR" "$HIST_FILE" "$CPU_POPUP_STAT_FILE" "$NET_POPUP_STAT_FILE" "$PROC_POPUP_STAT_FILE" "$TICK_FILE" "$proc_sort" <<'PY'
import json, os, shutil, subprocess, sys, time
from pathlib import Path

state_dir = Path(sys.argv[1])
hist_file = Path(sys.argv[2])
cpu_prev_file = Path(sys.argv[3])
net_prev_file = Path(sys.argv[4])
proc_prev_file = Path(sys.argv[5])
tick_file = Path(sys.argv[6])
proc_sort = sys.argv[7]

cfg_file = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
try:
    sys_cfg = json.loads(cfg_file.read_text(encoding="utf-8")).get("sysperf", {})
except Exception:
    sys_cfg = {}
sel_net_iface = str(sys_cfg.get("net_iface") or "auto")
sel_disk_mount = str(sys_cfg.get("disk_mount") or "/")
if not Path(sel_disk_mount).exists():
    sel_disk_mount = "/"

# Alternating suffix (0/1) forces GTK3 image widget to reload SVG cleanly
try:
    tick = (int(tick_file.read_text(encoding="utf-8").strip()) + 1) % 2
except Exception:
    tick = 0
tick_file.write_text(str(tick), encoding="utf-8")
cpu_svg = Path(f"/tmp/waybar-shell-cpu-spark-{tick}.svg")
ram_svg = Path(f"/tmp/waybar-shell-ram-spark-{tick}.svg")

def read_cpu_sample():
    with open("/proc/stat", encoding="utf-8") as f:
        parts = [int(x) for x in f.readline().split()[1:9]]
    return sum(parts), parts[3] + parts[4]

def default_route_iface():
    try:
        lines = Path("/proc/net/route").read_text(encoding="utf-8").splitlines()[1:]
        best = None
        for ln in lines:
            cols = ln.split()
            if len(cols) >= 8 and cols[1] == "00000000" and (int(cols[3], 16) & 2):
                m = int(cols[6])
                if best is None or m < best[0]:
                    best = (m, cols[0])
        if best:
            return best[1]
    except Exception:
        pass
    return ""

def read_net_sample():
    rt = default_route_iface() if sel_net_iface == "auto" else sel_net_iface
    if rt and Path(f"/sys/class/net/{rt}/statistics/rx_bytes").exists():
        rx = int(Path(f"/sys/class/net/{rt}/statistics/rx_bytes").read_text(encoding="utf-8").strip())
        tx = int(Path(f"/sys/class/net/{rt}/statistics/tx_bytes").read_text(encoding="utf-8").strip())
        return rx, tx, rt
    rx_bytes = tx_bytes = 0
    with open("/proc/net/dev", encoding="utf-8") as f:
        for line in f.readlines()[2:]:
            iface, rest = line.split(":", 1)
            name = iface.strip()
            if name == "lo" or name.startswith(("virbr", "docker", "br-", "veth", "tailscale", "tun", "wg")):
                continue
            cols = rest.split()
            if len(cols) >= 9:
                rx_bytes += int(cols[0])
                tx_bytes += int(cols[8])
    return rx_bytes, tx_bytes, "all"

def read_proc_ticks():
    ticks = {}
    self_pid = str(os.getpid())
    for p in Path("/proc").iterdir():
        pid = p.name
        if not pid.isdigit() or pid == self_pid:
            continue
        try:
            st = (p / "stat").read_text(encoding="utf-8")
            rparen = st.rfind(")")
            if rparen == -1:
                continue
            name = st[st.find("(") + 1:rparen]
            fields = st[rparen + 2:].split()
            # fields[11]=utime, fields[12]=stime, fields[21]=rss pages
            if len(fields) > 22:
                ticks[pid] = (name, int(fields[11]) + int(fields[12]), int(fields[21]))
        except Exception:
            continue
    return ticks

now = time.time()
need_baseline = True
prev_cpu = None
if cpu_prev_file.exists():
    try:
        pts = cpu_prev_file.read_text(encoding="utf-8").split()
        if len(pts) == 3 and 0.2 <= (now - float(pts[2])) <= 10.0:
            prev_cpu = (int(pts[0]), int(pts[1]), float(pts[2]))
            need_baseline = False
    except Exception:
        pass

if need_baseline:
    c_t1, c_i1 = read_cpu_sample()
    n_r1, n_t1, active_iface = read_net_sample()
    p_s1 = read_proc_ticks()
    t1 = time.time()
    time.sleep(0.20)
    now = time.time()
    c_t2, c_i2 = read_cpu_sample()
    n_r2, n_t2, active_iface = read_net_sample()
    p_s2 = read_proc_ticks()
    dt_sec = max(0.05, now - t1)
    dt_cpu = max(1, c_t2 - c_t1)
    di_cpu = max(0, c_i2 - c_i1)
    cpu_pct = max(0, min(100, int(round(100.0 * (dt_cpu - di_cpu) / dt_cpu))))
    rx_rate = max(0.0, (n_r2 - n_r1) / dt_sec)
    tx_rate = max(0.0, (n_t2 - n_t1) / dt_sec)
    cpu_prev_file.write_text(f"{c_t2} {c_i2} {now:.3f}", encoding="utf-8")
    net_prev_file.write_text(f"{now:.3f} {n_r2} {n_t2} {active_iface}", encoding="utf-8")
    proc_prev_dt = dt_sec
    proc_prev_map = {pid: vals[1] for pid, vals in p_s1.items()}
    proc_cur_map = p_s2
    proc_prev_file.write_text(json.dumps({"ts": now, "ticks": {pid: vals[1] for pid, vals in p_s2.items()}}), encoding="utf-8")
else:
    c_t2, c_i2 = read_cpu_sample()
    dt_cpu = max(1, c_t2 - prev_cpu[0])
    di_cpu = max(0, c_i2 - prev_cpu[1])
    cpu_pct = max(0, min(100, int(round(100.0 * (dt_cpu - di_cpu) / dt_cpu))))
    cpu_prev_file.write_text(f"{c_t2} {c_i2} {now:.3f}", encoding="utf-8")

    n_r2, n_t2, active_iface = read_net_sample()
    rx_rate = tx_rate = 0.0
    if net_prev_file.exists():
        try:
            parts = net_prev_file.read_text(encoding="utf-8").split()
            pt, prx, ptx = float(parts[0]), float(parts[1]), float(parts[2])
            p_iface = parts[3] if len(parts) > 3 else active_iface
            dt_net = max(0.2, now - pt)
            if p_iface == active_iface and n_r2 >= prx and n_t2 >= ptx:
                rx_rate = max(0.0, (n_r2 - prx) / dt_net)
                tx_rate = max(0.0, (n_t2 - ptx) / dt_net)
        except Exception:
            pass
    net_prev_file.write_text(f"{now:.3f} {n_r2} {n_t2} {active_iface}", encoding="utf-8")

    proc_cur_map = read_proc_ticks()
    proc_prev_map = {}
    proc_prev_dt = 1.0
    if proc_prev_file.exists():
        try:
            pdata = json.loads(proc_prev_file.read_text(encoding="utf-8"))
            proc_prev_dt = max(0.2, now - float(pdata.get("ts", now - 1.0)))
            proc_prev_map = pdata.get("ticks", {})
        except Exception:
            pass
    proc_prev_file.write_text(json.dumps({"ts": now, "ticks": {pid: vals[1] for pid, vals in proc_cur_map.items()}}), encoding="utf-8")

# CPU temperature (prefer x86_pkg_temp / k10temp / TCPU)
temp_str = "--°C"
temp_val = -1
try:
    zones = sorted(Path("/sys/class/thermal").glob("thermal_zone*"))
    chosen = None
    for z in zones:
        tname = (z / "type").read_text(encoding="utf-8").strip().lower()
        if any(k in tname for k in ("x86_pkg", "k10temp", "zenpower", "tcpu", "cpu", "core", "acpitz")):
            chosen = z
            if "x86_pkg" in tname or "k10temp" in tname or "tcpu" in tname:
                break
    if chosen is None and zones:
        chosen = zones[0]
    if chosen:
        mc = int((chosen / "temp").read_text(encoding="utf-8").strip())
        temp_val = round(mc / 1000)
        temp_str = f"{temp_val}°C"
except Exception:
    pass

# CPU frequency (GHz) and 1m load average
cpu_freq_str="--"
try:
    khz_vals = []
    for fp in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpufreq/scaling_cur_freq"):
        try:
            khz_vals.append(int(fp.read_text(encoding="utf-8").strip()))
        except Exception:
            pass
    if khz_vals:
        cpu_freq_str = f"{(sum(khz_vals) / len(khz_vals)) / 1_000_000.0:.2f} GHz"
    else:
        mhz_vals = []
        with open("/proc/cpuinfo", encoding="utf-8") as cf:
            for ln in cf:
                if ln.startswith("cpu MHz"):
                    mhz_vals.append(float(ln.split(":", 1)[1].strip()))
        if mhz_vals:
            cpu_freq_str = f"{(sum(mhz_vals) / len(mhz_vals)) / 1000.0:.2f} GHz"
except Exception:
    pass

load_str = "--"
try:
    load_str = Path("/proc/loadavg").read_text(encoding="utf-8").split()[0]
except Exception:
    pass

# GPU utilization, clock & VRAM auto-detect (Intel / AMD sysfs or NVIDIA nvidia-smi)
gpu_pct = -1
gpu_str = "--"
gpu_detail = ""
try:
    for card_dir in sorted(Path("/sys/class/drm").glob("card*/device")):
        if (card_dir / "gpu_busy_percent").exists():
            gp = int((card_dir / "gpu_busy_percent").read_text(encoding="utf-8").strip())
            gt_str = ""
            for hw in card_dir.glob("hwmon/hwmon*/temp1_input"):
                try:
                    gt = round(int(hw.read_text(encoding="utf-8").strip()) / 1000)
                    gt_str = f" · {gt}°C"
                    break
                except Exception:
                    pass
            gpu_pct = max(0, min(100, gp))
            gpu_str = f"{gpu_pct}%{gt_str}"
            if (card_dir / "mem_info_vram_used").exists() and (card_dir / "mem_info_vram_total").exists():
                vu = int((card_dir / "mem_info_vram_used").read_text(encoding="utf-8").strip()) / (1024**3)
                vt = int((card_dir / "mem_info_vram_total").read_text(encoding="utf-8").strip()) / (1024**3)
                gpu_detail = f"VRAM {vu:.1f}/{vt:.1f} GiB"
            break
    # Intel i915 frequency detection if no AMD gpu_busy_percent found
    if not gpu_detail:
        for gt_f in sorted(Path("/sys/class/drm").glob("card*/gt_cur_freq_mhz")):
            try:
                mhz = int(gt_f.read_text(encoding="utf-8").strip())
                gpu_detail = f"{mhz} MHz"
                if gpu_str == "--":
                    gpu_str = f"{mhz} MHz"
                break
            except Exception:
                pass
    if gpu_pct < 0 and shutil.which("nvidia-smi"):
        nv = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,clocks.gr", "--format=csv,noheader,nounits"],
            text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip().splitlines()
        if nv and "," in nv[0]:
            parts_nv = [x.strip() for x in nv[0].split(",")]
            if len(parts_nv) >= 2 and parts_nv[0].isdigit():
                gpu_pct = max(0, min(100, int(parts_nv[0])))
                gpu_str = f"{gpu_pct}% · {parts_nv[1]}°C" if parts_nv[1].isdigit() else f"{gpu_pct}%"
                if len(parts_nv) >= 5:
                    gpu_detail = f"{parts_nv[2]}/{parts_nv[3]} MiB · {parts_nv[4]} MHz"
except Exception:
    pass

# Fan speed (real hwmon fan*_input only; never fabricated)
fan_rpm = "--"
try:
    for f_in in sorted(Path("/sys/class/hwmon").glob("hwmon*/fan*_input")):
        rpm = int(f_in.read_text(encoding="utf-8").strip())
        if rpm >= 0:
            fan_rpm = f"{rpm} RPM"
            break
except Exception:
    pass

# Power draw in Watts (sysfs BAT* or powercap RAPL)
power_w = "--"
try:
    for bat in sorted(Path("/sys/class/power_supply").glob("BAT*")):
        if (bat / "power_now").exists():
            pw = abs(int((bat / "power_now").read_text(encoding="utf-8").strip())) / 1_000_000.0
            if pw > 0.05:
                power_w = f"{pw:.1f}W"
                break
        elif (bat / "current_now").exists() and (bat / "voltage_now").exists():
            pw = (abs(int((bat / "current_now").read_text().strip())) * abs(int((bat / "voltage_now").read_text().strip()))) / 1e12
            if pw > 0.05:
                power_w = f"{pw:.1f}W"
                break
except Exception:
    pass

# Failed systemd user units count (real capability check)
failed_units = 0
if shutil.which("systemctl"):
    try:
        fu = subprocess.check_output(["systemctl", "--user", "--failed", "--plain", "--no-legend"], text=True, stderr=subprocess.DEVNULL, timeout=1.5)
        failed_units = len([l for l in fu.splitlines() if l.strip()])
    except Exception:
        pass

# Memory & Swap from /proc/meminfo
mem = {}
with open("/proc/meminfo", encoding="utf-8") as f:
    for line in f:
        k, v = line.split(":", 1)
        mem[k] = int(v.strip().split()[0])

mem_total_kib = mem.get("MemTotal", 1)
mem_avail_kib = mem.get("MemAvailable", mem.get("MemFree", 0))
mem_used_kib = max(0, mem_total_kib - mem_avail_kib)
ram_pct = max(0, min(100, int(round(100.0 * mem_used_kib / mem_total_kib))))

swap_total_kib = mem.get("SwapTotal", 0)
swap_free_kib = mem.get("SwapFree", 0)
swap_used_kib = max(0, swap_total_kib - swap_free_kib)
swap_pct = max(0, min(100, int(round(100.0 * swap_used_kib / swap_total_kib)))) if swap_total_kib > 0 else 0

gib = 1024 * 1024
mem_str = f"{mem_used_kib / gib:.1f} / {mem_total_kib / gib:.1f} GiB ({ram_pct}%)"
swap_str = f"{swap_used_kib / gib:.1f} / {swap_total_kib / gib:.1f} GiB ({swap_pct}%)" if swap_total_kib > 0 else "0.0 / 0.0 GiB (0%)"

# Disk usage (selectable mount)
du = shutil.disk_usage(sel_disk_mount)
disk_pct = max(0, min(100, int(round(100.0 * du.used / du.total))))
disk_str = f"{du.used / (1024**3):.0f} / {du.total / (1024**3):.0f} GiB ({disk_pct}%)"

def fmt_rate(bps):
    if bps >= 1048576:
        mb = bps / 1048576.0
        return f"{mb:.2f} MB/s" if mb < 10 else f"{mb:.1f} MB/s"
    if bps >= 1024:
        kb = bps / 1024.0
        return f"{kb:.1f} KB/s" if kb < 100 else f"{kb:.0f} KB/s"
    return f"{max(0, int(round(bps)))} B/s"

# Rolling sparkline history (24 points, updated strictly by popup monitor)
try:
    hist = json.loads(hist_file.read_text(encoding="utf-8"))
except Exception:
    hist = {"cpu": [], "ram": []}
hist["cpu"] = (hist.get("cpu", []) + [cpu_pct])[-24:]
hist["ram"] = (hist.get("ram", []) + [ram_pct])[-24:]
hist_file.write_text(json.dumps(hist), encoding="utf-8")

theme = "meridian"
if (state_dir / "theme").exists():
    theme = (state_dir / "theme").read_text(encoding="utf-8").strip()
PALETTES = {
    "meridian": ("#2dd4bf", "45, 212, 191"),
    "glassmorphism": ("#89b4fa", "137, 180, 250"),
    "liquid-glass": ("#ebbcba", "235, 188, 186"),
    "floating-islands": ("#a855f7", "168, 85, 247"),
    "floating-purple": ("#a855f7", "168, 85, 247"),
    "neumorphism": ("#88c0d0", "136, 192, 208"),
    "cyberpunk-neon": ("#00f0ff", "0, 240, 255"),
    "minimal-flat": ("#2dd4bf", "45, 212, 191"),
    "flat-blue": ("#83a598", "131, 165, 152"),
    "dock-center": ("#cba6f7", "203, 166, 247"),
}
stroke, fill_rgb = PALETTES.get(theme, ("#2dd4bf", "45, 212, 191"))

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

# Top 5 processes by live delta CPU% (normalized to total system CPU capacity 0-100%)
clk_tck = os.sysconf(os.sysconf_names["SC_CLK_TCK"])
page_kib = os.sysconf("SC_PAGE_SIZE") // 1024
ncpu = os.cpu_count() or 1
proc_rows = []
for pid, (name, tot_ticks, rss_pages) in proc_cur_map.items():
    pticks = proc_prev_map.get(pid)
    if pticks is None:
        continue
    dticks = max(0, tot_ticks - pticks)
    pcpu = min(100.0, 100.0 * (dticks / clk_tck) / (proc_prev_dt * ncpu))
    pmem = min(100.0, 100.0 * (rss_pages * page_kib) / mem_total_kib)
    proc_rows.append((pcpu, pmem, pid, name))

if proc_sort == "mem":
    proc_rows.sort(key=lambda x: (x[1], x[0]), reverse=True)
else:
    proc_rows.sort(key=lambda x: (x[0], x[1]), reverse=True)

protected = {"hyprland", "waybar", "eww", "pipewire", "wireplumber", "systemd", "swaync", "dbus-daemon", "sddm", "gdm"}
procs = [
    {
        "pid": pid,
        "name": name[:16],
        "cpu": f"{pcpu:.1f}%",
        "mem": f"{pmem:.1f}%",
        "killable": name.lower() not in protected,
    }
    for pcpu, pmem, pid, name in proc_rows[:6]
]

print(json.dumps({
    "cpu_pct": cpu_pct,
    "ram_pct": ram_pct,
    "swap_pct": swap_pct,
    "disk_pct": disk_pct,
    "disk_mount": sel_disk_mount,
    "gpu_pct": gpu_pct,
    "gpu_str": gpu_str,
    "gpu_detail": gpu_detail,
    "fan_rpm": fan_rpm,
    "power_w": power_w,
    "failed_units": failed_units,
    "temp": temp_str,
    "temp_warn": (temp_val >= 80),
    "disk_warn": (disk_pct >= 90),
    "cpu_freq": cpu_freq_str,
    "load": load_str,
    "proc_sort": proc_sort,
    "mem_str": mem_str,
    "swap_str": swap_str,
    "disk_str": disk_str,
    "net_iface": ("auto (" + active_iface + ")") if sel_net_iface == "auto" else sel_net_iface,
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
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  python3 - "$data" <<'PY'
import json, subprocess, sys
d = json.loads(sys.argv[1])
subprocess.Popen([
    "eww", "update",
    f"perf_cpu_pct={d.get('cpu_pct', 0)}",
    f"perf_ram_pct={d.get('ram_pct', 0)}",
    f"perf_swap_pct={d.get('swap_pct', 0)}",
    f"perf_disk_pct={d.get('disk_pct', 0)}",
    f"perf_disk_mount={d.get('disk_mount', '/')}",
    f"perf_gpu_pct={d.get('gpu_pct', -1)}",
    f"perf_gpu_str={d.get('gpu_str', '--')}",
    f"perf_gpu_detail={d.get('gpu_detail', '')}",
    f"perf_fan_rpm={d.get('fan_rpm', '--')}",
    f"perf_power_w={d.get('power_w', '--')}",
    f"perf_failed_units={d.get('failed_units', 0)}",
    f"perf_temp={d.get('temp', '--°C')}",
    f"perf_temp_warn={'true' if d.get('temp_warn') else 'false'}",
    f"perf_disk_warn={'true' if d.get('disk_warn') else 'false'}",
    f"perf_cpu_freq={d.get('cpu_freq', '--')}",
    f"perf_load={d.get('load', '--')}",
    f"perf_proc_sort={d.get('proc_sort', 'cpu')}",
    f"perf_mem_str={d.get('mem_str', '')}",
    f"perf_swap_str={d.get('swap_str', '')}",
    f"perf_disk_str={d.get('disk_str', '')}",
    f"perf_net_iface={d.get('net_iface', 'auto')}",
    f"perf_net_down={d.get('net_down', '0 B/s')}",
    f"perf_net_up={d.get('net_up', '0 B/s')}",
    f"perf_cpu_svg={d.get('cpu_svg', '')}",
    f"perf_ram_svg={d.get('ram_svg', '')}",
    f"perf_procs_json={json.dumps(d.get('procs', []), ensure_ascii=False)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

case "${1:-}" in
  --bar-cpu)
    DATA="$(collect_bar_json cpu)"
    jq -cn --arg text "$(jq -r '.cpu_pct' <<<"$DATA")" \
      --arg tip "CPU: $(jq -r '.cpu_pct' <<<"$DATA")% ($(jq -r '.temp' <<<"$DATA"))" \
      '{text: $text, tooltip: $tip}'
    ;;
  --bar-ram)
    DATA="$(collect_bar_json ram)"
    jq -cn --arg text "$(jq -r '.ram_pct' <<<"$DATA")" \
      --arg tip "Memory: $(jq -r '.used_gib' <<<"$DATA") / $(jq -r '.total_gib' <<<"$DATA") GiB ($(jq -r '.ram_pct' <<<"$DATA")% · Avail $(jq -r '.avail_gib' <<<"$DATA") GiB)" \
      '{text: $text, tooltip: $tip}'
    ;;
  --bar-icon)
    DATA="$(collect_bar_json icon)"
    jq -cn \
      --arg tip "System Performance — CPU $(jq -r '.cpu_pct' <<<"$DATA")% ($(jq -r '.temp' <<<"$DATA")) · RAM $(jq -r '.ram_pct' <<<"$DATA")% ($(jq -r '.used_gib' <<<"$DATA")/$(jq -r '.total_gib' <<<"$DATA") GiB)" \
      '{text: "󰍛", tooltip: $tip}'
    ;;
  --tab)
    eww update perf_tab="${2:-overview}" >/dev/null 2>&1 || true
    ;;
  --sort)
    S="${2:-cpu}"
    [[ "$S" == "mem" ]] || S="cpu"
    echo "$S" > "$PROC_SORT_FILE"
    DATA="$(collect_json)"
    push_eww "$DATA"
    ;;
  --kill-proc)
    PID="${2:-}"
    if [[ "$PID" =~ ^[0-9]+$ ]] && [[ "$PID" -gt 1 ]]; then
      python3 - "$PID" <<'PY'
import os, signal, sys
from pathlib import Path
pid = int(sys.argv[1])
protected = {"hyprland", "waybar", "eww", "pipewire", "wireplumber", "systemd", "swaync", "dbus-daemon", "sddm", "gdm"}
try:
    st = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8")
    comm = st[st.find("(") + 1:st.rfind(")")].lower()
    if comm not in protected:
        os.kill(pid, signal.SIGTERM)
except Exception:
    pass
PY
      sleep 0.25
      DATA="$(collect_json)"
      push_eww "$DATA"
    fi
    ;;
  --refresh)
    DATA="$(collect_json)"
    push_eww "$DATA"
    ;;
  --cycle-disk)
    python3 - "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shell-config.py" <<'PY'
import json, os, subprocess, sys
sc = sys.argv[1]
cur = subprocess.check_output([sc, "--get", "sysperf.disk_mount"], text=True).strip() or "/"
cands = ["/"]
home_p = os.path.expanduser("~")
for m in ("/home", home_p, "/var", "/tmp"):
    try:
        if os.path.exists(m) and os.stat(m).st_dev != os.stat("/").st_dev and m not in cands:
            cands.append(m)
    except OSError:
        pass
nxt = cands[(cands.index(cur) + 1) % len(cands)] if cur in cands else cands[0]
subprocess.run([sc, "--set-json", "sysperf.disk_mount", json.dumps(nxt)], stdout=subprocess.DEVNULL)
PY
    DATA="$(collect_json)"
    push_eww "$DATA"
    ;;
  --cycle-net)
    python3 - "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/shell-config.py" <<'PY'
import json, subprocess, sys
from pathlib import Path
sc = sys.argv[1]
cur = subprocess.check_output([sc, "--get", "sysperf.net_iface"], text=True).strip() or "auto"
cands = ["auto"]
for p in sorted(Path("/sys/class/net").iterdir()):
    n = p.name
    if n == "lo" or n.startswith(("virbr", "docker", "br-", "veth", "tun", "wg")):
        continue
    cands.append(n)
nxt = cands[(cands.index(cur) + 1) % len(cands)] if cur in cands else "auto"
subprocess.run([sc, "--set-json", "sysperf.net_iface", json.dumps(nxt)], stdout=subprocess.DEVNULL)
PY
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
