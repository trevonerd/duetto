"""Bundle reviewed notices for both macOS slices, offline, from locked Cargo sources."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist" / "licenses"
TARGETS = ("aarch64-apple-darwin", "x86_64-apple-darwin")
REGISTRY = "registry+https://github.com/rust-lang/crates.io-index"
NOTICE = re.compile(r"^(?:LICEN[CS]E|COPYING|COPYRIGHT|NOTICE|UNLICENSE|AUTHORS|"
                    r"ACKNOWLEDGEMENT|THIRD[-_]PARTY|PATENTS)", re.I)
REVIEWED = {
    "BSD-2-Clause", "BSD-3-Clause", "Zlib", "MIT", "ISC", "Apache-2.0", "Unicode-3.0",
    "CDLA-Permissive-2.0", "MIT/Apache-2.0", "Apache-2.0 / MIT", "Unlicense OR MIT",
    "MIT OR Apache-2.0", "Apache-2.0 OR MIT", "Apache-2.0 OR BSL-1.0", "Apache-2.0 AND ISC",
    "Apache-2.0 OR ISC OR MIT", "Zlib OR Apache-2.0 OR MIT", "MIT OR Apache-2.0 OR Zlib",
    "CC0-1.0 OR MIT-0 OR Apache-2.0", "BSD-3-Clause OR MIT OR Apache-2.0",
    "(MIT OR Apache-2.0) AND Unicode-3.0",
    "CC0-1.0 OR Apache-2.0 OR Apache-2.0 WITH LLVM-exception",
}
# Deliberately version-specific. New gaps require review before building a release.
MIT_ONLY = {"block2-0.6.2", "objc2-0.6.5", "objc2-encode-4.1.0"}
APACHE_OPTION = {
    "dispatch2-0.3.1", "objc2-core-foundation-0.3.2", "objc2-security-0.3.2",
    "objc2-system-configuration-0.3.2", "enum-assoc-1.5.0", "iroh-base-1.7.0",
    "iroh-dns-1.7.0", "iroh-metrics-derive-1.0.1", "n0-error-macros-1.0.3",
    "netwatch-0.20.3",
    # These two contain third-party Tailscale notices only. Keep those as well.
    "iroh-1.7.0", "iroh-relay-1.7.0",
}
TERMS = {
    "MIT": "23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3",
    "APACHE": "62c7a1e35f56406896d7aa7ca52d0cc0d272ac022b5d2796e7d6905db8a3636a",
}


def require(condition, why):
    if not condition:
        raise SystemExit(why)


def packages():
    result = {}
    for workspace in (ROOT, ROOT / "link"):
        for target in TARGETS:
            raw = subprocess.check_output(
                ["cargo", "metadata", "--locked", "--offline", "--format-version=1",
                 "--filter-platform", target], cwd=workspace
            )
            for crate in json.loads(raw)["packages"]:
                path = Path(crate["manifest_path"]).parent
                if crate["source"] is None:
                    require(path.resolve().is_relative_to(ROOT), "Unexpected external local crate")
                    continue
                name = crate["name"] + "-" + crate["version"]
                require(crate["source"] == REGISTRY and path.name == name and
                        re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.+-]+", name)
                        and not path.is_symlink(), "Review source for " + name)
                require(crate["license"] in REVIEWED and not crate["license_file"],
                        "Review licence declaration for " + name)
                previous = result.setdefault(name, crate)
                require(previous["id"] == crate["id"], "Conflicting sources for " + name)
    return result


def standard_terms(crates, label):
    path = Path(crates["serde-1.0.228"]["manifest_path"]).parent / ("LICENSE-" + label)
    require(path.is_file() and not path.is_symlink(), "Invalid standard terms")
    text = path.read_bytes()
    require(hashlib.sha256(text).hexdigest() == TERMS[label], "Review changed " + label + " terms")
    return text.decode("utf-8")


def isc_headers(path):
    # The ring root licence points to file-specific ISC copyright holders.
    headers = set()
    for file in path.rglob("*"):
        if not file.is_file():
            continue
        with file.open("rb") as stream:
            prefix = stream.read(8192)
        if b"permission to use, copy" not in prefix.lower():
            continue
        found = re.search(rb"copyright.*?connection with the use or performance of this software\.",
                          prefix, re.I | re.S)
        require(found, "Review incomplete ISC notice: " + str(file))
        headers.add(found.group().decode("utf-8"))
    require(headers, "Missing ISC source notices in " + path.name)
    return "\n\n".join(sorted(headers)) + "\n"


def collect(crates, name, crate, dest):
    path = Path(crate["manifest_path"]).parent
    dest.mkdir()
    license_id = crate["license"]
    primary = False
    for file in sorted(path.rglob("*")):
        require(not file.is_symlink(), "Unexpected symlink in " + name)
        if file.is_dir() or not NOTICE.match(file.name):
            continue
        rel = file.relative_to(path)
        require(file.is_file() and 0 < file.stat().st_size <= 1024 * 1024
                and rel.suffix.lower() in {"", ".md", ".txt"}
                and all(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]*", part) for part in rel.parts),
                "Review notice path " + str(rel))
        text = file.read_bytes()
        require(b"\0" not in text, "Unexpected binary notice " + str(rel))
        text.decode("utf-8")
        target = dest / rel
        target.parent.mkdir(exist_ok=True, parents=True)
        with target.open("xb") as out:
            out.write(text)
        if file.parent == path and file.name.upper().startswith(("LICENSE", "LICENCE", "COPYING")):
            primary = True
    if license_id == "Apache-2.0 AND ISC":
        require(name == "ring-0.17.14" and all((dest / notice).is_file() for notice in (
            "LICENSE-BoringSSL", "LICENSE-other-bits", "src/polyfill/once_cell/LICENSE-APACHE",
            "src/polyfill/once_cell/LICENSE-MIT", "third_party/fiat/LICENSE",
        )), "Review Apache and ISC notices for " + name)
    if license_id == "(MIT OR Apache-2.0) AND Unicode-3.0":
        require((dest / "LICENSE-UNICODE").is_file(), "Missing Unicode notice for " + name)
    if name in {"iroh-1.7.0", "iroh-relay-1.7.0"}:
        require((dest / "LICENSE-BSD3").is_file(), "Missing Tailscale notice for " + name)
    if name in {"ring-0.17.14", "rustls-webpki-0.103.17"}:
        (dest / "ISC-HEADERS.txt").write_text(isc_headers(path), encoding="utf-8")
    if name in MIT_ONLY | APACHE_OPTION:
        if name in MIT_ONLY:
            label = "MIT"
            require(license_id == "MIT" and crate["repository"] == "https://github.com/madsmtm/objc2"
                    and any("Mads Marquart" in author for author in crate["authors"]),
                    "Review attribution for " + name)
        else:
            label = "APACHE"
            require(license_id in {"MIT OR Apache-2.0", "Zlib OR Apache-2.0 OR MIT"},
                    "Review licence options for " + name)
        attribution = ", ".join(a.split("<")[0].strip() for a in crate["authors"])
        lines = [name, "Repository: " + crate["repository"], "Declared license: " + license_id]
        if attribution:
            lines.append("Package authors: " + attribution)
        lines.append("Standard terms supplied separately because the crate omits its own licence text.")
        lines.append("MIT License" if label == "MIT" else "Selected option: Apache-2.0")
        with (dest / "SUPPLIED-TERMS.txt").open("x", encoding="utf-8") as file:
            file.write("\n".join(lines) + "\n\n" + standard_terms(crates, label))
        print("Supplied", label, "terms for", name)
    else:
        require(primary, "Missing upstream licence, manual review required: " + name)


def main():
    crates = packages()
    require(not OUT.parent.is_symlink() and not OUT.is_symlink(), "Unsafe output path")
    OUT.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT.parent) as temp:
        stage = Path(temp) / "licenses"
        stage.mkdir()
        rows = ["Package\tDeclared licence\tSupplemental terms"]
        for name, crate in sorted(crates.items()):
            collect(crates, name, crate, stage / name)
            extra = "MIT" if name in MIT_ONLY else "Apache-2.0" if name in APACHE_OPTION else "-"
            rows.append(f"{name}\t{crate['license']}\t{extra}")
        (stage / "INDEX.txt").write_text("\n".join(rows) + "\n", encoding="utf-8")
        # Never follow stale output links or merge unknown files into the app.
        if OUT.exists():
            require(OUT.is_dir(), "Expected a generated licences directory")
            for old in OUT.rglob("*"):
                require(not old.is_symlink() and (stage / old.relative_to(OUT)).exists(),
                        "Review unexpected old output: " + str(old))
            OUT.rename(Path(temp) / "previous")
        try:
            stage.rename(OUT)
        except OSError:
            if (Path(temp) / "previous").exists():
                (Path(temp) / "previous").rename(OUT)
            raise
    print(f"Collected notices for {len(crates)} macOS registry package versions")


if __name__ == "__main__":
    main()
