//! Native Linux telemetry & power capability collector (/proc + /sys + /dev).
//! Exposes shared snapshots, bounded history ring buffer, and capability flags
//! without inventing missing hardware metrics.

use milkyway_ipc::json::{obj, JsonValue};
use std::collections::VecDeque;
use std::fs;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, Default)]
struct CpuTimes {
    total: u64,
    idle: u64,
}

#[derive(Debug)]
pub struct TelemetryEngine {
    prev_total: Option<CpuTimes>,
    prev_cores: Vec<CpuTimes>,
    prev_net: Option<(u64, u64, f64)>,
    history_cap: usize,
    cpu_history: VecDeque<f64>,
    ram_history: VecDeque<f64>,
    last_sample: Option<JsonValue>,
    last_sample_ts: f64,
}

fn now_secs() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

fn read_trimmed(path: &Path) -> Option<String> {
    fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}

fn parse_proc_stat() -> (Option<CpuTimes>, Vec<CpuTimes>) {
    let Ok(raw) = fs::read_to_string("/proc/stat") else {
        return (None, Vec::new());
    };
    let mut total = None;
    let mut cores = Vec::new();
    for line in raw.lines() {
        let mut parts = line.split_whitespace();
        let Some(tag) = parts.next() else { continue };
        if tag == "cpu" || (tag.starts_with("cpu") && tag[3..].chars().all(|c| c.is_ascii_digit())) {
            let nums: Vec<u64> = parts.filter_map(|p| p.parse::<u64>().ok()).collect();
            if nums.len() < 4 {
                continue;
            }
            let sum: u64 = nums.iter().sum();
            let idle = nums[3].saturating_add(*nums.get(4).unwrap_or(&0));
            let rec = CpuTimes { total: sum, idle };
            if tag == "cpu" {
                total = Some(rec);
            } else {
                cores.push(rec);
            }
        }
    }
    (total, cores)
}

fn pct_delta(prev: &CpuTimes, cur: &CpuTimes) -> f64 {
    let dt = cur.total.saturating_sub(prev.total);
    let di = cur.idle.saturating_sub(prev.idle);
    if dt == 0 {
        return 0.0;
    }
    let busy = dt.saturating_sub(di) as f64;
    ((busy / dt as f64) * 1000.0).round() / 10.0
}

fn read_meminfo() -> (f64, u64, u64, u64, f64) {
    let Ok(raw) = fs::read_to_string("/proc/meminfo") else {
        return (0.0, 0, 0, 0, 0.0);
    };
    let mut total_kb = 0u64;
    let mut avail_kb = 0u64;
    let mut swap_total_kb = 0u64;
    let mut swap_free_kb = 0u64;
    for line in raw.lines() {
        let mut it = line.split_whitespace();
        let Some(k) = it.next() else { continue };
        let val = it.next().and_then(|v| v.parse::<u64>().ok()).unwrap_or(0);
        match k {
            "MemTotal:" => total_kb = val,
            "MemAvailable:" => avail_kb = val,
            "SwapTotal:" => swap_total_kb = val,
            "SwapFree:" => swap_free_kb = val,
            _ => {}
        }
    }
    let used_kb = total_kb.saturating_sub(avail_kb);
    let ram_pct = if total_kb > 0 {
        ((used_kb as f64 / total_kb as f64) * 1000.0).round() / 10.0
    } else {
        0.0
    };
    let swap_used_kb = swap_total_kb.saturating_sub(swap_free_kb);
    let swap_pct = if swap_total_kb > 0 {
        ((swap_used_kb as f64 / swap_total_kb as f64) * 1000.0).round() / 10.0
    } else {
        0.0
    };
    (
        ram_pct,
        used_kb / 1024,
        total_kb / 1024,
        avail_kb / 1024,
        swap_pct,
    )
}

fn read_net_totals() -> (u64, u64) {
    let Ok(raw) = fs::read_to_string("/proc/net/dev") else {
        return (0, 0);
    };
    let mut rx_sum = 0u64;
    let mut tx_sum = 0u64;
    for line in raw.lines().skip(2) {
        let Some((iface, rest)) = line.split_once(':') else {
            continue;
        };
        let iface = iface.trim();
        if iface == "lo" || iface.starts_with("docker") || iface.starts_with("veth") {
            continue;
        }
        let cols: Vec<u64> = rest.split_whitespace().filter_map(|v| v.parse().ok()).collect();
        if cols.len() >= 9 {
            rx_sum = rx_sum.saturating_add(cols[0]);
            tx_sum = tx_sum.saturating_add(cols[8]);
        }
    }
    (rx_sum, tx_sum)
}

fn read_hwmon() -> (Option<f64>, Option<u64>, Option<f64>) {
    let Ok(dir) = fs::read_dir("/sys/class/hwmon") else {
        return (None, None, None);
    };
    let mut best_temp: Option<f64> = None;
    let mut best_fan: Option<u64> = None;
    let mut best_power_w: Option<f64> = None;

    for entry in dir.flatten() {
        let p = entry.path();
        let name = read_trimmed(&p.join("name")).unwrap_or_default();
        let is_cpu_sensor = matches!(name.as_str(), "k10temp" | "coretemp" | "zenpower" | "acpitz" | "thinkpad");

        if let Ok(files) = fs::read_dir(&p) {
            for f in files.flatten() {
                let fname = f.file_name().to_string_lossy().to_string();
                if fname.starts_with("temp") && fname.ends_with("_input") {
                    if let Some(milli) = read_trimmed(&f.path()).and_then(|s| s.parse::<i64>().ok()) {
                        let c = (milli as f64) / 1000.0;
                        if (0.0..130.0).contains(&c) && (is_cpu_sensor || best_temp.is_none()) {
                            best_temp = Some((c * 10.0).round() / 10.0);
                        }
                    }
                } else if fname.starts_with("fan") && fname.ends_with("_input") {
                    if let Some(rpm) = read_trimmed(&f.path()).and_then(|s| s.parse::<u64>().ok()) {
                        if best_fan.is_none() || rpm > 0 {
                            best_fan = Some(rpm);
                        }
                    }
                } else if fname.starts_with("power") && (fname.ends_with("_average") || fname.ends_with("_input")) {
                    if let Some(uw) = read_trimmed(&f.path()).and_then(|s| s.parse::<u64>().ok()) {
                        let w = ((uw as f64) / 1_000_000.0 * 10.0).round() / 10.0;
                        if w > 0.0 && w < 500.0 && best_power_w.is_none() {
                            best_power_w = Some(w);
                        }
                    }
                }
            }
        }
    }
    (best_temp, best_fan, best_power_w)
}

fn read_gpu_sysfs() -> (Option<f64>, Option<u64>, Option<u64>) {
    let Ok(dir) = fs::read_dir("/sys/class/drm") else {
        return (None, None, None);
    };
    for entry in dir.flatten() {
        let fname = entry.file_name().to_string_lossy().to_string();
        if !fname.starts_with("card") || fname.contains('-') {
            continue;
        }
        let dev = entry.path().join("device");
        let util = read_trimmed(&dev.join("gpu_busy_percent")).and_then(|s| s.parse::<f64>().ok());
        let vram_used = read_trimmed(&dev.join("mem_info_vram_used")).and_then(|s| s.parse::<u64>().ok()).map(|b| b / (1024 * 1024));
        let vram_total = read_trimmed(&dev.join("mem_info_vram_total")).and_then(|s| s.parse::<u64>().ok()).map(|b| b / (1024 * 1024));
        if util.is_some() || vram_total.is_some() {
            return (util, vram_used, vram_total);
        }
    }
    (None, None, None)
}

pub fn read_power_supply() -> JsonValue {
    let Ok(dir) = fs::read_dir("/sys/class/power_supply") else {
        return obj(vec![("present", JsonValue::Bool(false))]);
    };
    let mut ac_online = None;
    let mut bat_cap = None;
    let mut bat_status = None;
    let mut health_pct = None;
    let mut power_w = None;
    let mut cycles = None;

    for entry in dir.flatten() {
        let p = entry.path();
        let kind = read_trimmed(&p.join("type")).unwrap_or_default();
        if kind == "Mains" {
            if let Some(online) = read_trimmed(&p.join("online")).and_then(|s| s.parse::<u8>().ok()) {
                ac_online = Some(online == 1);
            }
        } else if kind == "Battery" && bat_cap.is_none() {
            bat_cap = read_trimmed(&p.join("capacity")).and_then(|s| s.parse::<i64>().ok());
            bat_status = read_trimmed(&p.join("status"));
            cycles = read_trimmed(&p.join("cycle_count")).and_then(|s| s.parse::<i64>().ok()).filter(|&c| c > 0);
            let full = read_trimmed(&p.join("energy_full")).or_else(|| read_trimmed(&p.join("charge_full"))).and_then(|s| s.parse::<f64>().ok());
            let design = read_trimmed(&p.join("energy_full_design")).or_else(|| read_trimmed(&p.join("charge_full_design"))).and_then(|s| s.parse::<f64>().ok());
            if let (Some(f), Some(d)) = (full, design) {
                if d > 0.0 {
                    health_pct = Some(((f / d) * 1000.0).round() / 10.0);
                }
            }
            if let Some(uw) = read_trimmed(&p.join("power_now")).and_then(|s| s.parse::<u64>().ok()) {
                power_w = Some(((uw as f64) / 1_000_000.0 * 10.0).round() / 10.0);
            }
        }
    }

    obj(vec![
        ("present", JsonValue::Bool(bat_cap.is_some())),
        ("ac_online", ac_online.map(JsonValue::Bool).unwrap_or(JsonValue::Null)),
        ("capacity_pct", bat_cap.map(JsonValue::Int).unwrap_or(JsonValue::Null)),
        ("status", bat_status.map(JsonValue::String).unwrap_or(JsonValue::Null)),
        ("health_pct", health_pct.map(JsonValue::Float).unwrap_or(JsonValue::Null)),
        ("power_watts", power_w.map(JsonValue::Float).unwrap_or(JsonValue::Null)),
        ("cycle_count", cycles.map(JsonValue::Int).unwrap_or(JsonValue::Null)),
    ])
}

impl TelemetryEngine {
    pub fn new(history_cap: usize) -> Self {
        Self {
            prev_total: None,
            prev_cores: Vec::new(),
            prev_net: None,
            history_cap: history_cap.clamp(10, 300),
            cpu_history: VecDeque::new(),
            ram_history: VecDeque::new(),
            last_sample: None,
            last_sample_ts: 0.0,
        }
    }

    pub fn sample(&mut self) -> JsonValue {
        let ts = now_secs();
        let (cur_tot, cur_cores) = parse_proc_stat();
        let cpu_pct = match (&self.prev_total, &cur_tot) {
            (Some(p), Some(c)) => pct_delta(p, c),
            _ => 0.0,
        };
        let mut core_pcts = Vec::new();
        for (idx, c) in cur_cores.iter().enumerate() {
            let pct = self.prev_cores.get(idx).map(|p| pct_delta(p, c)).unwrap_or(0.0);
            core_pcts.push(JsonValue::Float(pct));
        }
        self.prev_total = cur_tot;
        self.prev_cores = cur_cores;

        let (ram_pct, ram_used_mb, ram_total_mb, ram_avail_mb, swap_pct) = read_meminfo();
        let load_1m = read_trimmed(Path::new("/proc/loadavg"))
            .and_then(|s| s.split_whitespace().next()?.parse::<f64>().ok())
            .unwrap_or(0.0);

        let (rx_now, tx_now) = read_net_totals();
        let (rx_kbps, tx_kbps) = if let Some((prx, ptx, pts)) = self.prev_net {
            let dt = (ts - pts).max(0.2);
            (
                ((rx_now.saturating_sub(prx) as f64 / dt) / 1024.0 * 10.0).round() / 10.0,
                ((tx_now.saturating_sub(ptx) as f64 / dt) / 1024.0 * 10.0).round() / 10.0,
            )
        } else {
            (0.0, 0.0)
        };
        self.prev_net = Some((rx_now, tx_now, ts));

        let (temp_c, fan_rpm, hw_power_w) = read_hwmon();
        let (gpu_pct, gpu_vram_used_mb, gpu_vram_total_mb) = read_gpu_sysfs();

        if self.cpu_history.len() >= self.history_cap {
            self.cpu_history.pop_front();
        }
        self.cpu_history.push_back(cpu_pct);
        if self.ram_history.len() >= self.history_cap {
            self.ram_history.pop_front();
        }
        self.ram_history.push_back(ram_pct);

        let snap = obj(vec![
            ("ts", JsonValue::Float(ts)),
            ("cpu_pct", JsonValue::Float(cpu_pct)),
            ("cpu_cores", JsonValue::Array(core_pcts)),
            ("load_1m", JsonValue::Float(load_1m)),
            ("ram_pct", JsonValue::Float(ram_pct)),
            ("ram_used_mb", JsonValue::Int(ram_used_mb as i64)),
            ("ram_total_mb", JsonValue::Int(ram_total_mb as i64)),
            ("ram_avail_mb", JsonValue::Int(ram_avail_mb as i64)),
            ("swap_pct", JsonValue::Float(swap_pct)),
            ("net_rx_kbps", JsonValue::Float(rx_kbps)),
            ("net_tx_kbps", JsonValue::Float(tx_kbps)),
            ("temp_c", temp_c.map(JsonValue::Float).unwrap_or(JsonValue::Null)),
            ("fan_rpm", fan_rpm.map(|v| JsonValue::Int(v as i64)).unwrap_or(JsonValue::Null)),
            ("power_watts", hw_power_w.map(JsonValue::Float).unwrap_or(JsonValue::Null)),
            ("gpu_pct", gpu_pct.map(JsonValue::Float).unwrap_or(JsonValue::Null)),
            ("gpu_vram_used_mb", gpu_vram_used_mb.map(|v| JsonValue::Int(v as i64)).unwrap_or(JsonValue::Null)),
            ("gpu_vram_total_mb", gpu_vram_total_mb.map(|v| JsonValue::Int(v as i64)).unwrap_or(JsonValue::Null)),
        ]);

        self.last_sample = Some(snap.clone());
        self.last_sample_ts = ts;
        snap
    }

    pub fn snapshot_with_history(&self, include_history: bool) -> JsonValue {
        let mut out = self.last_sample.clone().unwrap_or_else(|| obj(vec![]));
        if include_history {
            if let Some(m) = out.as_object_mut() {
                m.insert(
                    "cpu_history".into(),
                    JsonValue::Array(self.cpu_history.iter().copied().map(JsonValue::Float).collect()),
                );
                m.insert(
                    "ram_history".into(),
                    JsonValue::Array(self.ram_history.iter().copied().map(JsonValue::Float).collect()),
                );
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn telemetry_reads_linux_proc() {
        let mut eng = TelemetryEngine::new(16);
        let s = eng.sample();
        assert!(s.get("ram_total_mb").and_then(JsonValue::as_i64).unwrap_or(0) > 0);
        assert!(s.get("cpu_cores").and_then(JsonValue::as_array).is_some());
    }
}
