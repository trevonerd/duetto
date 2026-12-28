# Engineering kickoff

M1 is implemented in scripts/rehearsal.py. Run cargo fetch --locked before the first offline build. M2 has a candidate adapter and requires a disposable Live installation for validation. Read QUICKSTART.md and LIVE_PROBE.md. Record real results before expanding the supported controls. The Mac panel is an early piece of M7. Its existence says nothing about Live compatibility.

| Milestone | Build | Exit condition |
|---|---|---|
| M1 • fake pair | Add a Rust command-line host and two fake bridge clients. Read protocol/gesture.json, validate the framed body, submit to Room, deliver the authoritative result to both fakes and compare their read-backs. | One command runs 100 gestures in each direction and checks final equality, contested touches, stale generation, duplicate delivery, missed commit and restart. No external service. |
| M2 • Live probe | Create bridge/Duetto with create_instance, lifecycle and a minimal control-surface adapter. Subscribe to one explicitly identified stock filter. Add an authenticated local endpoint. | Read a manual drag, apply one approved value, confirm it and restore the original. Log capability booleans. Restart Live and confirm no duplicate listeners. |
| M3 • two Macs | Add two authenticated sessions over a trusted LAN or private VPN, operating on identical pre-copied fixtures. Both are allowed to edit. | Pass checks 01 and 25 on separate Macs. Remove the cable during a gesture. A stale release cannot overwrite a later edit. |
| M4 • rooms | Add WebRTC negotiation, verified invites, ICE, TURN fallback, snapshot and journal replay. | Run 31–33 and 36 from two external networks. No ports opened on home routers. |
| M5 • musical objects | Track identity, note-level revisions, Session and Arrangement, tempo, undo and presence. | Run 02–10 and 21–27. Document partial support by Live build. |
| M6 • original media | Staged verified transfers, recording finalisation, rebinding, render cache, revisions and rollback. | Run 11–20, 35 and 40. Reopen offline and recover from disk full and interrupted recording. |
| M7 • product | Compare two UI prototypes. Add installer, accessibility review, voice and diagnostics. | Run 28–30, 38 and the performance plan. Ship a signed Mac candidate only after safety review. |
| M8 • extensions | Self-hosted persistence, roles, team mode and Windows interoperability. | Run 34, 37, 39. Retest the full ledger before claiming cross-platform support. |

## Disposable fixture for M2

On each Mac record the exact Live edition, build, CPU, OS and audio buffer. Create a fresh Set at 124 BPM, two similarly named MIDI tracks, a stock Auto Filter on each and one empty audio track. Save and collect permitted media. Keep a clean copy outside the working directory. Start with one selected filter, no modulation, no mapping and no automation. Never choose by name alone.

Probe the embedded Python runtime and available control-surface lifecycle. Inventory device parameters and their native ranges. Confirm the right target by explicit selection on both machines. Register and remove a single value listener. Move the filter manually and compare callback frequency with a reconciliation read. Apply a valid midpoint once, then read on the next script tick. Restore on explicit exit only if the binding still matches. Repeat with an active envelope and confirm writes are refused. Uninstall by deselecting Duetto in settings and removing only its versioned folder after Live quits.

Deliver a transcript with redacted IDs, exact build metadata, observed capabilities and unsupported cases. M2 does not require replication of an entire Set.
