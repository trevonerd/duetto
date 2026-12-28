# Parameter Lab · local preflight

The trial uses a real Rust host process. The host and guest sockets are independent. The Python harness drives both sockets and two in-memory device doubles on a Linux x86_64 machine. The second stage instantiates the same Python Session class used by the Control Surface. It supplies test objects in place of Live.

## Reproduce

Run `cargo fetch --locked` once after installing the pinned toolchain. Run `python3 scripts/check.py`, `cargo test --release --workspace --locked --offline` and `python3 scripts/rehearsal.py` from the checkout. The tests need permission to bind a local loopback port. No external service is contacted by the rehearsal.

| Scenario | Observed in the fixture |
| --- | --- |
| First edit and contention | Valid guest begins, competing host touch rejected. The guest releases it. |
| 100 gestures from each role | 600 additional ordered operations. Both reported 383617 millionths at sequence 602. |
| Missed commit | Guest detected the gap, requested a new snapshot and returned to 400000 at sequence 604. |
| Host restart | Old credentials and a stale epoch were rejected. There is no journal recovery. |
| Two Python sessions | Both started at 60.0 in the mock 10–110 range. The host moved to 85.0, then the guest to 26.0. Both agreed and the sequence stopped advancing after release. |
| Probe enabled | The matching panel could observe but could not submit an edit. |
| Safety regression cases | Two matching filters, Session recording and silent idle drift each reproduced a failure before the fix. All now stop the affected probe or refuse the write. |

## Blocked hardware evidence

M2 and M3 need a disposable Live 12 installation and a second Mac for full acceptance. Record the exact builds, parameter identifiers, original values and normalized read-backs following LIVE_PROBE.md. Test one Mac per role, then switch. No row in the product acceptance ledger is promoted on the basis of a mock. Timing from localhost does not establish real Live performance, audio quality or wide-area latency.
