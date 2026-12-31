"""Offline integrated Zoo Shift qualification through ordinary visible browser controls."""
from __future__ import annotations
import argparse, hashlib, json, os, time, traceback
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import sync_playwright, expect

PIN_RC5 = "37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")

def now(): return datetime.now(timezone.utc).isoformat(timespec="milliseconds")
def sha(p): return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def emit(p, x): Path(p).write_text(json.dumps(x, ensure_ascii=False, indent=2)+"\n")
def checkpoint(report,out,label,page,frame=None):
    item={"label":label,"at_utc":now(),"host":snap(page)}
    if frame is not None:
        item["visible"]={"headline":frame.locator("#headline").inner_text(),"clock":frame.locator("#time").inner_text() if frame.locator("#time").count() else None}
    report.setdefault("progress",[]).append(item); emit(out/"qualification.json",report)
def snap(page): return page.evaluate("wcSnapshot()")
def wait(page, pred, timeout=8):
    end=time.monotonic()+timeout; state=None
    while time.monotonic()<end:
        state=snap(page)
        if pred(state): return state
        page.wait_for_timeout(35)
    raise AssertionError(("host state deadline", state))
def fit(page,w,h):
    s=page.context.new_cdp_session(page); win=s.send("Browser.getWindowForTarget")
    for _ in range(3):
        s.send("Browser.setWindowBounds",{"windowId":win["windowId"],"bounds":{"width":max(w,win["bounds"]["width"]),"height":h+170}})
        page.wait_for_timeout(130)
        if page.evaluate("[innerWidth,innerHeight]")==[w,h]: break
        page.set_viewport_size({"width":w,"height":h}); page.wait_for_timeout(80)
    actual=page.evaluate("[innerWidth,innerHeight]"); bounds=s.send("Browser.getWindowForTarget")["bounds"]; s.detach()
    assert actual==[w,h] and bounds["height"]>=h+140,(actual,bounds)
    return {"css":actual,"outer":[bounds["width"],bounds["height"]]}
def child(page): return page.locator("#player").element_handle().content_frame()
def enter(page):
    page.locator("#venues article#zoo-shift button").first.click()
    wait(page,lambda x:x["activeMode"]=="zoo-shift" and x["frameReady"])
    frame=child(page); expect(frame.locator("button:visible").first).to_be_visible(); return frame
def leave(page):
    page.locator("#leave").click()
    expect(page.locator("#venues article#zoo-shift button").first).to_be_focused()
    assert snap(page)["activeMode"] is None

def wait_room(frame, room):
    pos={0:("25%","25%"),1:("75%","25%"),2:("25%","75%"),3:("75%","75%"),4:("50%","50%")}[room]
    expect(frame.locator("#runner")).to_have_attribute("style", __import__('re').compile(".*"))
    end=time.monotonic()+5
    while time.monotonic()<end:
        got=frame.locator("#runner").evaluate("e=>[e.style.left,e.style.top]")
        if got==list(pos): return
        frame.page.wait_for_timeout(30)
    raise AssertionError(("runner did not reach room",room,got))
def pipeline(frame,page):
    deliveries=0
    for round_no,count in enumerate((4,5,6),1):
        for _ in range(count):
            pick=frame.locator("#arena button.pick").first
            origin=int(pick.get_attribute("id").removeprefix("room")); pick.click(); wait_room(frame,origin)
            page.keyboard.press("Space"); frame.locator("#midway").click(); wait_room(frame,4)
            page.keyboard.press("Space")
            drop=frame.locator("#arena button.drop").first
            destination=int(drop.get_attribute("id").removeprefix("room")); drop.click(); wait_room(frame,destination)
            page.keyboard.press("Space"); deliveries+=1
        if round_no<3:
            expect(frame.locator("#headline")).to_have_text("Round clear!")
            frame.get_by_role("button",name="Next round",exact=True).click()
    expect(frame.locator("#headline")).to_have_text("Activity clear!")
    return {"rounds":3,"deliveries":deliveries,"terminal":"Activity clear!"}
def raid(frame,page,report,out):
    completed=[]
    for seat in (0,1):
        plan=frame.locator(f"#plan{seat}")
        for _ in range(3):
            if "Ready!" in plan.inner_text(): break
            before=plan.inner_text()
            part=plan.locator("b").first.inner_text()
            button=frame.locator(f".station:nth-child({seat+1}) .pads button").filter(has_text=part)
            button.click(); checkpoint(report,out,f"raid-seat-{seat}-collected-{_+1}",page,frame)
            after=plan.inner_text()
            report["progress"][-1]["visible"]["plan_before"]=before
            report["progress"][-1]["visible"]["plan_after"]=after
            report["progress"][-1]["visible"]["chosen_part"]=part
            emit(out/"qualification.json",report)
        assert "Ready!" in plan.inner_text(),("station did not become ready",seat,plan.inner_text())
    assert all("Ready!" in frame.locator(f"#plan{seat}").inner_text() for seat in (0,1))
    frame.locator(".fit").nth(0).click(); frame.locator(".fit").nth(1).click()
    completed=[0,1]
    expect(frame.locator("#headline")).to_have_text("Activity clear!",timeout=7000)
    return {"assembled_seats":completed,"terminal":"Activity clear!"}
def signal_code(frame): return frame.locator(".code > div").inner_text().splitlines()[-1].strip()
def reach_signal_room(frame,code,match):
    rooms=[]
    for _step in range(4):
        value=frame.locator(".local-symbol").inner_text()
        rooms.append(value)
        if (code in value)==match: return value,rooms
        frame.get_by_role("button",name="Next room →",exact=True).click()
    raise AssertionError(("visible receiver room scan failed",code,match,rooms))
def signal_fail(frame):
    failures=[]
    for _ in range(3):
        code=signal_code(frame)
        frame.get_by_role("button",name="Pass to receiver · Space",exact=True).click()
        expect(frame.locator(".receiver")).to_be_visible()
        observed,scan=reach_signal_room(frame,code,False)
        frame.get_by_role("button",name="Confirm local symbol · Space",exact=True).click()
        failures.append({"called":code,"observed_wrong_symbol":observed,"visible_scan":scan})
    expect(frame.locator("#headline")).to_contain_text("Shift over",timeout=7000)
    return failures
def signal_win(frame):
    rounds=[]
    for _ in range(4):
        code=signal_code(frame)
        frame.get_by_role("button",name="Pass to receiver · Space",exact=True).click()
        expect(frame.locator(".receiver")).to_be_visible()
        observed,scan=reach_signal_room(frame,code,True)
        frame.get_by_role("button",name="Confirm local symbol · Space",exact=True).click()
        rounds.append({"called":code,"confirmed":observed,"visible_scan":scan})
    expect(frame.locator("#headline")).to_have_text("Activity clear!",timeout=7000)
    return rounds
def duel(frame,page):
    rooms=("Art Studio","Library","Café","Stage"); done=[]
    for _ in range(4):
        hint=frame.locator("#hint").inner_text(); name=next(x for x in rooms if x in hint); i=rooms.index(name)
        frame.locator(f"#choices1 button[data-act='r{i}']").click(); frame.locator(f"#choices2 button[data-act='p2r{i}']").click()
        end=time.monotonic()+5
        while time.monotonic()<end:
            if frame.locator("#belt").evaluate("e=>e.classList.contains('inside') && e.classList.contains('inside2')"): break
            page.wait_for_timeout(12)
        else: raise AssertionError("both cursors missed visible stamp gate")
        frame.get_by_role("button",name="Fox stamp now · Space",exact=True).click()
        frame.get_by_role("button",name="Bear stamp now · L",exact=True).click(); done.append(name)
    expect(frame.locator("#headline")).to_have_text("Activity clear!",timeout=7000)
    return done
def activity_start(frame,name):
    frame.get_by_role("button",name="Next activity",exact=True).click()
    frame.get_by_role("button",name=f"Start {name}",exact=True).click()
def replay_saved(page,run_id,out):
    before=snap(page); listbox=page.locator("#circuit-record")
    if not listbox.evaluate("e=>e.open"): listbox.locator("summary").click()
    button=page.locator(f'button.watch[data-run="{run_id}"]')
    expect(button).to_be_visible(); button.click()
    wait(page,lambda s:s["replay"] and s["frameReady"])
    image=out/"integrated-replay.png"; page.screenshot(path=str(image))
    after=wait(page,lambda s:s["replay"]["status"]!="playing",timeout=65)
    assert after["replay"]["status"]=="matched" and after["replay"]["checks"]>=2,after["replay"]
    for key in ("history","profileRevision","badges","resultCount","durableWrites"):
        assert before[key]==after[key],(key,before[key],after[key])
    page.locator("#leave").click(); expect(button).to_be_focused()
    return {"status":after["replay"]["status"],"checks":after["replay"]["checks"],"screenshot":image.name,"screenshot_sha256":sha(image)}
def main():
    os.umask(0o077)
    ap=argparse.ArgumentParser(); ap.add_argument("--app",required=True,type=Path); ap.add_argument("--out",required=True,type=Path)
    ap.add_argument("--width",default=1350,type=int); ap.add_argument("--height",default=900,type=int)
    cli=ap.parse_args(); app=cli.app.resolve(); out=cli.out.resolve(); out.mkdir(parents=True,exist_ok=True)
    digest=sha(app); report={"suite":"integrated-zoo-shift-qualification-v1","app_sha256":digest,"started_utc":now(),"status":"INCOMPLETE","scope":"Offline stock Chrome, ordinary visible buttons and keyboard, no game hooks or clock shortcuts; host persistence and replay checked.","requests":[],"page_errors":[],"cases":[]}
    if digest==PIN_RC5: report["release_candidate"]="RC5"
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=CHROME,headless=True); report["browser_version"]=browser.version
            ctx=browser.new_context(viewport={"width":cli.width,"height":cli.height},offline=True,reduced_motion="reduce")
            ctx.on("request",lambda r:report["requests"].append(r.url) if r.url.startswith(("http:","https:")) else None)
            page=ctx.new_page(); page.set_default_timeout(7000); page.on("pageerror",lambda e:report["page_errors"].append(str(e)[:240]))
            report["geometry"]=fit(page,cli.width,cli.height); page.goto(app.as_uri()); page.wait_for_timeout(100)
            frame=enter(page); frame.locator("#fullShift").click(); frame.get_by_role("button",name="Two local players",exact=True).click(); wait(page,lambda s:s["activeRunId"] is not None)
            checkpoint(report,out,"full-shift-started",page,frame)
            cases=[]
            cases.append({"activity":"Hot Potato Pipeline","result":pipeline(frame,page)}); checkpoint(report,out,"pipeline-cleared",page,frame)
            activity_start(frame,"Desk Raid"); checkpoint(report,out,"raid-started",page,frame); cases.append({"activity":"Desk Raid","result":raid(frame,page,report,out)}); checkpoint(report,out,"raid-cleared",page,frame)
            activity_start(frame,"Signal Jam")
            failed=signal_fail(frame); loss_state=wait(page,lambda s:s["activeRunId"] is not None)
            assert loss_state["resultCount"]==0 and not loss_state["history"],loss_state
            loss_path=out/"integrated-loss.png"; page.screenshot(path=str(loss_path),full_page=True)
            report["cases"].append({"case":"integrated-signal-loss","misses":failed,"active_attempt_preserved":True,"no_premature_host_result":True,"screenshot":loss_path.name,"screenshot_sha256":sha(loss_path)})
            frame.get_by_role("button",name="Retry this activity",exact=True).click()
            retry=wait(page,lambda s:s["activeRunId"] is not None)
            assert retry["activeRunId"]==loss_state["activeRunId"] and retry["resultCount"]==loss_state["resultCount"],retry
            # A retry starts a new bridge attempt while preserving earlier cleared activities.
            rounds=signal_win(frame)
            cases.append({"activity":"Signal Jam","result":{"loss_then_retry":True,"retry_rounds":rounds,"prior_clear_count":2}})
            activity_start(frame,"Deadline Duel"); cases.append({"activity":"Deadline Duel","result":{"cards":duel(frame,page)}})
            expect(frame.locator("#headline")).to_have_text("Shift complete!",timeout=9000)
            expect(frame.locator("#sheet")).to_contain_text("No ribbon this run.")
            win_path=out/"integrated-perfect-shift.png"; page.screenshot(path=str(win_path),full_page=True)
            state=wait(page,lambda s:s["resultCount"]>=1,timeout=10)
            wins=[x for x in state["results"] if x["outcome"]=="win"]
            row=next((x for x in wins if x["modeId"]=="zoo-shift"),None); assert row,row
            assert row["assisted"] is False and isinstance(row["score"],list) and row["score"][0]>0 and state["badges"]==["zoo-shift"],(row,state["badges"])
            assert state["activeRunId"] is None and len(state["clips"])==1,(state["activeRunId"],state["clips"])
            assert state["durableWrites"]==1 and not report["requests"] and not report["page_errors"],state
            report["full_shift"]={"activities":cases,"retry_loss_ui":failed,"final_result":row,"score_text":frame.locator("#brief").inner_text(),"badge_status":state["badges"],"history":state["history"],"clips":len(state["clips"]),"screenshots":{win_path.name:sha(win_path)}}
            leave(page); page.reload(); refreshed=snap(page)
            assert refreshed["resultCount"]==0 and refreshed["history"]==[row],refreshed
            assert refreshed["badges"]==["zoo-shift"] and len(refreshed["clips"])==1,refreshed
            report["after_reload"]={k:refreshed[k] for k in ("history","badges","profileRevision","clips","durableWrites")}
            report["replay"]=replay_saved(page,row["runId"],out)
            assert not report["requests"] and not report["page_errors"],report
            report["status"]="PASS"; ctx.close(); browser.close()
    except BaseException as e:
        report["failure"]={"message":str(e)[:700],"trace":"".join(traceback.format_tb(e.__traceback__))[-1200:]}
        try:
            image=out/"failure-visible-state.png"; page.screenshot(path=str(image),timeout=3000); report["failure"]["screenshot"]={"name":image.name,"sha256":sha(image)}
        except Exception: pass
        raise
    finally:
        report["ended_utc"]=now(); emit(out/"qualification.json",report)
    print("PASS" if report["status"]=="PASS" else "INCOMPLETE",digest)
if __name__=="__main__": main()
