"""Smoke-test the built website on a running local static server."""
import os
import shutil
from playwright.sync_api import sync_playwright

base = os.environ.get("DUETTO_TEST_URL", "http://127.0.0.1:3000/")
with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=os.getenv("CHROMIUM") or shutil.which("chromium"))
    for width in (360, 768, 1280):
        p = browser.new_page(viewport={"width":width,"height":920})
        p.set_default_timeout(4000)
        errors = []
        p.on("pageerror", lambda err: errors.append(str(err)))
        assert p.goto(base).ok
        def fits():
            assert p.evaluate("document.documentElement.scrollWidth <= innerWidth")
        fits()
        a,b = p.locator(".dial").all()
        before = a.get_attribute("aria-valuenow")
        b.press("ArrowUp")
        assert before != a.get_attribute("aria-valuenow") == b.get_attribute("aria-valuenow")
        p.locator("#doclink").click()
        p.locator("#docs-01").wait_for(state="visible")
        fits()
        p.locator("#find").fill("wavetable")
        assert p.locator("#toc a:visible").count() > 0
        p.locator("#find").press("Enter")
        p.locator("#docs-17").wait_for(state="visible")
        p.locator("#demolink").click()
        assert a.is_visible()
        p.goto(base+"#docs-16")
        p.locator("#docs-16").wait_for(state="visible")
        fits()
        assert p.locator("#docs-16 tbody tr").count()==10
        assert p.evaluate("Array.from(document.images).every(i=>i.naturalWidth>0)")
        assert not errors, errors
        print(width, "OK")
        p.close()
    browser.close()
