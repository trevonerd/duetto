"""Build only reviewed public files. No third-party dependencies."""
from html import escape
from pathlib import Path
import re
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist" / "pages"
ASSETS = ["Duetto.pdf", "Duetto-Offline.html", "brand/icon.png",
          "brand/duetto-logo.svg", "showcase/01-room.png", "showcase/02-controls.png",
          "showcase/03-audio.png", "showcase/04-set.png"]


def read(name):
    return (ROOT / name).read_text(encoding="utf-8")


def chapter(body):
    result = []
    code = table = False
    for line in body.splitlines() + [""]:
        if table and not line.startswith("|"):
            result.append("</tbody></table></div>")
            table = False
        if line.startswith("```"):
            result.append("</pre>" if code else "<pre>")
            code = not code
        elif code:
            result.append(escape(line))
        elif line.startswith("| ---") or not line:
            continue
        elif line.startswith("|"):
            tag = "td" if table else "th"
            if not table:
                result.append('<div class="scrolltable" tabindex="0"><table><thead>')
            cells = "".join(f"<{tag}>{escape(x.strip())}</{tag}>" for x in line.split("|")[1:-1])
            result.append("<tr>" + cells + "</tr>")
            if not table:
                result.append("</thead><tbody>")
            table = True
        elif line.startswith("### "):
            result.append("<h3>" + escape(line[4:]) + "</h3>")
        elif line.startswith("!["):
            alt, path = line[2:-1].split("](")
            if path not in ASSETS:
                raise ValueError(path)
            result.append(f'<a href="{path}"><img alt="{escape(alt)}" src="{path}"></a>')
        elif line.startswith("> "):
            result.append("<blockquote>" + escape(line[2:]) + "</blockquote>")
        else:
            result.append("<p>" + re.sub(r'\[(.*?)\]\((https://[^)]+)\)',r'<a href="\2">\1</a>',escape(line)) + "</p>")
    return "\n".join(result)


def build():
    toc, articles = [], []
    sections = read("Project.md").split("\n## ")[1:]
    for n, section in enumerate(sections, 1):
        label, title, body = section.split("\n", 2)
        assert title.startswith("# ") and label.startswith(f"{n:02}")
        toc.append(f'<a href="#docs-{n:02}">{escape(label)}</a>')
        prev = f'<a href="#docs-{n-1:02}">← Previous</a>' if n>1 else '<a href="#demo">← Demo</a>'
        nex = f'<a href="#docs-{n+1:02}">Next →</a>' if n<len(sections) else '<a href="#demo">Try demo →</a>'
        articles.append(f'<article hidden id="docs-{n:02}"><small>{escape(label)}</small><h1>{escape(title[2:])}</h1>{chapter(body)}<div class="step">{prev}<span>{n} / {len(sections)}</span>{nex}</div></article>')
    assert len(articles) == 21
    page = read("demo.html").replace("Duetto • Studio demo","Duetto · One Live Set. Two studios.")
    head = '<meta name="robots" content="noindex"><meta name="description" content="Explore collaborative editing for Ableton Live 12 with a simulated two-Mac session and an illustrated product guide."><link rel="icon" href="brand/icon.png"><style>'+read("site/styles.css")+'</style>'
    page = page.replace("<body>",head+"<body>"+read("site/header.html"))
    bottom = read("site/footer.html").replace("CONTENTS","\n".join(toc)).replace("CHAPTERS","\n".join(articles))
    page = page.replace("</body>",bottom+"</body>")
    for f in ASSETS:
        (OUT/f).parent.mkdir(exist_ok=True,parents=True)
        shutil.copyfile(ROOT/f,OUT/f)
    (OUT/"index.html").write_text(page, encoding="utf-8")
    (OUT/".nojekyll").touch()
    actual = {f.relative_to(OUT).as_posix() for f in OUT.rglob("*") if f.is_file()}
    if actual != set(ASSETS) | {"index.html", ".nojekyll"}:
        sys.exit("Unexpected content in site output. Review before publishing.")
    print("Built",len(articles),"chapters and",len(actual),"public files")


if __name__ == "__main__":
    build()
