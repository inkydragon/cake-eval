"""Smoke test the generated dashboard against the frozen AllCakes snapshot."""

import os
import sys

from playwright.sync_api import sync_playwright

with sync_playwright() as pw:
    b = pw.chromium.launch(executable_path=os.environ.get("CHROME"))
    p = b.new_page(viewport={"width": 1360, "height": 940}, accept_downloads=True)
    errors = []
    p.on("pageerror", lambda e: errors.append(str(e)))
    p.goto(sys.argv[1])
    p.wait_for_timeout(850)
    print(errors, p.locator("figcaption").count())
    p.screenshot(path="../../run/allcakes-analysis/preview.png")
    assert not errors and p.locator("figcaption").count() == 4
    print("figures", p.evaluate("basePages.flatMap(s=>s[2]).length"))
    pos = p.evaluate("charts[1].convertToPixel({gridIndex:0},[0,0])")
    p.locator(".plot").nth(1).click(position=dict(x=pos[0], y=pos[1]))
    assert p.evaluate(
        "selection.length===1128 && selection.every(r=>r.reason==='unsupported_manifest')"
    )
    p.wait_for_timeout(750)
    p.click("#clear")
    with p.expect_download() as png:
        p.locator('button[title="保存图形"]').first.click()
    assert png.value.path().read_bytes().startswith(b"\x89PNG")
    p.locator("tbody tr").first.click()
    p.wait_for_selector("dialog[open]")
    p.click("#close")
    p.select_option("#range", "daily")
    p.wait_for_timeout(400)
    with p.expect_download() as download:
        p.click("#csv")
    assert len(download.value.path().read_text().splitlines()) == 31
    p.click("#reset")
    p.check("#pair")
    p.wait_for_timeout(400)
    assert p.locator(".plot").count() == 8
    assert not errors, errors
    assert p.locator("nav button").count() == 11
    p.set_default_timeout(4000)
    for i in range(11):
        p.locator("nav button").nth(i).click()
        p.wait_for_timeout(420)
        print(
            i,
            p.locator("h1").inner_text(),
            p.locator("figcaption").count(),
            errors,
            flush=True,
        )
        assert not errors
        assert p.evaluate(
            "document.querySelectorAll('canvas').length>=basePages[tab][2].length*2"
        )
        p.evaluate("""() => { for(let i=0;i<basePages[tab][2].length;i++){
         const spec=basePages[tab][2][i]
         if(spec[2].split('|').length===3)params.set('g'+tab+'_'+i,spec[2].split('|')[2])
         if(['hist','scatter','coverage'].includes(spec[1])) params.set('g'+tab+'_'+i+'l','1')
         }render()}""")
        if i in (2, 7, 8):
            p.screenshot(path=f"../../run/allcakes-analysis/tab{i}.png")
        assert not errors, errors
    p.uncheck("#pair")
    p.set_viewport_size({"width": 390, "height": 840})
    for i in range(11):
        p.locator("nav button").nth(i).click()
        p.wait_for_timeout(150)
        assert p.evaluate("document.documentElement.scrollWidth<=innerWidth"), i
        assert not errors, errors
    p.fill("#q", "no-such-module!?")
    p.wait_for_timeout(380)
    assert p.locator("tbody tr").count() == 0
    for i in range(11):
        p.locator("nav button").nth(i).click()
        p.wait_for_timeout(100)
        assert not errors, errors
    p.click("#theme")
    assert not errors, errors
    b.close()
