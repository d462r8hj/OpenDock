//! Der komplette Ablauf: Backup → App-Daten-Versionen → Regeln.
//! Wird von Oberfläche, Kommandozeile und Headless-Dienst gleich genutzt.

use chrono::Local;

use crate::backup::Backup;
use crate::config::{Config, State};
use crate::device::{Connection, Tools};
use crate::{rules, snapshot};

pub type Progress<'a> = &'a mut dyn FnMut(Option<f32>, &str);

pub fn open_backup(cfg: &Config, udid: &str) -> Result<Backup, String> {
    let pw = cfg.device(udid).map(|d| d.backup_password.clone()).unwrap_or_default();
    Backup::open(&cfg.backups_dir().join(udid), &pw, &cfg.backup_root.join(".cache"))
}

/// Legt App-Daten-Versionen aus dem vorhandenen Backup an und führt die Regeln aus.
pub fn post_process(cfg: &Config, udid: &str, p: Progress) -> Result<String, String> {
    let b = open_backup(cfg, udid)?;
    let scope = cfg.device(udid).map(|d| d.app_scope.clone()).unwrap_or_default();
    p(None, "App-Daten werden versioniert …");
    let res = snapshot::take(cfg, &b, &scope, |m| p(None, m));
    let new = res.iter().filter(|(_, r)| matches!(r, Ok(Some(_)))).count();
    let errs: Vec<String> = res.iter().filter_map(|(b, r)| r.as_ref().err().map(|e| format!("{b}: {e}"))).collect();
    for e in &errs {
        p(None, &format!("Fehler {e}"));
    }
    let rr = rules::run_all(cfg, &b, &mut |m| p(None, m));
    let rule_err = rr.iter().filter(|(_, r)| r.is_err()).count();
    let mut msg = format!("{new} neue App-Versionen ({} Apps geprüft)", res.len());
    if !rr.is_empty() {
        msg += &format!(", {} Regeln ausgeführt", rr.len());
    }
    if !errs.is_empty() || rule_err > 0 {
        msg += &format!(", {} Fehler", errs.len() + rule_err);
    }
    Ok(msg)
}

/// Erstellt ein Backup (inkrementell im selben Ordner) und verarbeitet es weiter.
pub fn backup_and_process(cfg: &Config, tools: &Tools, udid: &str, conn: Connection, p: Progress) -> Result<String, String> {
    State::update(cfg, |s| s.devices.entry(udid.to_string()).or_default().last_attempt = Some(Local::now()));
    p(Some(0.0), "Backup startet …");
    let r = tools
        .backup(udid, conn, &cfg.backups_dir(), |pct, line| p(pct.map(|x| x / 100.0), line))
        .and_then(|_| {
            p(Some(1.0), "Backup abgeschlossen");
            post_process(cfg, udid, p)
        });
    State::update(cfg, |s| {
        let d = s.devices.entry(udid.to_string()).or_default();
        match &r {
            Ok(m) => {
                d.last_backup = Some(Local::now());
                d.last_result = format!("OK – {m}");
            }
            Err(e) => d.last_result = format!("Fehler – {e}"),
        }
    });
    r.map(|m| format!("Backup fertig, {m}"))
}
