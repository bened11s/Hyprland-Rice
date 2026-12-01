use anyhow::{Context, Result, bail};
use std::fs::OpenOptions;
use std::os::unix::process::CommandExt;
use std::path::PathBuf;
use std::process::{Command as Process, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

use crate::ipc::{self, Command, ControlResponse};
use crate::paths::Paths;
use crate::state::State;

pub fn main() -> Result<()> {
    let mut args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().is_some_and(|arg| arg == "ctl") {
        args.remove(0);
    }

    let Some(command) = args.first().cloned() else {
        print_help();
        return Ok(());
    };
    let rest = &args[1..];
    let paths = Paths::new()?;

    match command.as_str() {
        "help" | "--help" | "-h" => {
            print_help();
            Ok(())
        }
        "start" | "enable" => {
            ensure_daemon(&paths)?;
            let response = ipc::send(&paths, &Command::Enable)?;
            print_response(response)
        }
        "stop" | "disable" => stop(&paths),
        "toggle" => {
            let active = ipc::send(&paths, &Command::Status)
                .ok()
                .and_then(|response| response.state)
                .is_some_and(|state| state.active);
            if active {
                stop(&paths)
            } else {
                ensure_daemon(&paths)?;
                print_response(ipc::send(&paths, &Command::Enable)?)
            }
        }
        "status" => {
            let state = match ipc::send(&paths, &Command::Status) {
                Ok(response) if response.ok => response.state.unwrap_or_default(),
                _ => {
                    let mut state = State::load(&paths);
                    state.active = false;
                    state
                }
            };
            println!("{}", serde_json::to_string(&state)?);
            Ok(())
        }
        "set-mode" => {
            let value = rest.first().context("set-mode braucht auto|direct|relay")?;
            send(
                &paths,
                Command::SetMode {
                    value: value.clone(),
                },
            )
        }
        "set-relay" => {
            let value = rest.join(" ");
            send(&paths, Command::SetRelay { value })
        }
        "set-feature" => {
            let key = rest.first().context("set-feature braucht key und on|off")?;
            let value = parse_bool(rest.get(1).context("set-feature braucht on|off")?)?;
            send(
                &paths,
                Command::SetFeature {
                    key: key.clone(),
                    value,
                },
            )
        }
        "pair" => {
            ensure_daemon(&paths)?;
            send(&paths, Command::Pair)
        }
        "cancel-pair" => send(&paths, Command::CancelPair),
        "rename" => {
            let id = rest.first().context("rename braucht id und name")?;
            let name = rest[1..].join(" ");
            if name.trim().is_empty() {
                bail!("rename braucht einen Namen");
            }
            send(
                &paths,
                Command::Rename {
                    id: id.clone(),
                    name,
                },
            )
        }
        "forget" => {
            let id = rest.first().context("forget braucht eine Geraete-ID")?;
            send(&paths, Command::Forget { id: id.clone() })
        }
        "permission" => {
            let id = rest.first().context("permission braucht id, key, on|off")?;
            let key = rest.get(1).context("permission braucht key")?;
            let value = parse_bool(rest.get(2).context("permission braucht on|off")?)?;
            send(
                &paths,
                Command::Permission {
                    id: id.clone(),
                    key: key.clone(),
                    value,
                },
            )
        }
        "cancel-transfer" => {
            let id = rest.first().context("cancel-transfer braucht eine ID")?;
            send(&paths, Command::CancelTransfer { id: id.clone() })
        }
        "clear-history" => send(&paths, Command::ClearHistory),
        "sync-clipboard" => send(&paths, Command::SyncClipboard),
        "demo" => send(&paths, Command::Demo),
        "reset" => send(&paths, Command::Reset),
        "shutdown" => send(&paths, Command::Shutdown),
        other => bail!("unbekanntes Kommando: {other}"),
    }
}

fn send(paths: &Paths, command: Command) -> Result<()> {
    print_response(ipc::send(paths, &command)?)
}

fn print_response(response: ControlResponse) -> Result<()> {
    if !response.ok {
        bail!(
            response
                .error
                .unwrap_or_else(|| "unbekannter Fehler".into())
        );
    }
    if let Some(text) = response.text {
        println!("{text}");
        return Ok(());
    }
    if let Some(state) = response.state {
        if let Some(pairing) = state.pairing {
            println!("{}", pairing.uri);
        } else {
            println!("ok");
        }
    } else {
        println!("ok");
    }
    Ok(())
}

fn stop(paths: &Paths) -> Result<()> {
    match ipc::send(paths, &Command::Disable) {
        Ok(response) => print_response(response),
        Err(_) => {
            // Kein Daemon: wenigstens die Anzeige ehrlich auf "aus" setzen.
            let mut state = State::load(paths);
            state.active = false;
            state.transfers.clear();
            state.pairing = None;
            state.save(paths)?;
            let _ = std::fs::remove_file(&paths.socket);
            let _ = std::fs::remove_file(&paths.pid);
            println!("ok");
            Ok(())
        }
    }
}

fn ensure_daemon(paths: &Paths) -> Result<()> {
    if ipc::send(paths, &Command::Status).is_ok() {
        return Ok(());
    }

    let daemon = daemon_path()?;
    if !daemon.exists() {
        bail!("hypr-connectd nicht gefunden: {}", daemon.display());
    }

    let log = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&paths.log)
        .context("Daemon-Log oeffnen")?;
    let log_err = log.try_clone()?;

    let mut process = Process::new(&daemon);
    process
        .stdin(Stdio::null())
        .stdout(Stdio::from(log))
        .stderr(Stdio::from(log_err));
    unsafe {
        process.pre_exec(|| {
            libc::setsid();
            Ok(())
        });
    }
    let mut child = process.spawn().context("Daemon starten")?;

    let deadline = Instant::now() + Duration::from_secs(3);
    while Instant::now() < deadline {
        if ipc::send(paths, &Command::Status).is_ok() {
            return Ok(());
        }
        if let Ok(Some(status)) = child.try_wait() {
            bail!("Daemon wurde sofort beendet: {status}");
        }
        sleep(Duration::from_millis(50));
    }
    bail!("Daemon ist nicht rechtzeitig erreichbar")
}

fn daemon_path() -> Result<PathBuf> {
    Ok(std::env::current_exe()?
        .parent()
        .context("Binary ohne Verzeichnis")?
        .join("hypr-connectd"))
}

fn parse_bool(value: &str) -> Result<bool> {
    match value {
        "on" | "true" | "1" | "yes" | "an" => Ok(true),
        "off" | "false" | "0" | "no" | "aus" => Ok(false),
        other => bail!("erwartet on|off, bekommen: {other}"),
    }
}

fn print_help() {
    println!(
        "hypr-connect — Steuerung des HYPR-Connect-Cores

  hypr-connect ctl status
  hypr-connect ctl start | stop | toggle
  hypr-connect ctl set-mode auto|direct|relay
  hypr-connect ctl set-relay <host:port>
  hypr-connect ctl set-feature files|clipboard|notifications|media on|off
  hypr-connect ctl pair | cancel-pair
  hypr-connect ctl rename <id> <name>
  hypr-connect ctl forget <id>
  hypr-connect ctl permission <id> <key> on|off
  hypr-connect ctl cancel-transfer <id>
  hypr-connect ctl clear-history
  hypr-connect ctl sync-clipboard
  hypr-connect ctl demo
  hypr-connect ctl reset

Der Zustand liegt in ~/.local/state/hypr-connect/state.json."
    );
}
