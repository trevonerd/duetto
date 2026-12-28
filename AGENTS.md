# Duetto implementation instructions

Build a reliable two-person editor for independent, local Ableton Live 12 instances. Preserve the English project documentation and the lime/cream identity. Read README.md and docs/FIRST_TASK.md first. The specification is a target. Never mark a capability as working because a competitor describes it or because a mock passes.

## Before editing
- Inspect git status and active instructions. Run python3 scripts/check.py. Use a disposable fixture and a new branch. Record the starting result. Work in small, reversible steps. Keep the offline demo and production integrations separate.
- Resolve inconsistent requirements in this order: current user instructions, safety constraints, protocol contract, acceptance ledger, product book, demo. Document changes in docs/DECISIONS.md. The intended architecture is headless Rust plus Python. Test SwiftUI/AppKit first, then compare Tauri. No UI dependency belongs in the core.
- Build the earliest unblocked milestone. If Live or a Mac is unavailable, complete applicable simulation tests, provide a precise hardware procedure and label hardware tests BLOCKED. Do not invent timings. Do not modify real projects or install scripts on a user's machine without a specific request.

## During development
- Keep the remote script bounded, nonblocking and compatible with Live's embedded Python. No pip dependencies inside Live. Avoid broad global listeners. Unsubscribe on reload, rebind or disconnect. Keep file operations, networking and serialisation away from audio callbacks. Treat all content and both peers as untrusted.
- No arbitrary command or filesystem interface. No third-party code reuse before licence review. Never patch Live binaries, bypass licensing, intercept unrelated apps, or send plug-in binaries. Use supported integrations and explicit save/reopen where necessary.
- Add a failing test for every bug, then demonstrate the fix. Pin dependencies and review changes to Cargo.lock, CI and the update path. Avoid unsafe Rust. For platform FFI, isolate it outside the core and review ownership, lifetimes and error handling.
- Change one protocol version at a time. Include golden fixtures, malformed cases, rollback and compatibility checks. Avoid logging project contents. Each acceptance row needs both directions and reproducible evidence.

## Before handoff
Run scripts/check.py, release tests and the relevant manual checks. Review the diff, update the evidence ledger and docs, and report environment, tested behavior, gaps and next task. Never push, publish builds, add collaborators or upload recordings without the owner's authorization. Do not use a real studio Set for experiments.
