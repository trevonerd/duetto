# Security requirements

The Rust child and both local Live endpoints use IPv4 loopback. Local frames use bearer authentication without encryption or independent server authentication. Use trusted OS accounts and machines. Never expose a loopback port publicly. Each room grants one panel and one Live client per role. Local grant files must be private and revoked when finished.

Remote mode adds an authenticated TLS listener on one detected private VPN address. Discovery looks for an active utun address in 100.64.0.0/10. Other VPNs may use this range. Check addresses against Tailscale and verify the collaborator before sharing. Grant network access as narrowly as possible. Sharing a Tailscale machine may also expose unrelated services on that device. End the Duetto room to revoke the Duetto invitation. Revoke machine sharing separately. Local / SSH mode requires separately authenticated forwarding between Macs.

The invitation is a reusable room secret. Send it through a private channel only. Clipboard history and clipboard sharing can retain copies. The guest credential and TLS pre-shared key are derived independently for the room. Any holder of the invitation can act as the guest or impersonate the TLS endpoint if they can intercept the connection. The PSK suite alone provides no forward secrecy. Tailscale supplies the outer encrypted network. The handshake limits, connection caps and guest credential do not protect against a malicious authorized participant denying service. No hosted rendezvous, updater or project file transfer runs in the app.

The host and client do not check Set identity across machines. The test only supports one verified stock filter on a disposable Set. A connected peer can immediately change that parameter. Keep playback stopped and levels low. Close both probes before switching Sets. Logs, release archives and screenshots must never contain a live token.

The following controls are production requirements. They are not certified properties of a shipped product.

| Boundary | Risk | Required control and test |
|---|---|---|
| Pairing | Leaked link or malicious signalling | Generate expiring single-use capabilities with a platform CSPRNG. Bind peer verification to the actual transport identity via a reviewed library. Compare out of band. Revoke on leave. Reject a third peer, replay, mismatch and brute-force attempts. Never log invitations. |
| Local bridge | Another app writing into Live | Use a per-launch secret delivered through an OS-protected channel and authenticate both ends. Loopback alone is insufficient. Permit only typed, versioned operations on explicitly bound objects. Simulate an unauthorized local client. |
| Remote inputs | Denial of service or unintended edits | Validate types, counts, ranges, generations and roles before mutation. Limit proposals per peer, outstanding requests, JSON size and queue depth. No arbitrary Python, command execution or OS control. Test malformed streams and stale state. |
| Staging | Traversal, links, collisions, disk exhaustion | Lock to a fresh user-selected root. Reject symlinks, hard-link surprises, absolute paths, traversal, reserved names, normalization and case collisions. Use descriptor-relative no-follow operations and no-replace promotion. Never rely on a string check alone. Cap counts, per-file bytes, total bytes and disk reserve before accepting. |
| Content | Active devices and unlicensed assets | Treat every Set as active content. Display sender and inventory before opening. Block unknown active content by default. Never transfer executables, plug-in binaries or libraries without rights. A hash checks bytes, not whether they are safe. |
| Storage | Lost recordings or exposed keys | Keychain on macOS and OS credential storage on Windows. Local-only by default. Separate session cache from working copies. Keep prior versions. Simulate a crash on each transition and verify recovery from a clean copy. |
| Audio | Remote recording or privacy leaks | Local-only arm, solo, monitoring and recording by default. Distinct session consent for voice, shared record commands and uploads. Immediate mute and disconnect. Never enable desktop control. |
| Distribution | Supply-chain or updater abuse | Pin dependencies and CI actions. Review advisories, licences and lockfile diffs. Sign and notarise releases. Verify signed update manifests and reject downgrades. Never expose signing credentials to PR jobs. |

Before the first online build require an independent review of authentication, relay policy, file promotion and the update path. Use established secure libraries. Turn off diagnostics by default. Store operation codes and timing only, with bounded retention. Review exported reports for path, token and project data leaks.

Report security problems privately to the repository owner. Include affected versions and a minimal synthetic fixture. Never include a real musician's Set, audio, account token or private key. Suspend synchronisation and preserve both copies if data integrity is uncertain.
