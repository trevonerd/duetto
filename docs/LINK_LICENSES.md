# Rust notices for the macOS developer kit

After fetching both locked graphs from a trusted checkout, run the collector from the repository root. The root workspace and the standalone link helper each use their own Rust toolchain.

```sh
cargo fetch --locked
(cd link && cargo fetch --locked)
python3 scripts/licenses.py
```

The collector itself runs offline. It combines Cargo metadata for both macOS architectures and both manifests, including build dependencies. It consolidates identical registry versions and preserves different versions separately. Keep the entire generated `dist/licenses` tree, including `INDEX.txt`, with the app and developer archive. These are third-party terms, independent of the licence status of Duetto's own code.

## Reviewed inputs

The initial scan found 253 registry package/version pairs. It preserved 431 packaged files including nested notices, British-spelled LICENCE, COPYRIGHT, THIRD_PARTY and Unicode terms. The collector also retains ISC source-header notices from ring and rustls-webpki. The webpki-roots data licence is included. Check the index after dependency updates. A full distribution review must also address non-Cargo components.

Fifteen versions need supplemental terms. Each such package gets an explicit `SUPPLIED-TERMS.txt` with its metadata, selected terms and attribution where available. The standard texts come from the checksum-checked MIT and Apache files in the locked serde 1.0.228 source. No author or date is inferred from the build environment.

- **MIT** — The three MIT-only crates below list Mads Marquart as author and omit standalone licence files. Review of the upstream repository at the revisions recorded in their packaged Cargo VCS metadata confirmed a reference to the standard [MIT terms](https://opensource.org/license/MIT) without additional package-specific copyright wording.
  - [block2 0.6.2](https://github.com/madsmtm/objc2/blob/b4167b582b2f75f9a1be75495c41b765344fd03c/LICENSE.md)
  - [objc2 0.6.5](https://github.com/madsmtm/objc2/blob/d7d2fa23ceaa5e6096c923b081040e5d81b3b9df/LICENSE.md)
  - [objc2-encode 4.1.0](https://github.com/madsmtm/objc2/blob/8d214f5477365ffcbcbb7de058c86ed9a518efb7/LICENSE.md)
- **Apache-2.0 option** — The declared alternatives for dispatch2, objc2-core-foundation, objc2-security, objc2-system-configuration, enum-assoc, iroh-base, iroh-dns, iroh-metrics-derive, n0-error-macros and netwatch include Apache-2.0. Their packaged sources omit standalone licence files.
- **Additional attribution** — iroh and iroh-relay 1.7.0 have a BSD-3-Clause notice for code derived from Tailscale. Preserve it alongside the selected Apache-2.0 terms for the crates themselves.

## Updating the lockfiles

Review changes to source, licence expressions, authorship, vendored code and package-specific notices before distributing a new build. The collector checks known licence expressions, exact supplemental versions and compound obligations for this graph. It cannot determine the legal status of every source fragment. Never substitute terms for an unknown package simply to get a passing build. If the collector reports unexpected stale files in an existing output, inspect and move the old generated tree aside before rerunning it.
