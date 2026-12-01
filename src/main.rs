//! OpenDock – freie Geräteverwaltung für iPhone und iPad.
//! Copyright (C) 2026  OpenDock-Mitwirkende. Lizenz: GPL-3.0-or-later.

mod api;
mod backup;
mod config;
mod crypto;
mod daemon;
mod device;
mod extract;
mod importer;
mod launcher;
mod pipeline;
mod rules;
mod snapshot;

use config::Config;
use device::{human_bytes, Connection, Tools};

const HELP: &str = "OpenDock – freie Geräteverwaltung für iPhone und iPad

Aufruf:
  opendock                         native Oberfläche starten (SwiftUI / Qt-Kirigami / WinUI)
  opendock --screenshot <bild.png> Oberfläche starten, Bild speichern, beenden
  opendock daemon [--once]         Headless-Dienst: tägliche Backups, sobald ein Gerät erreichbar ist
  opendock list                    Erreichbare Geräte anzeigen (USB und WLAN)
  opendock backup <udid|all>       Backup erstellen, App-Daten versionieren, Regeln ausführen
  opendock process <udid>          Nur App-Daten versionieren und Regeln ausführen
  opendock versions <udid> [app]   Gesicherte App-Daten-Versionen anzeigen
  opendock export <version.json> <ziel>  Eine App-Daten-Version in einen Ordner wiederherstellen
  opendock config                  Pfad und Inhalt der Konfiguration anzeigen
  opendock api …  /  opendock job …  JSON-Schnittstelle für die nativen Oberflächen

Umgebung: OPENDOCK_CONFIG (Konfigurationsordner), OPENDOCK_BACKUPS (Backup-Ordner)";

fn print_progress(p: Option<f32>, line: &str) {
    match p {
        Some(p) => eprint!("\r{:5.1} %  ", p * 100.0),
        None => eprintln!("\n{line}"),
    }
}

fn find_conn(tools: &Tools, udid: &str) -> Result<Connection, String> {
    tools
        .list_devices()?
        .into_iter()
        .find(|(u, _)| u == udid)
        .map(|(_, c)| c)
        .ok_or_else(|| format!("Gerät {udid} ist nicht erreichbar"))
}

fn cli(args: &[String]) -> Result<(), String> {
    let cfg = Config::load();
    let tools = Tools::new(cfg.tools_dir.clone());
    match args[0].as_str() {
        "daemon" | "--headless" => daemon::run(args.iter().any(|a| a == "--once")),
        "list" => {
            for (udid, conn) in tools.list_devices()? {
                let i = tools.device_info(&udid, conn);
                println!("{udid}  {:5}  {}  {}  iOS {}", conn.label(), i.name, i.model_name, i.ios);
            }
        }
        "backup" => {
            let target = args.get(1).ok_or("Bitte UDID oder „all“ angeben")?;
            let list: Vec<(String, Connection)> = if target == "all" {
                tools.list_devices()?
            } else {
                vec![(target.clone(), find_conn(&tools, target)?)]
            };
            for (udid, conn) in list {
                let m = pipeline::backup_and_process(&cfg, &tools, &udid, conn, &mut print_progress)?;
                println!("\n{udid}: {m}");
            }
        }
        "process" => {
            let udid = args.get(1).ok_or("Bitte UDID angeben")?;
            println!("{}", pipeline::post_process(&cfg, udid, &mut print_progress)?);
        }
        "versions" => {
            let udid = args.get(1).ok_or("Bitte UDID angeben")?;
            match args.get(2) {
                Some(app) => {
                    for m in snapshot::list(&cfg, udid, app) {
                        println!(
                            "{}  {:>6} Dateien  {:>10}  +{} ~{} -{}  {}",
                            m.created.format("%Y-%m-%d %H:%M"),
                            m.files,
                            human_bytes(m.total_bytes),
                            m.added,
                            m.changed,
                            m.removed,
                            m.file.display()
                        );
                    }
                }
                None => {
                    for h in snapshot::histories(&cfg, udid) {
                        let last = h.last.map(|d| d.format("%Y-%m-%d %H:%M").to_string()).unwrap_or_default();
                        println!("{:50} {:>4} Versionen  zuletzt {last}", h.bundle, h.versions);
                    }
                }
            }
        }
        "export" => {
            let (Some(src), Some(dest)) = (args.get(1), args.get(2)) else {
                return Err("Aufruf: opendock export <version.json> <ziel>".into());
            };
            let s = snapshot::load(std::path::Path::new(src)).ok_or("Version nicht lesbar")?;
            let n = snapshot::export(&cfg, &s, std::path::Path::new(dest))?;
            println!("{n} Dateien wiederhergestellt nach {dest}");
        }
        "api" => api::run(&args[1..])?,
        "job" => api::job(&args[1..])?,
        "config" => {
            println!("{}", Config::path().display());
            println!("{}", serde_json::to_string_pretty(&cfg).unwrap());
        }
        "-h" | "--help" | "help" => println!("{HELP}"),
        other => return Err(format!("Unbekannter Befehl „{other}“\n\n{HELP}")),
    }
    Ok(())
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let is_gui = args.is_empty() || args[0] == "--screenshot";
    if !is_gui {
        if let Err(e) = cli(&args) {
            eprintln!("Fehler: {e}");
            std::process::exit(1);
        }
        return;
    }
    std::process::exit(launcher::run(&args));
}
