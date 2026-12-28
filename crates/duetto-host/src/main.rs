//! An ephemeral, local-only room for a single explicitly mapped parameter.
//! Secrets are supplied on stdin and never appear in argv, stdout or diagnostics.
#![forbid(unsafe_code)]
mod client;
mod wire;

use client::{Client, encode};
use duetto_core::{Peer, Room};
use serde_json::{Value, json};
use std::io::{self, BufRead, Read, Write};
use std::net::{Ipv4Addr, TcpListener};
use std::sync::mpsc;
use std::time::{Duration, Instant};
use wire::{Config, Control, GENERATION, Identity, Message, TARGET, parse, role};

const MAX_SOCKETS: usize = 8;
const BASELINE: u32 = 500_000;

struct Server {
    config: Config,
    room: Room,
    clients: Vec<Client>,
    start: Instant,
}

impl Server {
    fn new(config: Config) -> Self {
        let mut room = Room::new(config.epoch);
        room.bind(TARGET, GENERATION, BASELINE)
            .expect("valid static target");
        Self {
            config,
            room,
            clients: Vec::new(),
            start: Instant::now(),
        }
    }

    fn connected(&self, id: Identity) -> bool {
        self.clients.iter().any(|c| !c.closed && c.id == Some(id))
    }

    fn state(&self) -> Value {
        let live = |peer| self.connected(Identity { peer, live: true });
        let present = |peer| live(peer) || self.connected(Identity { peer, live: false });
        json!({
            "type":"state","seq":self.room.seq(),"epoch":self.config.epoch,
            "value":self.room.value(TARGET),"host":present(Peer::Host),"guest":present(Peer::Guest),
            "host_live":live(Peer::Host),"guest_live":live(Peer::Guest),
            "host_counter":self.room.counter(Peer::Host),"guest_counter":self.room.counter(Peer::Guest)
        })
    }

    fn broadcast(&mut self, data: Value) {
        let frame = encode(&data);
        for c in &mut self.clients {
            if c.id.is_some() && !c.closed {
                c.send(&frame);
            }
        }
    }

    fn reject(&mut self, index: usize, peer: Peer, reason: &str) {
        self.clients[index].send(&encode(&json!({
            "type":"reject","reason":reason,"seq":self.room.seq(),
            "value":self.room.value(TARGET),"counter":self.room.counter(peer)
        })));
    }

    fn dispatch(&mut self, index: usize, body: &[u8]) -> Option<()> {
        let Some(id) = self.clients[index].id else {
            let id = self.config.authenticate(body)?;
            if self.connected(id) {
                return None;
            }
            self.clients[index].id = Some(id);
            self.broadcast(self.state());
            return Some(());
        };
        match parse::<Message>(body).ok()? {
            Message::Edit(edit) => {
                let op = edit.gesture()?;
                if !id.live
                    && self.connected(Identity {
                        peer: id.peer,
                        live: true,
                    })
                {
                    self.reject(index, id.peer, "ReadOnly");
                    return Some(());
                }
                let now = self.start.elapsed().as_millis() as u64;
                match self.room.submit(id.peer, now, op) {
                    Ok(commit) => self.broadcast(json!({
                        "type": "commit",
                        "seq": commit.seq,
                        "author": role(id.peer),
                        "op": edit,
                    })),
                    Err(reason) => self.reject(index, id.peer, &format!("{reason:?}")),
                }
            }
            Message::Control(Control::Sync {}) => {
                let frame = encode(&self.state());
                self.clients[index].send(&frame);
            }
            Message::Control(Control::Ack { seq, value }) => {
                if seq > self.room.seq() || value > 1_000_000 {
                    return None;
                }
                self.broadcast(json!({
                    "type":"ack","role":role(id.peer),"client":if id.live {"live"}else{"panel"},
                    "seq":seq,"value":value
                }))
            }
        }
        Some(())
    }

    fn run(&mut self, listener: TcpListener, stop: mpsc::Receiver<()>) -> io::Result<()> {
        while matches!(stop.try_recv(), Err(mpsc::TryRecvError::Empty)) {
            // One accept and one frame per socket per tick bound work fairly.
            match listener.accept() {
                Ok((socket, _)) if self.clients.len() < MAX_SOCKETS => {
                    if let Ok(client) = Client::new(socket) {
                        self.clients.push(client)
                    }
                }
                Ok(_) => {}
                Err(e)
                    if matches!(
                        e.kind(),
                        io::ErrorKind::WouldBlock
                            | io::ErrorKind::Interrupted
                            | io::ErrorKind::ConnectionAborted
                    ) => {}
                Err(e) => return Err(e),
            }
            let mut active = false;
            for index in 0..self.clients.len() {
                if self.clients[index].closed {
                    continue;
                }
                let keep = match self.clients[index].receive(Instant::now()) {
                    Err(_) => false,
                    Ok(None) => true,
                    Ok(Some(body)) => {
                        active = true;
                        self.dispatch(index, &body).is_some()
                    }
                };
                if !keep {
                    self.clients[index].closed = true;
                }
            }
            for c in &mut self.clients {
                if !c.closed {
                    c.flush();
                }
            }
            let changed = self.clients.iter().any(|c| c.closed && c.id.is_some());
            self.clients.retain(|c| !c.closed);
            if changed {
                self.broadcast(self.state());
            }
            let pause = if active {
                Duration::from_micros(250)
            } else if self.clients.is_empty() {
                Duration::from_millis(12)
            } else {
                Duration::from_millis(3)
            };
            std::thread::sleep(pause);
        }
        Ok(())
    }
}

fn main() -> io::Result<()> {
    let port = match std::env::args().skip(1).collect::<Vec<_>>().as_slice() {
        [] => 0,
        [flag, port] if flag == "--port" => port
            .parse::<u16>()
            .map_err(|_| io::ErrorKind::InvalidInput)?,
        _ => return Err(io::Error::other("usage: duetto-host [--port N]")),
    };
    let input = io::stdin();
    let mut line = Vec::new();
    input.lock().take(1025).read_until(b'\n', &mut line)?;
    if line.len() > 1024 || line.last() != Some(&b'\n') {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let config: Config = parse(&line)?;
    if !config.valid() {
        return Err(io::ErrorKind::InvalidData.into());
    }
    drop(line);
    let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, port))?;
    listener.set_nonblocking(true)?;
    let (sender, stop) = mpsc::channel();
    std::thread::spawn(move || {
        // EOF, an I/O failure, or additional data all indicate launcher shutdown.
        let _ = input.lock().read(&mut [0u8; 1]);
        let _ = sender.send(());
    });
    println!("{}", json!({"port":listener.local_addr()?.port()}));
    io::stdout().flush()?;
    Server::new(config).run(listener, stop)
}
