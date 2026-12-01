use anyhow::{Context, Result};
use std::path::Path;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt};
use tokio::net::UnixListener;
use tokio::signal::unix::{SignalKind, signal};

use crate::identity::Identity;
use crate::ipc::{self, Command, ControlResponse};
use crate::paths::{Paths, set_mode};
use crate::protocol::DEFAULT_PORT;
use crate::state::{Device, now_ms};

/// Foreground-Loop des Daemons. Wird von `hypr-connectd` gestartet; das CLI
/// startet ihn bei Bedarf im Hintergrund.
pub async fn run() -> Result<()> {
    let paths = Paths::new().context("State-Verzeichnis anlegen")?;
    paths.ensure_private()?;

    if paths.socket.exists() {
        if ipc::send(&paths, &Command::Status).is_ok() {
            eprintln!("hypr-connectd: laeuft bereits");
            return Ok(());
        }
        let _ = std::fs::remove_file(&paths.socket);
    }

    let identity = Identity::load_or_create(&paths).context("Geraeteidentitaet laden")?;
    let mut state = crate::state::State::load(&paths);
    state.active = true;
    state.error.clear();
    state.transfers.clear();
    state.pairing = None;
    state.save(&paths)?;

    let listener = UnixListener::bind(&paths.socket).context("Control-Socket binden")?;
    set_mode(&paths.socket, 0o600)?;
    std::fs::write(&paths.pid, std::process::id().to_string())?;
    set_mode(&paths.pid, 0o600)?;

    eprintln!(
        "hypr-connectd: bereit (id {}, fingerprint {})",
        identity.id, identity.fingerprint
    );

    let mut terminate = signal(SignalKind::terminate())?;
    let mut interrupt = signal(SignalKind::interrupt())?;
    let mut shutdown_requested = false;

    while !shutdown_requested {
        // Naechster Pairing-Ablauf; ohne Pairing nur ein Aufwachen pro Stunde.
        let wait_ms = state
            .pairing
            .as_ref()
            .map(|pairing| {
                let created = pairing.created.saturating_add(120_000);
                created.saturating_sub(now_ms()).clamp(250, 3_600_000)
            })
            .unwrap_or(3_600_000);

        tokio::select! {
            accepted = listener.accept() => {
                let (stream, _) = accepted?;
                let (reader, mut writer) = stream.into_split();
                let mut reader = tokio::io::BufReader::new(reader);
                let mut line = String::new();
                let response = match reader.read_line(&mut line).await {
                    Ok(0) => ControlResponse::error("leeres Kommando"),
                    Ok(_) => match ipc::parse_command(&line) {
                        Ok(command) => {
                            let (response, stop) = handle(command, &mut state, &paths, &identity).await;
                            shutdown_requested = stop;
                            response
                        }
                        Err(error) => ControlResponse::error(error.to_string()),
                    },
                    Err(error) => ControlResponse::error(error.to_string()),
                };
                let bytes = serde_json::to_vec(&response)?;
                let _ = writer.write_all(&bytes).await;
                let _ = writer.write_all(b"\n").await;
                let _ = writer.flush().await;
            }
            _ = terminate.recv() => {
                eprintln!("hypr-connectd: SIGTERM");
                shutdown_requested = true;
            }
            _ = interrupt.recv() => {
                eprintln!("hypr-connectd: SIGINT");
                shutdown_requested = true;
            }
            _ = tokio::time::sleep(Duration::from_millis(wait_ms)) => {
                if state.pairing.as_ref().is_some_and(|pairing| pairing.expired(now_ms())) {
                    state.pairing = None;
                    state.save(&paths)?;
                }
            }
        }
    }

    state.active = false;
    state.transfers.clear();
    state.pairing = None;
    state.save(&paths)?;
    let _ = std::fs::remove_file(&paths.socket);
    remove_own_pid(&paths.pid);
    eprintln!("hypr-connectd: beendet");
    Ok(())
}

async fn handle(
    command: Command,
    state: &mut crate::state::State,
    paths: &Paths,
    identity: &Identity,
) -> (ControlResponse, bool) {
    match command {
        Command::Status => (ControlResponse::ok(state.clone()), false),
        Command::Shutdown => (ControlResponse::ok(state.clone()), true),
        Command::Enable => {
            state.active = true;
            state.error.clear();
            save(state, paths)
        }
        Command::Disable => {
            state.active = false;
            state.transfers.clear();
            state.pairing = None;
            let response = save(state, paths);
            (response.0, true)
        }
        Command::Toggle => {
            if state.active {
                state.active = false;
                state.transfers.clear();
                state.pairing = None;
                let response = save(state, paths);
                (response.0, true)
            } else {
                state.active = true;
                state.error.clear();
                save(state, paths)
            }
        }
        Command::SetMode { value } => {
            if !matches!(value.as_str(), "auto" | "direct" | "relay") {
                return (ControlResponse::error("unbekannter Modus"), false);
            }
            state.mode = value;
            save(state, paths)
        }
        Command::SetRelay { value } => {
            state.relay = value.trim().to_string();
            save(state, paths)
        }
        Command::SetFeature { key, value } => {
            let features = &mut state.features;
            match key.as_str() {
                "files" => features.files = value,
                "clipboard" => features.clipboard = value,
                "notifications" => features.notifications = value,
                "media" => features.media = value,
                _ => return (ControlResponse::error("unbekannte Funktion"), false),
            }
            save(state, paths)
        }
        Command::Pair => {
            if !state.active {
                return (ControlResponse::error("HYPR Connect ist aus"), false);
            }
            let code = format!("{:06}", (now_ms() as u32 ^ random_u32()) % 1_000_000);
            let uri = format!(
                "hypr-connect://pair?v=1&id={}&pk={}&h={}&p={}&c={}&n={}",
                identity.id,
                identity.fingerprint,
                Identity::hostname(),
                DEFAULT_PORT,
                code,
                "linux"
            );
            state.pairing = Some(crate::state::Pairing {
                code,
                uri: uri.clone(),
                created: now_ms(),
            });
            let (mut response, stop) = save(state, paths);
            response.text = Some(uri);
            (response, stop)
        }
        Command::CancelPair => {
            state.pairing = None;
            save(state, paths)
        }
        Command::Rename { id, name } => {
            let name = name.trim();
            if name.is_empty() || name.chars().count() > 64 {
                return (
                    ControlResponse::error("Name muss 1 bis 64 Zeichen haben"),
                    false,
                );
            }
            match state.devices.iter_mut().find(|device| device.id == id) {
                Some(device) => {
                    device.name = name.to_string();
                    save(state, paths)
                }
                None => (ControlResponse::error("Geraet nicht gefunden"), false),
            }
        }
        Command::Forget { id } => {
            let before = state.devices.len();
            state.devices.retain(|device| device.id != id);
            if state.devices.len() == before {
                return (ControlResponse::error("Geraet nicht gefunden"), false);
            }
            save(state, paths)
        }
        Command::Permission { id, key, value } => {
            let permissions = match state.devices.iter_mut().find(|device| device.id == id) {
                Some(device) => &mut device.permissions,
                None => return (ControlResponse::error("Geraet nicht gefunden"), false),
            };
            match key.as_str() {
                "clipboard" => permissions.clipboard = value,
                "files" => permissions.files = value,
                "notifications" => permissions.notifications = value,
                "media" => permissions.media = value,
                _ => return (ControlResponse::error("unbekannte Berechtigung"), false),
            }
            save(state, paths)
        }
        Command::CancelTransfer { id } => {
            let before = state.transfers.len();
            state.transfers.retain(|transfer| transfer.id != id);
            if state.transfers.len() == before {
                return (ControlResponse::error("Transfer nicht gefunden"), false);
            }
            save(state, paths)
        }
        Command::ClearHistory => {
            state.history.clear();
            save(state, paths)
        }
        Command::SyncClipboard => {
            if !state.active {
                return (ControlResponse::error("HYPR Connect ist aus"), false);
            }
            if !state.features.clipboard {
                return (ControlResponse::error("Zwischenablage ist aus"), false);
            }
            match read_clipboard().await {
                Ok(text) => {
                    state.clipboard.text = text.clone();
                    state.clipboard.from = "Dieses Geraet".into();
                    state.clipboard.at = "gerade eben".into();
                    let (mut response, stop) = save(state, paths);
                    response.text = Some(text);
                    (response, stop)
                }
                Err(error) => (ControlResponse::error(error.to_string()), false),
            }
        }
        Command::Demo => {
            state.seed_demo();
            save(state, paths)
        }
        Command::Reset => {
            state.reset();
            save(state, paths)
        }
    }
}

fn save(state: &crate::state::State, paths: &Paths) -> (ControlResponse, bool) {
    match state.save(paths) {
        Ok(()) => (ControlResponse::ok(state.clone()), false),
        Err(error) => (ControlResponse::error(error.to_string()), false),
    }
}

async fn read_clipboard() -> Result<String> {
    let output = tokio::time::timeout(
        Duration::from_secs(2),
        tokio::process::Command::new("wl-paste")
            .arg("--no-newline")
            .output(),
    )
    .await
    .context("wl-paste Zeitueberschreitung")??;

    if !output.status.success() {
        anyhow::bail!("wl-paste ist fehlgeschlagen");
    }
    let text = String::from_utf8_lossy(&output.stdout);
    if text.len() > 65_536 {
        anyhow::bail!("Zwischenablage ist zu gross");
    }
    Ok(text.to_string())
}

fn random_u32() -> u32 {
    use rand_core::{OsRng, RngCore};
    OsRng.next_u32()
}

fn remove_own_pid(path: &Path) {
    let Ok(contents) = std::fs::read_to_string(path) else {
        return;
    };
    if contents.trim() == std::process::id().to_string() {
        let _ = std::fs::remove_file(path);
    }
}

/// Wird vom CLI benutzt, damit Demo-Geraete existieren koennen.
pub fn demo_device(id: &str, name: &str, icon: &str, battery: i32, connected: bool) -> Device {
    Device {
        id: id.into(),
        name: name.into(),
        kind: icon.into(),
        icon: icon.into(),
        address: String::new(),
        connected,
        battery,
        last_seen: String::new(),
        fingerprint: String::new(),
        permissions: crate::state::Permissions::default(),
    }
}
