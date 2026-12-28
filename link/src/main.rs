//! Two fixed streams between the guest's private sockets and one local room.
//! No remotely supplied service addresses, commands or filesystem paths.
#![forbid(unsafe_code)]

use iroh::defaults::prod;
use iroh::endpoint::{Connection, QuicTransportConfig, RecvStream, SendStream, presets};
use iroh::{Endpoint, EndpointAddr, EndpointId, RelayMode, RelayUrl, SecretKey};
use serde::Deserialize;
use std::io::{self, BufRead, Read, Write};
use std::net::Ipv4Addr;
use std::time::Duration;
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::oneshot;
use tokio::task::JoinSet;
use tokio::time::timeout;

const ALPN: &[u8] = b"duetto/room/2";
const SETUP: Duration = Duration::from_secs(30);
const STREAMS: usize = 2;
const LOCAL: Ipv4Addr = Ipv4Addr::LOCALHOST;
type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

#[derive(Deserialize)]
#[serde(tag = "role", rename_all = "lowercase", deny_unknown_fields)]
enum Setup {
    Host { port: u16, key: String },
    Guest { id: String, relay: u8, key: String },
}

// Protocol v2 pins the order of the four allowed n0 relay locations.
fn relays() -> [RelayUrl; 4] {
    [
        prod::default_na_east_relay().url,
        prod::default_na_west_relay().url,
        prod::default_eu_relay().url,
        prod::default_ap_relay().url,
    ]
}

fn hex32(text: &str) -> Result<[u8; 32]> {
    if text.len() != 64
        || !text
            .bytes()
            .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
    {
        return Err("invalid key".into());
    }
    let mut out = [0; 32];
    for (i, byte) in out.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&text[i * 2..i * 2 + 2], 16)?;
    }
    Ok(out)
}

fn ready(message: serde_json::Value) -> Result<()> {
    let mut out = io::stdout().lock();
    writeln!(out, "{message}")?;
    out.flush()?;
    Ok(())
}

async fn endpoint(host: bool, key: SecretKey, mode: RelayMode) -> Result<Endpoint> {
    let config = QuicTransportConfig::builder()
        .max_concurrent_bidi_streams((if host { STREAMS as u32 } else { 0 }).into())
        .max_concurrent_uni_streams(0u32.into())
        .build();
    // Minimal avoids the default public PKARR publisher and DNS endpoint lookup.
    let mut builder = Endpoint::builder(presets::Minimal)
        .secret_key(key)
        .relay_mode(mode)
        .transport_config(config);
    if host {
        builder = builder.alpns(vec![ALPN.to_vec()]);
    }
    Ok(builder.bind().await?)
}

async fn bridge(mut local: TcpStream, (mut send, mut receive): (SendStream, RecvStream)) {
    if local.set_nodelay(true).is_err() {
        return;
    }
    let (mut reader, mut writer) = local.split();
    // Frames are already length-bounded in the local protocol. A half-close,
    // error or lost peer ends the entire stream instead of retaining a writer.
    tokio::select! {
        _ = tokio::io::copy(&mut reader, &mut send) => {}
        _ = tokio::io::copy(&mut receive, &mut writer) => {}
    }
    let _ = send.finish();
}

async fn serve(connection: Connection, port: u16) {
    let mut jobs = JoinSet::new();
    loop {
        tokio::select! {
            _ = connection.closed() => break,
            _ = jobs.join_next(), if !jobs.is_empty() => {},
            next = connection.accept_bi(), if jobs.len() < STREAMS => {
                let Ok(pair) = next else { break };
                jobs.spawn(async move {
                    if let Ok(Ok(socket)) = timeout(Duration::from_secs(3), TcpStream::connect((LOCAL,port))).await {
                        bridge(socket, pair).await;
                    }
                });
            }
        }
    }
}

async fn host(endpoint: &Endpoint, allowed: EndpointId, port: u16) -> Result<()> {
    let mut pending: JoinSet<Option<Connection>> = JoinSet::new();
    let mut active = JoinSet::new();
    loop {
        tokio::select! {
            _ = active.join_next(), if !active.is_empty() => {},
            result = pending.join_next(), if !pending.is_empty() => {
                if let Some(Ok(Some(peer))) = result {
                    if peer.remote_id() != allowed || !active.is_empty() {
                        peer.close(1u32.into(), b"unavailable");
                    } else {
                        active.spawn(serve(peer, port));
                    }
                }
            }
            incoming = endpoint.accept() => {
                let Some(incoming) = incoming else { return Err("endpoint closed".into()) };
                if !active.is_empty() || pending.len() >= 4 {
                    incoming.refuse();
                } else {
                    pending.spawn(async move {
                        let handshake = incoming.accept().ok()?;
                        timeout(Duration::from_secs(8), handshake).await.ok()?.ok()
                    });
                }
            }
        }
    }
}

async fn guest(connection: Connection, listener: TcpListener) -> Result<()> {
    let mut jobs = JoinSet::new();
    loop {
        tokio::select! {
            _ = connection.closed() => return Err("room closed".into()),
            _ = jobs.join_next(), if !jobs.is_empty() => {},
            accepted = listener.accept() => {
                let (local, _) = accepted?;
                if jobs.len() < STREAMS {
                    let session = connection.clone();
                    jobs.spawn(async move {
                        if let Ok(Ok(stream)) = timeout(Duration::from_secs(5),session.open_bi()).await {
                            bridge(local, stream).await;
                        }
                    });
                }
            }
        }
    }
}

async fn run(settings: Setup) -> Result<()> {
    match settings {
        Setup::Host { port, key } => {
            if port < 1024 {
                return Err("invalid host port".into());
            }
            let allowed = SecretKey::from_bytes(&hex32(&key)?).public();
            let ep = timeout(SETUP, async {
                let ep = endpoint(true, SecretKey::generate(), RelayMode::Default).await?;
                ep.online().await;
                Ok::<_, Box<dyn std::error::Error + Send + Sync>>(ep)
            })
            .await??;
            let addr = ep.addr();
            let url = addr.relay_urls().next().ok_or("no relay")?;
            let relay = relays()
                .iter()
                .position(|u| u == url)
                .ok_or("unsupported relay")?;
            ready(serde_json::json!({"id":ep.id().to_string(), "relay":relay}))?;
            host(&ep, allowed, port).await
        }
        Setup::Guest { id, relay, key } => {
            let identity = SecretKey::from_bytes(&hex32(&key)?);
            let host_id = EndpointId::from_bytes(&hex32(&id)?)?;
            let relay = relays()
                .get(usize::from(relay))
                .ok_or("unsupported relay")?
                .clone();
            let addr = EndpointAddr::new(host_id).with_relay_url(relay);
            let (_ep, connection) = timeout(SETUP, async {
                let ep = endpoint(false, identity, RelayMode::Default).await?;
                let connection = ep.connect(addr, ALPN).await?;
                Ok::<_, Box<dyn std::error::Error + Send + Sync>>((ep, connection))
            })
            .await??;
            let listener = TcpListener::bind((LOCAL, 0)).await?;
            ready(serde_json::json!({"port":listener.local_addr()?.port()}))?;
            guest(connection, listener).await
        }
    }
}

fn startup(mut input: impl BufRead) -> Result<Setup> {
    let mut line = Vec::new();
    input.by_ref().take(513).read_until(b'\n', &mut line)?;
    if line.len() > 512 || line.last() != Some(&b'\n') {
        return Err("invalid configuration".into());
    }
    Ok(serde_json::from_slice(&line)?)
}

#[tokio::main(worker_threads = 2)]
async fn main() {
    // All credentials travel over private pipes. Only emit a bounded readiness
    // message. Never print networking diagnostics or retain session identities.
    let Ok(settings) = startup(io::stdin().lock()) else {
        std::process::exit(2)
    };
    let (tx, rx) = oneshot::channel();
    std::thread::spawn(move || {
        let _ = io::stdin().read(&mut [0u8; 1]);
        let _ = tx.send(());
    });
    tokio::select! {
        _ = rx => {},
        result = run(settings) => if result.is_err() { std::process::exit(1); }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};

    #[test]
    fn rejects_invalid_startup_and_keys() {
        for s in [
            "a".repeat(63),
            "A".repeat(64),
            "z".repeat(64),
            "é".repeat(32),
        ] {
            assert!(hex32(&s).is_err());
        }
        assert!(
            startup(&b"{\"role\":\"host\",\"port\":1234,\"key\":\"x\",\"extra\":0}\n"[..]).is_err()
        );
        assert!(startup(&[b'a'; 513][..]).is_err());
        assert_eq!(relays().len(), 4);
    }

    #[tokio::test]
    async fn private_pair_rejects_stranger_and_forwards_independent_streams() -> Result<()> {
        timeout(Duration::from_secs(12), async {
            let service = TcpListener::bind((LOCAL, 0)).await?;
            let port = service.local_addr()?.port();
            let key = SecretKey::generate();
            let server = endpoint(true, SecretKey::generate(), RelayMode::Disabled).await?;
            let udp = server
                .bound_sockets()
                .into_iter()
                .find(|s| s.is_ipv4())
                .unwrap()
                .port();
            let addr = EndpointAddr::new(server.id()).with_ip_addr((LOCAL, udp).into());
            let allowed = key.public();
            let task = tokio::spawn(async move { host(&server, allowed, port).await });
            // A different, perfectly valid QUIC identity is still an outsider.
            let other = endpoint(false, SecretKey::generate(), RelayMode::Disabled).await?;
            if let Ok(denied) = other.connect(addr.clone(), ALPN).await {
                denied.closed().await;
            }
            assert!(
                timeout(Duration::from_millis(100), service.accept())
                    .await
                    .is_err()
            );
            let client = endpoint(false, key, RelayMode::Disabled).await?;
            let peer = client.connect(addr, ALPN).await?;
            let listener = TcpListener::bind((LOCAL, 0)).await?;
            let local = listener.local_addr()?;
            let forward = tokio::spawn(guest(peer, listener));
            let mut held = Vec::new();
            for tag in [0x19, 0x24] {
                let mut a = TcpStream::connect(local).await?;
                a.write_all(&[tag; 8193]).await?;
                let (mut b, _) = service.accept().await?;
                let mut data = [0; 8193];
                b.read_exact(&mut data).await?;
                assert_eq!(data, [tag; 8193]);
                b.write_all(&[tag + 1]).await?;
                assert_eq!(a.read_u8().await?, tag + 1);
                held.push((a, b));
            }
            assert_eq!(held.len(), 2);
            forward.abort();
            task.abort();
            Ok::<_, Box<dyn std::error::Error + Send + Sync>>(())
        })
        .await?
    }
}
