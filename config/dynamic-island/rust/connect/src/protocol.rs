//! Protokollhuelle. Alle Nachrichten sind versioniert und tragen `msg_id`,
//! Session-Nonce und Zaehler. Der Relay sieht nur diese Huelle.

use anyhow::{Context, Result};
use prost::Message;

pub mod pb {
    include!(concat!(env!("OUT_DIR"), "/hypr_connect.v1.rs"));
}

pub const PROTOCOL_VERSION: u32 = 1;
pub const ALPN: &[u8] = b"hypr-connect/1";
pub const DEFAULT_PORT: u16 = 47100;

/// Baut eine Huelle mit Pflicht-Metadaten. `counter` muss pro Session streng
/// monoton steigen; die Gegenseite verwirft Wiederholungen.
pub fn envelope(
    msg_id: impl Into<String>,
    session_nonce: Vec<u8>,
    counter: u64,
    payload: pb::envelope::Payload,
) -> pb::Envelope {
    pb::Envelope {
        version: PROTOCOL_VERSION,
        msg_id: msg_id.into(),
        session_nonce,
        counter,
        payload: Some(payload),
    }
}

pub fn encode(envelope: &pb::Envelope) -> Vec<u8> {
    envelope.encode_to_vec()
}

pub fn decode(bytes: &[u8]) -> Result<pb::Envelope> {
    pb::Envelope::decode(bytes).context("Protobuf-Nachricht ist unlesbar")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hello_roundtrip() {
        let hello = pb::Hello {
            device_id: "abc123".into(),
            device_name: "Test".into(),
            public_key: vec![1, 2, 3],
            app_version: "0.3.0".into(),
            features: vec!["clipboard".into()],
        };
        let message = envelope("msg-1", vec![9; 16], 1, pb::envelope::Payload::Hello(hello));
        let decoded = decode(&encode(&message)).expect("decode");
        assert_eq!(decoded.msg_id, "msg-1");
        assert_eq!(decoded.counter, 1);
        match decoded.payload {
            Some(pb::envelope::Payload::Hello(hello)) => {
                assert_eq!(hello.device_id, "abc123");
            }
            _ => panic!("falscher Payload"),
        }
    }

    #[test]
    fn rejects_garbage() {
        assert!(decode(&[0xff, 0x00, 0x13]).is_err());
    }
}
