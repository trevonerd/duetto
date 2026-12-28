![Duetto](brand/Duetto.png)

# One Live Set. Two studios.

Duetto explores how two producers can edit the same Ableton Live 12 project from different studios. Each person has their own local Set, audio interface and view. Either person can turn a knob, record a take or contribute a clip. No desktop sharing is part of the design.

**[Interactive demo](https://trevonerd.github.io/duetto/#demo) · [Read the guide](https://trevonerd.github.io/duetto/#docs-01) · [PDF](Duetto.pdf) · [Offline edition](Duetto-Offline.html)**

> The links above require GitHub Pages to be enabled. To share the complete site offline, run `python3 scripts/share_site.py` from the repository root and send `dist/Duetto-Showcase.zip`.

![Two simulated Auto Filter controls on Marco and Andrea's Macs](showcase/02-controls.png)

## Parameter Lab 0.3.0 · Integrated Internet rooms

Install one DMG per Mac. The offline welcome screen checks both bundled engines and guides Live setup. Choose Use panels only to start with a shared dial. Host → Start room → Copy invitation. Guest → Join → paste → Join room. No separate VPN, SSH, router configuration or machine sharing is required. The built-in iroh transport uses public n0 relays for initial contact and encrypted fallback, and attempts a direct QUIC connection. Relay availability and network policy can affect startup.

**[Remote quick start](docs/QUICKSTART.md) · [Hardware procedure](docs/LIVE_PROBE.md) · [Build requirements](docs/DEPENDENCIES.md) · [CI builds](https://github.com/trevonerd/duetto/actions/workflows/check.yml?query=branch%3Afeature%2Ffirst-session)**

With Live closed, use Install Live script… on both Macs. After enabling Duetto as a Control Surface, follow the hardware procedure in a disposable Set. Connecting immediately changes the selected Auto Filter cutoff. Native Live behavior and the two-network Internet path still require hardware validation. No project, audio, clip or preset transfer is implemented in this build. The developer build has an ad-hoc signature and lacks Apple notarization.

## Try the concept

1. Drag either dial vertically, then change the parameter. Both views reflect your edits.
2. Select **Set → Take 04** and check why the vocal clip is pending.
3. Choose **Audio transfers → Finish demo transfer**, then return to Set to see the verified clip.
4. Open **Docs** to search the proposal, inspect the system diagram or review the two-Mac acceptance plan.

## What works today

| Component | Status |
| --- | --- |
| Browser demo | Interactive simulation on one device. No network connection between users, Live integration, microphone or playback. |
| Rust host | Local TCP server, two roles, bounded frames, leases, sequence numbers and room snapshots. |
| Python Control Surface | Explicit Auto Filter binding, opt-in file, listener, remote application and read-back. Verified with test doubles. |
| macOS app | SwiftUI developer build for Intel and Apple silicon with a bundled Rust helper. Ad-hoc signature only. |

Version 0.3 is the product proposal. The crate has its own version. The native build is experimental. Only install the designated Remote Scripts folder into a disposable Live setup.

## Engineering map

- [Start a coding task](AGENTS.md) · [First milestone](docs/FIRST_TASK.md)
- [System architecture](docs/ARCHITECTURE.md) · [Wire protocol](protocol/README.md) · [Decisions](docs/DECISIONS.md)
- [Security](SECURITY.md) · [Performance and QA](docs/QA.md) · [40 acceptance checks](docs/acceptance.csv)
- [Product source](Project.md) · [Brand](brand/identity.png) · [Showcase](showcase/) · [Pages build](docs/PAGES.md)

## Run locally

Install Git, Python 3.11+ and rustup. On Mac install Apple command line tools. From the project root run the following. First toolchain setup needs connectivity. The pure core has no third-party dependencies. The host uses pinned serde and serde_json packages.

```sh
rustup toolchain install 1.90.0 --profile minimal --component rustfmt,clippy
cargo fetch --locked
python3 scripts/check.py
python3 scripts/rehearsal.py
cargo test --release --workspace --locked --offline
cargo run --release --locked --offline -p duetto-core --example bench
```

On Windows use Python 3 via the py launcher if required. The core benchmark excludes the network and Live. For optional PDF regeneration, install Python Playwright and Chromium separately, set CHROMIUM to the browser executable or use Playwright's installed browser, then run `python3 scripts/book.py` and `python3 scripts/render.py`. Do this on a trusted checkout. Update the offline export if the demo changes.

## Distribution

This repository is public. Do not commit credentials, private Sets or media. No open-source licence has been granted yet. Review ownership, dependencies and the brand before a public release. The product is independent of Ableton. The design includes concepts learned from vendor materials. No competitor code, third-party recording or plug-in is included.

For a new handoff from a clean Git checkout, review tracked files, run the checks, commit and execute `python3 scripts/package.py`. The output is dist/Duetto-Engineering.zip. Inspect the inventory before sending it. The packaging check includes a limited secret-pattern scan and is not a full security audit.
