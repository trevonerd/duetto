# QA and performance runbook

## Automated evidence

Run python3 scripts/check.py and cargo test --release --workspace --locked --offline. The standard checks cover formatting, strict Clippy warnings, typed core tests, Python boundary tests and the acceptance CSV. The optional scripts/render.py test requires Playwright and Chromium and rewrites Duetto.pdf. The workflow is configured for macOS, Linux and Windows. Hosted CI must run before reporting those platforms as tested.

Before adding dependencies establish a reviewed cargo-audit or cargo-deny policy, a locked advisory database update process, licence allowlist and SBOM output. Add generative tests for arbitrary proposal histories, fuzz framing and manifest import, simulate network faults and perform crash recovery testing before allowing external connections. Protect main with required checks after the first push.

## Timing procedure

Use identical fixture copies and warm up each configuration. Capture the idle baseline, companion without networking, local sync, direct internet and relay separately. Log CPU model, OS, Live build, enabled devices, audio interface, sample rate, buffer, peer direction and network profile. Test manual gestures and a repeatable synthetic input. Use a monotonic timer on the sender from admission through a remote Live read-back ACK. Do not mix this with one-way estimates or UI frame rate. Record rejected, timed-out and missing events separately. Report p50, p95, p99, worst and sample count per run, excluding warm-up only.

Test at least 3 × 30 min with both the small fixture and the load in Project.md section 21. Compare with Live alone under identical playback, then run an eight-hour soak. Measure CPU, resident memory, allocations, dropped frames, audio glitches, bridge tick duration, file throughput, ACK lag and queue depths. Start with a 2 ms cooperative bridge work budget per tick and 30 updates per second per moving knob. Stop admitting work on a saturated reliable queue, keep final commits, request resync and defer bulk transfers.

The bench example executes one million in-memory operations. It does not time the Python bridge, IPC, networking, disk, Live or audio. Do not convert its results into marketing claims.

## Evidence and release

- Fill docs/acceptance.csv with exact builds, hardware, a relative evidence link and observed limitations. Use PASS only for both directions. PARTIAL includes a required save or manual workaround where instant propagation was requested.
- For each run, store sanitized evidence under docs/evidence/ with the fixture revision, commands, results, errors, route and rollback check. Never commit private projects.
- Blindly compare identical renders only for deterministic fixtures. Align start points and account for latency compensation. Randomised synths and hardware require a human listening check. Preserve an approved printed part when exact sound is required.
- Test no-space, interrupted save, case-only rename, suspended laptop, missing sample, locked file, unavailable plugin, clock reset, reconnect, stale author and unexpected termination. Check source files after every run.
- Block release on data loss, wrong target, silent audio substitution, missed permissions or persistent divergence. Keep unsupported combinations visible in the compatibility matrix.

## Initial evidence in the development workspace

Linux x86_64, Rust 1.90.0. Six Rust integration tests and seven Python unit tests passed. The Rust suite includes a deterministic 20,000-commit sequence with duplicate attempts, lock expiry, stale binding, independent parameters, clock reversal and capacity checks. Chromium ran the offline interaction test at 320, 390, 768 and 1280 CSS pixels. These tests do not certify Ableton Live, the macOS UI, network timing, hardware audio, a GitHub runner or a release package.
