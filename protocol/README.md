# Duetto protocol draft 1

Only the gesture body validator and host ordering model exist. All framing, identity, persistence, reconnect, media and ACK work is specified for implementation. A peer can never supply its own author role or the host's monotonic clock.

## Channels

- Local IPC uses a 4-byte unsigned big-endian byte count followed by 1–16384 bytes of UTF-8 JSON. Bound length before allocation. Reject duplicate keys, unknown versions and unexpected fields. Disconnect on repeated violations. Use a connection deadline and partial-frame tests. The sample body in gesture.json is a fixture, not a credential.
- One reliable ordered proposal stream per authenticated sender carries begin, update and end. Use monotonically increasing counters across all targets for that sender. Coalesce before assigning counters. No concurrent senders may share a counter namespace. Never send integer identifiers through a floating-point JSON parser. Use integer-preserving codecs or decimal strings in any separate UI DTO.
- Reliable ordered commits have a single room sequence. A separate disposable channel can later carry cursor and playhead previews. It may never change durable state. Separate media into bounded frames under negotiated message limits. Data channels share congestion. Yield to control under pressure.

## Lifecycle

1. HELLO exchanges protocol range, peer identity binding, room epoch, last agreed revision, Live build and supported operations. Refuse incompatible major versions. A room code locates an invitation. Verify credentials and consent before sending a manifest.
2. SNAPSHOT contains project ID, revision, commit high-water mark, object generations, asset manifest and capability intersection. Stage and verify all required dependencies. Buffer newer commits with a fixed memory cap, restarting snapshot if exceeded. READY confirms successful binding.
3. PROPOSE carries exactly the fields of gesture.json for a parameter. Numbers are unsigned 64-bit, except value in 0..1000000. Phase is begin, update or end. Map units against the observed min and max. Reject discrete, read-only, automated or mapped controls until a tested adapter exists.
4. Bind only trusted baseline targets. A begin has touch equal to its positive counter. Every subsequent update or end names that touch. The first valid begin acquires the target for 750 ms of host monotonic time. Each accepted update renews it. End clears it. End an idle gesture after 120 ms where no hardware touch boundary is available. If connectivity stalls, a new begin is required after expiry. Rebind requires a strictly newer generation. Start a new room epoch before counters wrap.
5. The host emits COMMIT(epoch, seq, verified author, gesture) or REJECT(reason, target, authoritative value). A contested valid proposal consumes its counter. A duplicate request must never reapply. The current model rejects replays. The future durable layer should return the stored receipt for an exact retry. Conflicting bytes under one counter require disconnect and reconciliation.
6. Apply contiguous commits only. Register an expected callback keyed by generation, target and commit before writing. Ignore one matching echo within a narrow deadline, then read the actual value. ACK includes seq, status and read-back. On mismatch retry one reconciliation, then pause that object. ACK is evidence of application. A transport send is not.
7. RESUME carries epoch, baseline digest and last applied sequence. Supply the missing contiguous suffix or a fresh snapshot. Persist counter watermarks for the epoch. Treat abandoned leases as expired after a restart. Never reuse an epoch after losing state. Offline edits are explicitly merged against an ancestor, never replayed as unqualified writes.

## Reference trace

Start epoch 7 and bind target 10 generation 1. Guest sends gesture.json at time 0 and receives sequence 1. Host proposes begin counter 1 at 5 ms and receives Busy. Guest sends end counter 2 with touch 1 at 20 ms and receives sequence 2. Host begins counter 2 with touch 2 at 30 ms and receives sequence 3. Replaying the first guest packet must not emit sequence 4. In a separate run, drop the guest end and verify that the host can acquire at 750 ms.

## Required failure tests

Exercise split length headers, grouped frames, invalid UTF-8, recursive JSON, huge counters, duplicate keys, unsupported operations, clock reversal, actor impersonation, expired invitations, late ACK, delivery after rebind, journal full, sequence gaps, crash before ACK, stale snapshots and control starvation during media traffic. Keep protocol logs free of source content and identity secrets.
