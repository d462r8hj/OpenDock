//! Headless-Dienst: sucht regelmäßig nach Geräten (USB und WLAN) und sichert jedes
//! Gerät höchstens einmal pro Intervall (Standard: täglich), sobald es erreichbar ist.

use chrono::{Local, Timelike};
use std::time::Duration;

use crate::config::{Config, State};
use crate::device::{Connection, Tools};
use crate::pipeline;

fn log(msg: &str) {
    println!("[{}] {msg}", Local::now().format("%Y-%m-%d %H:%M:%S"));
}

/// Prüft einmal alle Geräte. Gibt die Zahl der gestarteten Backups zurück.
pub fn tick(force: bool) -> usize {
    let mut cfg = Config::load();
    let tools = Tools::new(cfg.tools_dir.clone());
    let devices = match tools.list_devices() {
        Ok(d) => d,
        Err(e) => {
            log(&format!("Geräte nicht abrufbar: {e}"));
            State::update(&cfg, |s| {
                s.daemon_heartbeat = Some(Local::now());
                s.daemon_message = e.clone();
            });
            return 0;
        }
    };
    // Neue Geräte mit Standardwerten registrieren (automatisch sichern, alle Apps).
    let mut changed = false;
    for (udid, _) in &devices {
        if cfg.device(udid).is_none() {
            let info = tools.device_info(udid, Connection::Usb);
            cfg.device_mut(udid, &info.name);
            changed = true;
            log(&format!("Neues Gerät registriert: {udid} {}", info.name));
        }
    }
    if changed {
        let _ = cfg.save();
    }
    let now = Local::now();
    let state = State::load(&cfg);
    let mut started = 0;
    for (udid, conn) in devices {
        let settings = cfg.device(&udid).cloned().unwrap_or_default();
        let name = if settings.name.is_empty() { udid.clone() } else { settings.name.clone() };
        if conn == Connection::Wifi {
            State::update(&cfg, |s| s.devices.entry(udid.clone()).or_default().last_seen_wifi = Some(now));
        }
        if !force {
            if !settings.auto_backup {
                continue;
            }
            if cfg.schedule.wifi_only && conn != Connection::Wifi {
                continue;
            }
            if !cfg.schedule.in_window(now.hour()) {
                continue;
            }
            let last = state.devices.get(&udid).and_then(|d| d.last_backup);
            if let Some(l) = last {
                if now - l < chrono::Duration::hours(cfg.schedule.interval_hours as i64) {
                    continue;
                }
            }
            // Nach einem Fehler nicht sofort wieder versuchen (30 Minuten Pause).
            if let Some(a) = state.devices.get(&udid).and_then(|d| d.last_attempt) {
                if now - a < chrono::Duration::minutes(30) && last.map(|l| l < a).unwrap_or(true) {
                    continue;
                }
            }
            if cfg.schedule.require_charging && !tools.device_info(&udid, conn).charging {
                log(&format!("{name}: wartet auf Ladekabel"));
                continue;
            }
        }
        log(&format!("{name}: Backup über {} startet", conn.label()));
        let mut last_pct = -10.0f32;
        let res = pipeline::backup_and_process(&cfg, &tools, &udid, conn, &mut |p, line| {
            match p {
                Some(p) if p * 100.0 - last_pct >= 10.0 || p >= 1.0 => {
                    last_pct = p * 100.0;
                    log(&format!("{name}: {:.0} %", p * 100.0));
                }
                Some(_) => {}
                None => log(&format!("{name}: {line}")),
            }
        });
        match res {
            Ok(m) => log(&format!("{name}: {m}")),
            Err(e) => log(&format!("{name}: Fehler: {e}")),
        }
        started += 1;
    }
    State::update(&cfg, |s| {
        s.daemon_heartbeat = Some(Local::now());
        s.daemon_message = format!("läuft – letzte Prüfung {}", Local::now().format("%H:%M"));
    });
    started
}

pub fn run(once: bool) {
    let cfg = Config::load();
    if !Config::path().exists() {
        let _ = cfg.save();
    }
    log(&format!("OpenDock-Dienst gestartet. Konfiguration: {}", Config::path().display()));
    log(&format!("Backups: {}", cfg.backup_root.display()));
    let missing = Tools::new(cfg.tools_dir.clone()).missing();
    if !missing.is_empty() {
        log(&format!("Warnung: fehlende Werkzeuge: {}", missing.join(", ")));
    }
    loop {
        tick(false);
        if once {
            break;
        }
        let secs = Config::load().schedule.poll_seconds.max(15);
        std::thread::sleep(Duration::from_secs(secs));
    }
}
