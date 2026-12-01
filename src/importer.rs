//! Vorhandene Backups (Finder/iTunes) finden und als Grundlage übernehmen, damit OpenDock
//! danach nur noch Änderungen sichert – wichtig, wenn für ein erstes Vollbackup der Platz fehlt.

use chrono::Local;
use serde::Serialize;
use std::path::{Path, PathBuf};

use crate::backup;
use crate::config::{home_dir, Config};

#[derive(Debug, Clone, Serialize)]
pub struct Candidate {
    pub label: String,
    pub path: PathBuf,
    /// Lesbar? Unter macOS braucht der Ordner „Festplattenvollzugriff“.
    pub readable: bool,
    pub last_backup: Option<chrono::DateTime<Local>>,
    pub encrypted: bool,
    pub same_volume: bool,
}

fn finder_roots() -> Vec<(String, PathBuf)> {
    let h = home_dir();
    let mut v = vec![];
    if cfg!(target_os = "macos") {
        v.push(("Finder-Backup (macOS)".into(), h.join("Library/Application Support/MobileSync/Backup")));
    }
    if cfg!(windows) {
        if let Ok(a) = std::env::var("APPDATA") {
            v.push(("iTunes-Backup".into(), PathBuf::from(a).join("Apple Computer/MobileSync/Backup")));
        }
        v.push(("Backup der App „Apple-Geräte“".into(), h.join("Apple/MobileSync/Backup")));
    }
    v
}

#[cfg(unix)]
fn device_id(p: &Path) -> Option<u64> {
    use std::os::unix::fs::MetadataExt;
    std::fs::metadata(p).ok().map(|m| m.dev())
}
#[cfg(not(unix))]
fn device_id(_p: &Path) -> Option<u64> {
    None
}

pub fn candidates(cfg: &Config, udid: &str) -> Vec<Candidate> {
    let _ = std::fs::create_dir_all(cfg.backups_dir());
    let target_dev = device_id(&cfg.backups_dir());
    let mut out = vec![];
    for (label, root) in finder_roots() {
        let dir = root.join(udid);
        if !root.exists() {
            continue;
        }
        // Ohne Festplattenvollzugriff liefert macOS hier „Operation not permitted“.
        let readable = std::fs::read_dir(&root).is_ok();
        if readable && !dir.join("Manifest.db").exists() {
            continue;
        }
        let info = if readable { backup::read_info(&dir) } else { None };
        out.push(Candidate {
            label,
            same_volume: target_dev.is_some() && device_id(&root) == target_dev,
            path: dir,
            readable,
            last_backup: info.as_ref().and_then(|i| i.last_backup),
            encrypted: info.map(|i| i.encrypted).unwrap_or(false),
        });
    }
    out
}

/// Übernimmt ein vorhandenes Backup. Auf APFS (gleiches Laufwerk) als Klon ohne zusätzlichen Platz.
pub fn import(cfg: &Config, udid: &str, src: &Path, mut log: impl FnMut(&str)) -> Result<String, String> {
    if !src.join("Manifest.db").exists() {
        return Err(format!(
            "In {} liegt kein vollständiges Backup oder der Ordner ist nicht lesbar. Unter macOS braucht OpenDock dafür „Festplattenvollzugriff“ (Systemeinstellungen → Datenschutz & Sicherheit).",
            src.display()
        ));
    }
    let dest = cfg.backups_dir().join(udid);
    std::fs::create_dir_all(cfg.backups_dir()).map_err(|e| e.to_string())?;
    if dest.exists() {
        let aside = cfg.backups_dir().join(format!("{udid}.vorher-{}", Local::now().format("%Y%m%d-%H%M%S")));
        std::fs::rename(&dest, &aside).map_err(|e| e.to_string())?;
        log(&format!("Bisheriger Ordner beiseitegelegt: {}", aside.display()));
    }
    log("Backup wird übernommen …");
    if cfg!(target_os = "macos") {
        // cp -c nutzt APFS-Klone: sofort fertig und ohne zusätzlichen Speicher auf demselben Laufwerk.
        let cloned = std::process::Command::new("cp").arg("-cR").arg(src).arg(&dest).status().map(|s| s.success()).unwrap_or(false);
        if cloned {
            return Ok(format!("Backup übernommen (als Klon) nach {}", dest.display()));
        }
        let _ = std::fs::remove_dir_all(&dest);
    }
    let mut n = 0u64;
    for e in walkdir::WalkDir::new(src).into_iter().flatten() {
        let rel = e.path().strip_prefix(src).unwrap();
        let out = dest.join(rel);
        if e.file_type().is_dir() {
            std::fs::create_dir_all(&out).map_err(|e| e.to_string())?;
        } else if e.file_type().is_file() {
            std::fs::copy(e.path(), &out).map_err(|err| format!("{}: {err}", e.path().display()))?;
            n += 1;
            if n % 500 == 0 {
                log(&format!("{n} Dateien kopiert …"));
            }
        }
    }
    Ok(format!("Backup übernommen ({n} Dateien) nach {}", dest.display()))
}
