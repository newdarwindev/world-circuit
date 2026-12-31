"""Two-page same-reward race, duplicate/stale delivery and visible reset."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[2]
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
UNRELATED_KEY = "qa.independent.unrelated"


def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def snap(page):
    return page.evaluate("wcSnapshot()")


def fit_window(context, page, width=1350, height=900):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {"windowId":win["windowId"],
        "bounds":{"width":max(width,win["bounds"]["width"]),"height":height+170}})
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"originalHeight":win["bounds"]["height"],"nativeHeight":after["height"],"targetContent":[width,height]}


def enter_portal(page):
    page.locator("#venues article#portal-arcade button").click()
    frame = page.locator("#player").element_handle().content_frame()
    expect(frame.get_by_label("Game prompt")).to_be_visible()
    return frame


def win_portal(frame):
    start_portal(frame)
    for right in (False,False,True,True):
        if right:
            frame.get_by_role("button",name="Right →",exact=True).click()
        frame.get_by_role("button",name="Hop",exact=True).click()
        frame.page.wait_for_timeout(460)
    expect(frame.locator("#headline")).to_have_text("Cleared!")


def start_portal(frame):
    frame.get_by_label("Game prompt").fill("frog")
    for label in ("Preview ↗", "Call a vote →", "A · Admit", "Count now", "Play cabinet"):
        frame.get_by_role("button",name=label,exact=True).click()


def wait_result(page, n):
    page.wait_for_function("n=>wcSnapshot().resultCount===n",arg=n,timeout=10000)
    return snap(page)


def storage_keys(page):
    return page.evaluate("Object.fromEntries(Object.keys(localStorage).sort().map(k=>[k,localStorage.getItem(k)]))")


def run(app: Path, out: Path, expected_sha256: str | None):
    app = app.resolve()
    digest = hashlib.sha256(app.read_bytes()).hexdigest()
    if expected_sha256:
        assert digest == expected_sha256, (digest,expected_sha256)
    out = out.resolve()
    out.parent.mkdir(parents=True,exist_ok=True)
    data = {"test":"stage-a-race-reset", "started_utc":now(), "app_file":app.name,
        "app_sha256":digest,
        "scope":"Two pages opened before either normal UI win; sequential visible Portal wins; separately labeled transport replay; visible reset/cancel; one offline browser context.",
        "status":"RUNNING", "page_errors":[], "console_errors":[], "http_requests":[]}

    def checkpoint():
        out.write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n")

    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME,headless=True)
        data["browser"] = browser.version
        ctx = browser.new_context(offline=True,viewport={"width":1350,"height":900})
        pages = [ctx.new_page(),ctx.new_page()]
        for page in pages:
            page.set_default_timeout(7000)
            page.on("pageerror",lambda err:data["page_errors"].append(str(err)[:160]))
            page.on("console",lambda msg:data["console_errors"].append(msg.text[:160]) if msg.type=="error" else None)
            page.on("request",lambda req:data["http_requests"].append(req.url) if req.url.startswith(("http:","https:")) else None)
            data.setdefault("bounds",[]).append(fit_window(ctx,page))
            page.goto(app.as_uri())
            page.evaluate("(v)=>localStorage.setItem('"+UNRELATED_KEY+"',v)","leave-me")
        before=[snap(p) for p in pages]
        assert all(not s.get("history") and not s.get("badges") for s in before), before
        data["opened_before_wins"] = True
        data["initial_snapshots"] = before
        checkpoint()

        first_frame=enter_portal(pages[0])
        win_portal(first_frame)
        first=wait_result(pages[0],1)
        data["first_visible_result"] = first["history"][-1] if first.get("history") else first["results"][-1]
        checkpoint()

        second_frame=enter_portal(pages[1])
        win_portal(second_frame)
        second=wait_result(pages[1],1)
        data["second_visible_result"] = second["history"][-1] if second.get("history") else second["results"][-1]
        data["after_second_save"] = {k:second.get(k) for k in ("persistence","identityScope","profileRevision","profileWrites","durableWrites","badges","history","results")}
        data["unique_run_ids"] = len({data["first_visible_result"]["runId"],data["second_visible_result"]["runId"]}) == 2
        data["unique_result_ids"] = len({data["first_visible_result"]["resultId"],data["second_visible_result"]["resultId"]}) == 2
        assert data["unique_run_ids"] and data["unique_result_ids"], data
        assert second["history"] and len(second["history"])==2, second
        assert second["badges"]==["portal-arcade"], second
        assert second.get("profileRevision")==2, second
        data["after_second_save"]["unrelated"] = pages[1].evaluate(f"localStorage.getItem('{UNRELATED_KEY}')")
        checkpoint()

        # Duplicate and late messages are a synthetic delivery test, isolated from gameplay credit.
        observer = pages[1]
        observer.evaluate("""()=>{
          window.__qaMessages=[];
          const p=document.querySelector('#player');
          addEventListener('message',e=>{if(e.source===p.contentWindow)window.__qaMessages.push(structuredClone(e.data))});
        }""")
        observer.reload()
        # The ordinary UI test remains the source of the natural result. Reload itself doesn't mint a result.
        before_dup=snap(observer)
        n_results=len(before_dup.get("history",[]))
        # Start a new legitimate attempt, capture its actual child-to-host terminal envelope, then replay it.
        f=enter_portal(observer)
        observer.evaluate("""()=>{
          window.__qaMessages=[];
          const p=document.querySelector('#player');
          addEventListener('message',e=>{if(e.source===p.contentWindow)window.__qaMessages.push(structuredClone(e.data))});
        }""")
        win_portal(f)
        after_natural=wait_result(observer,1)
        new_result=after_natural.get("history",[])[-1] if after_natural.get("history") else after_natural.get("results",[])[-1]
        envelopes=observer.evaluate("window.__qaMessages")
        data["captured_child_messages"] = [{"type":m.get("type") if isinstance(m,dict) else type(m).__name__,
            "action":m.get("data",{}).get("action") if isinstance(m,dict) and isinstance(m.get("data"),dict) else m.get("action") if isinstance(m,dict) else None,
            "keys":sorted(m.keys()) if isinstance(m,dict) else []} for m in envelopes]
        data["natural_replay_source"] = new_result
        # Use the host bridge's own accepted envelope if the candidate exposes one in ordinary child messages.
        # No arbitrary payload is constructed. If no terminal envelope is observable, leave duplicate/stale BLOCKED.
        terminal=[m for m in envelopes if isinstance(m,dict) and (
            m.get("action")=="finish" or
            m.get("type") in ("ndwc:finish","wc:finish","wc:result") or
            (m.get("type")=="wc:frame" and isinstance(m.get("data"),dict) and
             m["data"].get("type")=="ndwc:attempt" and m["data"].get("action")=="finish"))]
        if terminal:
            payload=terminal[-1]
            f.evaluate("d=>window.parent.postMessage(d,'*')",payload)
            observer.wait_for_timeout(100)
            duplicate=snap(observer)
            data["synthetic_duplicate"]={"payload":"replayed captured real terminal envelope", "history_count":len(duplicate.get("history",[])),
                "profile_revision":duplicate.get("profileRevision"),"result_count":duplicate.get("resultCount"),"snapshot_keys":sorted(duplicate.keys())}
            data["synthetic_duplicate"]["no_extra_history"] = len(duplicate.get("history",[])) == len(after_natural.get("history",[]))
            data["synthetic_duplicate"]["no_revision_increment"] = duplicate.get("profileRevision")==after_natural.get("profileRevision")
            assert data["synthetic_duplicate"]["no_extra_history"],data["synthetic_duplicate"]
            assert data["synthetic_duplicate"]["no_revision_increment"],data["synthetic_duplicate"]
            checkpoint()
            observer.locator("#leave").click()
            stale_frame=enter_portal(observer)
            start_portal(stale_frame)
            observer.wait_for_function("()=>wcSnapshot().activeRunId!==null",timeout=7000)
            restarted=snap(observer)
            active=restarted["activeRunId"]
            stale_frame.evaluate("d=>window.parent.postMessage(d,'*')",payload)
            observer.wait_for_timeout(100)
            stale=snap(observer)
            data["synthetic_stale"]={"payload_run_id":new_result["runId"],"active_before":active,"active_after":stale["activeRunId"],
                "history_count":len(stale.get("history",[])),"profile_revision":stale.get("profileRevision"),
                "did_not_replace_active":stale["activeRunId"]==active,
                "no_extra_history":len(stale.get("history",[]))==len(restarted.get("history",[])),
                "no_revision_increment":stale.get("profileRevision")==restarted.get("profileRevision")}
            assert data["synthetic_stale"]["did_not_replace_active"] and data["synthetic_stale"]["no_extra_history"] and data["synthetic_stale"]["no_revision_increment"],data["synthetic_stale"]
            observer.locator("#leave").click()
        else:
            data["synthetic_duplicate"]={"status":"BLOCKED","reason":"No natural terminal envelope exposed to same-origin test observer"}
        checkpoint()

        # Return to the hub and verify reload, then cancel reset and confirm reset.
        if pages[1].locator("#leave").is_visible():
            pages[1].locator("#leave").click()
        pages[1].reload()
        reload_state=snap(pages[1])
        data["reload_before_reset"]={k:reload_state.get(k) for k in ("profileRevision","badges","history","cosmetics","persistence","identityScope")}
        assert len(reload_state.get("history",[]))==3, reload_state
        assert reload_state.get("badges")==["portal-arcade"]
        assert pages[1].evaluate(f"localStorage.getItem('{UNRELATED_KEY}')") == "leave-me"
        checkpoint()
        reset_button=pages[1].locator("#reset-profile")
        data["reset_ancestry"]=reset_button.evaluate("e=>{const a=[];for(let n=e;n&&n!==document.body;n=n.parentElement)a.push({tag:n.tagName,id:n.id,cls:String(n.className),hidden:n.hidden,open:n.open??null,display:getComputedStyle(n).display});return a}")
        for i in range(pages[1].locator("details").count()):
            detail=pages[1].locator("details").nth(i)
            if detail.locator("#reset-profile").count() and not detail.evaluate("e=>e.open"):
                detail.locator("summary").click()
        data["reset_button_visible"] = reset_button.is_visible()
        checkpoint()
        expect(reset_button).to_be_visible()
        reset_button.click()
        dialog=pages[1].get_by_role("dialog")
        expect(dialog).to_be_visible()
        dialog_buttons=dialog.locator("button")
        data["reset_dialog_buttons"]=[{"text":dialog_buttons.nth(i).inner_text(),"id":dialog_buttons.nth(i).get_attribute("id")} for i in range(dialog_buttons.count())]
        cancel=None
        for i in range(dialog_buttons.count()):
            candidate=dialog_buttons.nth(i)
            if candidate.get_attribute("id")!="confirm-reset":
                cancel=candidate
                break
        assert cancel is not None,data["reset_dialog_buttons"]
        checkpoint()
        cancel.click()
        cancelled=snap(pages[1])
        data["reset_cancel_preserved"] = len(cancelled.get("history",[]))==3 and cancelled.get("badges")==["portal-arcade"]
        assert data["reset_cancel_preserved"],cancelled
        pages[1].locator("#reset-profile").click()
        pages[1].locator("#confirm-reset").click()
        pages[1].wait_for_function("()=>{const s=wcSnapshot();return !s.history.length&&!s.badges.length}",timeout=10000)
        reset=snap(pages[1])
        data["reset_confirmed"]={k:reset.get(k) for k in ("profileRevision","badges","history","cosmetics","profileWrites","durableWrites")}
        data["unrelated_after_reset"] = pages[1].evaluate(f"localStorage.getItem('{UNRELATED_KEY}')")
        assert data["unrelated_after_reset"] == "leave-me"
        assert not reset.get("history") and not reset.get("badges"), reset
        data["ended_utc"] = now()
        data["status"] = "PASS" if not data.get("synthetic_duplicate",{}).get("status") == "BLOCKED" else "PARTIAL_BLOCKED"
        assert not data["http_requests"] and not data["page_errors"] and not data["console_errors"],data
        assert hashlib.sha256(app.read_bytes()).hexdigest()==digest
        checkpoint()
        ctx.close()
        browser.close()


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--app",default="dist/dev03/World-Circuit.html")
    p.add_argument("--out",default="tests/independent/results/dev03-race-reset.json")
    p.add_argument("--expected-sha256",default=None)
    a=p.parse_args()
    app=Path(a.app); out=Path(a.out)
    run(ROOT/app if not app.is_absolute() else app,ROOT/out if not out.is_absolute() else out,a.expected_sha256)


if __name__=="__main__":
    main()
