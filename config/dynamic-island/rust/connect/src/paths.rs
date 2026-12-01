use std::env;
use std::fs;
use std::io;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};

/// Alle Dateien des Linux-Cores liegen unter dem XDG-State-Verzeichnis.
/// Der Zustand ist bewusst reine Anzeige; Kommandos laufen ueber den Socket.
#[derive(Clone, Debug)]
pub struct Paths {
    pub dir: PathBuf,
    pub state: PathBuf,
    pub identity: PathBuf,
    pub socket: PathBuf,
    pub pid: PathBuf,
    pub log: PathBuf,
}

impl Paths {
    pub fn new() -> io::Result<Self> {
        let base = match env::var_os("XDG_STATE_HOME") {
            Some(value) if !value.is_empty() => PathBuf::from(value),
            _ => {
                let home = env::var_os("HOME")
                    .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "HOME fehlt"))?;
                PathBuf::from(home).join(".local/state")
            }
        };

        let dir = base.join("hypr-connect");
        fs::create_dir_all(&dir)?;
        set_mode(&dir, 0o700)?;

        Ok(Self {
            state: dir.join("state.json"),
            identity: dir.join("identity.json"),
            socket: dir.join("control.sock"),
            pid: dir.join("daemon.pid"),
            log: dir.join("daemon.log"),
            dir,
        })
    }

    pub fn ensure_private(&self) -> io::Result<()> {
        fs::create_dir_all(&self.dir)?;
        set_mode(&self.dir, 0o700)
    }
}

pub fn set_mode(path: &Path, mode: u32) -> io::Result<()> {
    let mut perms = fs::metadata(path)?.permissions();
    perms.set_mode(mode);
    fs::set_permissions(path, perms)
}

/// Schreibt eine Datei atomar: erst temporaer im selben Verzeichnis, dann
/// rename. Damit sieht der FileView-Watcher nie halbe JSON-Dokumente.
pub fn write_atomic(path: &Path, bytes: &[u8], mode: u32) -> io::Result<()> {
    let parent = path
        .parent()
        .ok_or_else(|| io::Error::new(io::ErrorKind::InvalidInput, "Pfad ohne Verzeichnis"))?;
    let tmp = parent.join(format!(
        ".{}.tmp.{}",
        path.file_name()
            .and_then(|name| name.to_str())
            .unwrap_or("state"),
        std::process::id()
    ));

    {
        use std::io::Write;
        let mut file = fs::OpenOptions::new()
            .create(true)
            .truncate(true)
            .write(true)
            .open(&tmp)?;
        file.write_all(bytes)?;
        file.sync_all()?;
    }

    set_mode(&tmp, mode)?;
    fs::rename(&tmp, path)
}

pub fn random_hex(bytes: usize) -> String {
    use rand_core::{OsRng, RngCore};
    let mut buf = vec![0u8; bytes];
    OsRng.fill_bytes(&mut buf);
    buf.iter().map(|byte| format!("{byte:02x}")).collect()
}
