//! Anbindung an iPhone/iPad über die freien libimobiledevice-Werkzeuge
//! (`idevice_id`, `ideviceinfo`, `idevicebackup2`, `ideviceinstaller`, `idevicepair`).
//! Diese gibt es für Linux, Windows und macOS. Im Docker-Container stellt
//! `netmuxd` Geräte im WLAN bereit.

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Connection {
    Usb,
    Wifi,
}

impl Connection {
    pub fn label(&self) -> &'static str {
        match self {
            Connection::Usb => "USB",
            Connection::Wifi => "WLAN",
        }
    }
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct DeviceInfo {
    pub name: String,
    pub product_type: String,
    pub model_name: String,
    pub ios: String,
    pub build: String,
    pub serial: String,
    pub phone: String,
    pub wifi_mac: String,
    pub color: String,
    pub battery: Option<u8>,
    pub charging: bool,
    pub total_bytes: u64,
    pub free_bytes: u64,
    pub raw: BTreeMap<String, String>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Device {
    pub udid: String,
    pub conn: Connection,
    pub info: DeviceInfo,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct AppInfo {
    pub bundle: String,
    pub name: String,
    pub version: String,
    pub app_bytes: u64,
    pub data_bytes: u64,
}

/// Zugriff auf die Kommandozeilenwerkzeuge.
#[derive(Clone, Debug, Default)]
pub struct Tools {
    pub dir: Option<PathBuf>,
}

impl Tools {
    pub fn new(dir: Option<PathBuf>) -> Self {
        Tools { dir }
    }

    pub fn path(&self, name: &str) -> PathBuf {
        let exe = if cfg!(windows) { format!("{name}.exe") } else { name.to_string() };
        if let Some(d) = &self.dir {
            let p = d.join(&exe);
            if p.exists() {
                return p;
            }
        }
        // Mitgelieferte Werkzeuge neben dem Programm (Programmpaket, AppImage, Windows-Ordner)
        if let Some(d) = std::env::current_exe().ok().and_then(|e| e.parent().map(|p| p.to_path_buf())) {
            for sub in ["", "tools", "libimobiledevice", "../tools", "../lib/opendock/tools"] {
                let p = d.join(sub).join(&exe);
                if p.is_file() {
                    return p;
                }
            }
        }
        if let Some(paths) = std::env::var_os("PATH") {
            for d in std::env::split_paths(&paths) {
                let p = d.join(&exe);
                if p.is_file() {
                    return p;
                }
            }
        }
        // Übliche Orte, die beim Start aus der Oberfläche nicht im PATH sind.
        for d in ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"] {
            let p = Path::new(d).join(&exe);
            if p.is_file() {
                return p;
            }
        }
        PathBuf::from(exe)
    }

    pub fn available(&self, name: &str) -> bool {
        self.path(name).is_file()
    }

    pub fn missing(&self) -> Vec<&'static str> {
        ["idevice_id", "ideviceinfo", "idevicebackup2", "ideviceinstaller", "idevicepair"]
            .into_iter()
            .filter(|t| !self.available(t))
            .collect()
    }

    pub fn cmd(&self, name: &str) -> Command {
        let mut c = Command::new(self.path(name));
        c.stdin(Stdio::null());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            c.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
        }
        c
    }

    fn run(&self, name: &str, args: &[&str]) -> Result<String, String> {
        let out = self
            .cmd(name)
            .args(args)
            .output()
            .map_err(|e| format!("{name} konnte nicht gestartet werden: {e}"))?;
        if out.status.success() {
            Ok(String::from_utf8_lossy(&out.stdout).into_owned())
        } else {
            let err = String::from_utf8_lossy(&out.stderr);
            let txt = if err.trim().is_empty() { String::from_utf8_lossy(&out.stdout).into_owned() } else { err.into_owned() };
            Err(format!("{name}: {}", txt.trim()))
        }
    }

    fn dev_args<'a>(udid: &'a str, conn: Connection) -> Vec<&'a str> {
        let mut v = vec!["-u", udid];
        if conn == Connection::Wifi {
            v.push("-n");
        }
        v
    }

    /// Alle erreichbaren Geräte (USB und WLAN). USB hat Vorrang.
    pub fn list_devices(&self) -> Result<Vec<(String, Connection)>, String> {
        if !self.available("idevice_id") {
            return Err("libimobiledevice wurde nicht gefunden".into());
        }
        let mut out: Vec<(String, Connection)> = vec![];
        if let Ok(s) = self.run("idevice_id", &["-l"]) {
            for l in s.lines().map(str::trim).filter(|l| !l.is_empty()) {
                let udid = l.split_whitespace().next().unwrap_or(l).to_string();
                out.push((udid, Connection::Usb));
            }
        }
        if let Ok(s) = self.run("idevice_id", &["-n"]) {
            for l in s.lines().map(str::trim).filter(|l| !l.is_empty()) {
                let udid = l.split_whitespace().next().unwrap_or(l).to_string();
                if !out.iter().any(|(u, _)| *u == udid) {
                    out.push((udid, Connection::Wifi));
                }
            }
        }
        Ok(out)
    }

    fn kv(&self, udid: &str, conn: Connection, domain: Option<&str>) -> BTreeMap<String, String> {
        let mut args = Self::dev_args(udid, conn);
        if let Some(d) = domain {
            args.push("-q");
            args.push(d);
        }
        let mut m = BTreeMap::new();
        if let Ok(s) = self.run("ideviceinfo", &args) {
            for l in s.lines() {
                if let Some((k, v)) = l.split_once(": ") {
                    if !k.starts_with(' ') {
                        m.insert(k.to_string(), v.trim().to_string());
                    }
                }
            }
        }
        m
    }

    pub fn device_info(&self, udid: &str, conn: Connection) -> DeviceInfo {
        let m = self.kv(udid, conn, None);
        let b = self.kv(udid, conn, Some("com.apple.mobile.battery"));
        let d = self.kv(udid, conn, Some("com.apple.disk_usage"));
        let g = |k: &str| m.get(k).cloned().unwrap_or_default();
        let total = d.get("TotalDataCapacity").or(d.get("TotalDiskCapacity")).and_then(|v| v.parse().ok()).unwrap_or(0);
        let free = d.get("TotalDataAvailable").and_then(|v| v.parse().ok()).unwrap_or(0);
        DeviceInfo {
            name: g("DeviceName"),
            model_name: model_name(&g("ProductType")),
            product_type: g("ProductType"),
            ios: g("ProductVersion"),
            build: g("BuildVersion"),
            serial: g("SerialNumber"),
            phone: g("PhoneNumber"),
            wifi_mac: g("WiFiAddress"),
            color: g("DeviceColor"),
            battery: b.get("BatteryCurrentCapacity").and_then(|v| v.parse().ok()),
            charging: b.get("BatteryIsCharging").map(|v| v == "true").unwrap_or(false),
            total_bytes: total,
            free_bytes: free,
            raw: m,
        }
    }

    pub fn apps(&self, udid: &str, conn: Connection) -> Result<Vec<AppInfo>, String> {
        let mut args = Self::dev_args(udid, conn);
        args.extend(["-l", "-o", "list_user", "-o", "xml"]);
        let s = match self.run("ideviceinstaller", &args) {
            Ok(s) => s,
            Err(_) => {
                // Neuere ideviceinstaller-Versionen nutzen Unterbefehle.
                let mut a = Self::dev_args(udid, conn);
                a.extend(["list", "--user", "--xml"]);
                self.run("ideviceinstaller", &a)?
            }
        };
        let start = s.find("<?xml").unwrap_or(0);
        let v = plist::Value::from_reader_xml(std::io::Cursor::new(&s.as_bytes()[start..]))
            .map_err(|e| format!("App-Liste nicht lesbar: {e}"))?;
        let mut apps = vec![];
        if let Some(arr) = v.as_array() {
            for a in arr {
                let Some(d) = a.as_dictionary() else { continue };
                let st = |k: &str| d.get(k).and_then(|v| v.as_string()).unwrap_or("").to_string();
                let num = |k: &str| d.get(k).and_then(|v| v.as_unsigned_integer()).unwrap_or(0);
                let name = if !st("CFBundleDisplayName").is_empty() { st("CFBundleDisplayName") } else { st("CFBundleName") };
                apps.push(AppInfo {
                    bundle: st("CFBundleIdentifier"),
                    name,
                    version: st("CFBundleShortVersionString"),
                    app_bytes: num("StaticDiskUsage"),
                    data_bytes: num("DynamicDiskUsage"),
                });
            }
        }
        apps.sort_by_key(|a| a.name.to_lowercase());
        Ok(apps)
    }

    pub fn install_ipa(&self, udid: &str, conn: Connection, ipa: &Path) -> Result<String, String> {
        let mut a = Self::dev_args(udid, conn);
        let p = ipa.to_string_lossy().to_string();
        a.extend(["-i", &p]);
        self.run("ideviceinstaller", &a)
    }

    pub fn uninstall(&self, udid: &str, conn: Connection, bundle: &str) -> Result<String, String> {
        let mut a = Self::dev_args(udid, conn);
        a.extend(["-U", bundle]);
        self.run("ideviceinstaller", &a)
    }

    pub fn pair_valid(&self, udid: &str) -> bool {
        self.run("idevicepair", &["-u", udid, "validate"]).is_ok()
    }

    pub fn pair(&self, udid: &str) -> Result<String, String> {
        self.run("idevicepair", &["-u", udid, "pair"])
    }

    /// Schaltet „Über WLAN verbinden“ ein. libimobiledevice hat dafür kein eigenes
    /// Werkzeug; wir nutzen pymobiledevice3, wenn es installiert ist.
    pub fn enable_wifi(&self, udid: &str) -> Result<String, String> {
        if self.available("pymobiledevice3") {
            self.run("pymobiledevice3", &["lockdown", "wifi-connections", "--state", "on", "--udid", udid])
        } else {
            Err("Bitte einmalig in Finder/iTunes „Dieses iPhone im WLAN anzeigen“ aktivieren \
                 oder pymobiledevice3 installieren."
                .into())
        }
    }

    /// Startet ein Backup, meldet den Fortschritt (0..=100), schreibt das Protokoll in `log` und erklärt Fehler.
    pub fn backup_logged(
        &self,
        udid: &str,
        conn: Connection,
        dir: &Path,
        log: &Path,
        mut progress: impl FnMut(Option<f32>, &str),
    ) -> Result<(), BackupError> {
        std::fs::create_dir_all(dir).map_err(|e| BackupError::other(e.to_string()))?;
        if let Some(p) = log.parent() {
            let _ = std::fs::create_dir_all(p);
        }
        let mut transcript = String::new();
        let mut a = Self::dev_args(udid, conn);
        let d = dir.to_string_lossy().to_string();
        a.extend(["backup", &d]);
        transcript.push_str(&format!("$ {} {}\n", self.path("idevicebackup2").display(), a.join(" ")));
        let r = self.stream_raw("idevicebackup2", &a, &mut |p, l| {
            if p.is_none() || l.contains("ErrorCode") || l.contains("rror") {
                transcript.push_str(l);
                transcript.push('\n');
            }
            progress(p, l)
        });
        let (code, stderr) = match r {
            Ok(()) => (0, String::new()),
            Err((code, stderr)) => (code, stderr),
        };
        transcript.push_str(&stderr);
        transcript.push_str(&format!("\nExit-Status: {code}\n"));
        let _ = std::fs::write(log, &transcript);
        if code == 0 {
            Ok(())
        } else {
            Err(BackupError::explain(code, &transcript))
        }
    }

    pub fn restore(
        &self,
        udid: &str,
        conn: Connection,
        dir: &Path,
        password: &str,
        mut progress: impl FnMut(Option<f32>, &str),
    ) -> Result<(), String> {
        let mut a = Self::dev_args(udid, conn);
        let d = dir.to_string_lossy().to_string();
        a.extend(["restore", "--system", "--settings", "--reboot"]);
        if !password.is_empty() {
            a.extend(["--password", password]);
        }
        a.push(&d);
        self.stream("idevicebackup2", &a, &mut progress)
    }

    fn stream(&self, name: &str, args: &[&str], progress: &mut dyn FnMut(Option<f32>, &str)) -> Result<(), String> {
        self.stream_raw(name, args, progress)
            .map_err(|(code, err)| format!("{name} beendet mit Status {code}: {}", err.trim()))
    }

    /// Führt ein Werkzeug aus; Fehler: (Exit-Status, stderr).
    fn stream_raw(&self, name: &str, args: &[&str], progress: &mut dyn FnMut(Option<f32>, &str)) -> Result<(), (i32, String)> {
        let mut child = self
            .cmd(name)
            .args(args)
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .map_err(|e| (-1, format!("{name} konnte nicht gestartet werden: {e}")))?;
        let mut stdout = child.stdout.take().unwrap();
        let stderr = child.stderr.take().unwrap();
        let err_thread = std::thread::spawn(move || {
            let mut s = String::new();
            let mut e = stderr;
            let _ = e.read_to_string(&mut s);
            s
        });
        let mut buf = [0u8; 4096];
        let mut line = Vec::new();
        loop {
            let n = match stdout.read(&mut buf) {
                Ok(0) | Err(_) => break,
                Ok(n) => n,
            };
            for &c in &buf[..n] {
                if c == b'\n' || c == b'\r' {
                    if !line.is_empty() {
                        let l = String::from_utf8_lossy(&line).to_string();
                        progress(parse_percent(&l), l.trim());
                        line.clear();
                    }
                } else {
                    line.push(c);
                }
            }
        }
        if !line.is_empty() {
            let l = String::from_utf8_lossy(&line).to_string();
            progress(parse_percent(&l), l.trim());
        }
        let status = child.wait().map_err(|e| (-1, e.to_string()))?;
        let err = err_thread.join().unwrap_or_default();
        if status.success() {
            Ok(())
        } else {
            Err((status.code().unwrap_or(-1), err))
        }
    }
}

/// Verständliche Erklärung für Fehler von idevicebackup2.
#[derive(Debug, Clone)]
pub struct BackupError {
    /// Maschinenlesbare Art: disk_space, locked, pairing, password, connection, other
    pub kind: &'static str,
    /// Fehlercode des Geräts (z. B. 105), falls bekannt
    #[allow(dead_code)]
    pub device_code: Option<i32>,
    pub message: String,
}

impl BackupError {
    pub fn other(m: String) -> Self {
        BackupError { kind: "other", device_code: None, message: m }
    }

    pub fn explain(exit: i32, transcript: &str) -> Self {
        // Gerätefehler stehen als „ErrorCode N: …“ im Protokoll; idevicebackup2 gibt sie
        // außerdem negativ als Exit-Status zurück (−105 → 151).
        let from_text = transcript
            .lines()
            .filter_map(|l| l.split("ErrorCode ").nth(1))
            .filter_map(|r| r.split(|c: char| !c.is_ascii_digit()).next()?.parse::<i32>().ok())
            .last();
        let code = from_text.or(if exit > 128 { Some(256 - exit) } else { None });
        let low = transcript.to_lowercase();
        let (kind, msg) = match code {
            Some(105) => ("disk_space", "Nicht genug freier Speicher am Ablageort (Gerätefehler 105). Das iPhone bricht ein Backup ab, wenn am Ablageort weniger Platz frei ist, als es übertragen möchte.".to_string()),
            _ if low.contains("could not connect to lockdownd") || low.contains("pairing") || low.contains("invalid hostid") =>
                ("pairing", "Das Gerät ist nicht (mehr) gekoppelt. Bitte erneut koppeln und auf dem iPhone „Vertrauen“ bestätigen.".to_string()),
            _ if low.contains("passcode") || low.contains("locked") =>
                ("locked", "Das iPhone ist gesperrt oder wartet auf den Gerätecode. Bitte entsperren und – falls gefragt – den Code auf dem iPhone eingeben.".to_string()),
            _ if low.contains("password") =>
                ("password", "Das Backup-Passwort wurde nicht akzeptiert. Bitte in den Geräteeinstellungen prüfen.".to_string()),
            _ if low.contains("no device found") || low.contains("device not found") || low.contains("connection") =>
                ("connection", "Die Verbindung zum iPhone ist abgebrochen. Kabel prüfen bzw. iPhone im selben WLAN halten und erneut versuchen.".to_string()),
            Some(c) => ("other", format!("Das Backup ist mit Gerätefehler {c} abgebrochen.")),
            None => ("other", format!("Das Backup ist abgebrochen (Status {exit}).")),
        };
        BackupError { kind, device_code: code, message: msg }
    }
}

pub fn parse_percent(l: &str) -> Option<f32> {
    let i = l.find('%')?;
    let head = &l[..i];
    let num: String = head.chars().rev().take_while(|c| c.is_ascii_digit() || *c == '.').collect::<Vec<_>>().into_iter().rev().collect();
    num.parse().ok()
}

pub fn model_name(product: &str) -> String {
    let known = [
        ("iPhone10,3", "iPhone X"), ("iPhone10,6", "iPhone X"),
        ("iPhone11,2", "iPhone XS"), ("iPhone11,8", "iPhone XR"),
        ("iPhone12,1", "iPhone 11"), ("iPhone12,3", "iPhone 11 Pro"), ("iPhone12,5", "iPhone 11 Pro Max"),
        ("iPhone12,8", "iPhone SE (2. Gen.)"),
        ("iPhone13,1", "iPhone 12 mini"), ("iPhone13,2", "iPhone 12"), ("iPhone13,3", "iPhone 12 Pro"), ("iPhone13,4", "iPhone 12 Pro Max"),
        ("iPhone14,2", "iPhone 13 Pro"), ("iPhone14,3", "iPhone 13 Pro Max"), ("iPhone14,4", "iPhone 13 mini"), ("iPhone14,5", "iPhone 13"),
        ("iPhone14,6", "iPhone SE (3. Gen.)"), ("iPhone14,7", "iPhone 14"), ("iPhone14,8", "iPhone 14 Plus"),
        ("iPhone15,2", "iPhone 14 Pro"), ("iPhone15,3", "iPhone 14 Pro Max"), ("iPhone15,4", "iPhone 15"), ("iPhone15,5", "iPhone 15 Plus"),
        ("iPhone16,1", "iPhone 15 Pro"), ("iPhone16,2", "iPhone 15 Pro Max"),
        ("iPhone17,1", "iPhone 16 Pro"), ("iPhone17,2", "iPhone 16 Pro Max"), ("iPhone17,3", "iPhone 16"), ("iPhone17,4", "iPhone 16 Plus"),
        ("iPhone17,5", "iPhone 16e"),
    ];
    known
        .iter()
        .find(|(k, _)| *k == product)
        .map(|(_, v)| v.to_string())
        .unwrap_or_else(|| if product.is_empty() { "iOS-Gerät".into() } else { product.to_string() })
}

pub fn human_bytes(b: u64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"];
    let mut v = b as f64;
    let mut i = 0;
    while v >= 1000.0 && i < units.len() - 1 {
        v /= 1000.0;
        i += 1;
    }
    if i == 0 {
        format!("{b} B")
    } else {
        format!("{v:.1} {}", units[i]).replace('.', ",")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn backup_errors() {
        // idevicebackup2 gibt Gerätefehler 105 als Exit-Status 151 zurück
        assert_eq!(BackupError::explain(151, "Backup Failed").kind, "disk_space");
        assert_eq!(BackupError::explain(1, "ErrorCode 105: Insufficient free disk space").device_code, Some(105));
        assert_eq!(BackupError::explain(1, "ERROR: Could not connect to lockdownd").kind, "pairing");
    }

    #[test]
    fn percent() {
        assert_eq!(parse_percent("[=====     ]  45% Finished"), Some(45.0));
        assert_eq!(parse_percent("no"), None);
    }
}
