#!/usr/bin/env python3
"""Real guest rounds check fresh opaque retry identity and one finish per run."""
import hashlib
import html
import json
import os
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT=Path(__file__).resolve().parents[2]
APP=ROOT/"src/games/camera-tag/index.html"
OUT=Path(__file__).resolve().parent
CHROME=os.environ.get("CHROMIUM","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
NONCE="0123456789abcdef0123456789abcdef"


def digest():return hashlib.sha256(APP.read_bytes()).hexdigest()
def text(locator):return " ".join(locator.inner_text().split())


def fit_window(context,page,width=1350,height=900):
    session=context.new_cdp_session(page)
    win=session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds",{"windowId":win["windowId"],
        "bounds":{"width":max(width,win["bounds"]["width"]),"height":height+170}})
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))")
    measured=session.send("Browser.getWindowForTarget")["bounds"]
    assert measured["height"]>=height+150,measured
    session.detach()
    return {"viewport":[width,height],"native_height":measured["height"]}


def wait_terminal(page,frame,timeout=65000):
    deadline=time.monotonic()+timeout/1000
    while time.monotonic()<deadline:
        if frame.locator("#winner").is_visible():return
        frame.locator("#clock").wait_for(state="visible",timeout=2000)
        page.wait_for_timeout(100)
    raise TimeoutError("Game did not render a terminal result before the browser-time bound")


def main():
    before=digest()
    nonce=NONCE
    launch={"modeId":"camera-tag","modeVersion":"v1","entryId":f"e-{nonce}-1",
            "runId":f"r-{nonce}-1","route":"portal-guest"}
    game=APP.read_text().replace("/*C1_LAUNCH*/null",json.dumps(launch))
    assert game!=APP.read_text()
    host=("<!doctype html><meta charset=utf-8><title>Local G04 Retry Contract Test</title>\n"
      "<main><h1>G04 local retry fixture</h1><pre id=messages aria-live=polite></pre>\n"
      '<iframe id=game title=CameraTag sandbox="allow-scripts" srcdoc="'+html.escape(game,quote=True)+'"></iframe></main>\n'
      "<script>\nconst frame=document.querySelector('#game'),log=document.querySelector('#messages');\n"
      "const nonce='"+nonce+"'; let count=1,active="+json.dumps(launch)+";\n"
      "const entries=[]; const show=()=>log.textContent=JSON.stringify(entries);\n"
      "addEventListener('message',event=>{\n"
      " if(event.source!==frame.contentWindow)return;\n const d=event.data;\n"
      " if(d?.type==='ndwc:again'&&d.runId===active.runId){\n"
      "   count++;active={...active,runId:'r-'+nonce+'-'+count};\n"
      "   entries.push({type:'again',previous:d.runId,next:active.runId,entryId:active.entryId});\n"
      "   frame.contentWindow.postMessage({type:'ndwc:identity',launch:active},'*');show();return;\n }\n"
      " if(d?.type==='ndwc:finish'){\n"
      "   entries.push({type:'finish',runId:d.runId,resultId:d.resultId,outcome:d.outcome,score:d.score,assisted:d.assisted});show();return;\n }\n"
      " if(d?.type==='back-to-hub'){entries.push({type:'return',modeId:d.mode_id});show()}\n});\n</script>")
    evidence={"test":"G04 real guest retry opaque identity","source":APP.name,
      "source_sha256_before":before,"route":"portal-guest","preset":"Guest · 45s",
      "identity_pattern":"e/r with same 32 lowercase-hex nonce; r counter increments from 1 to 2",
      "input":"ordinary ArrowRight down/up once per real timed round","offline":True,
      "http_requests":[],"page_errors":[],"started_utc":datetime.now(timezone.utc).isoformat()}
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True)
        evidence["browser"]=browser.version
        context=browser.new_context(offline=True,viewport={"width":1350,"height":900},reduced_motion="reduce")
        page=context.new_page();page.set_default_timeout(5000)
        page.on("pageerror",lambda e:evidence["page_errors"].append(str(e)[:160]))
        page.on("request",lambda req:evidence["http_requests"].append(req.url)
            if req.url.startswith(("http:","https:")) else None)
        evidence["window"]=fit_window(context,page)
        page.set_content(host,wait_until="load")
        frame=page.frame_locator("#game")
        frame.locator("#difficulty").select_option("standard")
        evidence["setup_note"]="" # populated from visible setup below
        evidence["setup_note"]=text(frame.locator("#difficulty-note"))
        for attempt in (1,2):
            frame.get_by_role("button",name="Start chase").click()
            page.wait_for_timeout(3300)
            page.keyboard.down("ArrowRight")
            page.wait_for_timeout(700)
            page.keyboard.up("ArrowRight")
            wait_terminal(page,frame)
            evidence.setdefault("terminals",[]).append({
                "attempt":attempt,"winner":text(frame.locator("#winner")),
                "result":text(frame.locator("#result")),"clock":text(frame.locator("#clock"))})
            page.screenshot(path=str(OUT/f"retry-attempt-{attempt}.png"))
            if attempt==1:
                frame.get_by_role("button",name="Play again").click()
                page.locator("#messages").wait_for(state="visible")
                page.wait_for_function("() => document.querySelector('#messages').textContent.includes('r-0123456789abcdef0123456789abcdef-2')")
        frame.get_by_role("button",name="Back to Portal").click()
        evidence["parent_messages"]=json.loads(text(page.locator("#messages")))
        evidence["finish_run_ids"]=[item["runId"] for item in evidence["parent_messages"] if item["type"]=="finish"]
        evidence["finish_count_by_run"]={run_id:evidence["finish_run_ids"].count(run_id) for run_id in set(evidence["finish_run_ids"])}
        evidence["return_seen"]=any(item["type"]=="return" for item in evidence["parent_messages"])
        evidence["identity_pass"]=(evidence["finish_run_ids"]==[f"r-{nonce}-1",f"r-{nonce}-2"] and
           all(v==1 for v in evidence["finish_count_by_run"].values()) and evidence["return_seen"])
        evidence["source_sha256_after"]=digest()
        evidence["source_unchanged"]=evidence["source_sha256_before"]==evidence["source_sha256_after"]
        evidence["http_request_count"]=len(evidence["http_requests"])
        evidence["http_requests"]=list(dict.fromkeys(evidence["http_requests"]))
        evidence["page_error_count"]=len(evidence["page_errors"])
        evidence["finished_utc"]=datetime.now(timezone.utc).isoformat()
        context.close();browser.close()
    evidence["status"]="PASS" if evidence["identity_pass"] and evidence["source_unchanged"] and not evidence["http_requests"] and not evidence["page_errors"] else "FAIL"
    (OUT/"retry-identity.json").write_text(json.dumps(evidence,indent=2,ensure_ascii=False)+"\n")
    print(evidence["status"],evidence.get("finish_run_ids"),evidence.get("return_seen"))
    if evidence["status"]!="PASS":raise SystemExit(1)


if __name__=="__main__":main()
