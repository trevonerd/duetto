![Duetto](brand/Duetto.png)

# One Live Set. Two studios.

Duetto explores how two producers can edit the same Ableton Live 12 project from different studios. Each person has their own local Set, audio interface and view. Either person can turn a knob, record a take or contribute a clip. No desktop sharing is part of the design.

**[Interactive demo](https://trevonerd.github.io/duetto/#demo) · [Read the guide](https://trevonerd.github.io/duetto/#docs-01) · [PDF](Duetto.pdf) · [Offline edition](Duetto-Offline.html)**

> The links above require GitHub Pages to be enabled. To share the complete site offline, run `python3 scripts/share_site.py` from the repository root and send `dist/Duetto-Showcase.zip`.

![Two simulated Auto Filter controls on Marco and Andrea's Macs](showcase/02-controls.png)

## Try the concept

1. Drag either dial vertically, then change the parameter. Both views reflect your edits.
2. Select **Set → Take 04** and check why the vocal clip is pending.
3. Choose **Audio transfers → Finish demo transfer**, then return to Set to see the verified clip.
4. Open **Docs** to search the proposal, inspect the system diagram or review the two-Mac acceptance plan.

## What works today

| Component | Status |
| --- | --- |
| Browser demo | Interactive simulation on one device. No network connection between users, Live integration, microphone or playback. |
| Rust prototype | In-memory ordering, first-touch leases, duplicate rejection and object generation checks. |
| Python prototype | Message validation, media path checks and a mock-tested parameter helper. |
| Native app | Planned. Requires a Control Surface, authenticated session, media transfer and two-Mac tests. |

Version 0.3 is the product proposal. The crate has its own version. No production binary is available. Do not copy this repository into Live.

## Engineering map

- [Start a coding task](AGENTS.md) · [First milestone](docs/FIRST_TASK.md)
- [System architecture](docs/ARCHITECTURE.md) · [Wire protocol](protocol/README.md) · [Decisions](docs/DECISIONS.md)
- [Security](SECURITY.md) · [Performance and QA](docs/QA.md) · [40 acceptance checks](docs/acceptance.csv)
- [Product source](Project.md) · [Brand](brand/identity.png) · [Showcase](showcase/) · [Pages build](docs/PAGES.md)

## Run locally

Install Git, Python 3.11+ and rustup. On Mac install Apple command line tools. From the project root run the following. First toolchain setup needs connectivity. The core currently has no third-party dependencies.

```sh
rustup toolchain install 1.90.0 --profile minimal --component rustfmt,clippy
python3 scripts/check.py
cargo test --release --workspace --locked --offline
cargo run --release --locked --offline -p duetto-core --example bench
```

On Windows use Python 3 via the py launcher if required. The core benchmark excludes the network and Live. For optional PDF regeneration, install Python Playwright and Chromium separately, set CHROMIUM to the browser executable or use Playwright's installed browser, then run `python3 scripts/book.py` and `python3 scripts/render.py`. Do this on a trusted checkout. Update the offline export if the demo changes.

## Distribution

Keep the repository private. No open-source licence has been granted yet. Review ownership, dependencies and the brand before a public release. The product is independent of Ableton. The design includes concepts learned from vendor materials. No competitor code, third-party recording or plug-in is included.

For a new handoff from a clean Git checkout, review tracked files, run the checks, commit and execute `python3 scripts/package.py`. The output is dist/Duetto-Engineering.zip. Inspect the inventory before sending it. The packaging check includes a limited secret-pattern scan and is not a full security audit.
