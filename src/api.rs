//! JSON-Schnittstelle für die nativen Oberflächen (SwiftUI, Qt/Kirigami, WinUI).
//!
//! Abfragen geben ein JSON-Dokument auf stdout aus:
//!   opendock api state | apps <udid> | content <udid> | messages <udid> <chat>
//!   opendock api files <udid> <domain> | histories <udid> | versions <udid> <app>
//!   opendock api version-files <version.json> | extract <udid> <domain> <pfad> <ziel>
//!   opendock api config | set-config   (neue Konfiguration als JSON auf stdin)
//!
//! Aufgaben geben JSON-Zeilen aus ({"type":"progress",…} … {"type":"done",…}):
//!   opendock job <art> <udid> [argumente]

use serde_json::{json, Value};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

use crate::backup::{self, Backup};
use crate::config::{AppScope, Config, State};
use crate::device::{Connection, Device, Tools};
use crate::{extract, pipeline, rules, snapshot};

fn out(v: Value) {
    println!("{}", serde_json::to_string(&v).unwrap());
}

fn arg<'a>(a: &'a [String], i: usize, what: &str) -> Result<&'a str, String> {
    a.get(i).map(|s| s.as_str()).ok_or_else(|| format!("{what} fehlt"))
}

fn daemon_status(cfg: &Config, st: &State) -> Value {
    let alive = st
        .daemon_heartbeat
        .map(|h| (chrono::Local::now() - h).num_seconds() < (cfg.schedule.poll_seconds as i64 * 3).max(300))
        .unwrap_or(false);
    json!({ "alive": alive, "message": st.daemon_message, "heartbeat": st.daemon_heartbeat })
}

fn device_json(cfg: &Config, st: &State, d: &Device) -> Value {
    let i = &d.info;
    let ds = st.devices.get(&d.udid).cloned().unwrap_or_default();
    let backup = backup::read_info(&cfg.backups_dir().join(&d.udid));
    let hist = snapshot::histories(cfg, &d.udid);
    let settings = cfg.device(&d.udid).cloned().unwrap_or_default();
    json!({
        "udid": d.udid, "conn": d.conn.label(),
        "name": i.name, "model": i.model_name, "product_type": i.product_type,
        "ios": i.ios, "build": i.build, "serial": i.serial, "phone": i.phone,
        "wifi_mac": i.wifi_mac, "color": i.color, "battery": i.battery, "charging": i.charging,
        "total_bytes": i.total_bytes, "free_bytes": i.free_bytes,
        "auto_backup": settings.auto_backup, "app_scope": settings.app_scope,
        "has_password": !settings.backup_password.is_empty(),
        "last_backup": ds.last_backup.or(backup.as_ref().and_then(|b| b.last_backup)),
        "last_result": ds.last_result,
        "backup": backup,
        "app_versions": hist.iter().map(|h| h.versions).sum::<usize>(),
        "apps_tracked": hist.len(),
    })
}

pub fn list_devices(tools: &Tools) -> (Vec<Device>, Option<String>) {
    match tools.list_devices() {
        Ok(l) if !l.is_empty() => (
            l.into_iter().map(|(udid, conn)| Device { info: tools.device_info(&udid, conn), udid, conn }).collect(),
            None,
        ),
        Ok(_) => (vec![], None),
        Err(e) => (vec![], Some(e)),
    }
}

pub fn run(args: &[String]) -> Result<(), String> {
    let cmd = arg(args, 0, "Abfrage")?;
    let mut cfg = Config::load();
    let tools = Tools::new(cfg.tools_dir.clone());
    let tmp = cfg.backup_root.join(".cache");
    match cmd {
        "state" => {
            let missing = tools.missing();
            let (devs, err) = list_devices(&tools);
            let mut changed = false;
            for d in &devs {
                if cfg.device(&d.udid).is_none() {
                    cfg.device_mut(&d.udid, &d.info.name);
                    changed = true;
                }
            }
            if changed {
                let _ = cfg.save();
            }
            let st = State::load(&cfg);
            let tool_list: Vec<Value> = ["idevice_id", "ideviceinfo", "idevicebackup2", "ideviceinstaller", "idevicepair"]
                .iter()
                .map(|t| json!({"name": t, "found": tools.available(t), "path": tools.path(t)}))
                .collect();
            out(json!({
                "onboarding_done": cfg.onboarding_done,
                "tools_missing": missing,
                "tools": tool_list,
                "usb_service": usb_service_ok(),
                "device_error": err,
                "config_path": Config::path(),
                "backup_root": cfg.backup_root,
                "backup_root_free": pipeline::free_space(&cfg.backups_dir()),
                "daemon": daemon_status(&cfg, &st),
                "schedule": cfg.schedule,
                "devices": devs.iter().map(|d| device_json(&cfg, &st, d)).collect::<Vec<_>>(),
                "known_devices": cfg.devices.iter().map(|d| json!({"udid": d.udid, "name": d.name})).collect::<Vec<_>>(),
                "backups": backup::list_backups(&cfg.backups_dir()),
            }));
        }
        "finish-onboarding" => {
            cfg.onboarding_done = true;
            cfg.save().map_err(|e| e.to_string())?;
            out(json!({"ok": true}));
        }
        "reset-onboarding" => {
            cfg.onboarding_done = false;
            cfg.save().map_err(|e| e.to_string())?;
            out(json!({"ok": true}));
        }
        "pair-status" => {
            let udid = arg(args, 1, "UDID")?;
            out(json!({"paired": tools.pair_valid(udid)}));
        }
        "apps" => {
            let udid = arg(args, 1, "UDID")?;
            let scope = cfg.device(udid).map(|d| d.app_scope.clone()).unwrap_or_default();
            let conn = tools.list_devices()?.into_iter().find(|(u, _)| u == udid).map(|(_, c)| c).unwrap_or(Connection::Usb);
            let apps = tools.apps(udid, conn)?;
            out(json!(apps
                .iter()
                .map(|a| json!({"bundle": a.bundle, "name": a.name, "version": a.version,
                    "app_bytes": a.app_bytes, "data_bytes": a.data_bytes, "tracked": scope.includes(&a.bundle)}))
                .collect::<Vec<_>>()));
        }
        "content" => {
            let udid = arg(args, 1, "UDID")?;
            let b = pipeline::open_backup(&cfg, udid)?;
            std::fs::create_dir_all(&tmp).map_err(|e| e.to_string())?;
            let photos = extract::photos(&b);
            out(json!({
                "domains": b.domains().iter().map(|(n, c)| json!({"name": n, "count": c})).collect::<Vec<_>>(), "bundles": b.app_bundles(),
                "chats": extract::chats(&b, &tmp).unwrap_or_default(),
                "contacts": extract::contacts(&b, &tmp).unwrap_or_default(),
                "photo_count": photos.len(),
                "photos": photos.iter().rev().take(2000).map(|f| json!({"domain": f.domain, "path": f.path, "name": f.name(), "size": f.size, "mtime": f.mtime})).collect::<Vec<_>>(),
            }));
        }
        "messages" => {
            let udid = arg(args, 1, "UDID")?;
            let chat: i64 = arg(args, 2, "Chat")?.parse().map_err(|_| "Chat-Nummer ungültig")?;
            let m = extract::messages(&pipeline::open_backup(&cfg, udid)?, &tmp, chat)?;
            out(json!(m));
        }
        "files" => {
            let udid = arg(args, 1, "UDID")?;
            let domain = arg(args, 2, "Bereich")?;
            let f: Vec<(String, u64)> = pipeline::open_backup(&cfg, udid)?.files(domain, "").into_iter().map(|f| (f.path, f.size)).collect();
            out(json!(f.iter().map(|(p, s)| json!({"path": p, "size": s})).collect::<Vec<_>>()));
        }
        "histories" => {
            let udid = arg(args, 1, "UDID")?;
            out(json!(snapshot::histories(&cfg, udid)));
        }
        "versions" => {
            let udid = arg(args, 1, "UDID")?;
            let app = arg(args, 2, "App")?;
            out(json!(snapshot::list(&cfg, udid, app)));
        }
        "version-files" => {
            let file = arg(args, 1, "Version")?;
            let v: Vec<(String, u64)> = match snapshot::load(Path::new(file)) {
                Some(s) => s.files.into_iter().map(|f| (f.path, f.size)).collect(),
                None => vec![],
            };
            out(json!(v.iter().map(|(p, s)| json!({"path": p, "size": s})).collect::<Vec<_>>()));
        }
        "extract" => {
            let udid = arg(args, 1, "UDID")?;
            let (domain, path, dest) = (arg(args, 2, "Bereich")?, arg(args, 3, "Pfad")?, arg(args, 4, "Ziel")?);
            let b = pipeline::open_backup(&cfg, udid)?;
            let f = b.find(domain, path).ok_or("Datei nicht im Backup")?;
            b.copy_to(&f, Path::new(dest))?;
            out(json!({"ok": true, "path": dest}));
        }
        "backup-candidates" => {
            let udid = arg(args, 1, "UDID")?;
            out(json!(crate::importer::candidates(&cfg, udid)));
        }
        "backup-size" => {
            let udid = arg(args, 1, "UDID")?;
            let s = backup::dir_size(&cfg.backups_dir().join(udid));
            out(json!({"size_bytes": s}));
        }
        "config" => out(serde_json::to_value(&cfg).unwrap()),
        "rule-kinds" => out(json!(crate::rules::Action::all_defaults()
            .into_iter()
            .map(|a| json!({"label": a.label(), "action": a}))
            .collect::<Vec<_>>())),
        "rules" => out(json!(cfg
            .rules
            .iter()
            .map(|r| json!({"name": r.name, "enabled": r.enabled, "devices": r.devices, "label": r.action.label(), "action": r.action}))
            .collect::<Vec<_>>())),
        "set-config" => {
            let mut s = String::new();
            std::io::stdin().read_to_string(&mut s).map_err(|e| e.to_string())?;
            let new: Config = serde_json::from_str(&s).map_err(|e| format!("Konfiguration ungültig: {e}"))?;
            new.save().map_err(|e| e.to_string())?;
            out(json!({"ok": true}));
        }
        "set-scope" => {
            // set-scope <udid> all|none|<bundle,bundle,…>
            let udid = arg(args, 1, "UDID")?;
            let v = arg(args, 2, "Umfang")?;
            let scope = match v {
                "all" => AppScope::All,
                "none" => AppScope::None,
                list => AppScope::Selected(list.split(',').filter(|s| !s.is_empty()).map(str::to_string).collect()),
            };
            cfg.device_mut(udid, "").app_scope = scope;
            cfg.save().map_err(|e| e.to_string())?;
            out(json!({"ok": true}));
        }
        other => return Err(format!("Unbekannte Abfrage „{other}“")),
    }
    Ok(())
}

struct JsonProgress;
impl JsonProgress {
    fn emit(p: Option<f32>, line: &str) {
        let mut o = std::io::stdout().lock();
        let _ = writeln!(o, "{}", json!({"type": "progress", "progress": p, "line": line}));
        let _ = o.flush();
    }
}

/// Lange Aufgaben mit Fortschritt als JSON-Zeilen.
pub fn job(args: &[String]) -> Result<(), String> {
    let r = job_inner(args);
    let v = match &r {
        Ok(m) => json!({"type": "done", "ok": true, "message": m}),
        Err(e) => {
            // Fehlerart steht als „[art] “ am Anfang der Meldung
            let (code, msg) = match e.strip_prefix('[').and_then(|r| r.split_once("] ")) {
                Some((c, m)) => (c.to_string(), m.to_string()),
                None => ("other".to_string(), e.clone()),
            };
            json!({"type": "done", "ok": false, "code": code, "message": msg})
        }
    };
    println!("{v}");
    r.map(|_| ())
}

fn job_inner(args: &[String]) -> Result<String, String> {
    let kind = arg(args, 0, "Aufgabe")?;
    if kind == "tick" {
        return Ok(format!("{} Backups gestartet", crate::daemon::tick(false)));
    }
    let udid = arg(args, 1, "UDID")?.to_string();
    let cfg = Config::load();
    let tools = Tools::new(cfg.tools_dir.clone());
    let p = &mut |x: Option<f32>, l: &str| JsonProgress::emit(x, l);
    let conn = || -> Result<Connection, String> {
        tools
            .list_devices()?
            .into_iter()
            .find(|(u, _)| *u == udid)
            .map(|(_, c)| c)
            .ok_or_else(|| "Gerät ist nicht erreichbar".to_string())
    };
    let open = || pipeline::open_backup(&cfg, &udid);
    let dest = |i: usize| -> Result<PathBuf, String> { Ok(PathBuf::from(arg(args, i, "Zielordner")?)) };
    match kind {
        "backup" => pipeline::backup_and_process(&cfg, &tools, &udid, conn()?, p),
        "process" => pipeline::post_process(&cfg, &udid, p),
        "rules" => {
            let b = open()?;
            let r = rules::run_all(&cfg, &b, &mut |m| JsonProgress::emit(None, m));
            Ok(format!("{} Regeln ausgeführt, {} Fehler", r.len(), r.iter().filter(|(_, x)| x.is_err()).count()))
        }
        "restore" => {
            let pw = cfg.device(&udid).map(|d| d.backup_password.clone()).unwrap_or_default();
            tools.restore(&udid, conn()?, &cfg.backups_dir(), &pw, |x, l| JsonProgress::emit(x.map(|v| v / 100.0), l))?;
            Ok("Wiederherstellung abgeschlossen – das Gerät startet neu".into())
        }
        "export-version" => {
            let s = snapshot::load(Path::new(arg(args, 2, "Version")?)).ok_or("Version nicht lesbar")?;
            let d = dest(3)?;
            Ok(format!("{} Dateien nach {} wiederhergestellt", snapshot::export(&cfg, &s, &d)?, d.display()))
        }
        "export-photos" => {
            let by_month = args.get(3).map(|s| s != "0" && s != "false").unwrap_or(true);
            let n = extract::export_photos(&open()?, &dest(2)?, by_month, |m| JsonProgress::emit(None, m))?;
            Ok(format!("{n} Fotos/Videos exportiert"))
        }
        "export-messages" => Ok(format!("{} Chats als CSV exportiert", extract::export_messages(&open()?, &cfg.backup_root.join(".cache"), &dest(2)?)?)),
        "export-contacts" => {
            let cs = extract::contacts(&open()?, &cfg.backup_root.join(".cache"))?;
            let d = dest(2)?;
            std::fs::create_dir_all(&d).map_err(|e| e.to_string())?;
            std::fs::write(d.join("Kontakte.vcf"), extract::to_vcard(&cs)).map_err(|e| e.to_string())?;
            Ok(format!("{} Kontakte gespeichert", cs.len()))
        }
        "export-domain" => {
            let domain = arg(args, 2, "Bereich")?;
            let d = dest(3)?;
            let b: Backup = open()?;
            let fs = b.files(domain, "");
            for (i, f) in fs.iter().enumerate() {
                if i % 25 == 0 {
                    JsonProgress::emit(Some(i as f32 / fs.len().max(1) as f32), &f.path);
                }
                b.copy_to(f, &d.join(domain).join(&f.path))?;
            }
            Ok(format!("{} Dateien exportiert", fs.len()))
        }
        "install" => tools.install_ipa(&udid, conn()?, Path::new(arg(args, 2, "IPA-Datei")?)),
        "uninstall" => tools.uninstall(&udid, conn()?, arg(args, 2, "App")?),
        "pair" => tools.pair(&udid),
        "import-backup" => crate::importer::import(&cfg, &udid, Path::new(arg(args, 2, "Quellordner")?), |m| JsonProgress::emit(None, m)),
        "wifi" => tools.enable_wifi(&udid),
        other => Err(format!("Unbekannte Aufgabe „{other}“")),
    }
}

/// Läuft der Dienst für USB-Verbindungen? (macOS: im System enthalten, Linux: usbmuxd, Windows: Apple-Treiber)
fn usb_service_ok() -> bool {
    if cfg!(target_os = "macos") {
        return true;
    }
    if cfg!(windows) {
        return std::process::Command::new("sc")
            .args(["query", "Apple Mobile Device Service"])
            .output()
            .map(|o| o.status.success())
            .unwrap_or(false);
    }
    Path::new("/var/run/usbmuxd").exists() || Path::new("/run/usbmuxd").exists() || std::env::var("USBMUXD_SOCKET_ADDRESS").is_ok()
}
