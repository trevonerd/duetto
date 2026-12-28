# System design and implementation boundaries

## Parameter Lab 0.1.0 · implemented slice

```mermaid
flowchart LR
  HA[Host panel] <-->|loopback| R[Rust room]
  HL[Host Live probe] <-->|loopback| R
  GA[Guest panel] <-->|loopback| T[Trusted SSH tunnel]
  GL[Guest Live probe] <-->|loopback| T
  T <-->|forward to host loopback| R
```

The host panel starts a child process. The guest uses a preconfigured tunnel or a second local instance. Each panel can edit while its own Live probe is disconnected. Enabling the probe grants the role to the selected stock device, and that role's panel becomes an observer. The server orders typed events for target 10 only. Every new room starts at 500000 millionths. ACK indicates a reported read-back, never a proof of peer identity or of audio output.

There is no durable journal, guest service, standalone signalling or media path in this build. The implementation uses one explicit target and no project-wide object discovery. The production design below remains a proposal.

## Target process model

```mermaid
flowchart LR
  LA[Live A] --- BA[Python A]
  BA <-->|local frames| A[Rust host]
  A --- JA[(Journal A)]
  A --- UA[Mac panel A]
  A <-->|WebRTC data| B[Rust guest]
  A -. ICE .-> S[Signalling]
  B -. ICE .-> S
  B --- JB[(Journal B)]
  B --- UB[Mac panel B]
  B <-->|local frames| BB[Python B]
  BB --- LB[Live B]
```

Audio stays in the two Live processes. Optional voice has an independent, muted-by-default track and must never feed a recorded track automatically.

## Boundaries and contracts

| Component | Owner | Input and output |
|---|---|---|
| bridge/Duetto, single target | Live script thread | Read selected capabilities and object bindings. Emit proposals and expected-value ACKs. Apply bounded commands. No bulk I/O. |
| crates/sync-core | One writer per room | Current Rust prototype takes typed gestures, peer and host time. Produces commit or rejection. Extend with musical operations as separate typed reducers. |
| Session service, partial | Rust worker | Authenticates, maps transport to peer, sequences and persists accepted commits, checks ACKs. Publishes read-only state to UI. |
| Media service, planned | Bounded worker pool | Accept approved manifests and chunk ranges, verify bytes and emit staged media IDs. Never takes an arbitrary destination. |
| UI, partial | Swift main actor | Show host/join, preflight, activity, permissions, conflicts, media and recovery. No direct writes into Live. |
| Rendezvous, planned | Small WSS service | Short-lived offer, answer and ICE routing. No project data. Rate limit and delete expired room state. |

Begin with one process per Mac outside Live and a private local authenticated control channel. On macOS consider Unix sockets with user-only directory permissions if supported by the embedded interpreter. Otherwise bind TCP only to loopback. Keep the same framed body on Windows. The desktop UI may restart without losing the journal.

## Object model and reconciliation

Assign stable project IDs at snapshot creation. Each object has parent ID, kind, creation operation, current generation and structural fingerprint. Keep runtime handles only inside the bridge. A locator such as track 3/device 2 is a hint. Invalidate descendants on deletion, structural mutation or a missed topology event. Stop writes on ambiguous remap. Require explicit reconciliation for two indistinguishable tracks. Keep a tombstone so deleted objects are never silently reused.

For supported note clips store timing in beats as rational ticks with an explicit resolution. Preserve original values when quantisation would discard information. Track per-note identity and revision plus independent loop, bounds and metadata revisions. Accept disjoint changes against a common ancestor. A delete-versus-edit, overlapping automation segment or identity ambiguity creates two intact candidates with an audition action. Store unknown properties unchanged. Undo emits an inverse operation with preconditions against current revisions. A structural inverse with new dependants requires review.

## Durable commit design

Use SQLite on a worker with WAL and explicit durability policy. Proposed primary keys are rooms(room_id, epoch), commits(room_id, epoch, seq), objects(project_id, object_id, generation), receipts(room_id, epoch, peer, counter), assets(digest), revisions(project_id, revision_id), pending(revision_id, target_id). Each receipt records a canonical payload digest and result. In one transaction insert the receipt, append the ordered operation and update the materialized revision. Broadcast only after durable commit. Stop admission on storage errors. Use snapshot barriers and bounded history. Never delete an unacknowledged branch to save space.

The pure Room is a model, not durable storage. Before persistence, evaluate a candidate against a reversible state delta. Commit it to disk before exposing the new state. On failure discard that candidate and pause. Never let a crash between journal append and broadcast duplicate a clip. Rebuild the model from an agreed snapshot and committed suffix on restart.

## Media and fallback audio

When a recording ends, verify stability with recording state and file metadata, stage once, hash and compare the source again. A manifest contains logical relative path, byte length, digest, chunk list, original sample rate, channels and associated musical placement. If the file is still locked, keep it pending. Transfer verified bytes before inserting the clip. Verify position, pitch, warp, gain and length. A cancelled transfer never creates an empty substitute clip.

For missing instruments, request an approved print including tails. Record source revision, MIDI range, tempo map, routing, sidechain dependencies and render settings. Invalidate the print immediately on any relevant change. A lack of dependency information also invalidates it. Preserve the original chain and suppress double playback. Local audition plus explicit confirmation precede switching back. If a render cannot reproduce sidechains or external hardware, label that difference.

## Operational states

Idle → preflight → authenticated → staging → binding → active. Mismatch enters paused. Disconnect creates an offline branch. Rejoin compares parent revision and replays or presents a merge. Ending the room revokes invitations and removes temporary media only after checking no Set refers to it. Verify closure by reopening offline. Screen capture, silent remote microphone activation and redistribution of licensed content are outside scope.
