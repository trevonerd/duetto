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

## 0.2.0 remote checks

The 0.1.0 baseline passed on the development branch before the transport changes. The first 0.2.0 build failed to compile because Network.framework callbacks did not carry Swift main actor isolation. The callbacks now dispatch to the main queue explicitly.

Run the Swift tests with DUETTO_HOST_BINARY set as shown in DEPENDENCIES.md. TunnelTests starts the Rust process, tries a bad PSK with an otherwise valid guest credential, joins through a TLS connection, edits the dial, then keeps the guest panel connected while two Python Session instances drive mock parameters in both directions. The guest adapter uses the same forward as the guest panel over a second stream. Teardown must disconnect the panel. LiveInstallerTests use a temporary library and verify repeated installation, rejection of modified files, symbolic links and a Live restart during staging.

This test uses real TCP and TLS endpoints on one runner with a loopback address in place of the VPN. It cannot confirm Tailscale routing, physical Mac firewall prompts, actual control surface availability or any WAN latency. The two-studio run in QUICKSTART and the hardware procedure remain required. Do not mark the two-Mac acceptance rows as passed.

On the Intel macOS runner the TLS and invitation tests passed, including bad-key rejection and both adapter directions. The first installer test run rejected the system /var alias in the temporary fixture. The installer now spells out the fixed macOS /private/var and /private/tmp prefixes before the descriptor-relative walk. Symlink checks remain enabled for all components.
