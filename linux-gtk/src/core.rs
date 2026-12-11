//! Bridge to the OpenDock core program: `opendock api …` (one JSON answer) and
//! `opendock job …` (JSON lines with progress, then `{"type":"done"}`).

use serde_json::{json, Value};
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::sync::mpsc;

/// Path of the core program: OPENDOCK_CORE, next to this program, the build folders, then PATH.
pub fn core_path() -> PathBuf {
    if let Ok(p) = std::env::var("OPENDOCK_CORE") {
        if !p.is_empty() {
            return PathBuf::from(p);
        }
    }
    let dir = std::env::current_exe().ok().and_then(|e| e.parent().map(|p| p.to_path_buf())).unwrap_or_default();
    for c in [
        dir.join("opendock"),
        dir.join("../lib/opendock/opendock"),
        dir.join("../../../target/release/opendock"),
        dir.join("../../../target/debug/opendock"),
        dir.join("../../target/release/opendock"),
    ] {
        if c.is_file() {
            return c.canonicalize().unwrap_or(c);
        }
    }
    PathBuf::from("opendock")
}

/// Synchronous query. Errors come back as `{"error": "…"}` like in the Qt front end.
pub fn api(args: &[&str], stdin: Option<&str>) -> Value {
    let mut cmd = Command::new(core_path());
    cmd.arg("api").args(args).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped());
    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(_) => return json!({ "error": format!("OpenDock-Kern nicht gefunden: {}", core_path().display()) }),
    };
    if let Some(mut s) = child.stdin.take() {
        if let Some(text) = stdin {
            let _ = s.write_all(text.as_bytes());
        }
    }
    let out = match child.wait_with_output() {
        Ok(o) => o,
        Err(e) => return json!({ "error": e.to_string() }),
    };
    if !out.status.success() {
        return json!({ "error": String::from_utf8_lossy(&out.stderr).trim().to_string() });
    }
    serde_json::from_slice(&out.stdout).unwrap_or_else(|e| json!({ "error": e.to_string() }))
}

pub fn err(v: &Value) -> Option<String> {
    v.get("error").and_then(|e| e.as_str()).map(String::from)
}

pub enum JobEvent {
    Progress(f64, String),
    Done(bool, String),
}

/// Long task in a thread; events arrive on the returned channel.
pub fn job(args: Vec<String>) -> mpsc::Receiver<JobEvent> {
    let (tx, rx) = mpsc::channel();
    std::thread::spawn(move || {
        let child = Command::new(core_path()).arg("job").args(&args).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn();
        let mut child = match child {
            Ok(c) => c,
            Err(e) => {
                let _ = tx.send(JobEvent::Done(false, e.to_string()));
                return;
            }
        };
        let mut finished = false;
        if let Some(out) = child.stdout.take() {
            for line in BufReader::new(out).lines().map_while(Result::ok) {
                let o: Value = serde_json::from_str(&line).unwrap_or(Value::Null);
                if o["type"] == "done" {
                    finished = true;
                    let _ = tx.send(JobEvent::Done(o["ok"].as_bool().unwrap_or(false), o["message"].as_str().unwrap_or("").to_string()));
                } else {
                    let _ = tx.send(JobEvent::Progress(o["progress"].as_f64().unwrap_or(-1.0), o["line"].as_str().unwrap_or("").to_string()));
                }
            }
        }
        let status = child.wait();
        if !finished {
            let ok = status.map(|s| s.success()).unwrap_or(false);
            let mut msg = String::new();
            if let Some(mut e) = child.stderr.take() {
                let _ = std::io::Read::read_to_string(&mut e, &mut msg);
            }
            let _ = tx.send(JobEvent::Done(ok, if ok { "fertig".into() } else { msg.trim().to_string() }));
        }
    });
    rx
}

/// Short readers for JSON values.
pub trait J {
    fn s(&self, k: &str) -> String;
    fn b(&self, k: &str) -> bool;
    fn n(&self, k: &str) -> f64;
    fn a(&self, k: &str) -> Vec<Value>;
}

impl J for Value {
    fn s(&self, k: &str) -> String {
        match &self[k] {
            Value::String(s) => s.clone(),
            Value::Number(n) => n.to_string(),
            _ => String::new(),
        }
    }
    fn b(&self, k: &str) -> bool {
        self[k].as_bool().unwrap_or(false)
    }
    fn n(&self, k: &str) -> f64 {
        self[k].as_f64().unwrap_or(0.0)
    }
    fn a(&self, k: &str) -> Vec<Value> {
        self[k].as_array().cloned().unwrap_or_default()
    }
}
