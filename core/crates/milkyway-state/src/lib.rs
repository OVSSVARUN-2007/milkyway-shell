//! Authoritative single-source-of-truth state owner for every Milkyway subsystem.

use milkyway_config::atomic_write_json;
use milkyway_ipc::json::{obj, parse, JsonObject, JsonValue};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub const SUBSYSTEMS: &[&str] = &[
    "meta",
    "clock",
    "media",
    "audio",
    "connectivity",
    "power",
    "telemetry",
    "notifications",
    "hypr",
    "privacy",
    "weather",
    "style",
    "appearance",
    "config",
    "dock",
    "osd",
    "health",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HealthStatus {
    Ok,
    Degraded,
    Unavailable,
}

impl HealthStatus {
    pub fn as_str(&self) -> &'static str {
        match self {
            HealthStatus::Ok => "ok",
            HealthStatus::Degraded => "degraded",
            HealthStatus::Unavailable => "unavailable",
        }
    }
}

#[derive(Debug)]
pub struct StateStore {
    topics: BTreeMap<String, JsonValue>,
    health: BTreeMap<String, (HealthStatus, String, f64)>,
    snapshot_path: PathBuf,
    dirty: bool,
    started_unix: f64,
}

pub fn unix_now_f64() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

impl StateStore {
    pub fn new(version: &str, snapshot_path: PathBuf, cache_dir: &Path, active_cfg: &JsonValue) -> Self {
        let now = unix_now_f64();
        let mut topics = BTreeMap::new();
        for &name in SUBSYSTEMS {
            topics.insert(name.to_string(), JsonValue::Object(JsonObject::new()));
        }
        topics.insert(
            "meta".to_string(),
            obj(vec![
                ("version", JsonValue::String(version.to_string())),
                ("runtime", JsonValue::String("rust-milkywayd-v8".to_string())),
                ("started_at", JsonValue::Float(now)),
            ]),
        );

        let mut store = Self {
            topics,
            health: BTreeMap::new(),
            snapshot_path,
            dirty: false,
            started_unix: now,
        };
        store.seed_from_cache(cache_dir, active_cfg);
        store
    }

    fn seed_from_cache(&mut self, cache_dir: &Path, cfg: &JsonValue) {
        for (topic, path) in [
            ("media", PathBuf::from("/tmp/waybar-shell-media.json")),
            ("weather", cache_dir.join("weather.json")),
            ("clock", cache_dir.join("clock-state.json")),
        ] {
            if let Ok(raw) = fs::read_to_string(path) {
                if let Ok(val) = parse(&raw) {
                    if val.as_object().is_some() {
                        self.topics.insert(topic.to_string(), val);
                    }
                }
            }
        }
        self.sync_from_config(cfg);
    }

    pub fn sync_from_config(&mut self, cfg: &JsonValue) {
        let app = cfg.get("appearance").cloned().unwrap_or(JsonValue::Object(JsonObject::new()));
        let mut cfg_slice = JsonObject::new();
        for k in ["schema_version", "appearance", "ui", "dock", "osd", "telemetry", "power", "intelligence"] {
            if let Some(v) = cfg.get(k) {
                cfg_slice.insert(k.to_string(), v.clone());
            }
        }
        self.topics.insert("config".to_string(), JsonValue::Object(cfg_slice));
        self.topics.insert("style".to_string(), app.clone());
        self.topics.insert("appearance".to_string(), app);
        self.dirty = true;
    }

    pub fn set_health(&mut self, adapter: &str, status: HealthStatus, detail: &str) {
        let now = unix_now_f64();
        self.health.insert(adapter.to_string(), (status, detail.to_string(), now));
        let mut health_obj = JsonObject::new();
        for (k, (st, msg, ts)) in &self.health {
            health_obj.insert(
                k.clone(),
                obj(vec![
                    ("status", JsonValue::String(st.as_str().to_string())),
                    ("detail", JsonValue::String(msg.clone())),
                    ("updated_at", JsonValue::Float(*ts)),
                ]),
            );
        }
        self.topics.insert("health".to_string(), JsonValue::Object(health_obj));
        self.dirty = true;
    }

    pub fn update_topic(&mut self, topic: &str, data: JsonValue, merge: bool) -> JsonValue {
        let entry = self
            .topics
            .entry(topic.to_string())
            .or_insert_with(|| JsonValue::Object(JsonObject::new()));
        if merge && entry.as_object().is_some() && data.as_object().is_some() {
            entry.merge_from(&data);
        } else {
            *entry = data;
        }
        self.dirty = true;
        entry.clone()
    }

    pub fn clear_topic(&mut self, topic: &str) -> bool {
        if let Some(slot) = self.topics.get_mut(topic) {
            *slot = JsonValue::Object(JsonObject::new());
            self.dirty = true;
            true
        } else {
            false
        }
    }

    pub fn get_topic(&self, topic: Option<&str>) -> JsonValue {
        match topic {
            Some(t) => self
                .topics
                .get(t)
                .cloned()
                .unwrap_or_else(|| JsonValue::Object(JsonObject::new())),
            None => JsonValue::Object(self.topics.clone()),
        }
    }

    pub fn topic_names(&self) -> Vec<JsonValue> {
        self.topics.keys().cloned().map(JsonValue::String).collect()
    }

    pub fn uptime_secs(&self) -> f64 {
        ((unix_now_f64() - self.started_unix) * 100.0).round() / 100.0
    }

    pub fn health_report(&self) -> JsonValue {
        self.topics
            .get("health")
            .cloned()
            .unwrap_or_else(|| JsonValue::Object(JsonObject::new()))
    }

    pub fn flush_if_dirty(&mut self) {
        if !self.dirty {
            return;
        }
        self.dirty = false;
        let snapshot = JsonValue::Object(self.topics.clone());
        let _ = atomic_write_json(&self.snapshot_path, &snapshot, 0o600);
    }
}
