//! Regeln zur Weiterverarbeitung nach jedem Backup (in Oberfläche und Dienst gleich).

use chrono::Local;
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

use crate::backup::Backup;
use crate::config::Config;
use crate::{extract, snapshot};

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(tag = "type")]
pub enum Action {
    /// Neueste App-Daten-Version passender Apps in einen Ordner spiegeln.
    CopyAppData { apps: String, dest: PathBuf },
    /// Fotos und Videos der Aufnahmen exportieren (nur neue).
    ExportPhotos { dest: PathBuf, by_month: bool },
    /// Nachrichten als CSV je Chat exportieren.
    ExportMessages { dest: PathBuf },
    /// Kontakte als vCard exportieren.
    ExportContacts { dest: PathBuf },
    /// Beliebige Dateien nach Domain/Pfad-Muster exportieren.
    ExportFiles { domain: String, path: String, dest: PathBuf },
    /// Vollständiges Backup datiert archivieren.
    ArchiveBackup { dest: PathBuf, keep: usize },
    /// Alte App-Daten-Versionen aufräumen.
    Prune { keep_last: usize, keep_days: u32 },
    /// Befehl ausführen (Umgebungsvariablen OPENDOCK_UDID, OPENDOCK_BACKUP, OPENDOCK_APPDATA).
    RunCommand { command: String },
}

impl Action {
    pub fn label(&self) -> &'static str {
        match self {
            Action::CopyAppData { .. } => "App-Daten spiegeln",
            Action::ExportPhotos { .. } => "Fotos exportieren",
            Action::ExportMessages { .. } => "Nachrichten exportieren",
            Action::ExportContacts { .. } => "Kontakte exportieren",
            Action::ExportFiles { .. } => "Dateien exportieren",
            Action::ArchiveBackup { .. } => "Backup archivieren",
            Action::Prune { .. } => "Alte Versionen löschen",
            Action::RunCommand { .. } => "Befehl ausführen",
        }
    }

    pub fn all_defaults() -> Vec<Action> {
        let base = crate::config::home_dir().join("OpenDock-Export");
        vec![
            Action::CopyAppData { apps: "*".into(), dest: base.join("App-Daten") },
            Action::ExportPhotos { dest: base.join("Fotos"), by_month: true },
            Action::ExportMessages { dest: base.join("Nachrichten") },
            Action::ExportContacts { dest: base.join("Kontakte") },
            Action::ExportFiles { domain: "AppDomain-*".into(), path: "Documents/*".into(), dest: base.join("Dateien") },
            Action::ArchiveBackup { dest: base.join("Archiv"), keep: 7 },
            Action::Prune { keep_last: 30, keep_days: 90 },
            Action::RunCommand { command: "echo Backup fertig für $OPENDOCK_UDID".into() },
        ]
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
pub struct Rule {
    pub name: String,
    pub enabled: bool,
    /// Leer = alle Geräte, sonst UDIDs.
    #[serde(default)]
    pub devices: Vec<String>,
    pub action: Action,
}

pub fn default_rules() -> Vec<Rule> {
    vec![
        Rule {
            name: "Fotos monatsweise ablegen".into(),
            enabled: false,
            devices: vec![],
            action: Action::ExportPhotos { dest: crate::config::home_dir().join("OpenDock-Export/Fotos"), by_month: true },
        },
        Rule {
            name: "Alte App-Versionen aufräumen".into(),
            enabled: true,
            devices: vec![],
            action: Action::Prune { keep_last: 30, keep_days: 90 },
        },
    ]
}

/// Einfacher Platzhalter-Vergleich mit `*` und `?`.
pub fn glob(pat: &str, s: &str) -> bool {
    fn m(p: &[char], s: &[char]) -> bool {
        match (p.first(), s.first()) {
            (None, None) => true,
            (Some('*'), _) => m(&p[1..], s) || (!s.is_empty() && m(p, &s[1..])),
            (Some('?'), Some(_)) => m(&p[1..], &s[1..]),
            (Some(a), Some(b)) if a == b => m(&p[1..], &s[1..]),
            _ => false,
        }
    }
    let p: Vec<char> = pat.chars().collect();
    let s: Vec<char> = s.chars().collect();
    m(&p, &s)
}

fn like_from_glob(g: &str) -> String {
    g.replace('*', "%").replace('?', "_")
}

pub fn run_rule(cfg: &Config, rule: &Rule, backup: &Backup, log: &mut dyn FnMut(&str)) -> Result<String, String> {
    let udid = backup.info.udid.clone();
    let tmp = cfg.backup_root.join(".cache");
    std::fs::create_dir_all(&tmp).map_err(|e| e.to_string())?;
    let dev_dest = |d: &Path| d.join(if backup.info.device_name.is_empty() { &udid } else { &backup.info.device_name });
    match &rule.action {
        Action::CopyAppData { apps, dest } => {
            let mut n = 0;
            for h in snapshot::histories(cfg, &udid) {
                if !glob(apps, &h.bundle) {
                    continue;
                }
                if let Some(m) = snapshot::list(cfg, &udid, &h.bundle).first() {
                    if let Some(s) = snapshot::load(&m.file) {
                        let out = dev_dest(dest).join(&h.bundle);
                        let _ = std::fs::remove_dir_all(&out);
                        snapshot::export(cfg, &s, &out)?;
                        n += 1;
                    }
                }
            }
            Ok(format!("{n} Apps gespiegelt"))
        }
        Action::ExportPhotos { dest, by_month } => {
            let n = extract::export_photos(backup, &dev_dest(dest), *by_month, |m| log(m))?;
            Ok(format!("{n} neue Fotos/Videos"))
        }
        Action::ExportMessages { dest } => {
            let n = extract::export_messages(backup, &tmp, &dev_dest(dest))?;
            Ok(format!("{n} Chats exportiert"))
        }
        Action::ExportContacts { dest } => {
            let cs = extract::contacts(backup, &tmp)?;
            let d = dev_dest(dest);
            std::fs::create_dir_all(&d).map_err(|e| e.to_string())?;
            std::fs::write(d.join("Kontakte.vcf"), extract::to_vcard(&cs)).map_err(|e| e.to_string())?;
            Ok(format!("{} Kontakte exportiert", cs.len()))
        }
        Action::ExportFiles { domain, path, dest } => {
            let files = backup.files(&like_from_glob(domain), "");
            let mut n = 0;
            for f in files.iter().filter(|f| glob(path, &f.path)) {
                backup.copy_to(f, &dev_dest(dest).join(&f.domain).join(&f.path))?;
                n += 1;
            }
            Ok(format!("{n} Dateien exportiert"))
        }
        Action::ArchiveBackup { dest, keep } => {
            let stamp = Local::now().format("%Y-%m-%d_%H-%M").to_string();
            let base = dev_dest(dest);
            let out = base.join(&stamp);
            let mut n = 0;
            for e in walkdir::WalkDir::new(&backup.info.dir).into_iter().flatten() {
                if e.file_type().is_file() {
                    let rel = e.path().strip_prefix(&backup.info.dir).unwrap();
                    let o = out.join(rel);
                    std::fs::create_dir_all(o.parent().unwrap()).map_err(|e| e.to_string())?;
                    std::fs::copy(e.path(), &o).map_err(|e| e.to_string())?;
                    n += 1;
                }
            }
            // Älteste Archive über der Höchstzahl löschen.
            let mut olds: Vec<PathBuf> = std::fs::read_dir(&base).map(|rd| rd.flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect()).unwrap_or_default();
            olds.sort();
            while olds.len() > (*keep).max(1) {
                let _ = std::fs::remove_dir_all(olds.remove(0));
            }
            Ok(format!("Archiv {stamp} mit {n} Dateien"))
        }
        Action::Prune { keep_last, keep_days } => {
            let n = snapshot::prune(cfg, &udid, *keep_last, *keep_days);
            Ok(format!("{n} alte Versionen gelöscht"))
        }
        Action::RunCommand { command } => {
            let (sh, flag) = if cfg!(windows) { ("cmd", "/C") } else { ("sh", "-c") };
            let out = std::process::Command::new(sh)
                .arg(flag)
                .arg(command)
                .env("OPENDOCK_UDID", &udid)
                .env("OPENDOCK_DEVICE", &backup.info.device_name)
                .env("OPENDOCK_BACKUP", &backup.info.dir)
                .env("OPENDOCK_APPDATA", snapshot::device_dir(cfg, &udid))
                .output()
                .map_err(|e| e.to_string())?;
            let txt = String::from_utf8_lossy(&out.stdout).trim().to_string();
            if out.status.success() {
                Ok(if txt.is_empty() { "ausgeführt".into() } else { txt })
            } else {
                Err(format!("Befehl fehlgeschlagen: {}", String::from_utf8_lossy(&out.stderr).trim()))
            }
        }
    }
}

pub fn run_all(cfg: &Config, backup: &Backup, log: &mut dyn FnMut(&str)) -> Vec<(String, Result<String, String>)> {
    let mut out = vec![];
    for r in cfg.rules.iter().filter(|r| r.enabled) {
        if !r.devices.is_empty() && !r.devices.contains(&backup.info.udid) {
            continue;
        }
        log(&format!("Regel: {}", r.name));
        let res = run_rule(cfg, r, backup, log);
        log(&format!("  → {}", match &res { Ok(s) => s.clone(), Err(e) => format!("Fehler: {e}") }));
        out.push((r.name.clone(), res));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::glob;
    #[test]
    fn globbing() {
        assert!(glob("*", "com.a.b"));
        assert!(glob("com.*.b", "com.a.b"));
        assert!(!glob("com.*.c", "com.a.b"));
        assert!(glob("Documents/*", "Documents/x/y.txt"));
    }
}
