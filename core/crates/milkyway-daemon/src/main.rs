//! milkywayd — Unified Rust Core Daemon for Milkyway Shell v8.0.0.
//! Serves typed Unix-socket RPC + bounded pub/sub event streams while collecting
//! Linux telemetry, power state, Hyprland IPC events, and transactional config updates.

use milkyway_config::{validate_config, ConfigManager, ConfigPaths};
use milkyway_ipc::json::{obj, parse, JsonValue};
use milkyway_ipc::{
    default_socket_path, err_response, ok_response, request_raw, IpcEnvelope, RequestOp,
    MAX_EVENT_QUEUE_PER_SUBSCRIBER,
};
use milkyway_state::{unix_now_f64, HealthStatus, StateStore};
use milkyway_telemetry::{read_power_supply, TelemetryEngine};
use std::collections::HashSet;
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{mpsc, Arc, Mutex};
use std::thread;
use std::time::Duration;

static STOP_FLAG: AtomicBool = AtomicBool::new(false);

extern "C" {
    fn signal(sig: i32, handler: usize) -> usize;
}

extern "C" fn handle_term_sig(_: i32) {
    STOP_FLAG.store(true, Ordering::SeqCst);
}

fn install_signal_handlers() {
    unsafe {
        let handler = handle_term_sig as *const () as usize;
        signal(2, handler); // SIGINT
        signal(15, handler); // SIGTERM
    }
}

struct Subscriber {
    topics: HashSet<String>,
    tx: mpsc::SyncSender<String>,
}

struct DaemonCtx {
    state: StateStore,
    config: ConfigManager,
    telemetry: TelemetryEngine,
    subscribers: Vec<Subscriber>,
}

impl DaemonCtx {
    fn broadcast(&mut self, topic: &str, payload: &JsonValue) {
        if self.subscribers.is_empty() {
            return;
        }
        let mut frame = obj(vec![
            ("event", JsonValue::String(topic.to_string())),
            ("ts", JsonValue::Float(unix_now_f64())),
            ("data", payload.clone()),
        ])
        .to_compact_string();
        frame.push('\n');

        self.subscribers.retain(|sub| {
            if !sub.topics.is_empty() && !sub.topics.contains(topic) {
                return true;
            }
            match sub.tx.try_send(frame.clone()) {
                Ok(()) => true,
                Err(mpsc::TrySendError::Full(_)) => true, // Bounded backpressure: drop overflow event without stalling bus
                Err(mpsc::TrySendError::Disconnected(_)) => false,
            }
        });
    }
}

fn read_repo_version() -> String {
    if let Ok(exe) = std::env::current_exe() {
        for ancestor in exe.ancestors() {
            let vf = ancestor.join("VERSION");
            if vf.is_file() {
                if let Ok(s) = fs::read_to_string(vf) {
                    let t = s.trim();
                    if !t.is_empty() {
                        return t.to_string();
                    }
                }
            }
        }
    }
    "8.0.0".to_string()
}

fn trigger_waybar_signal(sig: u8) {
    let flag = format!("-RTMIN+{sig}");
    let _ = Command::new("pkill")
        .args([&flag, "-x", "waybar"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

fn handle_connection(stream: UnixStream, ctx: Arc<Mutex<DaemonCtx>>) {
    let _ = stream.set_read_timeout(None);
    let _ = stream.set_write_timeout(Some(Duration::from_millis(500)));
    let Ok(writer_clone) = stream.try_clone() else {
        return;
    };
    let mut reader = BufReader::new(stream);
    let mut writer = writer_clone;
    let mut line = String::new();

    while !STOP_FLAG.load(Ordering::Relaxed) {
        line.clear();
        match reader.read_line(&mut line) {
            Ok(0) => break,
            Ok(_) => {}
            Err(_) => break,
        }
        let env = match IpcEnvelope::from_line(&line) {
            Ok(e) => e,
            Err(err) => {
                let code = if err.contains("unknown_op") { "unknown_op" } else { "invalid_request" };
                let mut msg = err_response(None, code, &err).to_compact_string();
                msg.push('\n');
                if writer.write_all(msg.as_bytes()).is_err() {
                    break;
                }
                continue;
            }
        };

        let req_id = env.id.as_deref();
        match env.op {
            RequestOp::Ping => {
                let guard = ctx.lock().unwrap();
                let resp = ok_response(
                    req_id,
                    vec![
                        ("version", guard.state.get_topic(Some("meta")).get("version").cloned().unwrap_or(JsonValue::String("8.0.0".into()))),
                        ("runtime", JsonValue::String("rust".into())),
                        ("uptime", JsonValue::Float(guard.state.uptime_secs())),
                        ("subscribers", JsonValue::Int(guard.subscribers.len() as i64)),
                        ("topics", JsonValue::Array(guard.state.topic_names())),
                    ],
                );
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Health => {
                let guard = ctx.lock().unwrap();
                let resp = ok_response(req_id, vec![("health", guard.state.health_report())]);
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Get { topic } => {
                let guard = ctx.lock().unwrap();
                let data = guard.state.get_topic(topic.as_deref());
                let resp = ok_response(req_id, vec![("state", data)]);
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Publish {
                topic,
                data,
                merge,
                waybar_signal,
            } => {
                let mut guard = ctx.lock().unwrap();
                let merged = guard.state.update_topic(&topic, data, merge);
                guard.broadcast(&topic, &merged);
                drop(guard);
                if let Some(sig) = waybar_signal {
                    trigger_waybar_signal(sig);
                }
                let mut s = ok_response(req_id, vec![]).to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Clear { topic } => {
                let mut guard = ctx.lock().unwrap();
                guard.state.clear_topic(&topic);
                let mut s = ok_response(req_id, vec![]).to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Telemetry { history } => {
                let guard = ctx.lock().unwrap();
                let snap = guard.telemetry.snapshot_with_history(history);
                let mut s = ok_response(req_id, vec![("telemetry", snap)]).to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::ConfigGet { path } => {
                let guard = ctx.lock().unwrap();
                let val = match path.as_deref() {
                    Some(p) => guard.config.active().get_path(p).cloned().unwrap_or(JsonValue::Null),
                    None => guard.config.active().clone(),
                };
                let mut s = ok_response(req_id, vec![("config", val)]).to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::ConfigStage { patch } => {
                let mut guard = ctx.lock().unwrap();
                let resp = match guard.config.stage_patch(&patch) {
                    Ok(preview) => ok_response(req_id, vec![("staged", preview)]),
                    Err(errs) => err_response(req_id, "validation_failed", &errs.join("; ")),
                };
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::ConfigApply => {
                let mut guard = ctx.lock().unwrap();
                let resp = match guard.config.apply_staged() {
                    Ok(applied) => {
                        guard.state.sync_from_config(&applied);
                        let cfg_state = guard.state.get_topic(Some("config"));
                        guard.broadcast("config", &cfg_state);
                        ok_response(req_id, vec![("config", applied)])
                    }
                    Err(msg) => err_response(req_id, "apply_failed", &msg),
                };
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::ConfigCancel => {
                let mut guard = ctx.lock().unwrap();
                guard.config.cancel_staged();
                let mut s = ok_response(req_id, vec![]).to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::ConfigRollback => {
                let mut guard = ctx.lock().unwrap();
                let resp = match guard.config.rollback_latest() {
                    Ok(bak) => {
                        let active = guard.config.active().clone();
                        guard.state.sync_from_config(&active);
                        ok_response(req_id, vec![("detail", JsonValue::String(bak))])
                    }
                    Err(msg) => err_response(req_id, "rollback_failed", &msg),
                };
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
            RequestOp::Subscribe { topics } => {
                let (tx, rx) = mpsc::sync_channel::<String>(MAX_EVENT_QUEUE_PER_SUBSCRIBER);
                {
                    let mut guard = ctx.lock().unwrap();
                    guard.subscribers.push(Subscriber {
                        topics: topics.into_iter().collect(),
                        tx,
                    });
                }
                let mut ack = ok_response(req_id, vec![("subscribed", JsonValue::Bool(true))]).to_compact_string();
                ack.push('\n');
                if writer.write_all(ack.as_bytes()).is_err() {
                    break;
                }
                while !STOP_FLAG.load(Ordering::Relaxed) {
                    match rx.recv_timeout(Duration::from_millis(250)) {
                        Ok(frame) => {
                            if writer.write_all(frame.as_bytes()).is_err() {
                                break;
                            }
                        }
                        Err(mpsc::RecvTimeoutError::Timeout) => continue,
                        Err(mpsc::RecvTimeoutError::Disconnected) => break,
                    }
                }
                break;
            }
            RequestOp::Dispatch { subsystem, command, args } => {
                let resp = ok_response(
                    req_id,
                    vec![
                        ("subsystem", JsonValue::String(subsystem)),
                        ("command", JsonValue::String(command)),
                        ("args", args),
                        ("queued", JsonValue::Bool(true)),
                    ],
                );
                let mut s = resp.to_compact_string();
                s.push('\n');
                if writer.write_all(s.as_bytes()).is_err() {
                    break;
                }
            }
        }
    }
}

fn spawn_hypr_watcher(ctx: Arc<Mutex<DaemonCtx>>) {
    thread::spawn(move || {
        let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") else {
            ctx.lock().unwrap().state.set_health("hyprland", HealthStatus::Unavailable, "HYPRLAND_INSTANCE_SIGNATURE unset");
            return;
        };
        let rt = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into());
        let sock2 = PathBuf::from(&rt).join("hypr").join(&sig).join(".socket2.sock");
        while !STOP_FLAG.load(Ordering::Relaxed) {
            match UnixStream::connect(&sock2) {
                Ok(stream) => {
                    ctx.lock().unwrap().state.set_health("hyprland", HealthStatus::Ok, "connected to .socket2");
                    let _ = stream.set_read_timeout(Some(Duration::from_millis(500)));
                    let mut reader = BufReader::new(stream);
                    let mut line = String::new();
                    while !STOP_FLAG.load(Ordering::Relaxed) {
                        line.clear();
                        match reader.read_line(&mut line) {
                            Ok(0) => break,
                            Ok(_) => {
                                let trimmed = line.trim();
                                if let Some((ev, data)) = trimmed.split_once(">>") {
                                    let payload = obj(vec![
                                        ("event", JsonValue::String(ev.to_string())),
                                        ("data", JsonValue::String(data.to_string())),
                                    ]);
                                    let mut guard = ctx.lock().unwrap();
                                    let merged = guard.state.update_topic("hypr", payload, true);
                                    guard.broadcast("hypr", &merged);
                                }
                            }
                            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock || e.kind() == std::io::ErrorKind::TimedOut => continue,
                            Err(_) => break,
                        }
                    }
                }
                Err(_) => {
                    ctx.lock().unwrap().state.set_health("hyprland", HealthStatus::Degraded, "waiting for hyprland .socket2");
                    thread::sleep(Duration::from_secs(2));
                }
            }
        }
    });
}

fn spawn_background_loops(ctx: Arc<Mutex<DaemonCtx>>) {
    thread::spawn(move || {
        let mut tick: u64 = 0;
        while !STOP_FLAG.load(Ordering::Relaxed) {
            thread::sleep(Duration::from_millis(500));
            let mut guard = ctx.lock().unwrap();
            // Sample telemetry every 2 seconds (4 ticks)
            if tick % 4 == 0 {
                let telem = guard.telemetry.sample();
                guard.broadcast("telemetry", &telem);
                guard.state.update_topic("telemetry", telem, false);

                let pwr = read_power_supply();
                guard.state.update_topic("power", pwr, false);
                guard.state.set_health("telemetry", HealthStatus::Ok, "proc+sys+hwmon active");
            }
            guard.state.flush_if_dirty();
            tick = tick.wrapping_add(1);
        }
    });
}

fn run_serve() -> i32 {
    install_signal_handlers();
    let paths = ConfigPaths::from_env();
    let sock_path = default_socket_path();
    if let Some(parent) = sock_path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    if sock_path.exists() {
        let _ = fs::remove_file(&sock_path);
    }

    let listener = match UnixListener::bind(&sock_path) {
        Ok(l) => l,
        Err(e) => {
            eprintln!("milkywayd: failed to bind {}: {e}", sock_path.display());
            return 1;
        }
    };
    let _ = fs::set_permissions(&sock_path, fs::Permissions::from_mode(0o600));
    let _ = listener.set_nonblocking(true);

    let cfg_mgr = ConfigManager::load(paths.clone());
    let history_cap = cfg_mgr
        .active()
        .get_path("telemetry.history_samples")
        .and_then(JsonValue::as_i64)
        .unwrap_or(60) as usize;
    let ver = read_repo_version();
    let snapshot_path = paths.state_dir.join("bus-state.json");
    let mut state = StateStore::new(&ver, snapshot_path, &paths.state_dir, cfg_mgr.active());
    state.set_health("daemon", HealthStatus::Ok, "unix socket active");

    let ctx = Arc::new(Mutex::new(DaemonCtx {
        state,
        config: cfg_mgr,
        telemetry: TelemetryEngine::new(history_cap),
        subscribers: Vec::new(),
    }));

    spawn_background_loops(Arc::clone(&ctx));
    spawn_hypr_watcher(Arc::clone(&ctx));

    while !STOP_FLAG.load(Ordering::Relaxed) {
        match listener.accept() {
            Ok((stream, _)) => {
                let c = Arc::clone(&ctx);
                thread::spawn(move || handle_connection(stream, c));
            }
            Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                thread::sleep(Duration::from_millis(1));
            }
            Err(_) => break,
        }
    }

    if let Ok(mut guard) = ctx.lock() {
        guard.state.flush_if_dirty();
    }
    let _ = fs::remove_file(&sock_path);
    0
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let cmd = args.first().map(String::as_str).unwrap_or("--serve");
    let sock = default_socket_path();

    let code = match cmd {
        "--serve" => run_serve(),
        "--ping" => match request_raw(&sock, &obj(vec![("op", JsonValue::String("ping".into())), ("protocol", JsonValue::Int(2))]), 250) {
            Ok(v) => {
                print!("{}", v.to_pretty_string());
                if v.get("ok").and_then(JsonValue::as_bool) == Some(true) { 0 } else { 1 }
            }
            Err(e) => {
                println!("{}", obj(vec![("ok", JsonValue::Bool(false)), ("error", JsonValue::String(e))]).to_pretty_string());
                1
            }
        },
        "--get" => {
            let topic = args.get(1).map(|s| JsonValue::String(s.clone())).unwrap_or(JsonValue::Null);
            let req = obj(vec![("op", JsonValue::String("get".into())), ("topic", topic)]);
            match request_raw(&sock, &req, 300) {
                Ok(v) if v.get("ok").and_then(JsonValue::as_bool) == Some(true) => {
                    let st = v.get("state").cloned().unwrap_or(JsonValue::Null);
                    print!("{}", st.to_pretty_string());
                    0
                }
                _ => {
                    println!("{{}}");
                    1
                }
            }
        }
        "--pub" if args.len() >= 3 => {
            let topic = args[1].clone();
            let Ok(data) = parse(&args[2]) else {
                eprintln!("invalid JSON payload");
                std::process::exit(1);
            };
            let req = obj(vec![
                ("op", JsonValue::String("publish".into())),
                ("topic", JsonValue::String(topic)),
                ("data", data),
                ("merge", JsonValue::Bool(true)),
            ]);
            match request_raw(&sock, &req, 250) {
                Ok(v) if v.get("ok").and_then(JsonValue::as_bool) == Some(true) => {
                    println!("{{\"ok\": true}}");
                    0
                }
                _ => {
                    println!("{{\"ok\": false}}");
                    1
                }
            }
        }
        "--health" => match request_raw(&sock, &obj(vec![("op", JsonValue::String("health".into()))]), 250) {
            Ok(v) => {
                print!("{}", v.to_pretty_string());
                0
            }
            Err(e) => {
                eprintln!("health unavailable: {e}");
                1
            }
        },
        "--telemetry" => {
            let mut eng = TelemetryEngine::new(10);
            let _ = eng.sample();
            thread::sleep(Duration::from_millis(80));
            let s = obj(vec![("telemetry", eng.sample()), ("power", read_power_supply())]);
            print!("{}", s.to_pretty_string());
            0
        }
        "--config-validate" => {
            let mgr = ConfigManager::load(ConfigPaths::from_env());
            let errs = validate_config(mgr.active());
            let out = obj(vec![
                ("ok", JsonValue::Bool(errs.is_empty())),
                ("schema_version", JsonValue::Int(800)),
                ("errors", JsonValue::Array(errs.into_iter().map(JsonValue::String).collect())),
            ]);
            print!("{}", out.to_pretty_string());
            if out.get("ok").and_then(JsonValue::as_bool) == Some(true) { 0 } else { 1 }
        }
        "--config-rollback" => {
            let mut mgr = ConfigManager::load(ConfigPaths::from_env());
            match mgr.rollback_latest() {
                Ok(d) => {
                    print!("{}", obj(vec![("ok", JsonValue::Bool(true)), ("detail", JsonValue::String(d))]).to_pretty_string());
                    0
                }
                Err(e) => {
                    print!("{}", obj(vec![("ok", JsonValue::Bool(false)), ("detail", JsonValue::String(e))]).to_pretty_string());
                    1
                }
            }
        }
        _ => {
            eprintln!("Usage: milkywayd [--serve | --ping | --get [topic] | --pub <topic> <json> | --health | --telemetry | --config-validate | --config-rollback]");
            1
        }
    };
    std::process::exit(code);
}
