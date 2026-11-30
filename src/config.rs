//! Konfiguration und Zustand, gemeinsam genutzt von Oberfläche und Headless-Dienst.
//!
//! Die Konfiguration liegt als JSON-Datei im Konfigurationsordner
//! (`$OPENDOCK_CONFIG` oder plattformüblicher Ordner, im Docker-Container `/config`).

use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use crate::rules::Rule;

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
#[serde(tag = "mode", content = "apps")]
pub enum AppScope {
    /// Alle Apps auf dem Gerät werden kontinuierlich gesichert.
    All,
    /// Nur diese Bundle-IDs.
    Selected(Vec<String>),
    /// Keine App-Daten-Schnappschüsse, nur das Gerätebackup.
    None,
}

impl Default for AppScope {
    fn default() -> Self {
        AppScope::All
    }
}

impl AppScope {
    pub fn includes(&self, bundle: &str) -> bool {
        match self {
            AppScope::All => true,
            AppScope::Selected(v) => v.iter().any(|b| b == bundle),
            AppScope::None => false,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct DeviceSettings {
    pub udid: String,
    pub name: String,
    pub auto_backup: bool,
    pub app_scope: AppScope,
    /// Passwort für verschlüsselte Backups (optional, wird nur lokal gespeichert).
    pub backup_password: String,
}

impl Default for DeviceSettings {
    fn default() -> Self {
        Self {
            udid: String::new(),
            name: String::new(),
            auto_backup: true,
            app_scope: AppScope::All,
            backup_password: String::new(),
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Schedule {
    /// Mindestabstand zwischen zwei automatischen Backups in Stunden.
    pub interval_hours: u32,
    /// Zeitfenster (Stunde von/bis, lokale Zeit). Gleiche Werte = ganztägig.
    pub window_start: u32,
    pub window_end: u32,
    /// Nur sichern, wenn das Gerät über WLAN erreichbar ist.
    pub wifi_only: bool,
    /// Nur sichern, wenn das Gerät lädt.
    pub require_charging: bool,
    /// Wie oft der Dienst nach Geräten sucht (Sekunden).
    pub poll_seconds: u64,
}

impl Default for Schedule {
    fn default() -> Self {
        Self {
            interval_hours: 24,
            window_start: 0,
            window_end: 0,
            wifi_only: false,
            require_charging: false,
            poll_seconds: 120,
        }
    }
}

impl Schedule {
    pub fn in_window(&self, hour: u32) -> bool {
        if self.window_start == self.window_end {
            return true;
        }
        if self.window_start < self.window_end {
            hour >= self.window_start && hour < self.window_end
        } else {
            hour >= self.window_start || hour < self.window_end
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    /// Wurzelordner für Backups, App-Daten-Archiv und Zustandsdateien.
    pub backup_root: PathBuf,
    /// Optionaler Ordner mit den libimobiledevice-Programmen.
    pub tools_dir: Option<PathBuf>,
    pub schedule: Schedule,
    pub devices: Vec<DeviceSettings>,
    pub rules: Vec<Rule>,
    /// Wie viele App-Daten-Versionen pro App mindestens behalten werden.
    pub keep_versions: usize,
    /// Einrichtung beim ersten Start abgeschlossen.
    pub onboarding_done: bool,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            backup_root: default_backup_root(),
            tools_dir: None,
            schedule: Schedule::default(),
            devices: vec![],
            rules: crate::rules::default_rules(),
            keep_versions: 60,
            onboarding_done: false,
        }
    }
}

pub fn config_dir() -> PathBuf {
    if let Ok(p) = std::env::var("OPENDOCK_CONFIG") {
        return PathBuf::from(p);
    }
    if Path::new("/.dockerenv").exists() && Path::new("/config").exists() {
        return PathBuf::from("/config");
    }
    let home = home_dir();
    if cfg!(target_os = "windows") {
        if let Ok(a) = std::env::var("APPDATA") {
            return PathBuf::from(a).join("OpenDock");
        }
    }
    if cfg!(target_os = "macos") {
        return home.join("Library/Application Support/OpenDock");
    }
    if let Ok(x) = std::env::var("XDG_CONFIG_HOME") {
        return PathBuf::from(x).join("opendock");
    }
    home.join(".config/opendock")
}

pub fn home_dir() -> PathBuf {
    std::env::var("HOME")
        .or_else(|_| std::env::var("USERPROFILE"))
        .map(PathBuf::from)
        .unwrap_or_else(|_| PathBuf::from("."))
}

fn default_backup_root() -> PathBuf {
    if let Ok(p) = std::env::var("OPENDOCK_BACKUPS") {
        return PathBuf::from(p);
    }
    if Path::new("/.dockerenv").exists() && Path::new("/backups").exists() {
        return PathBuf::from("/backups");
    }
    home_dir().join("OpenDock-Backups")
}

impl Config {
    pub fn path() -> PathBuf {
        config_dir().join("config.json")
    }

    pub fn load() -> Config {
        let p = Self::path();
        match std::fs::read_to_string(&p) {
            Ok(s) => serde_json::from_str(&s).unwrap_or_else(|e| {
                eprintln!("Konfiguration {} fehlerhaft ({e}), nutze Standardwerte", p.display());
                Config::default()
            }),
            Err(_) => Config::default(),
        }
    }

    pub fn save(&self) -> std::io::Result<()> {
        let p = Self::path();
        if let Some(d) = p.parent() {
            std::fs::create_dir_all(d)?;
        }
        let tmp = p.with_extension("json.tmp");
        std::fs::write(&tmp, serde_json::to_string_pretty(self).unwrap())?;
        std::fs::rename(tmp, p)
    }

    pub fn device(&self, udid: &str) -> Option<&DeviceSettings> {
        self.devices.iter().find(|d| d.udid == udid)
    }

    pub fn device_mut(&mut self, udid: &str, name: &str) -> &mut DeviceSettings {
        if let Some(i) = self.devices.iter().position(|d| d.udid == udid) {
            if !name.is_empty() {
                self.devices[i].name = name.to_string();
            }
            return &mut self.devices[i];
        }
        self.devices.push(DeviceSettings {
            udid: udid.to_string(),
            name: name.to_string(),
            ..Default::default()
        });
        self.devices.last_mut().unwrap()
    }

    pub fn backups_dir(&self) -> PathBuf {
        self.backup_root.join("backups")
    }
    pub fn appdata_dir(&self) -> PathBuf {
        self.backup_root.join("appdata")
    }
}

/// Laufzeitzustand (letzte Sicherungen usw.), getrennt von der Konfiguration,
/// damit Dienst und Oberfläche sich nicht gegenseitig überschreiben.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct State {
    pub devices: BTreeMap<String, DeviceState>,
    pub daemon_heartbeat: Option<DateTime<Local>>,
    pub daemon_message: String,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct DeviceState {
    pub last_backup: Option<DateTime<Local>>,
    pub last_attempt: Option<DateTime<Local>>,
    pub last_result: String,
    pub last_seen_wifi: Option<DateTime<Local>>,
}

impl State {
    pub fn path(cfg: &Config) -> PathBuf {
        cfg.backup_root.join("state.json")
    }
    pub fn load(cfg: &Config) -> State {
        std::fs::read_to_string(Self::path(cfg))
            .ok()
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default()
    }
    pub fn save(&self, cfg: &Config) -> std::io::Result<()> {
        let p = Self::path(cfg);
        if let Some(d) = p.parent() {
            std::fs::create_dir_all(d)?;
        }
        let tmp = p.with_extension("json.tmp");
        std::fs::write(&tmp, serde_json::to_string_pretty(self).unwrap())?;
        std::fs::rename(tmp, p)
    }
    /// Lädt, verändert und speichert den Zustand in einem Schritt.
    pub fn update(cfg: &Config, f: impl FnOnce(&mut State)) {
        let mut s = State::load(cfg);
        f(&mut s);
        let _ = s.save(cfg);
    }
}
