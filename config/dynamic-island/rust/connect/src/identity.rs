use anyhow::{Context, Result, bail};
use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use ed25519_dalek::{Signature, Signer, SigningKey, VerifyingKey};
use rand_core::OsRng;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;

use crate::paths::{Paths, set_mode, write_atomic};

const IDENTITY_VERSION: u32 = 1;

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct IdentityFile {
    version: u32,
    public_key: String,
    secret_key: String,
}

/// Lokale Geraeteidentitaet. Der private Schluessel verlaesst den Rechner
/// nicht; veroeffentlicht werden nur Public Key, ID und Fingerprint.
pub struct Identity {
    signing: SigningKey,
    pub id: String,
    pub fingerprint: String,
    pub public_key: Vec<u8>,
}

impl Identity {
    pub fn load_or_create(paths: &Paths) -> Result<Self> {
        if paths.identity.exists() {
            let bytes = fs::read(&paths.identity)?;
            let file: IdentityFile =
                serde_json::from_slice(&bytes).context("identity.json ist unlesbar")?;
            if file.version != IDENTITY_VERSION {
                bail!("unbekannte Identitaetsversion {}", file.version);
            }
            let secret = BASE64
                .decode(file.secret_key.as_bytes())
                .context("secretKey ist kein Base64")?;
            let secret: [u8; 32] = secret
                .try_into()
                .map_err(|_| anyhow::anyhow!("secretKey hat falsche Laenge"))?;
            let signing = SigningKey::from_bytes(&secret);
            let public = BASE64
                .decode(file.public_key.as_bytes())
                .context("publicKey ist kein Base64")?;
            if public != signing.verifying_key().to_bytes() {
                bail!("identity.json passt nicht zum privaten Schluessel");
            }
            Ok(Self::from_signing_key(signing))
        } else {
            let mut rng = OsRng;
            let signing = SigningKey::generate(&mut rng);
            let file = IdentityFile {
                version: IDENTITY_VERSION,
                public_key: BASE64.encode(signing.verifying_key().to_bytes()),
                secret_key: BASE64.encode(signing.to_bytes()),
            };
            let bytes = serde_json::to_vec_pretty(&file)?;
            write_atomic(&paths.identity, &bytes, 0o600)?;
            set_mode(&paths.identity, 0o600)?;
            Ok(Self::from_signing_key(signing))
        }
    }

    fn from_signing_key(signing: SigningKey) -> Self {
        let public_key = signing.verifying_key().to_bytes().to_vec();
        let digest = Sha256::digest(&public_key);
        let id = digest[..6]
            .iter()
            .map(|byte| format!("{byte:02x}"))
            .collect::<String>();
        let fingerprint = digest[..16]
            .iter()
            .map(|byte| format!("{byte:02X}"))
            .collect::<Vec<_>>()
            .join(":");

        Self {
            signing,
            id,
            fingerprint,
            public_key,
        }
    }

    pub fn sign(&self, message: &[u8]) -> Signature {
        self.signing.sign(message)
    }

    pub fn verify(&self, message: &[u8], signature: &Signature) -> bool {
        self.signing
            .verifying_key()
            .verify_strict(message, signature)
            .is_ok()
    }

    pub fn verifying_key(&self) -> VerifyingKey {
        self.signing.verifying_key()
    }

    pub fn hostname() -> String {
        std::fs::read_to_string("/proc/sys/kernel/hostname")
            .map(|name| name.trim().to_string())
            .ok()
            .filter(|name| !name.is_empty())
            .or_else(|| std::env::var("HOSTNAME").ok())
            .unwrap_or_else(|| "linux".into())
    }
}
