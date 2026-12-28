//! Strict incoming frame bodies. Peer identity belongs to the socket, never to an edit.
use duetto_core::{Gesture, Peer, Phase};
use serde::Deserialize;
use std::io;

pub const MAX_BODY: usize = 16_384;
pub const TARGET: u64 = 10;
pub const GENERATION: u64 = 1;

pub fn parse<'a, T: Deserialize<'a>>(data: &'a [u8]) -> io::Result<T> {
    // A derived struct may also deserialize a sequence of values. Only accept objects.
    if data.iter().find(|c| !c.is_ascii_whitespace()) != Some(&b'{') {
        return Err(io::ErrorKind::InvalidData.into());
    }
    serde_json::from_slice(data).map_err(|_| io::ErrorKind::InvalidData.into())
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Config {
    pub epoch: u64,
    host: String,
    guest: String,
}

impl Config {
    pub fn valid(&self) -> bool {
        self.host != self.guest
            && [&self.host, &self.guest].iter().all(|secret| {
                secret.len() == 64
                    && secret
                        .bytes()
                        .all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
            })
    }

    pub fn authenticate(&self, data: &[u8]) -> Option<Identity> {
        let hello: Hello = parse(data).ok()?;
        let (peer, secret) = match hello.role.as_str() {
            "host" => (Peer::Host, &self.host),
            "guest" => (Peer::Guest, &self.guest),
            _ => return None,
        };
        let live = match hello.client.as_str() {
            "live" => true,
            "panel" => false,
            _ => return None,
        };
        (hello.kind == "hello" && hello.v == 1 && secret == &hello.token)
            .then_some(Identity { peer, live })
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Hello {
    #[serde(rename = "type")]
    kind: String,
    v: u8,
    role: String,
    token: String,
    client: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Identity {
    pub peer: Peer,
    pub live: bool,
}

pub fn role(peer: Peer) -> &'static str {
    match peer {
        Peer::Host => "host",
        Peer::Guest => "guest",
    }
}

#[derive(Deserialize)]
#[serde(untagged)]
pub enum Message {
    Edit(Edit),
    Control(Control),
}

#[derive(Deserialize)]
#[serde(tag = "type", rename_all = "lowercase", deny_unknown_fields)]
pub enum Control {
    Sync {},
    Ack { seq: u64, value: u32 },
}

#[derive(Deserialize, serde::Serialize)]
#[serde(deny_unknown_fields)]
pub struct Edit {
    pub v: u8,
    pub epoch: u64,
    pub target: u64,
    pub generation: u64,
    pub counter: u64,
    pub touch: u64,
    pub phase: String,
    pub value: u32,
}

impl Edit {
    pub fn gesture(&self) -> Option<Gesture> {
        if self.v != 1 {
            return None;
        }
        let phase = match self.phase.as_str() {
            "begin" => Phase::Begin,
            "update" => Phase::Update,
            "end" => Phase::End,
            _ => return None,
        };
        Some(Gesture {
            epoch: self.epoch,
            target: self.target,
            generation: self.generation,
            counter: self.counter,
            touch: self.touch,
            phase,
            value: self.value,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn golden_gesture_and_strict_objects() {
        let text = include_str!("../../../protocol/gesture.json");
        let Message::Edit(edit) = parse::<Message>(text.as_bytes()).unwrap() else {
            panic!("expected edit")
        };
        let op = edit.gesture().unwrap();
        assert_eq!(
            (op.target, op.generation, op.value),
            (TARGET, GENERATION, 680000)
        );
        for invalid in [
            text.replace("\"epoch\":7", "\"epoch\":7,\"epoch\":7"),
            text.replace("\"epoch\":7", "\"epoch\":7,\"role\":\"host\""),
            text.replace("680000", "1.5"),
            text.replace("680000", "true"),
            text.replace("680000", "-1"),
            text.replace("680000", "18446744073709551616"),
            "[1,7,10,1,1,1,\"begin\",680000]".into(),
            r#"{"type":"sync","unexpected":true}"#.into(),
            r#"{"type":"ack","seq":5,"seq":1,"value":10}"#.into(),
        ] {
            assert!(parse::<Message>(invalid.as_bytes()).is_err(), "{invalid}");
        }
        assert!(parse::<Message>(b"{\xff}").is_err());
    }
}
