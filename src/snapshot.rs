//! Kontinuierliche App-Daten-Sicherung: Nach jedem Gerätebackup werden die
//! Container der gewählten Apps als Version abgelegt. Dateiinhalte liegen
//! inhaltsadressiert (SHA-256) und werden nur einmal gespeichert, sodass viele
//! Versionen kaum zusätzlichen Platz brauchen.

use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashSet};
use std::io::Read;
use std::path::{Path, PathBuf};

use crate::backup::Backup;
use crate::config::{AppScope, Config};

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct SnapFile {
    pub domain: String,
    pub path: String,
    pub hash: String,
    pub size: u64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Snapshot {
    pub created: DateTime<Local>,
    pub udid: String,
    pub bundle: String,
    pub files: Vec<SnapFile>,
    pub total_bytes: u64,
    pub added: usize,
    pub changed: usize,
    pub removed: usize,
}

#[derive(Clone, Debug, Serialize)]
pub struct SnapshotMeta {
    pub file: PathBuf,
    pub created: DateTime<Local>,
    pub files: usize,
    pub total_bytes: u64,
    pub added: usize,
    pub changed: usize,
    pub removed: usize,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct AppHistory {
    pub bundle: String,
    pub versions: usize,
    pub last: Option<DateTime<Local>>,
    pub last_bytes: u64,
}

pub fn device_dir(cfg: &Config, udid: &str) -> PathBuf {
    cfg.appdata_dir().join(udid)
}
fn store_dir(cfg: &Config, udid: &str) -> PathBuf {
    device_dir(cfg, udid).join("store")
}
fn app_dir(cfg: &Config, udid: &str, bundle: &str) -> PathBuf {
    device_dir(cfg, udid).join("apps").join(bundle)
}
fn blob_path(store: &Path, hash: &str) -> PathBuf {
    store.join(&hash[..2]).join(hash)
}

pub fn load(path: &Path) -> Option<Snapshot> {
    serde_json::from_str(&std::fs::read_to_string(path).ok()?).ok()
}

pub fn list(cfg: &Config, udid: &str, bundle: &str) -> Vec<SnapshotMeta> {
    let mut v = vec![];
    if let Ok(rd) = std::fs::read_dir(app_dir(cfg, udid, bundle)) {
        for e in rd.flatten() {
            if e.path().extension().map(|x| x == "json").unwrap_or(false) {
                if let Some(s) = load(&e.path()) {
                    v.push(SnapshotMeta {
                        file: e.path(),
                        created: s.created,
                        files: s.files.len(),
                        total_bytes: s.total_bytes,
                        added: s.added,
                        changed: s.changed,
                        removed: s.removed,
                    });
                }
            }
        }
    }
    v.sort_by(|a, b| b.created.cmp(&a.created));
    v
}

pub fn histories(cfg: &Config, udid: &str) -> Vec<AppHistory> {
    let mut out = vec![];
    if let Ok(rd) = std::fs::read_dir(device_dir(cfg, udid).join("apps")) {
        for e in rd.flatten() {
            let bundle = e.file_name().to_string_lossy().to_string();
            let l = list(cfg, udid, &bundle);
            out.push(AppHistory {
                versions: l.len(),
                last: l.first().map(|m| m.created),
                last_bytes: l.first().map(|m| m.total_bytes).unwrap_or(0),
                bundle,
            });
        }
    }
    out.sort_by(|a, b| a.bundle.cmp(&b.bundle));
    out
}

fn hash_reader(mut r: impl Read) -> std::io::Result<String> {
    let mut h = Sha256::new();
    let mut buf = vec![0u8; 1 << 16];
    loop {
        let n = r.read(&mut buf)?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n]);
    }
    Ok(hex::encode(h.finalize()))
}

/// Legt für jede App im Umfang eine neue Version an, wenn sich etwas geändert hat.
/// Gibt (App, Ergebnis) zurück.
pub fn take(
    cfg: &Config,
    backup: &Backup,
    scope: &AppScope,
    mut log: impl FnMut(&str),
) -> Vec<(String, Result<Option<Snapshot>, String>)> {
    let udid = backup.info.udid.clone();
    let store = store_dir(cfg, &udid);
    let mut results = vec![];
    let bundles: Vec<String> = backup.app_bundles().into_iter().filter(|b| scope.includes(b)).collect();
    for (i, bundle) in bundles.iter().enumerate() {
        log(&format!("App-Daten {}/{}: {}", i + 1, bundles.len(), bundle));
        results.push((bundle.clone(), take_one(cfg, backup, &store, &udid, bundle)));
    }
    results
}

fn take_one(cfg: &Config, backup: &Backup, store: &Path, udid: &str, bundle: &str) -> Result<Option<Snapshot>, String> {
    let entries = backup.app_files(bundle);
    let mut files = vec![];
    let mut total = 0u64;
    for f in &entries {
        let (hash, size) = if backup.info.encrypted {
            let data = backup.read(f)?;
            let mut h = Sha256::new();
            h.update(&data);
            let hash = hex::encode(h.finalize());
            let bp = blob_path(store, &hash);
            if !bp.exists() {
                std::fs::create_dir_all(bp.parent().unwrap()).map_err(|e| e.to_string())?;
                std::fs::write(&bp, &data).map_err(|e| e.to_string())?;
            }
            (hash, data.len() as u64)
        } else {
            let src = backup.stored_path(f);
            let file = match std::fs::File::open(&src) {
                Ok(x) => x,
                Err(_) => continue, // im Backup nicht vorhanden (z. B. ausgeschlossen)
            };
            let size = file.metadata().map(|m| m.len()).unwrap_or(0);
            let hash = hash_reader(file).map_err(|e| e.to_string())?;
            let bp = blob_path(store, &hash);
            if !bp.exists() {
                std::fs::create_dir_all(bp.parent().unwrap()).map_err(|e| e.to_string())?;
                // Kopie statt Hardlink: das nächste Backup darf die Datei sonst nicht verändern.
                std::fs::copy(&src, &bp).map_err(|e| e.to_string())?;
            }
            (hash, size)
        };
        total += size;
        files.push(SnapFile { domain: f.domain.clone(), path: f.path.clone(), hash, size });
    }
    if files.is_empty() {
        return Ok(None);
    }
    let prev = list(cfg, udid, bundle).first().and_then(|m| load(&m.file));
    let prev_map: BTreeMap<(String, String), String> = prev
        .as_ref()
        .map(|p| p.files.iter().map(|f| ((f.domain.clone(), f.path.clone()), f.hash.clone())).collect())
        .unwrap_or_default();
    let mut added = 0;
    let mut changed = 0;
    let mut seen = HashSet::new();
    for f in &files {
        let k = (f.domain.clone(), f.path.clone());
        match prev_map.get(&k) {
            None => added += 1,
            Some(h) if *h != f.hash => changed += 1,
            _ => {}
        }
        seen.insert(k);
    }
    let removed = prev_map.keys().filter(|k| !seen.contains(*k)).count();
    if prev.is_some() && added == 0 && changed == 0 && removed == 0 {
        return Ok(None); // unverändert – keine neue Version
    }
    let snap = Snapshot {
        created: Local::now(),
        udid: udid.to_string(),
        bundle: bundle.to_string(),
        files,
        total_bytes: total,
        added,
        changed,
        removed,
    };
    let dir = app_dir(cfg, udid, bundle);
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let name = snap.created.format("%Y-%m-%d_%H-%M-%S").to_string();
    std::fs::write(dir.join(format!("{name}.json")), serde_json::to_string(&snap).unwrap()).map_err(|e| e.to_string())?;
    Ok(Some(snap))
}

/// Stellt eine Version als normale Ordnerstruktur wieder her.
pub fn export(cfg: &Config, snap: &Snapshot, dest: &Path) -> Result<usize, String> {
    let store = store_dir(cfg, &snap.udid);
    let mut n = 0;
    for f in &snap.files {
        let rel: PathBuf = f.path.split('/').filter(|p| !p.is_empty() && *p != "..").collect();
        let sub = if f.domain.starts_with("AppDomain-") { PathBuf::new() } else { PathBuf::from(&f.domain) };
        let out = dest.join(sub).join(rel);
        if let Some(p) = out.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        std::fs::copy(blob_path(&store, &f.hash), &out).map_err(|e| format!("{}: {e}", f.path))?;
        n += 1;
    }
    Ok(n)
}

/// Löscht alte Versionen (behält mindestens `keep_last`, alles jünger als `keep_days`)
/// und entfernt danach nicht mehr benötigte Inhalte. Gibt die Zahl gelöschter Versionen zurück.
pub fn prune(cfg: &Config, udid: &str, keep_last: usize, keep_days: u32) -> usize {
    let cutoff = Local::now() - chrono::Duration::days(keep_days as i64);
    let mut removed = 0;
    for h in histories(cfg, udid) {
        for (i, m) in list(cfg, udid, &h.bundle).into_iter().enumerate() {
            if i >= keep_last.max(1) && m.created < cutoff {
                if std::fs::remove_file(&m.file).is_ok() {
                    removed += 1;
                }
            }
        }
    }
    if removed > 0 {
        gc(cfg, udid);
    }
    removed
}

fn gc(cfg: &Config, udid: &str) {
    let mut used = HashSet::new();
    for h in histories(cfg, udid) {
        for m in list(cfg, udid, &h.bundle) {
            if let Some(s) = load(&m.file) {
                used.extend(s.files.into_iter().map(|f| f.hash));
            }
        }
    }
    for e in walkdir::WalkDir::new(store_dir(cfg, udid)).into_iter().flatten() {
        if e.file_type().is_file() && !used.contains(&*e.file_name().to_string_lossy()) {
            let _ = std::fs::remove_file(e.path());
        }
    }
}
