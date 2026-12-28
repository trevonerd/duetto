"""Export reviewed tracked files from a clean Git commit."""
import hashlib
import re
from pathlib import Path
import subprocess
import zipfile

root=Path(__file__).resolve().parents[1]
def git(*args):
    return subprocess.check_output(["git",*args],cwd=root)
if git("status","--porcelain"):
    raise SystemExit("Commit changes before packaging")
out=root/"dist"
out.mkdir(exist_ok=True)
target=out/"Duetto-Engineering.zip"
items={}
for item in git("ls-tree","-rz","HEAD").split(b"\0"):
    if not item:
        continue
    meta, name=item.decode().split("\t",1)
    f=Path(name)
    if not meta.startswith("100") or f.name.startswith(".env") or f.suffix.lower() not in {
        ".md",".rs",".py",".toml",".lock",".html",".svg",".png",".webp",".pdf",
        ".swift",".css",".csv",".json",".yml",".gitignore",""
    } or f.name=="SHA256SUMS":
        raise SystemExit("Review file before adding to package: "+name)
    data=git("show","HEAD:"+name)
    if re.search(rb"-----BEGIN (?:OPENSSH |RSA |EC )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}|AKIA[A-Z0-9]{16}",data):
        raise SystemExit("Review possible secret: "+name)
    items[name]=data
items["SHA256SUMS"]="".join(hashlib.sha256(data).hexdigest()+"  "+name+"\n" for name,data in items.items()).encode()
with zipfile.ZipFile(target,"w") as archive:
    for name,data in items.items():
        info=zipfile.ZipInfo("Duetto/"+name)
        info.external_attr=0o100644<<16
        archive.writestr(info,data,compress_type=zipfile.ZIP_DEFLATED)
print(target, len(items),hashlib.sha256(target.read_bytes()).hexdigest())
