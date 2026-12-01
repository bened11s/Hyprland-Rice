use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};
use std::time::{SystemTime, UNIX_EPOCH};

use crate::paths::{Paths, write_atomic};

pub const STATE_VERSION: u32 = 1;

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct State {
    #[serde(default = "state_version")]
    pub version: u32,
    #[serde(default)]
    pub active: bool,
    /// Nur fuer Entwicklung/Screenshots; der Core setzt das nie selbst.
    #[serde(default)]
    pub mock: bool,
    #[serde(default = "default_mode")]
    pub mode: String,
    #[serde(default)]
    pub relay: String,
    #[serde(default)]
    pub error: String,
    #[serde(default)]
    pub devices: Vec<Device>,
    #[serde(default)]
    pub transfers: Vec<Transfer>,
    #[serde(default)]
    pub history: Vec<HistoryEntry>,
    #[serde(default)]
    pub pairing: Option<Pairing>,
    #[serde(default)]
    pub clipboard: ClipboardState,
    #[serde(default)]
    pub features: Features,
}

fn state_version() -> u32 {
    STATE_VERSION
}

fn default_mode() -> String {
    "auto".into()
}

impl Default for State {
    fn default() -> Self {
        Self {
            version: STATE_VERSION,
            active: false,
            mock: false,
            mode: default_mode(),
            relay: String::new(),
            error: String::new(),
            devices: Vec::new(),
            transfers: Vec::new(),
            history: Vec::new(),
            pairing: None,
            clipboard: ClipboardState::default(),
            features: Features::default(),
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Device {
    pub id: String,
    pub name: String,
    #[serde(default = "default_kind")]
    pub kind: String,
    #[serde(default = "default_device_icon")]
    pub icon: String,
    #[serde(default)]
    pub address: String,
    #[serde(default)]
    pub connected: bool,
    /// -1 bedeutet unbekannt/kein Akku.
    #[serde(default = "unknown_battery")]
    pub battery: i32,
    #[serde(default)]
    pub last_seen: String,
    #[serde(default)]
    pub fingerprint: String,
    #[serde(default)]
    pub permissions: Permissions,
}

fn default_kind() -> String {
    "laptop".into()
}

fn default_device_icon() -> String {
    "devices".into()
}

fn unknown_battery() -> i32 {
    -1
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Permissions {
    #[serde(default = "yes")]
    pub clipboard: bool,
    #[serde(default = "yes")]
    pub files: bool,
    #[serde(default)]
    pub notifications: bool,
    #[serde(default)]
    pub media: bool,
}

fn yes() -> bool {
    true
}

impl Default for Permissions {
    fn default() -> Self {
        Self {
            clipboard: true,
            files: true,
            notifications: false,
            media: false,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Transfer {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub direction: String,
    #[serde(default)]
    pub device: String,
    #[serde(default)]
    pub done: u32,
    #[serde(default)]
    pub bytes: u64,
    #[serde(default)]
    pub total: u64,
    #[serde(default)]
    pub speed: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct HistoryEntry {
    #[serde(default)]
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub direction: String,
    #[serde(default)]
    pub device: String,
    #[serde(default)]
    pub size: String,
    #[serde(default)]
    pub when: String,
    #[serde(default = "yes")]
    pub ok: bool,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Pairing {
    pub code: String,
    pub uri: String,
    /// Millisekunden seit UNIX_EPOCH.
    pub created: u64,
}

impl Pairing {
    pub fn expired(&self, now_ms: u64) -> bool {
        now_ms.saturating_sub(self.created) > 120_000
    }
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ClipboardState {
    #[serde(default)]
    pub text: String,
    #[serde(default)]
    pub from: String,
    #[serde(default)]
    pub at: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Features {
    #[serde(default = "yes")]
    pub files: bool,
    #[serde(default = "yes")]
    pub clipboard: bool,
    #[serde(default)]
    pub notifications: bool,
    #[serde(default)]
    pub media: bool,
}

impl Default for Features {
    fn default() -> Self {
        Self {
            files: true,
            clipboard: true,
            notifications: false,
            media: false,
        }
    }
}

pub fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_millis() as u64)
        .unwrap_or(0)
}

impl State {
    pub fn load(paths: &Paths) -> Self {
        let bytes = match std::fs::read(&paths.state) {
            Ok(bytes) => bytes,
            Err(_) => return Self::default(),
        };

        match serde_json::from_slice::<Self>(&bytes) {
            Ok(state) => state,
            Err(error) => {
                let backup = paths.state.with_extension(format!("corrupt.{}", now_ms()));
                let _ = std::fs::rename(&paths.state, backup);
                eprintln!("hypr-connectd: state.json unlesbar ({error}), neu begonnen");
                Self::default()
            }
        }
    }

    pub fn save(&self, paths: &Paths) -> Result<()> {
        let bytes = serde_json::to_vec_pretty(self).context("state serialisieren")?;
        write_atomic(&paths.state, &bytes, 0o600).context("state.json schreiben")?;
        Ok(())
    }

    /// Demo-Daten fuer UI-QA. Werden nur auf ausdruecklichen Befehl gesetzt.
    pub fn seed_demo(&mut self) {
        self.mock = true;
        self.devices = vec![
            Device {
                id: "lap-7f3a".into(),
                name: "ThinkPad X1".into(),
                kind: "laptop".into(),
                icon: "laptop".into(),
                address: "192.168.1.42".into(),
                connected: true,
                battery: 78,
                last_seen: String::new(),
                fingerprint: String::new(),
                permissions: Permissions::default(),
            },
            Device {
                id: "pix-91c2".into(),
                name: "Pixel 9".into(),
                kind: "phone".into(),
                icon: "smartphone".into(),
                address: "192.168.1.57".into(),
                connected: true,
                battery: 64,
                last_seen: String::new(),
                fingerprint: String::new(),
                permissions: Permissions::default(),
            },
            Device {
                id: "tab-2d10".into(),
                name: "Galaxy Tab".into(),
                kind: "tablet".into(),
                icon: "tablet".into(),
                address: String::new(),
                connected: false,
                battery: -1,
                last_seen: "gestern".into(),
                fingerprint: String::new(),
                permissions: Permissions::default(),
            },
        ];
        self.transfers = vec![Transfer {
            id: "t-1".into(),
            name: "Urlaub-Fotos.zip".into(),
            direction: "send".into(),
            device: "Pixel 9".into(),
            done: 38,
            bytes: 176_160_768,
            total: 463_470_592,
            speed: "42,6 MB/s".into(),
        }];
        self.history = vec![
            HistoryEntry {
                id: "h-1".into(),
                name: "Notizen.md".into(),
                direction: "receive".into(),
                device: "Pixel 9".into(),
                size: "12 KB".into(),
                when: "heute, 09:14".into(),
                ok: true,
            },
            HistoryEntry {
                id: "h-2".into(),
                name: "Wallpaper.png".into(),
                direction: "send".into(),
                device: "ThinkPad X1".into(),
                size: "8,4 MB".into(),
                when: "gestern, 18:02".into(),
                ok: true,
            },
            HistoryEntry {
                id: "h-3".into(),
                name: "setup.log".into(),
                direction: "receive".into(),
                device: "Pixel 9".into(),
                size: "—".into(),
                when: "gestern, 11:40".into(),
                ok: false,
            },
        ];
        self.clipboard = ClipboardState {
            text: "https://example.org/hypr-connect".into(),
            from: "Pixel 9".into(),
            at: "vor 2 Min".into(),
        };
    }

    /// Entfernt Demo- und Laufzeitdaten, behaelt aber Einstellungen.
    pub fn reset(&mut self) {
        self.mock = false;
        self.error.clear();
        self.devices.clear();
        self.transfers.clear();
        self.history.clear();
        self.pairing = None;
        self.clipboard = ClipboardState::default();
    }
}
