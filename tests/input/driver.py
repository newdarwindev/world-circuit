#!/usr/bin/env python3
"""Reproducible offline input/layout regression checks for an integrated HTML app.

Run from the project root, always through the local browser slot:
  python3 -B tools/browser_slot.py python3 -B tests/input/driver.py \
    --app reference/rc1/World-Circuit.html --out tests/input/rc1-original.json

Each output name is immutable: an existing --out path is never overwritten.
The fitted desktop cases use the RC1 `fit_window` helper to keep CSS and native
headless hit-surface dimensions aligned. No forced clicks, clock hooks, or game
state setters are used.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import TimeoutError as PlaywrightTimeout, expect, sync_playwright

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_APP = ROOT / "reference/rc1/World-Circuit.html"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
sys.path.insert(0, str(Path(__file__).resolve().parent))
from browser_window import fit_window  # noqa: E402


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fit_exact(context, page, width, height):
    """Use the RC1 fit helper, then correct outer bounds to exact CSS size."""
    initial=fit_window(context,page,width,height)
    actual=page.evaluate("[innerWidth,innerHeight]")
    if actual != [width,height]:
        session=context.new_cdp_session(page)
        window_id=session.send("Browser.getWindowForTarget")["windowId"]
        bounds=session.send("Browser.getWindowForTarget")["bounds"]
        bounds={"width":max(width,bounds["width"]),
                "height":max(250,bounds["height"]+height-actual[1])}
        session.send("Browser.setWindowBounds",{"windowId":window_id,"bounds":bounds})
        page.wait_for_timeout(160)
        page.evaluate("() => new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)))")
        actual=page.evaluate("[innerWidth,innerHeight]")
        session.detach()
    assert actual == [width,height], {"wanted":[width,height],"got":actual,"initial":initial}
    return {"helper":initial,"correctedClientViewport":actual}


def child_frame(page):
    return next(frame for frame in page.frames if frame != page.main_frame)


def enter(page, mode: str):
    page.locator(f"#{mode} button").first.click()
    page.locator("#transition").wait_for(state="hidden")
    child = child_frame(page)
    child.locator("body").wait_for(state="visible")
    return child


def add_probes(page, child):
    page.evaluate("""() => { window.__inputProbe = [];
      for (const type of ['pointerdown','pointerup','click'])
        document.addEventListener(type,e=>window.__inputProbe.push({type,target:e.target?.id||e.target?.tagName||''}),true);
    }""")
    child.evaluate("""() => { window.__inputProbe = [];
      for (const type of ['pointerdown','pointerup','click'])
        document.addEventListener(type,e=>window.__inputProbe.push({type,target:e.target?.id||e.target?.tagName||''}),true);
    }""")


def read_probes(page, child):
    return {"outer": page.evaluate("window.__inputProbe||[]"),
            "inner": child.evaluate("window.__inputProbe||[]")}


def target_geometry(page, child, selector):
    inner = child.locator(selector).evaluate("""e => {
      const r=e.getBoundingClientRect(),x=r.left+r.width/2,y=r.top+r.height/2;
      const hit=document.elementFromPoint(x,y);
      return {rect:{x:r.x,y:r.y,width:r.width,height:r.height},
        innerHit:hit?.id||hit?.tagName||null,viewport:[innerWidth,innerHeight],
        scroll:[scrollX,scrollY],visible:x>=0&&x<innerWidth&&y>=0&&y<innerHeight};
    }""")
    frame = page.locator("#player").bounding_box()
    point = {"x": frame["x"] + inner["rect"]["x"] + inner["rect"]["width"] / 2,
             "y": frame["y"] + inner["rect"]["y"] + inner["rect"]["height"] / 2}
    outer_view = page.evaluate("() => [innerWidth,innerHeight]")
    outer_hit = page.evaluate("p=>{const e=document.elementFromPoint(p.x,p.y);return e?.id||e?.tagName||null}", point)
    return {**inner, "outerHit": outer_hit,
            "outerPoint": {**point,"insideViewport":0<=point["x"]<outer_view[0] and 0<=point["y"]<outer_view[1]},
            "outerViewport": outer_view}


def wait_load(page, uri, size):
    page.goto(uri, wait_until="load")
    expect(page.locator("#venues article:visible")).to_have_count(8)
    actual=page.evaluate("[innerWidth,innerHeight]")
    assert actual == list(size), {"requested":size,"actual":actual,"playwrightViewport":page.viewport_size}


def pointer_case(browser, app: Path, size, fitted: bool):
    width, height = size
    if fitted:
        context = browser.new_context(no_viewport=True, offline=True, reduced_motion="reduce")
    else:
        context = browser.new_context(viewport={"width":width,"height":height}, offline=True, reduced_motion="reduce")
    page = context.new_page()
    page.set_default_timeout(5000)
    bounds = fit_exact(context,page,width,height) if fitted else None
    requests, errors = [], []
    page.on("request",lambda r:requests.append(r.url) if r.url.startswith(("http:","https:")) else None)
    page.on("pageerror",lambda e:errors.append(str(e)[:200]))
    wait_load(page,app.as_uri(),size)
    row={"size":list(size),"window":"fitted" if fitted else "default-emulated",
         "nativeBounds":bounds,"modes":{},"externalRequests":requests,"pageErrors":errors}
    for mode, control, expected in (("game-mutation","#action","Launch"),("windowball","#center",None)):
        child=enter(page,mode)
        add_probes(page,child)
        pre=target_geometry(page,child,control)
        if mode=="game-mutation":
            before=child.locator("#action").inner_text()
        else:
            before=child.locator("#center").inner_text()
        page.evaluate("window.__inputProbe=[]")
        child.evaluate("window.__inputProbe=[]")
        try:
            child.locator(control).click()
            attempt="completed"
        except PlaywrightTimeout as exc:
            attempt="timeout"
        after=(child.locator(control).inner_text())
        if mode=="windowball" and after=="Play match ▶":
            # It may still be in the serve window, but click delivery has a
            # synchronous label change in this build; leave actual clock alone.
            pass
        events=read_probes(page,child)
        delivered=bool(events["inner"])
        surface_miss=(not delivered and any(item["target"]=="player" for item in events["outer"]))
        row["modes"][mode]={"control":control,"innerGeometry":pre,
          "pointerAttempt":attempt,"before":before,"after":after,"events":events,
          "deliveredToChild":delivered,"outerIframeSurfaceMiss":surface_miss,
          "feedback":child.locator("body").inner_text()[:650]}
        if app==DEFAULT_APP:
            img_dir=app.parent
            # Keep screenshots with --out sibling artifacts, added by main below.
        page.locator("#leave").click()
        expect(page.locator("#lobby")).to_be_visible()
    context.close()
    return row


def keyboard_case(browser, app, size):
    width,height=size
    context=browser.new_context(viewport={"width":width,"height":height},offline=True,reduced_motion="reduce")
    page=context.new_page();page.set_default_timeout(5000);wait_load(page,app.as_uri(),size)
    page.locator("#game-mutation button").focus()
    page.keyboard.press("Enter")
    page.locator("#transition").wait_for(state="hidden")
    child=child_frame(page)
    before=child.locator("#action").inner_text()
    child.locator("#action").focus();page.keyboard.press("Enter")
    expect(child.locator("#action")).to_have_text("Launch")
    start_after=child.locator("#action").inner_text()
    state_before=child.locator("#feedback").inner_text()
    child.locator("#right").focus();page.keyboard.press("Enter")
    state_after=child.locator("#feedback").inner_text()
    traversal=[]
    for _ in range(40):
        page.keyboard.press("Tab")
        traversal.append(page.evaluate("""() => ({outer:document.activeElement?.id||document.activeElement?.tagName||'',
          child:document.querySelector('#player')===document.activeElement})"""))
        if traversal[-1]["outer"] not in ("player","BODY") and traversal[-1]["outer"]:
            break
    escaped=any(v["outer"] not in ("player","BODY") and v["outer"] for v in traversal)
    # Keyboard-only return is an explicit host control, followed by a focus check.
    page.locator("#leave").focus();page.keyboard.press("Enter")
    expect(page.locator("#lobby")).to_be_visible()
    restored=page.locator("#game-mutation button").evaluate("e=>document.activeElement===e")
    result={"size":list(size),"entry":"focused hub card + Enter","startBefore":before,
      "startAfter":start_after,
      "feedbackBeforeRight":state_before,"feedbackAfterRight":state_after,
      "keyboardChangedState":state_before!=state_after,"tabCount":len(traversal),
      "focusEscapedFrame":escaped,"tabTrace":traversal,"returnBy":"focused host Leave + Enter",
      "hubFocusRestored":restored}
    context.close()
    return result


def touch_resize_case(browser, app, start_size=(360,640), rotated=(640,360)):
    width,height=start_size
    context=browser.new_context(viewport={"width":width,"height":height},has_touch=True,is_mobile=True,offline=True,reduced_motion="reduce")
    page=context.new_page();page.set_default_timeout(5000);surface=fit_window(context,page,width,height)
    wait_load(page,app.as_uri(),start_size)
    page.locator("#windowball button").first.tap()
    page.locator("#transition").wait_for(state="hidden")
    child=child_frame(page)
    before=target_geometry(page,child,"#center")
    add_probes(page,child)
    child.locator("#center").tap()
    touch_events=read_probes(page,child)
    start_label=child.locator("#center").inner_text()
    started=start_label!="Play match ▶"
    time_before_resize=child.locator("#time").inner_text()
    expect(child.locator("#time")).not_to_have_text("1:30",timeout=4500)
    time_during_play=child.locator("#time").inner_text()
    page.set_viewport_size({"width":rotated[0],"height":rotated[1]})
    expect(page.locator("#player")).to_be_visible()
    dimensions=page.evaluate("[innerWidth,innerHeight]")
    after=target_geometry(page,child,"#center")
    child.locator("#center").tap()
    paused=child.locator("#center").inner_text()
    result={"from":list(start_size),"to":list(rotated),"touch":"tap",
      "fittedSurface":surface,
      "beforeRotation":before,"afterRotation":after,"actualViewportAfter":dimensions,
      "startLabelAfterTouch":start_label,
      "clockBeforeResize":time_before_resize,"clockDuringPlay":time_during_play,
      "startObserved":started,"touchEvents":touch_events,
      "pauseAfterRotation":paused,"pauseObserved":paused=="Resume"}
    page.locator("#leave").tap();expect(page.locator("#lobby")).to_be_visible()
    context.close()
    return result


def small_touch_case(browser,app,size):
    width,height=size
    context=browser.new_context(viewport={"width":width,"height":height},has_touch=True,is_mobile=True,
      offline=True,reduced_motion="reduce")
    page=context.new_page();page.set_default_timeout(5000);surface=fit_window(context,page,width,height)
    wait_load(page,app.as_uri(),size)
    page.locator("#game-mutation button").first.tap()
    page.locator("#transition").wait_for(state="hidden")
    child=child_frame(page);add_probes(page,child)
    geometry=target_geometry(page,child,"#action")
    child.locator("#action").tap()
    started=child.locator("#action").inner_text()
    before=child.locator("#feedback").inner_text()
    child.locator("#right").tap()
    after=child.locator("#feedback").inner_text()
    events=read_probes(page,child)
    page.locator("#leave").tap();expect(page.locator("#lobby")).to_be_visible()
    context.close()
    return {"size":list(size),"surface":surface,"startGeometry":geometry,
      "startLabel":started,"feedbackBeforeRight":before,"feedbackAfterRight":after,
      "rightChangedState":before!=after,"childPointerEvents":events["inner"],
      "hostReturn":True}


def focus_dialog_cases(browser, app, dialog_script=None):
    size=(1366,768)
    context=browser.new_context(viewport={"width":size[0],"height":size[1]},offline=True,reduced_motion="reduce")
    if dialog_script:
        context.add_init_script(path=str(dialog_script))
    page=context.new_page();page.set_default_timeout(5000);wait_load(page,app.as_uri(),size)
    result={"source":"app plus test IIFE injection" if dialog_script else "app as supplied",
      "scriptSha256":digest(dialog_script) if dialog_script else None,"games":[]}
    cases=(("portal-arcade","#help","#dialog"),
           ("zoo-shift","#cards button:first-child","#sheet"),
           ("game-mutation","#options","#modal"),
           ("world-anarchy","#help","#menu"),
           ("perspective-break","#help","#modal"))
    for mode,trigger_selector,dialog_selector in cases:
        child=enter(page,mode)
        trigger=child.locator(trigger_selector).first
        trigger.focus();page.keyboard.press("Enter")
        dialog=child.locator(dialog_selector)
        expect(dialog).to_be_visible()
        opened=dialog.get_attribute("open") is not None
        active_inside=dialog.evaluate("d=>d.contains(document.activeElement)")
        trace=[]
        host_escape=None
        for _ in range(20):
            page.keyboard.press("Tab")
            state=child.evaluate("""sel=>{const d=document.querySelector(sel),a=document.activeElement;
              return {tag:a?.tagName||'',id:a?.id||'',text:(a?.textContent||'').trim().slice(0,42),
                inDialog:!!d?.contains(a),dialogOpen:!!d?.open}}""",dialog_selector)
            state["outerActive"]=page.evaluate("({id:document.activeElement?.id||'',tag:document.activeElement?.tagName||''})")
            trace.append(state)
            if state["outerActive"]["id"] in ("leave","restart") and state["dialogOpen"]:
                host_escape=state["outerActive"]["id"]
                break
        focus_escaped=any(not state["inDialog"] and state["dialogOpen"] for state in trace)
        host_reachable=host_escape is not None
        if opened:
            # Put focus back inside the modal to exercise native Escape close.
            dialog.locator("button").last.focus()
            page.keyboard.press("Escape")
            expect(dialog).to_be_hidden()
        closed=opened and dialog.get_attribute("open") is None
        if opened and dialog_script:
            expect(trigger).to_be_focused()
        focus_return=trigger.evaluate("e=>document.activeElement===e")
        case={"mode":mode,"trigger":trigger_selector,"dialog":dialog_selector,
          "opened":opened,"initialFocusInside":active_inside,"tabTrace":trace,
          "focusEscapedDialog":focus_escaped,"hostControlReachedWhileOpen":host_reachable,
          "closedWithEscape":closed,"focusReturnedToOpener":focus_return}
        if dialog_script:
            assert opened and active_inside and not focus_escaped and not host_reachable, case
            assert closed and focus_return, case
        result["games"].append(case)
        page.locator("#leave").click();expect(page.locator("#lobby")).to_be_visible()
    context.close()
    return result


def dialog_control_fixture(browser, dialog_script):
    context=browser.new_context(viewport={"width":800,"height":600},offline=True)
    page=context.new_page();page.set_default_timeout(3000)
    page.set_content("""<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1'>
      <button id='opener'>Open modal</button>
      <dialog id='modal'><input id='first' aria-label='First field'>
        <input id='disabled' disabled aria-label='Disabled field'>
        <input id='hidden' hidden aria-label='Hidden field'>
        <select id='native-select' aria-label='Native select'><option>One</option><option>Two</option></select>
        <button id='last'>Activate button</button></dialog>
      <button id='plain-opener'>Open nonmodal</button>
      <dialog id='nonmodal'><button id='nonmodal-inside'>Inside</button></dialog>
      <button id='after-nonmodal'>After</button>
      <script>
        document.querySelector('#opener').onclick=()=>{document.querySelector('#modal').showModal();document.querySelector('#first').focus()};
        document.querySelector('#last').onclick=()=>document.querySelector('#last').dataset.used='yes';
        document.querySelector('#plain-opener').onclick=()=>{document.querySelector('#nonmodal').show();document.querySelector('#nonmodal-inside').focus()};
      </script>""")
    page.add_script_tag(path=str(dialog_script))
    page.locator("#opener").click()
    expect(page.locator("#modal")).to_be_visible()
    page.keyboard.press("Tab")
    first_tab=page.evaluate("document.activeElement.id")
    page.locator("#native-select").press("ArrowDown")
    select_value=page.locator("#native-select").input_value()
    page.keyboard.press("Tab")
    second_tab=page.evaluate("document.activeElement.id")
    page.keyboard.press("Tab")
    wrapped_forward=page.evaluate("document.activeElement.id")
    page.keyboard.press("Shift+Tab")
    wrapped_backward=page.evaluate("document.activeElement.id")
    page.keyboard.press("Enter")
    button_activated=page.locator("#last").get_attribute("data-used")=="yes"
    page.keyboard.press("Escape")
    expect(page.locator("#modal")).to_be_hidden()
    expect(page.locator("#opener")).to_be_focused()
    restored_after_modal=page.locator("#opener").evaluate("e=>document.activeElement===e")
    page.locator("#plain-opener").click()
    page.keyboard.press("Tab")
    nonmodal_focus=page.evaluate("document.activeElement.id")
    result={"firstTab":first_tab,"secondTab":second_tab,
      "forwardWrap":wrapped_forward,"backwardWrap":wrapped_backward,
      "nativeSelectAfterArrowDown":select_value,"buttonEnterActivated":button_activated,
      "escapeClosed":page.locator("#modal").get_attribute("open") is None,
      "focusRestored":restored_after_modal,
      "hiddenAndDisabledSkipped":first_tab=="native-select" and second_tab=="last",
      "nonmodalTabMovedOut":nonmodal_focus=="after-nonmodal","nonmodalFocus":nonmodal_focus}
    assert result["firstTab"]=="native-select" and result["secondTab"]=="last",result
    assert result["forwardWrap"]=="first" and result["backwardWrap"]=="last",result
    assert result["buttonEnterActivated"],result
    assert result["escapeClosed"] and result["focusRestored"],result
    assert result["nonmodalTabMovedOut"],result
    context.close()
    return result


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--app",type=Path,default=DEFAULT_APP)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--dialog-script",type=Path,help="Optional child-frame modal focus IIFE to test without changing --app")
    parser.add_argument("--only",choices=("all","pointer","keyboard","responsive","modal"),default="all")
    args=parser.parse_args()
    app=(ROOT/args.app).resolve() if not args.app.is_absolute() else args.app.resolve()
    dialog_script=((ROOT/args.dialog_script).resolve() if args.dialog_script and not args.dialog_script.is_absolute()
                   else args.dialog_script.resolve() if args.dialog_script else None)
    out=(ROOT/args.out).resolve() if not args.out.is_absolute() else args.out.resolve()
    if out.exists():parser.error(f"refusing to overwrite evidence: {out}")
    out.parent.mkdir(parents=True,exist_ok=True)
    app_digest=digest(app)
    data={"scope":"Offline local input regression; emulated headless pointer surface compared with fitted native bounds; keyboard, focus, touch and resize.",
      "app":os.path.relpath(app,ROOT),"appSha256":app_digest,
      "startedUtc":datetime.now(timezone.utc).isoformat(timespec="seconds"),
      "only":args.only,"cases":[],"qualification":"Browser emulation only; not physical-device evidence."}
    with sync_playwright() as p:
        browser=p.chromium.launch(headless=True,executable_path=CHROME)
        data["chrome"]=browser.version
        if args.only in ("all","pointer"):
            for size in ((1350,900),(1024,768)):
                for fitted in (False,True):
                    data["cases"].append({"kind":"desktop-pointer","result":pointer_case(browser,app,size,fitted)})
        if args.only in ("all","keyboard"):
            for size in ((320,640),(360,640),(640,360)):
                data["cases"].append({"kind":"keyboard","result":keyboard_case(browser,app,size)})
        if args.only in ("all","responsive"):
            for size in ((320,640),(360,640),(640,360)):
                data["cases"].append({"kind":"small-touch","result":small_touch_case(browser,app,size)})
            data["cases"].append({"kind":"touch-rotation-resize","result":touch_resize_case(browser,app)})
        if args.only in ("all","modal"):
            data["cases"].append({"kind":"modal-focus-original","result":focus_dialog_cases(browser,app)})
            if dialog_script:
                data["cases"].append({"kind":"modal-focus-with-script","result":focus_dialog_cases(browser,app,dialog_script)})
                data["cases"].append({"kind":"dialog-control-fixture","result":dialog_control_fixture(browser,dialog_script)})
        browser.close()
    data["appSha256After"]=digest(app)
    data["endedUtc"]=datetime.now(timezone.utc).isoformat(timespec="seconds")
    data["unchangedApp"]=data["appSha256After"]==app_digest
    out.write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n")
    print(json.dumps({"evidence":str(out),"appSha256":app_digest,"unchanged":data["unchangedApp"],
      "cases":len(data["cases"]),"chrome":data["chrome"]},indent=2))


if __name__=="__main__":
    main()
