"""Collect upstream licence notices from the exact Cargo.lock resolution."""
import json
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
meta = json.loads(subprocess.check_output(
    ["cargo", "metadata", "--locked", "--offline", "--format-version=1"], cwd=root
))
output = root / "dist" / "licenses"
for crate in meta["packages"]:
    if crate["source"] is None:
        continue
    name = crate["name"] + "-" + crate["version"]
    path = Path(crate["manifest_path"]).parent
    dest = output / name
    dest.mkdir(parents=True, exist_ok=True)
    notices = [p for p in path.iterdir() if p.is_file() and p.name.upper().startswith(("LICENSE", "COPYING", "NOTICE", "UNLICENSE"))]
    if not notices:
        raise SystemExit("Missing upstream notice for " + name)
    for file in notices:
        shutil.copyfile(file, dest / file.name)
    print(name, crate["license"])
