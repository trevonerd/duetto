use duetto_core::{Peer::*, Phase::*, *};
fn room() -> Room {
    let mut r = Room::new(7);
    r.bind(10, 1, 0).unwrap();
    r
}
fn event(counter: u64, touch: u64, phase: Phase) -> Gesture {
    Gesture {
        epoch: 7,
        target: 10,
        generation: 1,
        counter,
        touch,
        phase,
        value: 1200,
    }
}
#[test]
fn first_touch_and_explicit_release() {
    let mut r = room();
    assert_eq!(r.submit(Guest, 0, event(1, 1, Begin)).unwrap().seq, 1);
    assert_eq!(r.submit(Host, 5, event(1, 1, Begin)), Err(Reject::Busy));
    assert_eq!(r.submit(Host, 6, event(2, 1, End)), Err(Reject::Lease));
    r.submit(Guest, 10, event(2, 1, End)).unwrap();
    assert_eq!(r.submit(Host, 11, event(1, 1, Begin)), Err(Reject::Replay));
    assert_eq!(r.submit(Host, 12, event(3, 3, Begin)).unwrap().seq, 3);
}
#[test]
fn expiry_is_exact_and_old_updates_are_rejected() {
    let mut r = room();
    r.submit(Host, 0, event(1, 1, Begin)).unwrap();
    r.submit(Host, 10, event(2, 1, Update)).unwrap();
    assert_eq!(
        r.submit(Guest, LEASE_MS, event(1, 1, Begin)),
        Err(Reject::Busy)
    );
    r.submit(Guest, LEASE_MS + 10, event(2, 2, Begin)).unwrap();
    assert_eq!(
        r.submit(Host, LEASE_MS + 11, event(3, 1, End)),
        Err(Reject::Lease)
    );
}
#[test]
fn two_targets_do_not_block_each_other() {
    let mut r = room();
    r.bind(11, 2, 0).unwrap();
    r.submit(Guest, 0, event(1, 1, Begin)).unwrap();
    r.submit(
        Host,
        0,
        Gesture {
            target: 11,
            generation: 2,
            value: 99,
            ..event(1, 1, Begin)
        },
    )
    .unwrap();
    assert_eq!((r.value(10), r.value(11)), (Some(1200), Some(99)))
}
#[test]
fn reject_invalid_and_stale_edits() {
    let mut r = room();
    let op = event(1, 1, Begin);
    for (input, why) in [
        (Gesture { epoch: 8, ..op }, Reject::Epoch),
        (Gesture { target: 20, ..op }, Reject::Target),
        (
            Gesture {
                value: 1_000_001,
                ..op
            },
            Reject::Range,
        ),
        (Gesture { touch: 0, ..op }, Reject::Range),
    ] {
        assert_eq!(r.submit(Guest, 0, input), Err(why));
    }
    r.bind(10, 2, 90).unwrap();
    assert_eq!(r.submit(Guest, 0, op), Err(Reject::Generation));
    assert_eq!(r.bind(10, 2, 0), Err(Reject::Generation));
    assert_eq!((r.seq(), r.value(10)), (0, Some(90)));
}
#[test]
fn clocks_and_capacities_are_bounded() {
    let mut r = Room::new(7);
    for i in 0..MAX_TARGETS {
        r.bind(i as u64, 1, 0).unwrap();
    }
    assert_eq!(r.bind(99999, 1, 0), Err(Reject::Capacity));
    r.submit(Host, 5, event(1, 1, Begin)).unwrap();
    assert_eq!(r.submit(Host, 4, event(2, 1, Update)), Err(Reject::Clock));
    assert_eq!(
        r.submit(Host, u64::MAX, event(2, 1, End)),
        Err(Reject::Exhausted)
    );
}
#[test]
fn replay_twenty_thousand_commits() {
    let mut r = room();
    let mut mirror = 0;
    for i in 1..=10_000 {
        let peer = if i % 2 == 0 { Host } else { Guest };
        let n = i * 2;
        for (counter, phase) in [(n, Begin), (n + 1, End)] {
            let commit = r
                .submit(
                    peer,
                    i,
                    Gesture {
                        value: (counter * 73 % 1_000_001) as u32,
                        ..event(counter, n, phase)
                    },
                )
                .unwrap();
            assert_eq!(commit.seq, counter - 1);
            mirror = commit.op.value;
            assert_eq!(r.submit(peer, i, commit.op), Err(Reject::Replay));
        }
    }
    assert_eq!(r.value(10), Some(mirror));
    assert_eq!(r.seq(), 20_000);
}
