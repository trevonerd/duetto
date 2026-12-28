# Architecture decisions · 0.3

1. Host ordering with renewable per-target leases supersedes last-writer-wins for physical gestures. It prevents two hands fighting one fader. Room authority does not imply remote control. Disjoint fields can merge. Any conflicting offline result stays recoverable.
2. Prefer a Rust core independent of the window. Trial SwiftUI and a nonactivating AppKit panel on Mac. Compare the same workflow in Tauri 2 before committing to a second interface. Neither framework affects what Live exposes.
3. Try Python and local framed TCP first. AbletonOSC is a reference for capabilities. No upstream code is bundled. Max for Live object documentation does not establish Python support.
4. Production internet mode targets WebRTC with an authenticated signalling design and optional TURN. For initial proof use LAN or a private network. A TURN relay cannot host an offline room. That needs an explicitly enabled persistent service with access control, retention, storage budgets and its own availability plan.
5. The tool should remain usable by two people without paying Duetto. Relay traffic, signing and optional hosted storage have costs. Preserve a manual or self-hosted path.
6. 0.3 is the document version. The Rust crate has its own version 0.1.0. No production binary has been released. No code licence is implied by the goal of releasing as open source.

7. Parameter Lab 0.1.0 uses SwiftUI, Network.framework, an ephemeral Rust child and a Python Control Surface. Use an existing SSH route before adding a hosted rendezvous. One stock control keeps the first test independently auditable. Never change roles or advance a gesture using a peer-supplied identity after authentication.

8. Parameter Lab 0.2.0 uses a separately installed Tailscale VPN for the first two-studio trial. A single private invitation selects the host and supplies a random secret. The app builds the TLS tunnel for both the panel and Live. This keeps the Python and Rust loopback contract unchanged. Local / SSH remains an advanced fallback. Distribute a drag-to-Applications DMG and offer an explicit per-user script install. No background service or administrator installer is needed by Duetto. Apple notarization and testing on independent networks remain outstanding.
