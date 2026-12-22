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
    b.close()
