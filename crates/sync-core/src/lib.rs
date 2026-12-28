//! Deterministic two-person gesture sequencer. No transport, UI or Live calls.
#![forbid(unsafe_code)]
use std::collections::BTreeMap;

pub const MAX_TARGETS: usize = 4096;
pub const LEASE_MS: u64 = 750;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Peer {
    Host,
    Guest,
}
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Begin,
    Update,
    End,
}
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct Gesture {
    pub epoch: u64,
    pub target: u64,
    pub generation: u64,
    pub counter: u64,
    pub touch: u64,
    pub phase: Phase,
    /// Normalized millionths. The adapter owns conversion to Live-native units.
    pub value: u32,
}
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct Commit {
    pub seq: u64,
    pub author: Peer,
    pub op: Gesture,
}
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Reject {
    Epoch,
    Target,
    Generation,
    Range,
    Replay,
    Busy,
    Lease,
    Clock,
    Capacity,
    Exhausted,
}
#[derive(Clone, Copy, Debug)]
struct Lease {
    owner: Peer,
    touch: u64,
    expires: u64,
}
#[derive(Debug)]
struct Slot {
    generation: u64,
    value: u32,
    lease: Option<Lease>,
}

#[derive(Debug)]
pub struct Room {
    epoch: u64,
    seq: u64,
    time: u64,
    seen: [u64; 2],
    slots: BTreeMap<u64, Slot>,
}

impl Room {
    pub fn new(epoch: u64) -> Self {
        Self {
            epoch,
            seq: 0,
            time: 0,
            seen: [0; 2],
            slots: BTreeMap::new(),
        }
    }
    /// Trusted baseline operation. Rebinding requires a greater generation.
    pub fn bind(&mut self, id: u64, generation: u64, value: u32) -> Result<(), Reject> {
        if value > 1_000_000 {
            return Err(Reject::Range);
        }
        match self.slots.get(&id) {
            Some(s) if generation <= s.generation => return Err(Reject::Generation),
            None if self.slots.len() >= MAX_TARGETS => return Err(Reject::Capacity),
            _ => {}
        }
        self.slots.insert(
            id,
            Slot {
                generation,
                value,
                lease: None,
            },
        );
        Ok(())
    }
    pub fn value(&self, id: u64) -> Option<u32> {
        self.slots.get(&id).map(|s| s.value)
    }
    pub fn seq(&self) -> u64 {
        self.seq
    }
    /// High-water counter including valid but contested attempts.
    pub fn counter(&self, author: Peer) -> u64 {
        self.seen[author as usize]
    }
    /// Use one reliable ordered stream per peer. Peer and time come from the
    /// trusted host, never from a proposal. A valid but contested attempt
    /// consumes its counter so it cannot be replayed after lease expiry.
    pub fn submit(&mut self, author: Peer, now: u64, op: Gesture) -> Result<Commit, Reject> {
        if now < self.time {
            return Err(Reject::Clock);
        }
        if op.epoch != self.epoch {
            return Err(Reject::Epoch);
        }
        if op.value > 1_000_000 || op.touch == 0 || op.touch > op.counter {
            return Err(Reject::Range);
        }
        let slot = self.slots.get_mut(&op.target).ok_or(Reject::Target)?;
        if op.generation != slot.generation {
            return Err(Reject::Generation);
        }
        let seen = &mut self.seen[author as usize];
        if op.counter <= *seen {
            return Err(Reject::Replay);
        }
        let seq = self.seq.checked_add(1).ok_or(Reject::Exhausted)?;
        let expires = now.checked_add(LEASE_MS).ok_or(Reject::Exhausted)?;
        *seen = op.counter;
        self.time = now;
        let active = slot.lease.filter(|l| l.expires > now);
        match op.phase {
            Phase::Begin => {
                if op.touch != op.counter {
                    return Err(Reject::Lease);
                }
                if active.is_some() {
                    return Err(Reject::Busy);
                }
            }
            Phase::Update | Phase::End => {
                if !active.is_some_and(|l| l.owner == author && l.touch == op.touch) {
                    return Err(Reject::Lease);
                }
            }
        }
        slot.lease = if op.phase == Phase::End {
            None
        } else {
            Some(Lease {
                owner: author,
                touch: op.touch,
                expires,
            })
        };
        slot.value = op.value;
        self.seq = seq;
        Ok(Commit { seq, author, op })
    }
}
