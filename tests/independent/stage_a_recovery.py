"""Black-box legacy migration and isolated local-storage failure checks."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT=Path(__file__).resolve().parents[2]
CHROME=os.environ.get("CHROMIUM","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
LEGACY_VISITS="aniagents.circuit.visits.8"
LEGACY_BALL="aniagents.worldcircuit.windowball.r1"
UNRELATED="qa.independent.unrelated"
LEGACY_VISITS_VALUE='["game-mutation"]'
LEGACY_BALL_VALUE='{"count":7,"bank":false,"last":"3–5","rally":11,"future":"preserve"}'


def now():return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
def snap(page):return page.evaluate("wcSnapshot()")

def fit_window(context,page,width=1350,height=900):
    s=context.new_cdp_session(page);w=s.send("Browser.getWindowForTarget")
    s.send("Browser.setWindowBounds",{"windowId":w["windowId"],"bounds":{"width":max(width,w["bounds"]["width"]),"height":height+170}})
    page.wait_for_timeout(160);page.evaluate("()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)))")
    a=s.send("Browser.getWindowForTarget")["bounds"];assert a["height"]>=height+150;s.detach()
    return {"originalHeight":w["bounds"]["height"],"nativeHeight":a["height"],"targetContent":[width,height]}

def enter_portal(page):
    page.locator("#venues article#portal-arcade button").click()
    fr=page.locator("#player").element_handle().content_frame()
    expect(fr.get_by_label("Game prompt")).to_be_visible()
    return fr

def win_portal(fr):
    fr.get_by_label("Game prompt").fill("frog")
    for label in ("Preview ↗","Call a vote →","A · Admit","Count now","Play cabinet"):
        fr.get_by_role("button",name=label,exact=True).click()
    for right in (False,False,True,True):
        if right:fr.get_by_role("button",name="Right →",exact=True).click()
        fr.get_by_role("button",name="Hop",exact=True).click();fr.page.wait_for_timeout(460)
    expect(fr.locator("#headline")).to_have_text("Cleared!")

def run(app:Path,out:Path,expected_sha256:str|None):
    app=app.resolve();digest=hashlib.sha256(app.read_bytes()).hexdigest()
    if expected_sha256:assert digest==expected_sha256,(digest,expected_sha256)
    out=out.resolve();out.parent.mkdir(parents=True,exist_ok=True)
    data={"test":"stage-a-recovery","started_utc":now(),"app_file":app.name,"app_sha256":digest,
        "scope":"Offline browser contexts. Legacy data is fixture-seeded. Write/read failure modes are JS test-browser storage doubles. Result completion uses ordinary Portal controls.",
        "page_errors":[],"console_errors":[],"http_requests":[],"status":"RUNNING"}
    def save():out.write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n")
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True);data["browser"]=browser.version

        # One-time fixture seeding. The sentinel is session scoped so reload cannot rewrite legacy values.
        ctx=browser.new_context(offline=True,viewport={"width":1350,"height":900})
        ctx.add_init_script(f"""(()=>{{if(window===window.top&&!sessionStorage.getItem('__qa_legacy_seeded')){{
          localStorage.setItem('{LEGACY_VISITS}',{json.dumps(LEGACY_VISITS_VALUE)});
          localStorage.setItem('{LEGACY_BALL}',{json.dumps(LEGACY_BALL_VALUE)});
          localStorage.setItem('{UNRELATED}','keep');sessionStorage.setItem('__qa_legacy_seeded','1');}}}})()""")
        page=ctx.new_page();page.set_default_timeout(7000);data["bounds"]=fit_window(ctx,page)
        page.on("pageerror",lambda e:data["page_errors"].append(str(e)[:160]))
        page.on("console",lambda m:data["console_errors"].append(m.text[:160]) if m.type=="error" else None)
        page.on("request",lambda r:data["http_requests"].append(r.url) if r.url.startswith(("http:","https:")) else None)
        page.goto(app.as_uri());first=snap(page)
        before=page.evaluate("ks=>Object.fromEntries(ks.map(k=>[k,localStorage.getItem(k)]))",[LEGACY_VISITS,LEGACY_BALL,UNRELATED])
        assert before[LEGACY_VISITS]==LEGACY_VISITS_VALUE and before[LEGACY_BALL]==LEGACY_BALL_VALUE,before
        data["legacy_first_load"]={"snapshot":first,"raw_keys":before}
        assert not first.get("history") and not first.get("badges"),first
        page.reload();again=snap(page)
        after=page.evaluate("ks=>Object.fromEntries(ks.map(k=>[k,localStorage.getItem(k)]))",[LEGACY_VISITS,LEGACY_BALL,UNRELATED])
        data["legacy_after_reload"]={"snapshot":again,"raw_keys":after,"same_raw_values":before==after}
        assert before==after,(before,after)
        assert not again.get("history") and not again.get("badges"),again
        data["legacy_idempotent"] = first.get("profileRevision")==again.get("profileRevision")
        assert data["legacy_idempotent"],(first,again)
        ctx.close();save()

        # One-shot setItem failure is armed only after portal setup, immediately before a real terminal.
        ctx=browser.new_context(offline=True,viewport={"width":1350,"height":900})
        ctx.add_init_script("""(()=>{const original=Storage.prototype.setItem;window.__qaArmed=false;window.__qaFaulted=false;window.__qaFaultCount=0;
          Storage.prototype.setItem=function(k,v){if(window.__qaArmed&&!window.__qaFaulted){window.__qaFaulted=true;window.__qaFaultCount++;
            throw new DOMException('independent one-shot interruption','QuotaExceededError')}
            return original.call(this,k,v)}})()""")
        page=ctx.new_page();page.set_default_timeout(7000);page.on("pageerror",lambda e:data["page_errors"].append(str(e)[:160]))
        page.on("console",lambda m:data["console_errors"].append(m.text[:160]) if m.type=="error" else None)
        page.on("request",lambda r:data["http_requests"].append(r.url) if r.url.startswith(("http:","https:")) else None)
        fit_window(ctx,page);page.goto(app.as_uri());fr=enter_portal(page);page.evaluate("window.__qaArmed=true")
        win_portal(fr);page.wait_for_function("wcSnapshot().resultCount===1",timeout=10000);fault=snap(page)
        faulted=page.evaluate("window.__qaFaultCount")
        data["one_shot_write_failure"]={"injected_faults":faulted,"snapshot":fault,
            "warning_visible":page.locator("#profile-warning").is_visible(),"durable_before_reload":fault.get("durableWrites"),
            "result_count":fault.get("resultCount"),"accepted_results":fault.get("results")}
        assert faulted==1,faulted
        assert fault.get("resultCount")==1 and len(fault.get("results",[]))==1,fault
        page.evaluate("window.__qaArmed=false")
        page.locator("#leave").click()
        page.wait_for_function("()=>wcSnapshot().activeMode===null")
        status_text=page.locator("body").inner_text()
        data["one_shot_write_failure"]["status_text_after_return"]=status_text
        data["one_shot_write_failure"]["warning_visible_after_return"]="session only" in status_text.lower()
        page.reload();recovered=snap(page)
        data["one_shot_write_failure"]["after_reload"]={k:recovered.get(k) for k in ("profileRevision","history","badges","cosmetics","persistence")}
        assert len(recovered.get("history",[])) in (0,1),recovered
        if recovered.get("history"):
            assert len(recovered["history"])==1 and recovered["history"][0]["modeId"]=="portal-arcade",recovered
        ctx.close();save()

        # Read denial uses a fresh context and does not re-use legacy bytes or the previous test's profile.
        ctx=browser.new_context(offline=True,viewport={"width":1350,"height":900})
        ctx.add_init_script("""(()=>{const original=Storage.prototype.getItem;window.__qaReadDenied=0;
          Storage.prototype.getItem=function(k){window.__qaReadDenied++;throw new DOMException('independent read denial','SecurityError')}})()""")
        page=ctx.new_page();page.set_default_timeout(7000);page.on("pageerror",lambda e:data["page_errors"].append(str(e)[:160]))
        page.on("console",lambda m:data["console_errors"].append(m.text[:160]) if m.type=="error" else None)
        page.on("request",lambda r:data["http_requests"].append(r.url) if r.url.startswith(("http:","https:")) else None)
        fit_window(ctx,page);page.goto(app.as_uri());before_denial=snap(page)
        fr=enter_portal(page);win_portal(fr);page.wait_for_function("wcSnapshot().resultCount===1",timeout=10000)
        denied=snap(page)
        data["read_denial"]={"storage_reads_thrown":page.evaluate("window.__qaReadDenied"),
            "before":before_denial,"during":{"persistence":denied.get("persistence"),"identityScope":denied.get("identityScope"),
                "resultCount":denied.get("resultCount"),"profileRevision":denied.get("profileRevision"),"profileWrites":denied.get("profileWrites"),
                "durableWrites":denied.get("durableWrites"),"results":denied.get("results")},
            "warning_visible":page.locator("#profile-warning").is_visible()}
        assert data["read_denial"]["storage_reads_thrown"]>0
        assert denied.get("resultCount")==1 and denied.get("durableWrites",0)==0,denied
        page.locator("#leave").click()
        page.wait_for_function("()=>wcSnapshot().activeMode===null")
        status_text=page.locator("body").inner_text()
        data["read_denial"]["status_text_after_return"]=status_text
        data["read_denial"]["warning_visible_after_return"]="session only" in status_text.lower()
        page.reload();after_denial=snap(page)
        data["read_denial"]["after_reload"]={k:after_denial.get(k) for k in ("profileRevision","history","badges","persistence","resultCount")}
        assert not after_denial.get("history") and not after_denial.get("badges"),after_denial
        ctx.close()

        data["ended_utc"]=now()
        assert not data["http_requests"] and not data["page_errors"] and not data["console_errors"],data
        assert hashlib.sha256(app.read_bytes()).hexdigest()==digest
        data["status"]="PASS"
        save();browser.close()
        print("PASS",digest,data["ended_utc"],flush=True)

def main():
    p=argparse.ArgumentParser();p.add_argument("--app",default="dist/dev03/World-Circuit.html")
    p.add_argument("--out",default="tests/independent/results/dev03-recovery.json");p.add_argument("--expected-sha256",default=None)
    a=p.parse_args();app=Path(a.app);out=Path(a.out)
    run(ROOT/app if not app.is_absolute() else app,ROOT/out if not out.is_absolute() else out,a.expected_sha256)

if __name__=="__main__":main()
