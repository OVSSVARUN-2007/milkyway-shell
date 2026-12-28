//! Typed Unix-domain socket protocol (v2) with v7 backward-compatible framing.
//! Separates request/response RPC calls from bounded pub/sub event streams.

pub mod json;

pub use json::{obj, parse as parse_json, JsonError, JsonObject, JsonValue};

use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::Duration;

pub const PROTOCOL_VERSION: u32 = 2;
pub const MAX_EVENT_QUEUE_PER_SUBSCRIBER: usize = 64;

#[derive(Debug, Clone, PartialEq)]
pub enum RequestOp {
    Ping,
    Health,
    Get { topic: Option<String> },
    Publish {
        topic: String,
        data: JsonValue,
        merge: bool,
        waybar_signal: Option<u8>,
    },
    Subscribe { topics: Vec<String> },
    Clear { topic: String },
    Telemetry { history: bool },
    ConfigGet { path: Option<String> },
    ConfigStage { patch: JsonValue },
    ConfigApply,
    ConfigCancel,
    ConfigRollback,
    Dispatch { subsystem: String, command: String, args: JsonValue },
}

#[derive(Debug, Clone, PartialEq)]
pub struct IpcEnvelope {
    pub protocol: u32,
    pub id: Option<String>,
    pub op: RequestOp,
}

impl IpcEnvelope {
    pub fn from_line(line: &str) -> Result<Self, String> {
        let root = parse_json(line.trim()).map_err(|e| e.to_string())?;
        let protocol = root
            .get("protocol")
            .and_then(JsonValue::as_i64)
            .map(|v| v.max(1) as u32)
            .unwrap_or(1);
        let id = root.get("id").and_then(JsonValue::as_str).map(ToOwned::to_owned);
        let op_str = root
            .get("op")
            .and_then(JsonValue::as_str)
            .ok_or_else(|| "missing op".to_string())?;

        let op = match op_str {
            "ping" => RequestOp::Ping,
            "health" => RequestOp::Health,
            "get" | "get_state" => RequestOp::Get {
                topic: root
                    .get("topic")
                    .and_then(JsonValue::as_str)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned),
            },
            "publish" => {
                let topic = root
                    .get("topic")
                    .and_then(JsonValue::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "invalid_publish: missing topic".to_string())?
                    .to_string();
                let data = root
                    .get("data")
                    .filter(|v| v.as_object().is_some())
                    .cloned()
                    .ok_or_else(|| "invalid_publish: data must be object".to_string())?;
                let merge = root.get("merge").and_then(JsonValue::as_bool).unwrap_or(true);
                let waybar_signal = root
                    .get("waybar_signal")
                    .and_then(JsonValue::as_i64)
                    .and_then(|n| if (1..=30).contains(&n) { Some(n as u8) } else { None });
                RequestOp::Publish {
                    topic,
                    data,
                    merge,
                    waybar_signal,
                }
            }
            "subscribe" => {
                let topics = root
                    .get("topics")
                    .and_then(JsonValue::as_array)
                    .map(|arr| {
                        arr.iter()
                            .filter_map(JsonValue::as_str)
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(ToOwned::to_owned)
                            .collect()
                    })
                    .unwrap_or_default();
                RequestOp::Subscribe { topics }
            }
            "clear" => RequestOp::Clear {
                topic: root
                    .get("topic")
                    .and_then(JsonValue::as_str)
                    .unwrap_or("")
                    .trim()
                    .to_string(),
            },
            "telemetry" => RequestOp::Telemetry {
                history: root.get("history").and_then(JsonValue::as_bool).unwrap_or(false),
            },
            "config_get" => RequestOp::ConfigGet {
                path: root
                    .get("path")
                    .and_then(JsonValue::as_str)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned),
            },
            "config_stage" => {
                let patch = root
                    .get("patch")
                    .filter(|v| v.as_object().is_some())
                    .cloned()
                    .ok_or_else(|| "config_stage requires object patch".to_string())?;
                RequestOp::ConfigStage { patch }
            }
            "config_apply" => RequestOp::ConfigApply,
            "config_cancel" => RequestOp::ConfigCancel,
            "config_rollback" => RequestOp::ConfigRollback,
            "dispatch" => {
                let subsystem = root
                    .get("subsystem")
                    .and_then(JsonValue::as_str)
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "dispatch requires subsystem".to_string())?
                    .to_string();
                let command = root
                    .get("command")
                    .and_then(JsonValue::as_str)
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "dispatch requires command".to_string())?
                    .to_string();
                let args = root.get("args").cloned().unwrap_or(JsonValue::Null);
                RequestOp::Dispatch {
                    subsystem,
                    command,
                    args,
                }
            }
            other => return Err(format!("unknown_op:{other}")),
        };
        Ok(Self { protocol, id, op })
    }
}

pub fn default_socket_path() -> PathBuf {
    if let Ok(explicit) = std::env::var("MILKYWAY_BUS_SOCK") {
        if !explicit.trim().is_empty() {
            return PathBuf::from(explicit);
        }
    }
    let rt = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".to_string());
    Path::new(&rt).join("milkyway-shell.sock")
}

pub fn request_raw(sock_path: &Path, req: &JsonValue, timeout_ms: u64) -> Result<JsonValue, String> {
    let mut stream = UnixStream::connect(sock_path).map_err(|e| format!("connect: {e}"))?;
    let dur = Duration::from_millis(timeout_ms.max(20));
    let _ = stream.set_read_timeout(Some(dur));
    let _ = stream.set_write_timeout(Some(dur));
    let mut wire = req.to_compact_string();
    wire.push('\n');
    stream
        .write_all(wire.as_bytes())
        .map_err(|e| format!("write: {e}"))?;
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader
        .read_line(&mut line)
        .map_err(|e| format!("read: {e}"))?;
    if line.trim().is_empty() {
        return Err("empty reply".to_string());
    }
    parse_json(&line).map_err(|e| e.to_string())
}

pub fn ok_response(id: Option<&str>, extra: Vec<(&str, JsonValue)>) -> JsonValue {
    let mut pairs = Vec::with_capacity(extra.len() + 3);
    pairs.push(("ok", JsonValue::Bool(true)));
    pairs.push(("protocol", JsonValue::Int(PROTOCOL_VERSION as i64)));
    if let Some(req_id) = id {
        pairs.push(("id", JsonValue::String(req_id.to_string())));
    }
    pairs.extend(extra);
    obj(pairs)
}

pub fn err_response(id: Option<&str>, code: &str, message: &str) -> JsonValue {
    let mut pairs = vec![
        ("ok", JsonValue::Bool(false)),
        ("protocol", JsonValue::Int(PROTOCOL_VERSION as i64)),
        ("error", JsonValue::String(code.to_string())),
        ("message", JsonValue::String(message.to_string())),
    ];
    if let Some(req_id) = id {
        pairs.push(("id", JsonValue::String(req_id.to_string())));
    }
    obj(pairs)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_json_and_envelope() {
        let parsed = IpcEnvelope::from_line(
            r#"{"protocol":2,"id":"r1","op":"publish","topic":"style","data":{"ui_style":"minimal"},"merge":true,"waybar_signal":9}"#,
        )
        .expect("envelope parse");
        assert_eq!(parsed.protocol, 2);
        assert_eq!(parsed.id.as_deref(), Some("r1"));
        match parsed.op {
            RequestOp::Publish {
                topic,
                waybar_signal,
                ..
            } => {
                assert_eq!(topic, "style");
                assert_eq!(waybar_signal, Some(9));
            }
            _ => panic!("wrong op"),
        }
    }

    #[test]
    fn nested_json_unicode_and_numbers() {
        let raw = r#"{"msg":"hello \u0041 \n","num":-42,"pi":3.14,"arr":[true,false,null]}"#;
        let val = parse_json(raw).expect("valid json");
        assert_eq!(val.get("num").and_then(JsonValue::as_i64), Some(-42));
        assert_eq!(val.get("msg").and_then(JsonValue::as_str), Some("hello A \n"));
    }
}
