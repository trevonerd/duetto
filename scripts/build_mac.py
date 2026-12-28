"""Build and validate a disposable, ad-hoc signed universal macOS developer kit."""
import hashlib
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist"
TARGETS = ("aarch64-apple-darwin", "x86_64-apple-darwin")
VERSION = "0.3.0"


def run(*cmd):
    print("+", *cmd, flush=True)
    subprocess.run(cmd, check=True)


def icon(temp, resources):
    icons = temp / "Duetto.iconset"
    icons.mkdir()
    for points in [16, 32, 128, 256, 512]:
        for scale in [1, 2]:
            px = str(points * scale)
            suffix = "@2x" if scale == 2 else ""
            file = icons / f"icon_{points}x{points}{suffix}.png"
            run("sips", "-z", px, px, "brand/icon.png", "--out", file)
    run("iconutil", "-c", "icns", icons, "-o", resources / "Duetto.icns")


def universal(temp, dest):
    """Build architecture slices independently for predictable SwiftPM output paths."""
    slices = []
    for arch in ("arm64", "x86_64"):
        args = ["swift", "build", "--package-path", "mac", "--arch", arch,
                "--scratch-path", str(temp / ("swift-" + arch)), "-c", "release"]
        run(*args)
        folder = Path(subprocess.check_output([*args, "--show-bin-path"], text=True).strip())
        slices.append(folder / "Duetto")
    run("lipo", "-create", *slices, "-output", dest / "Duetto")
    hosts = [ROOT / "target" / triple / "release" / "duetto-host" for triple in TARGETS]
    run("lipo", "-create", *hosts, "-output", dest / "duetto-host")
    links = [ROOT / "link" / "target" / triple / "release" / "duetto-link" for triple in TARGETS]
    run("lipo", "-create", *links, "-output", dest / "duetto-link")
    for name in ("Duetto", "duetto-host", "duetto-link"):
        (dest / name).chmod(0o755)
        run("lipo", dest / name, "-verify_arch", "arm64", "x86_64")


def build():
    if sys.platform != "darwin":
        sys.exit("Use a Mac with Xcode selected. Linux can run scripts/rehearsal.py.")
    os.chdir(ROOT)
    os.environ["MACOSX_DEPLOYMENT_TARGET"] = "13.0"
    OUT.mkdir(exist_ok=True)
    if sys.argv[1:] not in ([], ["--ci-link-slices"]):
        sys.exit("Unexpected build option")
    for target in TARGETS:
        if not sys.argv[1:]:
            subprocess.run(["cargo", "build", "--release", "--locked", "--offline",
                            "--target", target], cwd=ROOT / "link", check=True)
        run("cargo", "build", "--release", "--locked", "--offline", "-p",
            "duetto-host", "--target", target)
    with tempfile.TemporaryDirectory(dir=OUT) as work:
        temp = Path(work)
        kit = temp / "Duetto-Developer"
        app = kit / "Duetto.app"
        contents = app / "Contents"
        binaries = contents / "MacOS"
        resources = contents / "Resources"
        binaries.mkdir(parents=True)
        resources.mkdir()
        info = {
            "CFBundleIdentifier": "io.github.trevonerd.duetto.dev",
            "CFBundleExecutable": "Duetto", "CFBundleName": "Duetto",
            "CFBundleDisplayName": "Duetto", "CFBundleShortVersionString": VERSION,
            "CFBundleVersion": "3", "CFBundlePackageType": "APPL",
            "CFBundleIconFile": "Duetto", "LSMinimumSystemVersion": "13.0",
            "NSLocalNetworkUsageDescription": "Connect two Duetto panels over an encrypted connection.",
            "NSHighResolutionCapable": True, "NSPrincipalClass": "NSApplication",
        }
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        icon(temp, resources)
        universal(temp, binaries)
        bundled = resources / "Remote Scripts" / "Duetto"
        bundled.mkdir(parents=True)
        for name in ("__init__.py", "session.py", "binding.py", "wire.py"):
            shutil.copyfile(ROOT / "bridge" / "Duetto" / name, bundled / name)
        shutil.copytree(OUT / "licenses", resources / "licenses")
        run("codesign", "--force", "--sign", "-", binaries / "duetto-host")
        run("codesign", "--force", "--sign", "-", binaries / "duetto-link")
        run("codesign", "--force", "--sign", "-", app)
        run("codesign", "--verify", "--deep", "--strict", "--verbose=2", app)
        run(sys.executable, "scripts/rehearsal.py", "--binary", binaries / "duetto-host")
        packaged = kit / "Remote Scripts" / "Duetto"
        packaged.mkdir(parents=True)
        for file in Path("bridge/Duetto").glob("*.py"):
            shutil.copyfile(file, packaged / file.name)
        assert (packaged / "__init__.py").exists()
        for filename in ("docs/QUICKSTART.md", "docs/LIVE_PROBE.md", "docs/DEPENDENCIES.md"):
            shutil.copyfile(filename, kit / Path(filename).name)
        shutil.copytree(OUT / "licenses", kit / "licenses")
        filename = "Duetto-macOS-universal-dev.zip"
        archive = temp / filename
        run("ditto", "-c", "-k", "--keepParent", "--norsrc", kit, archive)
        run("unzip", "-tq", archive)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        archive.replace(OUT / filename)
        (OUT / (filename + ".sha256")).write_text(f"{digest}  {filename}\n")
        print("Ad-hoc developer build", digest)
        image_root = temp / "disk"
        image_root.mkdir()
        shutil.copytree(app, image_root / app.name)
        (image_root / "Applications").symlink_to("/Applications", target_is_directory=True)
        for doc in ("QUICKSTART", "LIVE_PROBE"):
            shutil.copyfile(kit / (doc + ".md"), image_root / (doc + ".txt"))
        dmg = temp / ("Duetto-" + VERSION + ".dmg")
        run("hdiutil", "create", "-volname", "Duetto", "-format", "UDZO",
            "-fs", "HFS+", "-srcfolder", image_root, dmg)
        run("hdiutil", "verify", dmg)
        digest = hashlib.sha256(dmg.read_bytes()).hexdigest()
        dmg.replace(OUT / dmg.name)
        (OUT / (dmg.name + ".sha256")).write_text(f"{digest}  {dmg.name}\n")
        print("Verified installer image", digest)


if __name__ == "__main__":
    build()
