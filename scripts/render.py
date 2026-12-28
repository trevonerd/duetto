"""Regenerate the product book and smoke-test the offline demo with local Chromium."""
import os
import shutil
from pathlib import Path
from playwright.sync_api import sync_playwright

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=os.getenv("CHROMIUM") or shutil.which("chromium"))
    ctx = browser.new_context(offline=True)
    page = ctx.new_page()
    page.set_content(Path("book.html").read_text())
    margins = page.evaluate("""Array.from(document.querySelectorAll('article'), a => {
       const footer = a.querySelector('footer')
       return Math.floor(footer.getBoundingClientRect().top -
          footer.previousElementSibling.getBoundingClientRect().bottom)
    })""")
    print("Page clearances", margins)
    assert len(margins)==22 and min(margins)>6
    page.pdf(path="Duetto.pdf", prefer_css_page_size=True, print_background=True)
    for width in (320,390,768,1280):
        page=ctx.new_page()
        page.set_viewport_size({"width":width,"height":850})
        page.set_content(Path("Duetto-Offline.html").read_text())
        assert page.evaluate('Array.from(document.images).filter(i=>i.naturalWidth>0).length') == 5
        for i in [0,1]:
            dial=page.locator('.dial').nth(i)
            old=dial.get_attribute('aria-valuenow')
            a=dial.bounding_box()
            x,y=a['x']+a['width']/2,a['y']+a['height']/2
            page.mouse.move(x,y)
            page.mouse.down()
            page.mouse.move(x,y+21)
            page.mouse.up()
            assert old!=dial.get_attribute('aria-valuenow')==page.locator('.dial').nth(1-i).get_attribute('aria-valuenow')
        for view in ('Room','Set','Audio'):
            page.get_by_role('button',name=view,exact=True).click()
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        page.get_by_text('Finish demo transfer').click()
        assert 'Clip linked' in page.inner_text('body')
        page.close()
    print("Offline gallery and controls verified at four widths")
    browser.close()
