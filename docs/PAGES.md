# Publishing the demo and guide

The private main branch contains the engineering kit. The separate gh-pages branch contains only the static presentation. The hosted presentation is public on a personal GitHub account. Do not include production sessions, credentials, personal contact details or unreleased recordings. The noindex directive is a search preference and provides no access control.

## Build and preview

From the repository root, run `python3 scripts/site.py`. The output is dist/pages. The allowlist in that script includes the proposal PDF, the offline simulation, two brand files and four screenshots. The script generates a searchable reader from Project.md and combines it with demo.html and the files under site/. Review the public text and images before publishing.

Run `python3 -m http.server 3000 --bind 127.0.0.1 --directory dist/pages` and open http://127.0.0.1:3000/. For browser QA, install Python Playwright and Chromium and run `python3 scripts/check_site.py` in another shell. The reader uses fragment routes, so a link to a chapter opens directly without rewrite rules. Open index.html inside the extracted site archive for offline use.

## Enable GitHub Pages

In the repository's Settings → Pages, choose Deploy from a branch, gh-pages and / (root). Save. Keep main private. If the account does not support Pages for private repositories, do not change repository visibility. Use the shareable site archive until hosting is available.

## Update

Build and check the site. Check out the existing gh-pages branch in a separate clean worktree, copy only the generated files, review deletions and inspect the staged diff. Never merge main into gh-pages. Commit and push without force. Verify that the deployed site contains the expected build, the guide and the PDF. A Git branch alone does not guarantee a live site.

## Send a copy privately

From the repository root run `python3 scripts/share_site.py`. Send dist/Duetto-Showcase.zip to a reviewer. It includes a single HTML file with the demo, searchable chapters, images and embedded downloads, plus a separate PDF. Extract first, then open Duetto-Showcase.html in a desktop browser. This copy does not require GitHub access. External reference links need an internet connection.
