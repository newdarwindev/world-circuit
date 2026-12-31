#!/usr/bin/env python3
"""One offline natural Runner round using only public HUD/pixels and real keys."""
import argparse
import hashlib
import io
import json
import os
import re
import time
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/camera-tag/index.html"
OUT = Path(__file__).resolve().parent
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
PROPS = [(140,164,166,64),(654,164,166,64),(364,268,114,65),
         (554,347,110,68),(137,365,132,64),(787,326,67,99)]
GATES = [(530,132),(888,465)]
ENDS = [(321,476),(656,479)]
COVER = (410,245)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def visible(locator):
    return " ".join(locator.inner_text().split())


def fit_window(context, page, width=1350, height=900):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": win["windowId"],
        "bounds": {"width": max(width, win["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))")
    measured = session.send("Browser.getWindowForTarget")["bounds"]
    assert measured["height"] >= height + 150, measured
    session.detach()
    return {"viewport": [width, height], "native_height": measured["height"]}


def lion_center(png, prior=None):
    image = Image.open(io.BytesIO(png)).convert("RGB")
    width, height = image.size
    mask = bytearray(width * height)
    pixels = image.load()
    for y in range(height):
        offset = y * width
        for x in range(width):
            red, green, blue = pixels[x, y]
            if red >= 245 and 170 <= green <= 225 and 55 <= blue <= 150:
                mask[offset + x] = 1
    seen = bytearray(width * height)
    choices = []
    for start, active in enumerate(mask):
        if not active or seen[start]:
            continue
        queue = [start]
        seen[start] = 1
        xs, ys = [], []
        for index in queue:
            x, y = index % width, index // width
            xs.append(x); ys.append(y)
            for adjacent in (index - 1 if x else -1,
                             index + 1 if x + 1 < width else -1,
                             index - width if y else -1,
                             index + width if y + 1 < height else -1):
                if adjacent >= 0 and mask[adjacent] and not seen[adjacent]:
                    seen[adjacent] = 1
                    queue.append(adjacent)
        bw, bh = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
        if 180 <= len(queue) <= 500 and 18 <= bw <= 40 and 18 <= bh <= 40:
            point = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2)
            score = 0 if prior is None else (point[0]-prior[0])**2 + (point[1]-prior[1])**2
            choices.append((score, point))
    return min(choices)[1] if choices else None


def clear(a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    best = float("inf")
    for x, y, w, h in PROPS:
        aa, bb = (x-16-a[0])/(dx or 1e-10), (x+w+16-a[0])/(dx or 1e-10)
        cc, dd = (y-16-a[1])/(dy or 1e-10), (y+h+16-a[1])/(dy or 1e-10)
        entry = max(0, min(aa,bb), min(cc,dd))
        if entry <= min(max(aa,bb), max(cc,dd)):
            best = min(best, entry)
    return best > 1


def valid(p):
    x,y=p
    return 39<=x<=921 and 95<=y<=509 and not any(
        x>rx-16 and x<rx+w+16 and y>ry-16 and y<ry+h+16
        for rx,ry,w,h in PROPS)


def next_waypoint(start, goal):
    nodes=[start,goal]
    for x,y,w,h in PROPS:
        for xx in (x-20,x+w+20):
            for yy in (y-20,y+h+20):
                if valid((xx,yy)):nodes.append((xx,yy))
    cost=[float("inf")] * len(nodes); previous=[None]*len(nodes); seen=set();cost[0]=0
    while True:
        candidates=[i for i in range(len(nodes)) if i not in seen]
        if not candidates:return goal
        at=min(candidates,key=lambda i:cost[i])
        if at==1:break
        seen.add(at)
        for i,p in enumerate(nodes):
            value=cost[at]+((p[0]-nodes[at][0])**2+(p[1]-nodes[at][1])**2)**.5
            if i not in seen and value<cost[i] and clear(nodes[at],p):
                cost[i],previous[i]=value,at
    path=[];at=1
    while at:path.insert(0,nodes[at]);at=previous[at]
    return path[0] if path else goal


def route_goal(next_label, laps_label):
    gates_done, laps_done = (int(n) for n in re.findall(r"\d+", laps_label)[:2])
    order = [0,1] if laps_done % 2 == 0 else [1,0]
    if "Finish" in next_label:return ENDS[laps_done % 2]
    match=re.search(r"Gate (\d+)/2",next_label)
    if not match:return GATES[order[0]]
    return GATES[order[int(match.group(1))-1]]


def run(level, style, name):
    evidence={
        "test":name,"source":APP.name,"source_sha256_before":digest(APP),
        "seed_reference":106,"preset":"Guest · 45s","role":"Runner vs CPU Director",
        "difficulty":level,"play_style":style,
        "input":"visible screenshot-guided arrow keys and Space; no game-state reads or writes",
        "offline":True,"http_requests":[],"page_errors":[],"samples":[],
        "started_utc":datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    }
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True)
        evidence["browser"]=browser.version
        context=browser.new_context(offline=True,viewport={"width":1350,"height":900},reduced_motion="reduce")
        page=context.new_page();page.set_default_timeout(5000)
        page.on("pageerror",lambda e:evidence["page_errors"].append(str(e)[:160]))
        page.on("request",lambda req:evidence["http_requests"].append(req.url)
                if req.url.startswith(("http:","https:")) else None)
        evidence["window"]=fit_window(context,page)
        page.goto(APP.as_uri(),wait_until="load")
        page.get_by_role("button",name="Guest · 45s").click()
        page.get_by_role("button",name="Runner",exact=True).click()
        page.locator("#difficulty").select_option(level)
        evidence["setup_note"]=visible(page.locator("#difficulty-note"))
        page.get_by_role("button",name="Start chase").click()
        canvas=page.locator("#world");box=canvas.bounding_box()
        prior=None;held=set();dash_at=0;gate_target=0;parked=False;gate_witness=None
        started=time.monotonic();last_sample=started
        deadline=time.monotonic()+62
        while time.monotonic()<deadline:
            if page.locator("#winner").is_visible():break
            png=canvas.screenshot();center=lion_center(png,prior)
            if center:
                prior=center
                width,height=Image.open(io.BytesIO(png)).size
                pos=(center[0]*960/width,center[1]*552/height)
                label=visible(page.locator("#next"));laps=visible(page.locator("#laps"))
                gates_done=int(re.findall(r"\d+",laps)[0])
                if style=="one-gate-then-cover" and gates_done>=1 and not parked:
                    gate_witness={"clock":visible(page.locator("#clock")),"gates_laps":laps}
                    goal=COVER
                    if ((pos[0]-goal[0])**2+(pos[1]-goal[1])**2)**.5<18:
                        parked=True
                elif parked:
                    goal=pos
                else:
                    goal=route_goal(label,laps)
                waypoint=next_waypoint(pos,goal) if not parked else pos
                dx,dy=waypoint[0]-pos[0],waypoint[1]-pos[1]
                wanted=set()
                if abs(dx)>7:wanted.add("ArrowRight" if dx>0 else "ArrowLeft")
                if abs(dy)>7:wanted.add("ArrowDown" if dy>0 else "ArrowUp")
                if parked:wanted=set()
                for key in held-wanted:page.keyboard.up(key)
                for key in wanted-held:page.keyboard.down(key)
                held=wanted
                if page.locator("#winner").is_visible():
                    break
                if style=="active-route" and time.monotonic()-dash_at>3.55:
                    page.keyboard.press("Space");dash_at=time.monotonic()
            page.wait_for_timeout(110)
            if time.monotonic()-last_sample>=2:
                evidence["samples"].append({
                    "wall_seconds":round(time.monotonic()-started,2),
                    "clock":visible(page.locator("#clock")),"pace":visible(page.locator("#pace")),
                    "route_goal":visible(page.locator("#route-goal")),
                    "gates_laps":visible(page.locator("#laps")),"tags_escapes":visible(page.locator("#tags")),
                    "signal":visible(page.locator("#signal")),"avatar_visible":center is not None,"parked":parked
                })
                last_sample=time.monotonic()
        for key in held:page.keyboard.up(key)
        if not page.locator("#winner").is_visible():
            evidence["terminal"]={"winner":None,"result":None,
                "clock":visible(page.locator("#clock")),
                "route_goal":visible(page.locator("#route-goal")),
                "gates_laps":visible(page.locator("#laps"))}
            evidence["timeout_reason"]="No visible terminal within the browser-time bound"
            canvas.screenshot(path=str(OUT/(name+"-canvas.png")))
            page.screenshot(path=str(OUT/(name+"-terminal.png")))
        else:
            evidence["terminal"]={"winner":visible(page.locator("#winner")),"result":visible(page.locator("#result"))}
            canvas.screenshot(path=str(OUT/(name+"-canvas.png")))
            page.screenshot(path=str(OUT/(name+"-terminal.png")))
        evidence["camp_gate_witness"]=gate_witness
        evidence["source_sha256_after"]=digest(APP)
        evidence["source_unchanged"]=evidence["source_sha256_before"]==evidence["source_sha256_after"]
        evidence["http_request_count"]=len(evidence["http_requests"])
        evidence["http_requests"]=list(dict.fromkeys(evidence["http_requests"]))
        evidence["finished_utc"]=datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        context.close();browser.close()
    return evidence


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--difficulty",choices=("approachable","standard","challenge"),required=True)
    parser.add_argument("--style",choices=("active-route","one-gate-then-cover"),default="active-route")
    parser.add_argument("--name",required=True)
    args=parser.parse_args()
    evidence=run(args.difficulty,args.style,args.name)
    status="PASS" if evidence["source_unchanged"] and not evidence["http_requests"] and not evidence["page_errors"] and evidence["terminal"].get("winner") else "FAIL"
    evidence["status"]=status
    (OUT/(args.name+".json")).write_text(json.dumps(evidence,indent=2,ensure_ascii=False)+"\n")
    print(status,evidence["terminal"].get("winner"),evidence["terminal"].get("result",evidence["terminal"].get("timeout_reason")))
    if status!="PASS":raise SystemExit(1)


if __name__=="__main__":main()
