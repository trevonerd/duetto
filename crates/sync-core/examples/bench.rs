use duetto_core::*;
fn main() {
    let mut room = Room::new(1);
    room.bind(1, 1, 0).unwrap();
    let start = std::time::Instant::now();
    for n in 1..=1_000_000 {
        let phase = if n % 2 == 1 { Phase::Begin } else { Phase::End };
        let e = Gesture {
            epoch: 1,
            target: 1,
            generation: 1,
            counter: n,
            touch: n - (n % 2 == 0) as u64,
            phase,
            value: n as u32,
        };
        std::hint::black_box(room.submit(Peer::Host, n, e).unwrap());
    }
    assert_eq!(room.seq(), 1_000_000);
    println!(
        "1,000,000 ordered in-memory operations in {:?}. No Live, disk, IPC or network.",
        start.elapsed()
    );
}
