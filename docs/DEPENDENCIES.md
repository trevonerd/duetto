# Developer build dependencies

The SwiftUI app uses Apple's Foundation, AppKit, SwiftUI, Network, Security and CryptoKit frameworks. An isolated helper in link/ uses iroh 1.7.0 and Tokio. It is built and packaged with the app. Its second lockfile and Rust toolchain are independent of the editor core. See LINK_LICENSES.md for notice collection. Duetto’s Swift package has no external package dependencies. Live supplies its own Python interpreter and _Framework module. No Ableton binary or sample is bundled.

Cargo.lock fixes the Rust dependency graph. serde and serde_json provide typed JSON handling. Review transitive updates, including proc-macro dependencies, before changing the lock. The packaging script collects upstream licence notices for all registry dependencies in the licenses directory. Retain these with a redistributed test build. The output is a developer preview with no claim of endorsement by Ableton or Apple.

Build from a trusted checkout on macOS 13+ with Xcode selected, Python 3.11+ and rustup installed. Use a fresh checkout for packaging.

```sh
rustup toolchain install 1.90.0 --profile minimal --component rustfmt,clippy
rustup target add aarch64-apple-darwin x86_64-apple-darwin
cargo fetch --locked
python3 scripts/check.py
python3 scripts/rehearsal.py
cargo build --release --locked --offline -p duetto-host
DUETTO_HOST_BINARY="$PWD/target/release/duetto-host" swift test --package-path mac
(cd link && rustup toolchain install 1.96.0 --profile minimal --component rustfmt,clippy && rustup target add aarch64-apple-darwin x86_64-apple-darwin && cargo fetch --locked && cargo test --locked --offline)
python3 scripts/licenses.py
python3 scripts/build_mac.py
```

The final command produces dist/Duetto-0.3.0.dmg plus the ad-hoc signed universal app and separate Remote Scripts directory inside dist/Duetto-macOS-universal-dev.zip. Check its adjacent SHA-256 file in the same directory using shasum -a 256 -c Duetto-macOS-universal-dev.zip.sha256. Do not distribute as a notarized release. Only the local machine architecture is exercised by the packaging test.
