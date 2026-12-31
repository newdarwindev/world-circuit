#!/usr/bin/env python3
"""Offline visual and safety check for the original eight venue SVGs."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "src/art/venues.js"
CATALOG = ROOT / "src/hub/catalog.json"
EVIDENCE = Path(__file__).resolve().parent / "evidence"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def fit(context, page, width, height):
    session = context.new_cdp_session(page)
    window = session.send("Browser.getWindowForTarget")
    for _ in range(3):
        session.send("Browser.setWindowBounds", {
            "windowId": window["windowId"],
            "bounds": {"width": max(width, window["bounds"]["width"]), "height": height + 170},
        })
        page.wait_for_timeout(130)
        if page.evaluate("[innerWidth,innerHeight]") == [width, height]:
            break
        page.set_viewport_size({"width": width, "height": height})
        page.wait_for_timeout(80)
    actual = page.evaluate("[innerWidth,innerHeight]")
    session.detach()
    assert actual == [width, height], actual
    return actual


def run():
    os.umask(0o077)
    EVIDENCE.mkdir(mode=0o700, parents=True, exist_ok=True)
    source = SOURCE.read_text(encoding="utf-8")
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    mode_ids = [item["mode_id"] for item in catalog]
    result = {"source_sha256": hashlib.sha256(source.encode()).hexdigest(),
              "source_bytes": len(source.encode()), "browser": None, "viewports": [],
              "venues": [], "page_errors": [], "external_requests": []}
    html = """<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width, initial-scale=1'>
    <title>World Circuit venue art proof</title><style>
    *{box-sizing:border-box}body{margin:0;padding:22px;background:#0b1424;color:#eff7ff;font:600 15px/1.3 system-ui,sans-serif}
    h1{margin:0 0 15px;font-size:20px}.sheet{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;max-width:1260px}
    article{min-width:0;padding:8px;border:1px solid #34465f;border-radius:13px;background:#111d2e;box-shadow:0 8px 22px #0004}
    h2{font-size:13px;margin:3px 4px 1px}.venue{display:block;width:100%;aspect-ratio:480/180;border-radius:8px;overflow:hidden}
    .venue svg{display:block;width:100%;height:100%}@media(max-width:800px){.sheet{grid-template-columns:repeat(2,minmax(0,1fr))}}
    @media(max-width:480px){.sheet{grid-template-columns:1fr}body{padding:12px}}
    </style><h1>World Circuit · Venue art proof</h1><main class=sheet id=sheet></main><script>\n""" + source + "\n</script>"

    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=CHROME, headless=True)
        result["browser"] = browser.version
        context = browser.new_context(offline=True, viewport={"width": 1366, "height": 768}, device_scale_factor=1)
        page = context.new_page()
        page.set_default_timeout(5000)
        page.on("pageerror", lambda err: result["page_errors"].append(str(err)))
        page.on("request", lambda req: result["external_requests"].append(req.url)
                if req.url.startswith(("http:", "https:")) else None)
        result["viewports"].append(fit(context, page, 1366, 768))
        page.set_content(html, wait_until="domcontentloaded")
        audit = page.evaluate("""(ids)=>{
          const sheet=document.getElementById('sheet');
          const allowed=new Set(['svg','g','path','rect','circle','ellipse','line','polygon','polyline','defs','lineargradient','radialgradient','stop']);
          const rows=[];
          for(const id of ids){
            const markup=window.WCVenues.art(id);
            const wrapper=document.createElement('div');wrapper.className='venue';wrapper.innerHTML=markup;
            const svg=wrapper.querySelector('svg');if(!svg)throw new Error('missing svg '+id);
            if(svg.getAttribute('viewBox')!=='0 0 480 180')throw new Error('wrong viewBox '+id);
            if(wrapper.querySelector('text,a,image,foreignObject,script,animate,animateTransform'))throw new Error('nondecorative tag '+id);
            if(wrapper.querySelector('[href]')||Array.from(wrapper.querySelectorAll('*')).some(n=>n.hasAttributeNS('http://www.w3.org/1999/xlink','href')))throw new Error('external link '+id);
            const localIds=Array.from(wrapper.querySelectorAll('[id]'),n=>n.id);
            if(new Set(localIds).size!==localIds.length)throw new Error('duplicate local id '+id);
            for(const node of wrapper.querySelectorAll('*'))for(const attr of node.attributes){
              for(const match of attr.value.matchAll(/url\(#([^)]+)\)/g))if(!localIds.includes(match[1]))throw new Error('unresolved local gradient '+id);
            }
            for(const node of wrapper.querySelectorAll('*')){
              if(!allowed.has(node.localName.toLowerCase()))throw new Error('unexpected element '+node.localName);
              for(const attr of node.attributes){
                if(attr.name.toLowerCase().startsWith('on')||(attr.name!=='xmlns'&&/https?:|url\\s*\\((?!#)|javascript:/i.test(attr.value)))throw new Error('active/external attr '+id);
              }
            }
            const article=document.createElement('article');const heading=document.createElement('h2');heading.textContent=id;
            article.append(wrapper,heading);sheet.append(article);
            const repeat=document.createElement('div');repeat.innerHTML=window.WCVenues.art(id);
            const repeatedIds=Array.from(repeat.querySelectorAll('[id]'),n=>n.id);
            if(localIds.some(value=>repeatedIds.includes(value)))throw new Error('id collision '+id);
            rows.push({mode_id:id,bytes:new Blob([markup]).size,element_count:wrapper.querySelectorAll('*').length});
          }
          return rows;
        }""", mode_ids)
        result["venues"] = audit
        assert len(audit) == 8 and all(row["bytes"] > 900 for row in audit), audit
        assert page.evaluate("window.WCVenues.art('unknown-mode')") == ""
        page.screenshot(path=str(EVIDENCE / "venue-sheet-desktop.png"), full_page=True)

        phone_context = browser.new_context(offline=True, viewport={"width": 390, "height": 844}, device_scale_factor=1)
        phone = phone_context.new_page()
        result["viewports"].append(fit(phone_context, phone, 390, 844))
        phone.set_content(html, wait_until="domcontentloaded")
        phone.evaluate("""ids=>{const sheet=document.getElementById('sheet');for(const id of ids){
          const card=document.createElement('article'),holder=document.createElement('div'),heading=document.createElement('h2');
          holder.className='venue';holder.innerHTML=window.WCVenues.art(id);heading.textContent=id;card.append(holder,heading);sheet.append(card);
        }}""", mode_ids)
        result["phone_cards"] = phone.locator(".venue").count()
        assert result["phone_cards"] == 8
        phone.screenshot(path=str(EVIDENCE / "venue-sheet-phone.png"), full_page=True)
        assert not result["page_errors"] and not result["external_requests"], result
        (EVIDENCE / "results.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        phone_context.close()
        context.close()
        browser.close()
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    run()
