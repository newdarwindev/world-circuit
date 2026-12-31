"""Offline real browser checks. Each run names the candidate digest."""
import argparse
import hashlib
import json
import os
import sys
import time
import traceback
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import sync_playwright, expect

ROOT=Path(__file__).resolve().parents[2]
CODES=[g["mode_id"] for g in json.loads((ROOT/"src/hub/catalog.json").read_text())]
CHROME=os.environ.get("CHROMIUM","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
def now():return datetime.now(timezone.utc).isoformat(timespec="milliseconds")
def sha(file):return hashlib.sha256(Path(file).read_bytes()).hexdigest()
def emit(file,data):Path(file).write_text(json.dumps(data,ensure_ascii=False,indent=2)+"\n")
def snap(page):return page.evaluate("wcSnapshot()")

def fit(page,w,h):
    s=page.context.new_cdp_session(page)
    win=s.send("Browser.getWindowForTarget")
    for i in range(3):
        s.send("Browser.setWindowBounds",{"windowId":win["windowId"],
            "bounds":{"width":max(w,win['bounds']['width']),"height":h+170}})
        page.wait_for_timeout(130)
        if page.evaluate("[innerWidth,innerHeight]")==[w,h]:break
        page.set_viewport_size({"width":w,"height":h})
        page.wait_for_timeout(80)
    actual=page.evaluate("[innerWidth,innerHeight]")
    bounds=s.send("Browser.getWindowForTarget")["bounds"]
    s.detach()
    assert actual==[w,h] and bounds["height"]>=h+140,(actual,bounds)
    return {"css":actual,"outer":[bounds["width"],bounds["height"]]}

def wait(page,predicate,timeout=5):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        state=snap(page)
        if predicate(state):return state
        page.wait_for_timeout(35)
    raise AssertionError(("State deadline",state))

def child(page):
    return page.locator('#player').element_handle().content_frame()

def enter(page,mode):
    page.locator("#venues article#"+mode+" button").first.click()
    wait(page,lambda x:x["activeMode"]==mode and x['frameReady'])
    fr=child(page)
    expect(fr.locator("button:visible").first).to_be_visible()
    return fr

def leave(page,mode):
    page.locator("#leave").click()
    expect(page.locator("#venues article#"+mode+" button").first).to_be_focused()
    assert snap(page)["activeMode"] is None

def inputs():
    parser=argparse.ArgumentParser()
    parser.add_argument("app",type=Path)
    parser.add_argument("out",type=Path)
    parser.add_argument("--width",default=1350,type=int)
    parser.add_argument("--height",default=900,type=int)
    parser.add_argument("--touch",action="store_true")
    parser.add_argument("--quick",action="store_true")
    parser.add_argument("--modes",default=",".join(CODES))
    cli=parser.parse_args()
    cli.out.mkdir(exist_ok=True,parents=True)
    return cli

@contextmanager
def session(cli,name):
    app=cli.app.resolve()
    summary=cli.out/(name+'.json')
    if summary.exists():raise FileExistsError(summary)
    report=dict(started=now(),app_sha256=sha(app),name=name,status='INCOMPLETE',requests=0,
                errors=[],console_errors=[],touch=cli.touch,modes=[])
    emit(summary,report)
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=CHROME,headless=True)
            report["browser"]=browser.version
            box=browser.new_context(viewport={"width":cli.width,"height":cli.height},has_touch=cli.touch,
                                    offline=True,reduced_motion="reduce")
            def watch(page):
                page.set_default_timeout(6500)
                page.on('pageerror',lambda ex:report["errors"].append(str(ex)[:180]))
                def see(item):
                    if item.type!='error':
                        return
                    report["console_errors"].append(item.text[:200])
                    report.setdefault("error_locations",[]).append(dict(utc=now(),
                        active=report.get("active"),replay=report.get("watching"),
                        line=item.location.get("lineNumber"),column=item.location.get("columnNumber")))
                page.on('console',see)
            def on_request(req):
                if req.url.startswith(('http:','https:')):report['requests']+=1
            box.on('page',watch)
            box.on('request',on_request)
            page=box.new_page()
            report['geometry']=fit(page,cli.width,cli.height)
            try:
                page.goto(app.as_uri())
                page.wait_for_timeout(140)
                assert not report["errors"],report["errors"]
                yield page,report
                assert sha(app)==report['app_sha256']
                faults={k:report[k] for k in ('requests','errors','console_errors') if report[k]}
                assert not faults,faults
            except BaseException as error:
                # Report a failed user path even if the browser later times out in teardown.
                report['play_failure']={'message':str(error)[:500],
                    'trace':''.join(traceback.format_tb(error.__traceback__))[-800:].replace(str(ROOT),'ROOT')}
                print('Failed before browser close:',report['play_failure'],flush=True)
                emit(summary,report)
                try:page.screenshot(path=cli.out/(name+'-error.png'),timeout=3000)
                except Exception:pass
                raise
            finally:
                emit(summary,report)
                box.close()
                browser.close()
        report['status']='PASS'
    except BaseException as e:
        report.update(failure=str(e)[:900],trace=''.join(traceback.format_tb(e.__traceback__))[-900:].replace(str(ROOT),'ROOT'))
        print(report['errors'],report['console_errors'],flush=True)
        raise
    finally:
        report['ended']=now()
        emit(summary,report)
        print(report['status'],name,report['app_sha256'],flush=True)
