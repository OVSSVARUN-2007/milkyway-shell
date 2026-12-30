//! Unified Single-Source-of-Truth configuration manager (schema v800).
//! Provides validation, atomic writes, pre-migration backups, rollback, and
//! transactional staging (stage -> preview -> apply / cancel).

use milkyway_ipc::json::{obj, parse, JsonValue};
use std::collections::BTreeMap;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub const SCHEMA_VERSION: i64 = 900;

#[derive(Debug, Clone)]
pub struct ConfigPaths {
    pub config_file: PathBuf,
    pub backup_dir: PathBuf,
    pub lock_cfg_file: PathBuf,
    pub state_dir: PathBuf,
}

impl ConfigPaths {
    pub fn from_env() -> Self {
        let home = std::env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
        let xdg_cfg = std::env::var("XDG_CONFIG_HOME").unwrap_or_else(|_| format!("{home}/.config"));
        let xdg_cache = std::env::var("XDG_CACHE_HOME").unwrap_or_else(|_| format!("{home}/.cache"));
        Self {
            config_file: Path::new(&xdg_cfg).join("waybar-shell/config.json"),
            backup_dir: Path::new(&xdg_cfg).join("waybar-shell/backups"),
            lock_cfg_file: Path::new(&xdg_cfg).join("lock/config"),
            state_dir: Path::new(&xdg_cache).join("waybar-shell"),
        }
    }
}

pub fn default_config() -> JsonValue {
    obj(vec![
        ("schema_version", JsonValue::Int(SCHEMA_VERSION)),
        (
            "appearance",
            obj(vec![
                ("bar_layout", JsonValue::String("minimal-flat".into())),
                ("palette", JsonValue::String("minimal-dark".into())),
                ("ui_style", JsonValue::String("minimal".into())),
                ("color_scheme", JsonValue::String("dark".into())),
                ("glass_variant", JsonValue::String("minimal".into())),
                ("reduced_motion", JsonValue::Bool(false)),
                ("auto_pair", JsonValue::Bool(false)),
                ("wallpaper_mode", JsonValue::Bool(false)),
                ("wallpaper_path", JsonValue::String(String::new())),
                ("wallpaper_day", JsonValue::String(String::new())),
                ("wallpaper_night", JsonValue::String(String::new())),
                ("adaptive_day_night", JsonValue::Bool(false)),
                ("wallpaper_favorites", JsonValue::Array(Vec::new())),
                ("animated_wallpaper", JsonValue::Bool(false)),
                ("card_radius", JsonValue::String(String::new())),
                ("border_width", JsonValue::Int(1)),
                ("font_scale", JsonValue::Float(1.0)),
                ("icon_scale", JsonValue::Float(1.0)),
                ("bar_height", JsonValue::Int(32)),
                ("bar_position", JsonValue::String("top".into())),
                ("bar_hidden_modules", JsonValue::Array(Vec::new())),
                ("bar_primary_only", JsonValue::Bool(false)),
                ("animation_scale", JsonValue::Float(1.0)),
                ("shadow_intensity", JsonValue::Float(1.0)),
                ("accent_override", JsonValue::String(String::new())),
                ("custom_gradient", JsonValue::String(String::new())),
                ("surface_alpha", JsonValue::String(String::new())),
                ("blur_level", JsonValue::String("sharp".into())),
            ]),
        ),
        (
            "ui",
            obj(vec![
                ("popup_backend", JsonValue::String("quickshell".into())),
                ("bar_backend", JsonValue::String("waybar".into())),
                ("notif_backend", JsonValue::String("swaync".into())),
            ]),
        ),
        (
            "lock",
            obj(vec![
                ("backend", JsonValue::String("quickshell".into())),
                ("theme", JsonValue::String("waybar".into())),
                ("clock_style", JsonValue::String("minimal".into())),
                ("blur_level", JsonValue::String("sharp".into())),
                ("background", JsonValue::String("wallpaper".into())),
                ("dim_timeout", JsonValue::Int(150)),
                ("lock_timeout", JsonValue::Int(300)),
                ("dpms_timeout", JsonValue::Int(330)),
                ("suspend_timeout", JsonValue::Int(900)),
                ("grace_warning_seconds", JsonValue::Int(12)),
                ("fingerprint", JsonValue::Bool(false)),
                ("fido2", JsonValue::Bool(true)),
                ("show_greeting", JsonValue::Bool(true)),
                ("show_media", JsonValue::Bool(true)),
                ("show_weather", JsonValue::Bool(true)),
                ("show_notifications", JsonValue::Bool(true)),
                ("notif_privacy", JsonValue::Bool(true)),
                ("strict_privacy", JsonValue::Bool(false)),
                ("mute_mic_on_lock", JsonValue::Bool(false)),
            ]),
        ),
        (
            "dock",
            obj(vec![
                ("enabled", JsonValue::Bool(true)),
                ("position", JsonValue::String("bottom".into())),
                ("icon_size", JsonValue::Int(40)),
                ("auto_hide", JsonValue::Bool(false)),
                ("pinned", JsonValue::Array(Vec::new())),
            ]),
        ),
        (
            "osd",
            obj(vec![
                ("enabled", JsonValue::Bool(true)),
                ("timeout_ms", JsonValue::Int(2200)),
                ("show_codec", JsonValue::Bool(true)),
                ("show_device", JsonValue::Bool(true)),
            ]),
        ),
        (
            "sysperf",
            obj(vec![
                ("net_iface", JsonValue::String("auto".into())),
                ("disk_mount", JsonValue::String("/".into())),
            ]),
        ),
        (
            "telemetry",
            obj(vec![
                ("poll_cpu_ms", JsonValue::Int(2000)),
                ("poll_gpu_ms", JsonValue::Int(3000)),
                ("poll_temp_ms", JsonValue::Int(3000)),
                ("history_samples", JsonValue::Int(60)),
            ]),
        ),
        (
            "power",
            obj(vec![
                ("ac_profile", JsonValue::String("balanced".into())),
                ("battery_profile", JsonValue::String("power-saver".into())),
                ("auto_profile_switch", JsonValue::Bool(false)),
                ("low_battery_pct", JsonValue::Int(15)),
            ]),
        ),
        (
            "audio",
            obj(vec![("pinned_apps", JsonValue::Object(BTreeMap::new()))]),
        ),
        (
            "weather",
            obj(vec![
                ("lat", JsonValue::Null),
                ("lon", JsonValue::Null),
                ("city", JsonValue::String(String::new())),
                ("unit", JsonValue::String("celsius".into())),
                ("provider", JsonValue::String("auto".into())),
            ]),
        ),
        (
            "pomodoro",
            obj(vec![
                ("focus_min", JsonValue::Int(25)),
                ("short_break_min", JsonValue::Int(5)),
                ("long_break_min", JsonValue::Int(15)),
                ("cycles_before_long", JsonValue::Int(4)),
                ("auto_dnd", JsonValue::Bool(false)),
            ]),
        ),
        (
            "clock",
            obj(vec![
                ("format_24h", JsonValue::Bool(false)),
                (
                    "world_zones",
                    JsonValue::Array(vec![
                        JsonValue::String("UTC".into()),
                        JsonValue::String("America/New_York".into()),
                        JsonValue::String("Europe/London".into()),
                        JsonValue::String("Asia/Tokyo".into()),
                    ]),
                ),
            ]),
        ),
        (
            "calendar",
            obj(vec![
                ("source", JsonValue::String("auto".into())),
                ("open_cmd", JsonValue::String(String::new())),
                ("ics_urls", JsonValue::Array(Vec::new())),
                ("holiday_countries", JsonValue::Array(vec![JsonValue::String("IN".into())])),
                ("holidays_telugu", JsonValue::Bool(true)),
            ]),
        ),
        (
            "transients",
            obj(vec![
                ("volume", JsonValue::Bool(true)),
                ("brightness", JsonValue::Bool(true)),
                ("charger", JsonValue::Bool(true)),
                ("low_battery", JsonValue::Bool(true)),
                ("notification", JsonValue::Bool(true)),
            ]),
        ),
        (
            "idle",
            obj(vec![
                ("inhibit_on_fullscreen", JsonValue::Bool(true)),
                ("inhibit_on_media", JsonValue::Bool(true)),
            ]),
        ),
        (
            "privacy",
            obj(vec![
                ("auto_meeting_on_share", JsonValue::Bool(true)),
                ("auto_close_popups", JsonValue::Bool(true)),
                ("shield_previews", JsonValue::Bool(true)),
                ("redact_sensitive_apps", JsonValue::Bool(true)),
                ("auto_on_calendar_meet", JsonValue::Bool(false)),
                ("bt_auto_restore", JsonValue::Bool(true)),
                (
                    "redact_apps",
                    JsonValue::Array(vec![
                        JsonValue::String("org.keepassxc.KeePassXC".into()),
                        JsonValue::String("Bitwarden".into()),
                        JsonValue::String("1Password".into()),
                        JsonValue::String("Gcr-prompter".into()),
                        JsonValue::String("pinentry.*".into()),
                        JsonValue::String("polkit-gnome-authentication-agent-1".into()),
                        JsonValue::String("hyprpolkitagent".into()),
                    ]),
                ),
            ]),
        ),
        (
            "clipboard",
            obj(vec![
                ("max_items", JsonValue::Int(40)),
                ("pinned", JsonValue::Array(Vec::new())),
                ("sensitive_ttl_sec", JsonValue::Int(60)),
                ("auto_expire_sensitive", JsonValue::Bool(true)),
            ]),
        ),
        (
            "ai",
            obj(vec![
                ("provider", JsonValue::String("auto".into())),
                ("model", JsonValue::String(String::new())),
                ("api_key", JsonValue::String(String::new())),
                ("ollama_url", JsonValue::String("http://127.0.0.1:11434".into())),
                ("stream", JsonValue::Bool(true)),
            ]),
        ),
        (
            "intelligence",
            obj(vec![
                ("code_engine_enabled", JsonValue::Bool(true)),
                ("math_plotting", JsonValue::Bool(true)),
                ("contextual_desktop", JsonValue::Bool(false)),
                ("ocr_context", JsonValue::Bool(false)),
            ]),
        ),
        (
            "launcher",
            obj(vec![
                (
                    "tabs",
                    JsonValue::Array(vec![
                        JsonValue::String("all".into()),
                        JsonValue::String("ai".into()),
                        JsonValue::String("code".into()),
                        JsonValue::String("apps".into()),
                        JsonValue::String("files".into()),
                        JsonValue::String("clip".into()),
                        JsonValue::String("emoji".into()),
                        JsonValue::String("windows".into()),
                        JsonValue::String("notes".into()),
                    ]),
                ),
                ("custom_tabs", JsonValue::Array(Vec::new())),
            ]),
        ),
    ])
}

pub fn validate_config(cfg: &JsonValue) -> Vec<String> {
    let mut errors = Vec::new();
    let Some(root) = cfg.as_object() else {
        return vec!["Root config must be a JSON object".into()];
    };
    if let Some(app) = root.get("appearance").and_then(JsonValue::as_object) {
        if let Some(pos) = app.get("bar_position").and_then(JsonValue::as_str) {
            if pos != "top" && pos != "bottom" {
                errors.push("appearance.bar_position must be 'top' or 'bottom'".into());
            }
        }
        if let Some(blur) = app.get("blur_level").and_then(JsonValue::as_str) {
            if !matches!(blur, "sharp" | "soft" | "balanced" | "deep") {
                errors.push("appearance.blur_level must be sharp|soft|balanced|deep".into());
            }
        }
        if let Some(scheme) = app.get("color_scheme").and_then(JsonValue::as_str) {
            if !matches!(scheme, "auto" | "light" | "dark") {
                errors.push("appearance.color_scheme must be auto|light|dark".into());
            }
        }
        if let Some(gv) = app.get("glass_variant").and_then(JsonValue::as_str) {
            if !matches!(gv, "minimal" | "clear" | "tinted") {
                errors.push("appearance.glass_variant must be minimal|clear|tinted".into());
            }
        }
        match app.get("bar_height").and_then(JsonValue::as_i64) {
            Some(bh) if (22..=64).contains(&bh) => {}
            _ => errors.push("appearance.bar_height must be an integer between 22 and 64".into()),
        }
        match app.get("font_scale").and_then(JsonValue::as_f64) {
            Some(fs) if (0.7..=1.6).contains(&fs) => {}
            _ => errors.push("appearance.font_scale must be between 0.7 and 1.6".into()),
        }
    } else {
        errors.push("missing appearance object".into());
    }

    if let Some(ui) = root.get("ui").and_then(JsonValue::as_object) {
        if let Some(pb) = ui.get("popup_backend").and_then(JsonValue::as_str) {
            if !matches!(pb, "quickshell" | "eww") {
                errors.push("ui.popup_backend must be quickshell|eww".into());
            }
        }
    }

    if let Some(w) = root.get("weather").and_then(JsonValue::as_object) {
        if let Some(u) = w.get("unit").and_then(JsonValue::as_str) {
            if !matches!(u, "celsius" | "fahrenheit") {
                errors.push("weather.unit must be celsius|fahrenheit".into());
            }
        }
        if let Some(p) = w.get("provider").and_then(JsonValue::as_str) {
            if !matches!(p, "auto" | "metno" | "openmeteo" | "wttr") {
                errors.push("weather.provider must be auto|metno|openmeteo|wttr".into());
            }
        }
    }

    if let Some(lck) = root.get("lock").and_then(JsonValue::as_object) {
        if let Some(b) = lck.get("backend").and_then(JsonValue::as_str) {
            if !matches!(b, "quickshell" | "hyprlock") {
                errors.push("lock.backend must be quickshell|hyprlock".into());
            }
        }
        if let Some(cs) = lck.get("clock_style").and_then(JsonValue::as_str) {
            if !matches!(cs, "minimal" | "split" | "compact" | "ring") {
                errors.push("lock.clock_style must be minimal|split|compact|ring".into());
            }
        }
    }
    errors
}

pub fn atomic_write_text(path: &Path, content: &str, mode: u32) -> std::io::Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let name = path.file_name().and_then(|s| s.to_str()).unwrap_or("file");
    let tmp = path.with_file_name(format!(".{name}.tmp.{}", std::process::id()));
    fs::write(&tmp, content.as_bytes())?;
    let _ = fs::set_permissions(&tmp, fs::Permissions::from_mode(mode));
    fs::rename(&tmp, path)?;
    Ok(())
}

pub fn atomic_write_json(path: &Path, payload: &JsonValue, mode: u32) -> std::io::Result<()> {
    atomic_write_text(path, &payload.to_pretty_string(), mode)
}

#[derive(Debug)]
pub struct ConfigManager {
    paths: ConfigPaths,
    active: JsonValue,
    staged: Option<JsonValue>,
}

impl ConfigManager {
    pub fn load(paths: ConfigPaths) -> Self {
        let _ = fs::create_dir_all(paths.config_file.parent().unwrap_or(Path::new(".")));
        if !paths.config_file.exists() {
            let initial = default_config();
            let _ = atomic_write_json(&paths.config_file, &initial, 0o600);
            return Self {
                paths,
                active: initial,
                staged: None,
            };
        }
        match fs::read_to_string(&paths.config_file).ok().and_then(|s| parse(&s).ok()) {
            Some(user_cfg) => {
                let prev_ver = user_cfg
                    .get("schema_version")
                    .and_then(JsonValue::as_i64)
                    .unwrap_or(0);
                let mut merged = default_config();
                merged.merge_from(&user_cfg);
                if prev_ver < SCHEMA_VERSION {
                    let _ = Self::backup_files(&paths, prev_ver);
                    merged.set_path("schema_version", JsonValue::Int(SCHEMA_VERSION)).ok();
                    let _ = atomic_write_json(&paths.config_file, &merged, 0o600);
                }
                Self {
                    paths,
                    active: merged,
                    staged: None,
                }
            }
            None => Self {
                paths,
                active: default_config(),
                staged: None,
            },
        }
    }

    fn backup_files(paths: &ConfigPaths, prev_ver: i64) -> Option<PathBuf> {
        let secs = SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_secs();
        let dest = paths.backup_dir.join(format!("pre-v{SCHEMA_VERSION}-from-v{prev_ver}-{secs}"));
        fs::create_dir_all(&dest).ok()?;
        if paths.config_file.exists() {
            let _ = fs::copy(&paths.config_file, dest.join("config.json"));
        }
        if paths.lock_cfg_file.exists() {
            let _ = fs::copy(&paths.lock_cfg_file, dest.join("lock.config"));
        }
        Some(dest)
    }

    pub fn active(&self) -> &JsonValue {
        &self.active
    }

    pub fn stage_patch(&mut self, patch: &JsonValue) -> Result<JsonValue, Vec<String>> {
        let mut candidate = self.staged.clone().unwrap_or_else(|| self.active.clone());
        candidate.merge_from(patch);
        let _ = candidate.set_path("schema_version", JsonValue::Int(SCHEMA_VERSION));
        let errs = validate_config(&candidate);
        if !errs.is_empty() {
            return Err(errs);
        }
        self.staged = Some(candidate.clone());
        Ok(candidate)
    }

    pub fn apply_staged(&mut self) -> Result<JsonValue, String> {
        let Some(candidate) = self.staged.take() else {
            return Ok(self.active.clone());
        };
        let errs = validate_config(&candidate);
        if !errs.is_empty() {
            return Err(errs.join("; "));
        }
        atomic_write_json(&self.paths.config_file, &candidate, 0o600)
            .map_err(|e| format!("persist failed: {e}"))?;
        self.active = candidate.clone();
        Ok(candidate)
    }

    pub fn cancel_staged(&mut self) {
        self.staged = None;
    }

    pub fn rollback_latest(&mut self) -> Result<String, String> {
        if !self.paths.backup_dir.exists() {
            return Err("No pre-migration backups found".into());
        }
        let mut entries: Vec<PathBuf> = fs::read_dir(&self.paths.backup_dir)
            .map_err(|e| e.to_string())?
            .filter_map(Result::ok)
            .map(|e| e.path())
            .filter(|p| p.is_dir())
            .collect();
        entries.sort();
        let latest = entries.pop().ok_or_else(|| "No backup directories found".to_string())?;
        let bak_cfg = latest.join("config.json");
        let raw = fs::read_to_string(&bak_cfg).map_err(|e| e.to_string())?;
        let parsed = parse(&raw).map_err(|e| e.to_string())?;
        atomic_write_text(&self.paths.config_file, &raw, 0o600).map_err(|e| e.to_string())?;
        let lock_bak = latest.join("lock.config");
        if lock_bak.exists() {
            if let Ok(lraw) = fs::read_to_string(&lock_bak) {
                let _ = atomic_write_text(&self.paths.lock_cfg_file, &lraw, 0o644);
            }
        }
        self.staged = None;
        self.active = default_config();
        self.active.merge_from(&parsed);
        Ok(latest.display().to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn transactional_stage_and_reject_invalid() {
        let nanos = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos();
        let base = std::env::temp_dir().join(format!("mw-cfg-test-{nanos}"));
        let paths = ConfigPaths {
            config_file: base.join("waybar-shell/config.json"),
            backup_dir: base.join("waybar-shell/backups"),
            lock_cfg_file: base.join("lock/config"),
            state_dir: base.join("cache"),
        };
        let mut mgr = ConfigManager::load(paths);
        assert_eq!(mgr.active().get("schema_version").and_then(JsonValue::as_i64), Some(900));

        // Invalid bar_position fails validation and never modifies active config
        let bad = obj(vec![("appearance", obj(vec![("bar_position", JsonValue::String("left".into()))]))]);
        assert!(mgr.stage_patch(&bad).is_err());

        // Valid stage -> apply -> persisted
        let good = obj(vec![("appearance", obj(vec![("bar_position", JsonValue::String("bottom".into()))]))]);
        mgr.stage_patch(&good).expect("valid patch");
        let applied = mgr.apply_staged().expect("apply");
        assert_eq!(applied.get_path("appearance.bar_position").and_then(JsonValue::as_str), Some("bottom"));
        let _ = fs::remove_dir_all(base);
    }
}
