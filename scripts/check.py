"""Offline baseline checks after provisioning Rust and Python."""
from pathlib import Path
import csv
import subprocess
import sys
import os

os.chdir(Path(__file__).resolve().parents[1])
def run(*cmd):
    print("+", *cmd, flush=True)
    subprocess.run(cmd, check=True)

if sys.flags.optimize:
    sys.exit("Run without -O so assertions are active")
run("cargo", "fmt", "--all", "--", "--check")
run("cargo", "clippy", "--locked", "--offline", "--workspace", "--all-targets", "--", "-D", "warnings")
run("cargo", "test", "--locked", "--offline", "--workspace", "--all-targets")
run(sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v")
run(sys.executable, "scripts/site.py")
with open("docs/acceptance.csv",encoding="utf-8") as file:
    rows=list(csv.DictReader(file))
assert [int(r["ID"]) for r in rows]==list(range(1,41))
for r in rows:
    assert r["Status"] in ("UNTESTED","PARTIAL","PASS","FAIL","BLOCKED")
    if r["Status"]=="PASS":
        assert all(r[k].strip() for k in ("Mac A","Mac B","Live A","Live B","Evidence"))
html=Path("Duetto-Offline.html").read_text(encoding="utf-8")
assert html.count("data:image/png;base64,")==5
assert Path("Duetto.pdf").read_bytes().startswith(b"%PDF")
for f in Path("showcase").glob("*.png"):
    assert f.read_bytes().startswith(b"\x89PNG")
print("Repository checks passed.")
