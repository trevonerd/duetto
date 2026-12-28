//! Exercise the real child process and its byte protocol without a Live installation.
use serde_json::{Value, json};
use std::io::{BufRead, BufReader, ErrorKind, Read, Write};
use std::net::TcpStream;
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

const GOLDEN: &str = include_str!("../../../protocol/gesture.json");
struct Host {
    process: Child,
    port: u16,
}

impl Host {
    fn launch() -> Self {
        let mut process = Command::new(env!("CARGO_BIN_EXE_duetto-host"))
            .args(["--port", "0"])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let config = json!({"host":"0".repeat(64),"guest":"1".repeat(64),"epoch":7});
        writeln!(process.stdin.as_mut().unwrap(), "{config}").unwrap();
        let mut line = String::new();
        BufReader::new(process.stdout.take().unwrap())
            .read_line(&mut line)
            .unwrap();
        let announcement: Value = serde_json::from_str(&line).unwrap();
        let port = announcement["port"].as_u64().unwrap().try_into().unwrap();
        assert_eq!(announcement, json!({"port":port}));
        Self { process, port }
    }

    fn socket(&self) -> TcpStream {
        let socket = TcpStream::connect(("127.0.0.1", self.port)).unwrap();
        socket
            .set_read_timeout(Some(Duration::from_secs(5)))
            .unwrap();
        socket
            .set_write_timeout(Some(Duration::from_secs(5)))
            .unwrap();
        socket.set_nodelay(true).unwrap();
        socket
    }

    fn join(&self, role: &str, client: &str) -> TcpStream {
        let mut socket = self.socket();
        let token = if role == "host" { "0" } else { "1" };
        let hello = frame(
            json!({"v":1,"type":"hello","role":role,"client":client,"token":token.repeat(64)}),
        );
        for part in hello.chunks(3) {
            socket.write_all(part).unwrap();
        }
        socket
    }
}

impl Drop for Host {
    fn drop(&mut self) {
        drop(self.process.stdin.take());
        let deadline = Instant::now() + Duration::from_secs(2);
        while Instant::now() < deadline {
            if let Some(status) = self.process.try_wait().unwrap() {
                if !std::thread::panicking() {
                    assert!(status.success())
                }
                return;
            }
            std::thread::sleep(Duration::from_millis(10));
        }
        let _ = self.process.kill();
        let _ = self.process.wait();
        assert!(std::thread::panicking(), "host did not exit on stdin EOF");
    }
}

fn frame(data: Value) -> Vec<u8> {
    let bytes = serde_json::to_vec(&data).unwrap();
    let mut packet = (bytes.len() as u32).to_be_bytes().to_vec();
    packet.extend(bytes);
    packet
}

fn read(client: &mut TcpStream) -> Value {
    let mut len = [0u8; 4];
    client.read_exact(&mut len).unwrap();
    let size = u32::from_be_bytes(len) as usize;
    assert!((1..=16_384).contains(&size));
    let mut body = vec![0u8; size];
    client.read_exact(&mut body).unwrap();
    serde_json::from_slice(&body).unwrap()
}

fn closed(mut client: TcpStream) {
    match client.read(&mut [0u8; 1]) {
        Ok(0) => {}
        Err(e)
            if matches!(
                e.kind(),
                ErrorKind::ConnectionReset | ErrorKind::ConnectionAborted
            ) => {}
        result => panic!("expected a closed socket, got {result:?}"),
    }
}

#[test]
fn rejects_impersonation_duplicate_connections_and_oversized_headers() {
    let host = Host::launch();
    let mut panel = host.join("host", "panel");
    assert_eq!(read(&mut panel)["guest"], false);
    closed(host.join("host", "panel"));
    let mut impostor = host.socket();
    impostor
        .write_all(&frame(
            json!({"v":1,"type":"hello","role":"host","client":"live","token":"1".repeat(64)}),
        ))
        .unwrap();
    closed(impostor);
    for invalid in [0u32, 16_385, u32::MAX] {
        let mut socket = host.socket();
        socket.write_all(&invalid.to_be_bytes()).unwrap();
        closed(socket);
    }
    panel.write_all(&frame(json!({"type":"sync"}))).unwrap();
    assert_eq!(read(&mut panel)["seq"], 0);
    panel
        .write_all(&frame(json!({"type":"ack","seq":10,"value":1})))
        .unwrap();
    closed(panel);
}

#[test]
fn live_takes_priority_commits_and_forwards_readback() {
    let host = Host::launch();
    let mut panel = host.join("host", "panel");
    assert_eq!(read(&mut panel)["host_live"], false);
    let mut live = host.join("host", "live");
    assert_eq!(read(&mut panel)["host_live"], true);
    assert_eq!(read(&mut live)["seq"], 0);
    let mut guest = host.join("guest", "panel");
    let state = read(&mut guest);
    assert_eq!(state, read(&mut live));
    assert_eq!(state, read(&mut panel));
    assert_eq!(
        state,
        json!({"type":"state","seq":0,"epoch":7,"value":500000,"host":true,"guest":true,"host_live":true,"guest_live":false,"host_counter":0,"guest_counter":0})
    );

    let op: Value = serde_json::from_str(GOLDEN).unwrap();
    panel.write_all(&frame(op.clone())).unwrap();
    assert_eq!(
        read(&mut panel),
        json!({"type":"reject","reason":"ReadOnly","counter":0,"seq":0,"value":500000})
    );
    let ack = json!({"type":"ack","seq":1,"value":680000});
    let packets = [frame(op.clone()), frame(ack)].concat();
    live.write_all(&packets).unwrap();
    for client in [&mut panel, &mut live, &mut guest] {
        assert_eq!(
            read(client),
            json!({"type":"commit","seq":1,"author":"host","op":op})
        );
        assert_eq!(
            read(client),
            json!({"type":"ack","role":"host","client":"live","seq":1,"value":680000})
        );
    }

    guest.write_all(&frame(op.clone())).unwrap();
    assert_eq!(
        read(&mut guest),
        json!({"type":"reject","reason":"Busy","counter":1,"seq":1,"value":680000})
    );
    guest.write_all(&frame(op)).unwrap();
    assert_eq!(read(&mut guest)["reason"], "Replay");
    drop(live);
    let state = read(&mut panel);
    assert_eq!(state["host_live"], false);
    assert_eq!(state["host_counter"], 1);
    assert_eq!(state["guest_counter"], 1);
    assert_eq!(state["value"], 680000);
}
