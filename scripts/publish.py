"""Initial private publication from an unmodified Duetto handoff ZIP."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
NAME = "trevonerd/duetto"
OWNER = NAME.split("/")[0]


def run(*args, cwd=ROOT):
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def inventory():
    files = {}
    for line in (ROOT / "SHA256SUMS").read_text().splitlines():
        digest, name = line.split("  ", 1)
        path = ROOT / name
        if not path.resolve().is_relative_to(ROOT) or path.is_symlink() or any(
            x in {".git", "target", "..", ".env"} for x in Path(name).parts
        ) or Path(name).is_absolute():
            sys.exit("Unsafe path")
        data = path.read_bytes()
        if hashlib.sha256(data).hexdigest() != digest or name in files:
            sys.exit("Invalid inventory entry " + name)
        files[name] = data
    if not files or "AGENTS.md" not in files:
        sys.exit("Incomplete archive")
    print("Verified", len(files), "files")
    return files


def publish(files):
    if run("gh", "api", "user", "--jq", ".login") != OWNER:
        sys.exit("Wrong account")
    try:
        run("gh", "api", "repos/" + NAME)
    except subprocess.CalledProcessError:
        run("gh", "repo", "create", NAME, "--private")
    info = json.loads(run("gh", "api", "repos/" + NAME))
    if info["full_name"] != NAME or not info["private"] or not info["permissions"]["push"]:
        sys.exit("Destination must be private and writable")
    url = "https://github.com/" + NAME + ".git"
    git = ["git", "-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential"]
    if run(*git, "ls-remote", url):
        sys.exit("Destination already contains work")
    with tempfile.TemporaryDirectory() as temp:
        for name, data in files.items():
            dest = Path(temp) / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
        run("git", "init", "-b", "main", cwd=temp)
        run("git", "add", "--", *files, cwd=temp)
        run("git", "-c", "user.name=Duetto", "-c", "user.email=trevonerd@users.noreply.github.com",
            "commit", "-m", "Initialize Duetto engineering kit", cwd=temp)
        run(*git, "push", url, "HEAD:refs/heads/main", cwd=temp)
        sha = run("git", "rev-parse", "HEAD", cwd=temp)
        if run(*git, "ls-remote", url, "refs/heads/main").split()[0] != sha:
            sys.exit("Verify remote commit manually")
        print("Verified private repository", NAME, sha)


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--publish"]):
        sys.exit("Usage: python3 scripts/publish.py [--publish]")
    contents = inventory()
    if sys.argv[1:]:
        publish(contents)
