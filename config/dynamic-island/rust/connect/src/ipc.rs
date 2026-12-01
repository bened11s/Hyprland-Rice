use anyhow::{Context, Result, bail};
use serde::{Deserialize, Serialize};
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::time::Duration;

use crate::paths::Paths;
use crate::state::State;

/// Kommandos werden nur vom CLI an den Daemon geschickt. QML startet das CLI
/// bei Aktionen; der Zustand kommt weiterhin aus `state.json`.
#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(tag = "cmd", rename_all = "snake_case")]
pub enum Command {
    Status,
    Shutdown,
    Enable,
    Disable,
    Toggle,
    SetMode {
        value: String,
    },
    SetRelay {
        value: String,
    },
    SetFeature {
        key: String,
        value: bool,
    },
    Pair,
    CancelPair,
    Rename {
        id: String,
        name: String,
    },
    Forget {
        id: String,
    },
    Permission {
        id: String,
        key: String,
        value: bool,
    },
    CancelTransfer {
        id: String,
    },
    ClearHistory,
    SyncClipboard,
    Demo,
    Reset,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct ControlResponse {
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub state: Option<State>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
}

impl ControlResponse {
    pub fn ok(state: State) -> Self {
        Self {
            ok: true,
            error: None,
            state: Some(state),
            text: None,
        }
    }

    pub fn text(text: impl Into<String>) -> Self {
        Self {
            ok: true,
            error: None,
            state: None,
            text: Some(text.into()),
        }
    }

    pub fn error(message: impl Into<String>) -> Self {
        Self {
            ok: false,
            error: Some(message.into()),
            state: None,
            text: None,
        }
    }
}

pub fn send(paths: &Paths, command: &Command) -> Result<ControlResponse> {
    let mut stream = UnixStream::connect(&paths.socket)
        .with_context(|| format!("Daemon nicht erreichbar ({})", paths.socket.display()))?;
    stream.set_read_timeout(Some(Duration::from_secs(3)))?;
    stream.set_write_timeout(Some(Duration::from_secs(3)))?;

    let payload = serde_json::to_vec(command)?;
    stream.write_all(&payload)?;
    stream.write_all(b"\n")?;
    stream.flush()?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader.read_line(&mut line)?;
    if line.trim().is_empty() {
        bail!("Daemon hat keine Antwort geliefert");
    }
    Ok(serde_json::from_str(line.trim()).context("Antwort des Daemons ist unlesbar")?)
}

/// Liest genau eine JSON-Zeile vom Socket (Daemon-Seite).
pub fn read_command<R: Read>(reader: R) -> Result<Command> {
    let mut reader = BufReader::new(reader);
    let mut line = String::new();
    reader.read_line(&mut line)?;
    parse_command(&line)
}

pub fn parse_command(line: &str) -> Result<Command> {
    if line.trim().is_empty() {
        bail!("leeres Kommando");
    }
    Ok(serde_json::from_str(line.trim()).context("Kommando ist unlesbar")?)
}

pub fn write_response<W: Write>(mut writer: W, response: &ControlResponse) -> Result<()> {
    let bytes = serde_json::to_vec(response)?;
    writer.write_all(&bytes)?;
    writer.write_all(b"\n")?;
    writer.flush()?;
    Ok(())
}
