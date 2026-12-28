"""Build a self-contained showcase for offline sharing from the repository root."""
from pathlib import Path
import base64, zipfile
import runpy

runpy.run_path("scripts/site.py",run_name="__main__")
base=Path('dist/pages')
output=Path('dist')
types = {'.png':'image/png', '.svg':'image/svg+xml', '.pdf':'application/pdf', '.html':'text/html'}
page=(base/'index.html').read_text()
for f in base.rglob('*'):
    if not f.is_file() or f.name in ['index.html','.nojekyll']:continue
    key=f.relative_to(base).as_posix()
    src='data:'+types[f.suffix]+';base64,'+base64.b64encode(f.read_bytes()).decode()
    page=page.replace(f'src="{key}"',f'src="{src}"')
    if key.startswith("showcase"):
        page=page.replace(f'href="{key}"',f'download="{f.name}"')
    else:
        page=page.replace(f'href="{key}" download',f'href="{src}" download="{f.name}"').replace(f'href="{key}"',f'href="{src}"')
page=page.replace('</body>','<script>document.querySelectorAll("article a[download]").forEach(a=>a.href=a.querySelector("img").src)</script></body>')
(output/'Duetto-Showcase.html').write_text(page)
with zipfile.ZipFile(output/'Duetto-Showcase.zip','w',zipfile.ZIP_DEFLATED) as z:
    z.write(output/'Duetto-Showcase.html','Duetto-Showcase.html')
    z.write('Duetto.pdf','Duetto.pdf')
