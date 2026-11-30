//! Lesen von iOS-Backups (Ordnerformat von idevicebackup2/Finder/iTunes):
//! `Manifest.db` (SQLite) verweist auf Dateien `xx/xxxxxxxx…` im Backupordner.

use chrono::{DateTime, Local};
use rusqlite::{params, Connection as Db, OpenFlags};
use std::path::{Path, PathBuf};

use crate::crypto::{aes_cbc_decrypt, strip_pkcs7, Keybag};

#[derive(Clone, Debug, Default, serde::Serialize)]
pub struct BackupInfo {
    pub udid: String,
    pub dir: PathBuf,
    pub device_name: String,
    pub product_type: String,
    pub ios: String,
    pub last_backup: Option<DateTime<Local>>,
    pub encrypted: bool,
    pub size_bytes: u64,
}

#[derive(Clone, Debug)]
pub struct FileEntry {
    pub file_id: String,
    pub domain: String,
    pub path: String,
    #[allow(dead_code)]
    pub flags: i64,
    pub size: u64,
    pub mtime: i64,
    blob: Option<Vec<u8>>,
}

impl FileEntry {
    pub fn name(&self) -> &str {
        self.path.rsplit('/').next().unwrap_or(&self.path)
    }
}

pub struct Backup {
    pub info: BackupInfo,
    db: Db,
    keybag: Option<Keybag>,
}

fn plist_date(v: Option<&plist::Value>) -> Option<DateTime<Local>> {
    let d = v?.as_date()?;
    let st: std::time::SystemTime = d.into();
    Some(DateTime::<Local>::from(st))
}

pub fn read_info(dir: &Path) -> Option<BackupInfo> {
    let info = plist::Value::from_file(dir.join("Info.plist")).ok();
    let manifest = plist::Value::from_file(dir.join("Manifest.plist")).ok();
    if info.is_none() && manifest.is_none() {
        return None;
    }
    let id = info.as_ref().and_then(|v| v.as_dictionary());
    let s = |k: &str| id.and_then(|d| d.get(k)).and_then(|v| v.as_string()).unwrap_or("").to_string();
    let encrypted = manifest
        .as_ref()
        .and_then(|m| m.as_dictionary())
        .and_then(|d| d.get("IsEncrypted"))
        .and_then(|v| v.as_boolean())
        .unwrap_or(false);
    Some(BackupInfo {
        udid: dir.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default(),
        dir: dir.to_path_buf(),
        device_name: s("Device Name"),
        product_type: s("Product Type"),
        ios: s("Product Version"),
        last_backup: plist_date(id.and_then(|d| d.get("Last Backup Date"))),
        encrypted,
        size_bytes: 0,
    })
}

/// Alle Backups unterhalb von `root` (je Gerät ein Ordner mit UDID als Name).
pub fn list_backups(root: &Path) -> Vec<BackupInfo> {
    let mut v = vec![];
    if let Ok(rd) = std::fs::read_dir(root) {
        for e in rd.flatten() {
            if e.path().is_dir() {
                if let Some(i) = read_info(&e.path()) {
                    v.push(i);
                }
            }
        }
    }
    v.sort_by(|a, b| b.last_backup.cmp(&a.last_backup));
    v
}

pub fn dir_size(p: &Path) -> u64 {
    walkdir::WalkDir::new(p)
        .into_iter()
        .flatten()
        .filter_map(|e| e.metadata().ok())
        .filter(|m| m.is_file())
        .map(|m| m.len())
        .sum()
}

impl Backup {
    /// Öffnet das Backup. Für verschlüsselte Backups wird das Passwort benötigt;
    /// `Manifest.db` wird dann entschlüsselt in `cache_dir` abgelegt.
    pub fn open(dir: &Path, password: &str, cache_dir: &Path) -> Result<Backup, String> {
        let info = read_info(dir).ok_or_else(|| format!("Kein Backup in {}", dir.display()))?;
        let mut keybag = None;
        let db_path = if info.encrypted {
            if password.is_empty() {
                return Err("Das Backup ist verschlüsselt – bitte das Backup-Passwort in den Geräteeinstellungen hinterlegen".into());
            }
            let m = plist::Value::from_file(dir.join("Manifest.plist")).map_err(|e| e.to_string())?;
            let d = m.as_dictionary().ok_or("Manifest.plist unlesbar")?;
            let kb_data = d.get("BackupKeyBag").and_then(|v| v.as_data()).ok_or("BackupKeyBag fehlt")?;
            let mk = d.get("ManifestKey").and_then(|v| v.as_data()).ok_or("ManifestKey fehlt")?;
            let mut kb = Keybag::parse(kb_data);
            kb.unlock(password)?;
            let class = u32::from_le_bytes(mk[..4].try_into().unwrap());
            let key = kb.unwrap_for_class(class, &mk[4..]).ok_or("Manifest-Schlüssel nicht entpackbar")?;
            let enc = std::fs::read(dir.join("Manifest.db")).map_err(|e| e.to_string())?;
            let plain = strip_pkcs7(aes_cbc_decrypt(&key, &enc));
            std::fs::create_dir_all(cache_dir).map_err(|e| e.to_string())?;
            let out = cache_dir.join(format!("{}-Manifest.db", info.udid));
            std::fs::write(&out, plain).map_err(|e| e.to_string())?;
            keybag = Some(kb);
            out
        } else {
            dir.join("Manifest.db")
        };
        let db = Db::open_with_flags(&db_path, OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX)
            .map_err(|e| format!("Manifest.db: {e}"))?;
        db.query_row("SELECT count(*) FROM Files", [], |r| r.get::<_, i64>(0))
            .map_err(|e| format!("Manifest.db unlesbar (falsches Passwort?): {e}"))?;
        Ok(Backup { info, db, keybag })
    }

    pub fn domains(&self) -> Vec<(String, i64)> {
        let mut st = match self.db.prepare("SELECT domain, count(*) FROM Files WHERE flags=1 GROUP BY domain ORDER BY domain") {
            Ok(s) => s,
            Err(_) => return vec![],
        };
        st.query_map([], |r| Ok((r.get(0)?, r.get(1)?)))
            .map(|it| it.flatten().collect())
            .unwrap_or_default()
    }

    /// Bundle-IDs aller Apps, deren Daten im Backup liegen.
    pub fn app_bundles(&self) -> Vec<String> {
        self.domains()
            .into_iter()
            .filter_map(|(d, _)| d.strip_prefix("AppDomain-").map(str::to_string))
            .collect()
    }

    /// Dateien, deren Domain dem SQL-LIKE-Muster entspricht und deren Pfad mit `prefix` beginnt.
    pub fn files(&self, domain_like: &str, prefix: &str) -> Vec<FileEntry> {
        let sql = "SELECT fileID, domain, relativePath, flags, file FROM Files \
                   WHERE domain LIKE ?1 AND relativePath LIKE ?2 AND flags=1 ORDER BY domain, relativePath";
        let mut st = match self.db.prepare(sql) {
            Ok(s) => s,
            Err(_) => return vec![],
        };
        let pat = format!("{}%", prefix.replace('%', "\\%"));
        let rows = st.query_map(params![domain_like, pat], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, String>(2)?,
                r.get::<_, i64>(3)?,
                r.get::<_, Option<Vec<u8>>>(4)?,
            ))
        });
        let mut out = vec![];
        if let Ok(rows) = rows {
            for (id, domain, path, flags, blob) in rows.flatten() {
                let (size, mtime) = blob.as_deref().map(mbfile_meta).unwrap_or((0, 0));
                out.push(FileEntry { file_id: id, domain, path, flags, size, mtime, blob });
            }
        }
        out
    }

    /// Dateien einer App (App-Container und zugehörige Plugin-Container).
    pub fn app_files(&self, bundle: &str) -> Vec<FileEntry> {
        let mut v = self.files(&format!("AppDomain-{bundle}"), "");
        v.extend(self.files(&format!("AppDomainPlugin-{bundle}.%"), ""));
        v
    }

    pub fn find(&self, domain: &str, path: &str) -> Option<FileEntry> {
        self.files(domain, path).into_iter().find(|f| f.path == path)
    }

    pub fn stored_path(&self, f: &FileEntry) -> PathBuf {
        self.info.dir.join(&f.file_id[..2.min(f.file_id.len())]).join(&f.file_id)
    }

    /// Liest den Inhalt einer Datei aus dem Backup (bei Bedarf entschlüsselt).
    pub fn read(&self, f: &FileEntry) -> Result<Vec<u8>, String> {
        let raw = std::fs::read(self.stored_path(f)).map_err(|e| format!("{}: {e}", f.path))?;
        let Some(kb) = &self.keybag else { return Ok(raw) };
        let blob = f.blob.as_deref().ok_or("Metadaten fehlen")?;
        let (class, wrapped, size) = mbfile_key(blob).ok_or("Dateischlüssel fehlt")?;
        let key = kb.unwrap_for_class(class, &wrapped).ok_or("Dateischlüssel nicht entpackbar")?;
        let mut plain = aes_cbc_decrypt(&key, &raw);
        if size > 0 && (size as usize) <= plain.len() {
            plain.truncate(size as usize);
        } else {
            plain = strip_pkcs7(plain);
        }
        Ok(plain)
    }

    pub fn copy_to(&self, f: &FileEntry, dest: &Path) -> Result<u64, String> {
        if let Some(p) = dest.parent() {
            std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
        }
        if self.keybag.is_none() {
            std::fs::copy(self.stored_path(f), dest).map_err(|e| e.to_string())
        } else {
            let d = self.read(f)?;
            std::fs::write(dest, &d).map_err(|e| e.to_string())?;
            Ok(d.len() as u64)
        }
    }

    /// Kopiert eine SQLite-Datenbank aus dem Backup in eine temporäre Datei und öffnet sie.
    pub fn open_sqlite(&self, domain: &str, path: &str, tmp: &Path) -> Result<Db, String> {
        let f = self.find(domain, path).ok_or_else(|| format!("{path} nicht im Backup"))?;
        let out = tmp.join(format!("{}-{}", self.info.udid, f.name()));
        self.copy_to(&f, &out)?;
        Db::open_with_flags(&out, OpenFlags::SQLITE_OPEN_READ_ONLY).map_err(|e| e.to_string())
    }
}

/// Liest Größe und Änderungszeit aus dem NSKeyedArchiver-Plist (`MBFile`).
fn mbfile_meta(blob: &[u8]) -> (u64, i64) {
    let Ok(v) = plist::Value::from_reader(std::io::Cursor::new(blob)) else { return (0, 0) };
    let Some(objs) = v.as_dictionary().and_then(|d| d.get("$objects")).and_then(|o| o.as_array()) else { return (0, 0) };
    for o in objs {
        if let Some(d) = o.as_dictionary() {
            if d.contains_key("Size") {
                let size = d.get("Size").and_then(|v| v.as_unsigned_integer()).unwrap_or(0);
                let mtime = d.get("LastModified").and_then(|v| v.as_signed_integer()).unwrap_or(0);
                return (size, mtime);
            }
        }
    }
    (0, 0)
}

/// Schutzklasse, verpackter Dateischlüssel und Größe aus dem `MBFile`-Plist.
fn mbfile_key(blob: &[u8]) -> Option<(u32, Vec<u8>, u64)> {
    let v = plist::Value::from_reader(std::io::Cursor::new(blob)).ok()?;
    let objs = v.as_dictionary()?.get("$objects")?.as_array()?;
    let file = objs.iter().filter_map(|o| o.as_dictionary()).find(|d| d.contains_key("ProtectionClass"))?;
    let size = file.get("Size").and_then(|v| v.as_unsigned_integer()).unwrap_or(0);
    let ek = file.get("EncryptionKey")?;
    let key_obj = match ek {
        plist::Value::Uid(u) => objs.get(u.get() as usize)?,
        other => other,
    };
    let data = match key_obj {
        plist::Value::Dictionary(d) => d.get("NS.data")?.as_data()?.to_vec(),
        plist::Value::Data(d) => d.clone(),
        _ => return None,
    };
    if data.len() < 8 {
        return None;
    }
    let class = u32::from_le_bytes(data[..4].try_into().ok()?);
    Some((class, data[4..].to_vec(), size))
}
