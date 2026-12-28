//! Nonblocking TCP framing. A slow peer cannot stall the other Mac.
use crate::wire::{Identity, MAX_BODY};
use serde_json::Value;
use std::collections::VecDeque;
use std::io::{self, Read, Write};
use std::net::TcpStream;
use std::time::{Duration, Instant};

const DEADLINE: Duration = Duration::from_secs(3);
const MAX_PENDING: usize = 64;

pub fn encode(message: &Value) -> Vec<u8> {
    let mut result = vec![0; 4];
    serde_json::to_writer(&mut result, message).expect("host emits JSON values");
    let len = result.len() - 4;
    assert!((1..=MAX_BODY).contains(&len));
    result[..4].copy_from_slice(&(len as u32).to_be_bytes());
    result
}

pub struct Client {
    pub id: Option<Identity>,
    socket: TcpStream,
    input: Vec<u8>,
    read: usize,
    deadline: Option<Instant>,
    queue: VecDeque<Vec<u8>>,
    written: usize,
    last_progress: Instant,
    pub closed: bool,
}

impl Client {
    pub fn new(socket: TcpStream) -> io::Result<Self> {
        socket.set_nonblocking(true)?;
        socket.set_nodelay(true)?;
        let now = Instant::now();
        Ok(Self {
            id: None,
            socket,
            input: vec![0; 4],
            read: 0,
            deadline: Some(now + DEADLINE),
            queue: VecDeque::new(),
            written: 0,
            last_progress: now,
            closed: false,
        })
    }

    /// The frame length is checked before any allocation proportional to it.
    /// Keep a deadline across fragments, including slow, incomplete headers.
    pub fn receive(&mut self, now: Instant) -> io::Result<Option<Vec<u8>>> {
        if self.deadline.is_some_and(|d| now >= d) {
            return Err(io::ErrorKind::TimedOut.into());
        }
        loop {
            match self.socket.read(&mut self.input[self.read..]) {
                Ok(0) => return Err(io::ErrorKind::UnexpectedEof.into()),
                Ok(n) => self.read += n,
                Err(e)
                    if matches!(
                        e.kind(),
                        io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
                    ) =>
                {
                    return Ok(None);
                }
                Err(e) => return Err(e),
            }
            self.deadline.get_or_insert(now + DEADLINE);
            if self.read < self.input.len() {
                return Ok(None);
            }
            self.read = 0;
            if self.input.len() == 4 {
                let len = u32::from_be_bytes(self.input[..4].try_into().unwrap()) as usize;
                if !(1..=MAX_BODY).contains(&len) {
                    return Err(io::ErrorKind::InvalidData.into());
                }
                self.input.resize(len + 4, 0);
                self.read = 4;
            } else {
                self.deadline = None;
                let body = self.input.split_off(4);
                return Ok(Some(body));
            }
        }
    }

    pub fn send(&mut self, frame: &[u8]) {
        if self.queue.len() >= MAX_PENDING {
            // The client must reconnect for a snapshot. Never silently skip a commit.
            self.closed = true;
            return;
        }
        if self.queue.is_empty() {
            self.last_progress = Instant::now();
        }
        self.queue.push_back(frame.to_vec());
    }

    pub fn flush(&mut self) {
        while let Some(frame) = self.queue.front() {
            if self.last_progress.elapsed() > DEADLINE {
                self.closed = true;
                return;
            }
            match self.socket.write(&frame[self.written..]) {
                Ok(n) if n > 0 => {
                    self.last_progress = Instant::now();
                    self.written += n;
                    if self.written == frame.len() {
                        self.queue.pop_front();
                        self.written = 0;
                    }
                }
                Err(e)
                    if matches!(
                        e.kind(),
                        io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
                    ) =>
                {
                    return;
                }
                _ => {
                    self.closed = true;
                    return;
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::{Ipv4Addr, TcpListener};

    fn pair() -> (Client, TcpStream) {
        let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
        let other = TcpStream::connect(listener.local_addr().unwrap()).unwrap();
        let (socket, _) = listener.accept().unwrap();
        (Client::new(socket).unwrap(), other)
    }

    #[test]
    fn idle_session_is_allowed_but_incomplete_frames_expire() {
        let (mut client, mut other) = pair();
        let now = Instant::now();
        assert_eq!(
            client.receive(now + DEADLINE).unwrap_err().kind(),
            io::ErrorKind::TimedOut
        );
        // After handshake, no deadline is in effect until a frame starts arriving.
        client.deadline = None;
        assert!(client.receive(now + DEADLINE).unwrap().is_none());
        other.write_all(&[0, 0]).unwrap();
        while client.read == 0 {
            assert!(now.elapsed() < Duration::from_secs(2));
            assert!(client.receive(now).unwrap().is_none());
            std::thread::yield_now();
        }
        assert_eq!(
            client.receive(now + DEADLINE).unwrap_err().kind(),
            io::ErrorKind::TimedOut
        );
    }

    #[test]
    fn queue_overflow_closes_instead_of_skipping_a_message() {
        let (mut client, _other) = pair();
        for _ in 0..MAX_PENDING {
            client.send(b"queued");
        }
        assert!(!client.closed);
        client.send(b"excess");
        assert!(client.closed);
        assert_eq!(client.queue.len(), MAX_PENDING);
    }
}
