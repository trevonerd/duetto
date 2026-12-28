# Duetto

**One Live Set. Two studios.**
Product and engineering proposal · 0.3 · 28 December 2026
Marco & Andrea · Ableton Live 12 · macOS

## 01 / Product brief
# Two local copies, one shared revision
Marco shapes the bass in his studio. Andrea records a vocal in another city. Each works in their own copy of Ableton Live 12, hears local playback and keeps control of their own workspace.

### The working agreement
Marco starts a room from a saved project. Andrea joins with a compatible installation of Live. Either producer can initiate a supported edit. The host gives those edits a single order and publishes checkpoints. The guest has the same creative controls. Neither grants desktop access.

### What follows the project
Device values, mixer settings, Session clips, MIDI notes and finished recordings are the first targets. The longer-term goal covers the entire Set, including Arrangement, automation and plug-in state. Each operation earns real-time support through a two-Mac test. Until then, a saved revision carries whatever Live can persist.

### What stays personal
Window layout, selection, zoom, local audio hardware and monitoring stay on each Mac. A shared Play command is optional. Independent playback is the default. Neither screen video nor a master audio stream passes between studios.

### Cost and ownership
Duetto should be open source and usable by two people without a subscription. Each person supplies Live and any licensed content. Manual connection and self-hosted services keep a free path available where the network permits. Relay bandwidth and Mac distribution can still cost money.

> Release principle | Show exactly what matches. A working connection alone tells a musician nothing about whether the latest vocal will play.

## 02 / Room
# Start from the same Set
The host saves a dedicated collaboration copy, uses Collect All and Save for approved media, and reviews the file list. The guest opens a separate working directory. Existing projects stay untouched.

![Room concept](showcase/01-room.png)

### Pair the two Macs
The guest redeems a single-use invitation. Both people verify the connection using a trusted channel, then approve sharing. The illustrated words stand in for the verification UI. The real flow must use a reviewed identity check before sending project data.

### Check the baseline
Compare the exact Live build, edition capabilities, Set digest and sample manifest. Ask both users to confirm unresolved devices, Packs and versions. Offer a frozen or rendered copy for missing instruments. Keep edits paused until both open the same revision and the bridge verifies its supported objects.

## 03 / Shared controls
# Turn either knob
Andrea opens Auto Filter on Bassline and raises the cutoff to 2.19 kHz. Marco sees the change on his own device. He can immediately turn it back. The two dials below illustrate the two local views.

![Controls concept](showcase/02-controls.png)

### Keep the gesture responsive
Live responds locally first. Duetto sends the latest value for each moving parameter up to 30 times per second. It sends a reliable final value after a short idle period. The remote bridge reads back the value Live accepted before showing a match.

### Resolve a collision
If both people turn the same knob, the host grants a short, renewable lease to the first accepted gesture. Show the author and reconcile both displays. Separate controls remain independent. Exclude automated, mapped or read-only parameters until tests establish safe behavior.

## 04 / Session View
# Edit clips without losing a take
Each producer navigates Live independently. Duetto’s Set view is a compact inspection panel. Select a clip to see whether its notes or media have reached the other Mac.

![Set concept](showcase/04-set.png)

### MIDI editing
Start with one existing Session clip. Compare note pitch, start, duration, velocity and mute state after a short quiet period. Send a revisioned change only when every affected note can be identified. Preserve unknown note properties. Fall back to a checkpoint for unsupported expression or ambiguous duplicates.

### Conflict handling
Merge disjoint note and loop edits. If both change the same field offline, preserve both versions for review. A track reorder invalidates positional addresses. Suspend affected edits until both object maps agree.

## 05 / Recorded audio
# A recording arrives in two parts
Marco stops recording. Duetto transfers the completed WAV and the information needed to place it on Andrea’s Mac. The clip stays pending until the media and the placement both check out.

![Audio concept](showcase/03-audio.png)

### Move the original file
Wait for recording to stop and for the file to close or stabilise. Hash a staged copy, send missing chunks and check the complete SHA-256 digest. If the source changes, discard the stale manifest and start a new revision. Repeat in either direction.

### Restore the musical context
Resolve track and scene IDs, then apply supported clip boundaries, loop, gain and warp settings. Read them back. If Live cannot create or reproduce that clip accurately, offer a saved Set revision with the media collected. A verified file alone earns no “clip ready” label.

## 06 / Coverage
# What “in sync” means
Treat each row as a testable promise. This matrix describes intended behavior. No Live integration has been validated yet.

| Project area | First implementation | If it cannot be reproduced |
| --- | --- | --- |
| Mixer and devices | Exchange writable, observable values on mapped controls. | Flag unknown parameters. Compare after reopening a checkpoint. |
| Session MIDI | Edit supported notes and clip properties on known objects. | Preserve alternate versions. Use a checkpoint for advanced data. |
| Audio and samples | Transfer finalised files, then link supported Session clips. | Keep media staged and request a collected Set revision. |
| Tracks and devices | Test create, delete and reorder separately. Validate both maps. | Pause structural edits and rebuild from the next baseline. |
| Arrangement | Test live edits and envelopes first. Flag any save-only fallback. | Stage a revision and request a reopen when required. |
| Plug-ins and Packs | Check known dependencies and exposed parameters. | Request a matching licensed install or a rendered stem. |
| Transport | Offer opt-in tempo and scheduled launch tests after state sync. | Keep playback local. Never promise sample-accurate WAN timing. |
| Undo and redo | Observe resulting supported changes and compare revisions. | Pause on an unknown change. Local undo histories may differ. |

> Matching state ≠ identical sound | Equal Set files do not guarantee identical audio. Random instruments, external hardware, missing libraries and different plug-in builds can change the result. Share a printed stem when the exact sound matters.

## 07 / System design
# The host orders changes
Both Macs run the same components. The host owns the room sequence and the last agreed revision. Each copy of Live remains its own audio engine.

```text
Marco (host)                           Andrea (guest)
Live 12 + Python bridge                Live 12 + Python bridge
       | TCP loopback                         | TCP loopback
Duetto (Rust service) <-- WebRTC --> Duetto (Rust service)
       Connection setup via WSS or manual exchange
```

### Inside Live
Prototype a Python Control Surface with a small, versioned command set. Evaluate AbletonOSC as an adapter after checking its license and the chosen Live build. Probe read, listen, write and read-back capabilities separately. Schedule Live calls on the supported script thread. Keep network and file work outside Live.

### On each Mac
Use a headless Rust engine for the journal, identity map, file staging and network. Test SwiftUI and AppKit first. Keep Tauri 2 as a candidate. Use framed loopback TCP with per-launch authentication and bounded queues. Reconcile missed changes after reconnect.

### Between studios
Use WebRTC data channels with DTLS. Separate time-sensitive gestures from reliable commits and bulk traffic. Throttle files when control queues grow. A small WSS service exchanges session descriptions and ICE candidates. Offer manual exchange too. Direct paths use ICE and STUN. TURN forwards encrypted traffic when a direct route fails.

## 08 / Event protocol
# Keep both copies convergent
A track number is a display position. An edit needs a stable target, a known baseline and a single place in the room’s history.

```text
PROPOSE  epoch 7  · Andrea #84 · filter_9.freq · 2190 Hz
COMMIT   seq 1824 · final · generation 3
ACK      seq 1824 · Marco · applied 2190 Hz
```

### 01   Resolve the target
Assign IDs at the baseline and keep a sidecar map per project. Bind IDs to runtime objects using hierarchy, device type and structural fingerprints. Names and positions alone are insufficient. After reload or duplication, require a unique match or pause. Never guess which of two identical racks should receive an edit.

### 02   Order and acknowledge
Each client sends a unique operation ID and a per-source counter. The host validates room epoch, permissions, object generation and range, drops repeats and assigns a monotonic commit number. Ignore late previews after a final commit. A newer gesture starts a new sequence. Quantised controls use legal steps.

### 03   Suppress echoes
Before writing, record the expected target, operation and value. Consume only a matching callback within tolerance and a short time window. Read back the applied value. If it differs, reconcile once and flag a persistent mismatch. Avoid treating every local callback during that interval as remote.

### 04   Recover gaps
Stage a snapshot at commit N, buffer later commits, then replay N+1 onward. Request missing entries on gaps. On reconnect, compare the room epoch and baseline before replay. If the journal is too old, fetch a fresh snapshot. A host failure freezes shared writes until both approve a new baseline.

## 09 / Checkpoints
# Save without overwriting a partner
Only one person publishes a complete Set revision at a time. Either person can become that publisher. A save is a local action until both people accept the new baseline.

### 01   Reserve a revision
For an unsupported edit, request exclusive publishing rights first. Drain outstanding events, compare the last common commit and pause shared changes. If Andrea needs to edit Arrangement, Marco grants the turn to Andrea. The network host stays the same.

### 02   Capture a complete copy
The publisher saves to a new version and collects approved media. Watcher events trigger a stability check, never an automatic replacement. Package the saved .als as opaque bytes with a manifest, parent revision, commit number and dependency report. Do not patch an open Set or assume Live can hot-reload it.

### 03   Stage and reopen
Transfer into a fresh revision directory. Verify digests, free space and relative paths. Ask the other producer to preserve unsaved work before opening the new copy. Both confirm the same revision, rebuild object bindings and verify the tracked subset before resuming.

### 04   Handle divergence
If both people made unsupported changes, retain two named branches. Compare them in Live, choose a working copy and manually import the other parts or stems. No automatic .als merge. If the new Set fails, reopen the previous agreed revision and keep the failed copy for inspection.

> Visibility limit | A Remote Script may never observe a private plug-in edit. Ask each musician to declare those changes before switching revisions. Keep “last verified checkpoint” visible beside the narrower real-time status.

## 10 / Trust and reliability
# Protect the project folder
A peer can send a large file or a request to change a device. Each Mac must decide which operations it will accept, even in a room between friends.

### Admit one collaborator
Use an expiring high-entropy invite, explicit host approval and authenticated peer verification bound to the actual WebRTC fingerprints. A short room name only locates a room. Reject a third peer, invalidate invites after use and stop accepting edits immediately on revocation.

### Limit file access
Accept only approved project-relative paths and file types. Reject absolute paths, traversal, links, case collisions and ambiguous Unicode names. Resolve writes inside a staging root. Check declared sizes, storage quotas and chunk bounds. Never distribute plug-in binaries or unlicensed libraries. Review any active content before opening.

### Resume transfers safely
Start with 256 KiB logical chunks split into transport-sized frames. Persist a verified chunk bitmap, resume missing ranges and verify the complete file before atomic promotion on the same volume. Reuse an existing digest locally. A name collision with different bytes requires an explicit new path and a corrected clip reference.

### Explain a failed connection
Show Direct, Relayed or Offline with the last acknowledged revision. If both ICE paths fail, offer a configured relay or a private network route. Never silently discard offline work. Keep local branches and ask before replacing them. Signalling sees connection metadata and a relay sees traffic volume.

> Local diagnostics | Record operation IDs, queue depth, acknowledgement time and mismatch counts. Exclude raw audio, file paths, invitation secrets and project names from exported diagnostics by default.

## 11 / Delivery plan
# Prove the smallest useful session
Build in order of risk. Each stage ends with a repeatable demonstration. Dates depend on the results of the Live 12 capability tests.

| Stage | Work | Exit test |
| --- | --- | --- |
| 0.0   Bridge | Pin a Live 12 build. Test one stock Auto Filter and log callbacks. | A script can read, observe, write and confirm cutoff without an echo. |
| 0.1   Two Macs | Pair peers, map one device, order gestures and recover drops. | Either person turns the knob inside Live. Both reach the same final value. |
| 0.2   Shared Set | Add mixer controls, notes in both views, identity checks and a journal. | Reorder tracks and edit concurrently without writing to a wrong target. |
| 0.3   Media | Add original recordings, resumable transfer and revision handoff. | Record on each Mac. Reopen offline with every required file resolved. |
| 1.0   macOS | Package bridge setup, recovery, diagnostics, signing and notarisation. | Complete a full two-person session on the published hardware matrix. |
| 1.5   Windows | Isolate paths and installer logic early. Test common VST3 builds. | Repeat acceptance tests Mac to Windows. Flag AU-only dependencies. |
| Research | Close gaps in automation, plug-in coverage and transport. | Promote each operation only after a round-trip test on supported builds. |

### First engineering decision
Test the bridge before building a room service. If a stock parameter cannot be observed and written reliably, stop the real-time scope there. If audio clip insertion fails, keep original media transfer and require the checkpoint workflow for placement.

## 12 / Acceptance plan
# The two-Mac rehearsal
Use a disposable Set with two similar tracks, one stock filter per track, one MIDI clip and a recorded vocal. Run every directional test twice, switching authors. All figures below are proposed targets.

### Gesture accuracy
Run 100 gestures per direction at 40 ms simulated round-trip latency and 1% packet loss. Target p95 remote read-back below 150 ms for previews and final agreement within one second after release. Measure from sender input to returned acknowledgement on the sender’s clock. Require zero sustained echo loops.

### Identity and contention
Reorder, duplicate, delete and reopen the two tracks. Move both filters at once, then touch the same filter. Require zero misdirected writes. Force a simultaneous MIDI edit and recover both variants. Check that stale packets cannot undo a later commit.

### Media integrity
Record on each side. Interrupt a 100 MB transfer at 60%, resume, inject a corrupt chunk and repeat with a same-name file. Require matching full digests, correct clip placement, preserved originals and no missing media after reopening offline. Confirm that a repeated transfer sends no duplicate payload.

### Loss and recovery
Disconnect the host during a save, block direct networking and try a used invitation. Verify paused writes, explicit relay status and rejected re-entry. Restore the last agreed revision. Try an unavailable plug-in and confirm that the UI reports the mismatch before editing resumes.

> Release evidence | Keep an anonymised run log with both Live builds, macOS versions, CPU types, network conditions, timing distribution, mismatches and recovery outcome. A passing browser demo cannot certify the Live bridge.

## 13 / Implementation notes
# Decisions to verify before release
The following resources are starting points for an engineering spike. Confirm behavior against the installed Live 12 builds and record results per operating system.

### Live object access
[Live Object Model — Cycling ’74](https://docs.cycling74.com/apiref/lom/) · [AbletonOSC repository](https://github.com/ideoforms/AbletonOSC)
Use the object reference to shortlist operations. Test the Python bridge separately. A documented Max for Live property does not establish Python callback behavior or long-term compatibility. Review the pinned upstream license before reusing code.

### Project portability
[Managing files and Sets — Ableton](https://www.ableton.com/en/live-manual/12/managing-files-and-sets/) · [Collect All and Save](https://help.ableton.com/hc/en-us/articles/209775645-Collect-All-and-Save)
Test the exact files included by each collection option. Confirm external sample references and licensing. A third-party instrument may maintain its own library outside the project directory.

### Transport and packaging
[WebRTC data channels](https://www.rfc-editor.org/rfc/rfc8831) · [ICE](https://www.rfc-editor.org/rfc/rfc8445) · [TURN](https://www.rfc-editor.org/rfc/rfc8656) · [Tauri distribution](https://v2.tauri.app/distribute/)
Validate data-channel size limits, backpressure and relay costs on real networks. Test Apple Silicon and Intel separately before listing either as supported. Review code signing and notarisation requirements before distributing builds.

### Project governance
Propose MIT for original code after dependency review. Keep project files and brand rights separate. Publish the tested compatibility matrix and a known-limitations file with each build. Duetto is an independent concept. Ableton has not endorsed this project.

> Deliverable status | The companion interface is a local simulation with example values. The repository includes a reference sequencer. Live integration, networking, file transfer and the native UI remain proposed work.

## 14 / Competitive review
# SessionCollab sets the bar
Its product page describes concurrent editing in local copies of Live, including notes in the same clip and Arrangement automation as it is drawn. These are vendor claims. The terms explicitly acknowledge gaps in Set coverage.

### What changes the product
When two people turn one control, the first person keeps it until release. A note edit and a loop change can coexist. Offline conflicts can be auditioned and resolved by keeping either version or both. Coloured outlines, names, selection and playheads show presence. The promotional video adds mouse pointers for illustration.

### Plug-ins deserve a separate test
The site describes immediate VST parameter changes, with a short delay for changes inside the plug-in window. If one person lacks a VST, a computer with the instrument supplies rendered audio automatically in beta. The listener plays that local audio and can switch back when the plug-in is installed. This does not grant a licence or an editable synth. Test AU support independently.

### Compatibility and cost
The published requirement is Live 12.4.17, including Lite, on Apple silicon with macOS 13+ or 64-bit Windows 10/11. Intel Macs are excluded. Joining is free. Hosting starts with a 14-day trial, then USD 9 monthly, 79 annually or 199 lifetime. Recheck the exact build and pricing before testing.

### Three ways to connect
The legal terms describe online storage for access while the host is away, a host computer reached through a forwarding relay, and LAN hosting. These modes have different availability and retention. Duetto should display both who stores the Set and who can join when the host closes Live.

[SessionCollab product and pricing](https://sessioncollab.com/) · [Hosting and limits](https://sessioncollab.com/legal/terms/) · [Privacy](https://sessioncollab.com/legal/privacy/)

## 15 / Competitive review
# Compare the actual workflow
Public guides and repository documentation reviewed on 28 December 2026. A listed feature needs a two-Mac trial before it counts as demonstrated. A missing statement means unknown.

### S   SameSet  /  open beta
Live 12.2+ on Mac and Windows. The free host tier covers two collaborators in total, four hours a week and 750 MB projects. Its guide separates immediate clip edits and finished takes from save-triggered automation, fades, MPE and mappings. Mac presets can transfer after a pause. Big Sets may require a save. Grouping and reordering depend on Accessibility permission on Mac.
[Product and FAQ](https://sameset.app/) · [Working together](https://sameset.app/docs/together) · [Joining](https://sameset.app/docs/join)

### M   Ableton Multiplayer  /  project documentation
Describes cursors, friend codes, rack controls, incremental rejoin and a bounce for missing instruments. Its own documentation limits undo after structural changes, cursor alignment at different zoom levels and deletion of some rack chains.
[Project README](https://github.com/maxvolkan/ableton-multiplayer)

### P   AbletonMP  /  command-line prototype
Describes Python, loopback TCP, Rust and QUIC over LAN or VPN. Reports gaps for private plug-in state, Sampler media, rack zones and routing. Joining replaces tracks. Only test disposable copies.
[Prototype and limitations](https://github.com/phoneticalb/abletonmp)

### C   Revision tools
Ableton Collab describes structural merge with side-by-side pattern review. Clavus adds cue comments, snapshot comparison, restore and store integrity checks. Their value here is recovery between revisions.
[Ableton Collab](https://github.com/realairr/ableton-collab) · [Clavus](https://github.com/castle-queenside/clavus)

### X   Adjacent workflows
Satellite exchanges audio and MIDI across DAWs. Link provides network timing. SonoBus and Muse address monitoring or remote recording. None of these pages establishes concurrent replication of the entire Live Set.
[Satellite](https://mixedinkey.com/satellite/) · [Link](https://www.ableton.com/en/link/) · [SonoBus](https://sonobus.net/) · [Muse](https://www.musesessions.co/)

## 16 / Acceptance matrix 1 of 4
# Inside the Set
Every row is a proposed test. SC means SessionCollab. S, M, P, C and X refer to the previous page. D marks an additional Duetto test. A source identifies inspiration, not proof of every condition in the row.

| ID / source | Required behavior | Evidence for a pass |
| --- | --- | --- |
| 01 · SC S | Mixer and stock controls | Volume, pan, sends, mute and filter values agree after 100 edits in each direction. |
| 02 · SC S | Tempo, meter, groove, key, scale and scenes | Compare values and scene order after a peer joins late and saves. |
| 03 · SC S | Session and Arrangement clips | Create, move, split, trim, loop, rename, colour, mute and remove in both views without saving. |
| 04 · SC S | Same-clip editing | One person moves notes and changes velocity as the other adjusts loop bounds. Preserve both edits. |
| 05 · SC S | Arrangement automation and clip envelopes | Draw, edit and erase breakpoints in both views during playback. A save-only result is partial. |
| 06 · S D | Fades, Follow Actions, MPE and expression | Compare a reopened revision, including curve shape, probabilities and per-note expression. |
| 07 · SC S P | MIDI, audio, group, return and main tracks | Create applicable tracks, duplicate, group and reorder. Check sends, returns and master level. |
| 08 · M P | Instrument and effect chains | Insert, reorder, replace and delete devices in nested racks. Test a non-drum chain removal. |
| 09 · SC M P | Macros, LFOs, rack zones and variations | Audit the mapping and modulation source separately from the visible output value. |
| 10 · D P | Routing and sidechains | Reorder source tracks. Confirm the sidechain still points to the same source and tap point. |

## 17 / Acceptance matrix 2 of 4
# Files, takes and sound
Each producer must be able to close the network connection, reopen the revision and play the intended parts. An audible render and an editable instrument are distinct states.

| ID / source | Required behavior | Evidence for a pass |
| --- | --- | --- |
| 11 · S SC | Audio capture in both directions | Stop recording into Session and Arrangement. Check the original file, bar position and clip bounds without manual export. |
| 12 · SC P | Drum Rack, Simpler and Sampler | Change a pad, slice and multisample. Verify every zone and original sample after reopening. |
| 13 · M P | Warp, gain and tuning | Compare warp mode, markers, start offsets, transpose and gain against the recording. |
| 14 · S M | Dependency check before opening | Detect known missing Packs, third-party devices and Max dependencies. Show unknowns explicitly. |
| 15 · SC S | VST3 and AU parameters | Test exposed knobs and Configure separately by format. Preserve quantisation and parameter identity. |
| 16 · SC S | Private preset and patch state | Change an internal LFO, wavetable and preset without moving an exposed knob. Compare after reload. |
| 17 · SC M | Automatic audio substitute | Remove a VST on one Mac. Transfer approved audio, including the tail. Preserve the editable source. |
| 18 · SC D | Restore native playback | Install the matching instrument. Validate the patch, then switch without doubled output. |
| 19 · M D | Resume and deduplicate media | Interrupt a 100 MB transfer. Repeat with identical bytes and a different file under the same name. |
| 20 · D | Take lanes and comping | Record three passes and assemble a comp. Verify active takes, cuts, fades and missing media offline. |

## 18 / Acceptance matrix 3 of 4
# Playing and editing together
Use independent transport and personal monitoring by default. Broadcast performance decisions only after each participant opts in. A collaborator can decline remote recording at any time.

| ID / source | Required behavior | Evidence for a pass |
| --- | --- | --- |
| 21 · SC S | Shared Play, Stop, seek and loop | Opt in separately. Measure launch skew on both outputs. A local jump stays local after opt-out. |
| 22 · SC M | Record, solo, clip and scene launch | Toggle each permission independently. Never change remote inputs, arm or monitor by default. |
| 23 · SC S | Presence and attribution | Display names, colours, active track, selection, playhead and recording status with an edit feed. |
| 24 · M D | Optional cursor and follow mode | Different zoom levels and window sizes preserve musical position. Hide the pointer when uncertain. |
| 25 · SC S | Same-control conflict | Race two gestures. The first accepted touch holds the knob until release or timeout. No oscillation. |
| 26 · S M | Author-specific undo and redo | Undo Marco’s change after Andrea edits another object. Reject destructive reversals with dependencies. |
| 27 · SC C | Offline merge and preview | Reconnect conflicting edits. Audition A and B. Keep either or duplicate both. Restore the original. |
| 28 · S | Voice inside the session | Opt in, mute and switch microphones. No voice appears on the master or a recorded track. |
| 29 · S SC | Compact panel, badges and alerts | Collapse the panel and inspect the activity log. Live retains selection, keyboard focus and shortcuts. |
| 30 · C D | Comments anchored to bars | Add a cue, reply, resolve and reopen it. Track timeline movement and preserve its author. |

## 19 / Acceptance matrix 4 of 4
# Joining, recovery and reach
The core release targets two producers on Mac. Team, audience and cross-platform modes remain on the roadmap. Demos, partial fallbacks and untested claims must never count as a full pass.

| ID / source | Required behavior | Evidence for a pass |
| --- | --- | --- |
| 31 · SC S M | Invite link, short code and trusted contacts | Approve a returning friend, expire an invitation, remove a participant and reject reuse. |
| 32 · SC S | Initial copy and late join | Check version, edition, permissions and storage. Open a copy with samples and replay concurrent changes. |
| 33 · SC P | LAN, VPN, direct internet and relay | Test each route. Show the real path. Verify that local-only mode needs no external service. |
| 34 · SC D | Optional persistent room | Use a self-hosted journal and file store. Join without the original host, enforce quota and test deletion. |
| 35 · S C | Versions, diff and rollback | Inspect changed tracks, restore a room together and keep recoverable copies of unsaved work. |
| 36 · S D | Reconnect, restart and failover | Disconnect during save. Resume once per edit. Confirm a new host epoch before shared writes resume. |
| 37 · SC S | Teams and read-only review | Add a third editor in team mode. Deny viewer writes. Offer a separate consent-based review mix without desktop access. |
| 38 · S SC | Installer, updates and health checks | Verify signed upgrades, bridge compatibility, permission denial, rollback and opt-in redacted diagnostics. |
| 39 · S X | Platform and stem exchange | Test Apple silicon, Intel and Windows independently. Import timed WAV and MIDI into a second DAW. |
| 40 · D | Offline rehearsal | Close the room, unplug networking and reopen each copy. Verify the approved media, renders and change report. |

## 20 / Architecture decision
# Keep the engine independent
Build the first two-Mac trial without a desktop framework. Select the interface after measuring how it behaves alongside Live. Rust is the proposed engine language for either interface.

### Mac first  /  SwiftUI with AppKit
Use SwiftUI for rooms, dependencies, conflicts and history. Use AppKit’s nonactivating NSPanel for the floating controls. Separate the panel from the text-entry window. Test Spaces, multiple displays, full-screen Live, accessibility and shortcut routing. This path costs a separate Windows interface.
[Apple panel behavior](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel)

### Cross-platform candidate  /  Tauri 2
Reuse web design and TypeScript for both desktop platforms. Tauri uses operating-system WebViews and a Rust backend. Prototype focus behavior and native integration. A focusable flag alone does not establish that Live keeps every shortcut. Do not select either candidate on assumed CPU savings.
[Tauri architecture](https://v2.tauri.app/concept/architecture/) · [Window API](https://v2.tauri.app/reference/javascript/api/namespacewindow/)

### The decisive experiment
Connect a Python Control Surface to a Rust service with bounded, nonblocking local messages. Start with one parameter, one clip per view and an original recording. Test the same fixture with automation, an internal plug-in patch and a rack mapping. Record which edits can be observed, written and read back without a save. Max object documentation guides the tests. Python support must be measured independently.
[Track](https://docs.cycling74.com/apiref/lom/track/) · [Clip](https://docs.cycling74.com/apiref/lom/clip/) · [ClipSlot](https://docs.cycling74.com/apiref/lom/clipslot/)

> Decision rule | Prefer the native panel on Mac. Choose Tauri if it matches the native focus and performance tests and materially reduces Windows work. Neither framework grants deeper access to Live.

## 21 / Release criteria
# Measure a real session
All thresholds below are proposed targets. Compare Duetto against Live alone and the same two machines running the available competitors, one product at a time. Publish failures as well as successes.

### A repeatable load
Document both Macs, OS and Live builds, sample rate, buffer size and audio interfaces. Use 48 kHz at 128 and 256 samples. Run a small Set and a 64-track Set with eight racks, 500 clips and a 1 GB transfer. Repeat three 30-minute trials after warm-up, then an eight-hour stability run.

### Responsiveness under load
At 40 ms network round-trip and 1% packet loss, target p95 below 150 ms and p99 below 300 ms from gesture to confirmed remote read-back. Record the last-value error and queue depth. Test 120 ms round-trip and 3% loss separately. Cap transfer queues before they delay final control writes.

### Audio and resource limits
Require zero additional dropouts versus a clean baseline and no stuck notes. Target less than five percentage points of added Live CPU load and less than 2% of one CPU core for an idle companion. Record resident memory, energy use and wake-ups. Investigate sustained growth. Require zero stolen shortcuts over 200 panel interactions.

### A mix check before leaving
Offer a per-track report for editable, rendered, missing and unverified parts. Compare aligned offline bounces using a deterministic test Set. For random or hardware sources, audition the approved print. A stale render must be marked immediately when a dependency changes.

> Release gate | Run the 40 checks in both directions. Count a fallback as partial. Publish measured coverage by Live build. No data loss, wrong-target write, unsafe overwrite or unreported divergence is acceptable.
