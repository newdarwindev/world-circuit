#!/usr/bin/env python3
"""Offline visible-input Shutters challenge from setup through a real terminal."""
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


ROOT = Path(__file__).resolve().parents[3]
DEFAULT_APP = ROOT / 'src/games/camera-tag/index.html'
CHROME = os.environ.get('CHROMIUM', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
PROPS = [(140,164,166,64),(654,164,166,64),(364,268,114,65),(554,347,110,68),
         (137,365,132,64),(787,326,67,99),(500,218,18,150)]
GATES = [(530,132),(888,465)]
ENDS = [(321,476),(656,479)]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def text(locator):
    return ' '.join(locator.inner_text().split())


def fit_window(context, page, width=1350, height=900):
    session=context.new_cdp_session(page)
    win=session.send('Browser.getWindowForTarget')
    session.send('Browser.setWindowBounds',{'windowId':win['windowId'],
        'bounds':{'width':max(width,win['bounds']['width']),'height':height+170}})
    page.wait_for_timeout(160)
    measured=session.send('Browser.getWindowForTarget')['bounds']
    session.detach()
    return {'viewport':[width,height],'native_height':measured['height']}


def lion_center(png, prior=None):
    image=Image.open(io.BytesIO(png)).convert('RGB');width,height=image.size;mask=bytearray(width*height)
    pixels=image.load()
    for y in range(height):
        for x in range(width):
            r,g,b=pixels[x,y]
            if r>=245 and 170<=g<=225 and 55<=b<=150:mask[y*width+x]=1
    seen=bytearray(width*height);choices=[]
    for start,active in enumerate(mask):
        if not active or seen[start]:continue
        queue=[start];seen[start]=1;xs=[];ys=[]
        for index in queue:
            x,y=index%width,index//width;xs.append(x);ys.append(y)
            for other in (index-1 if x else -1,index+1 if x+1<width else -1,
                          index-width if y else -1,index+width if y+1<height else -1):
                if other>=0 and mask[other] and not seen[other]:seen[other]=1;queue.append(other)
        bw,bh=max(xs)-min(xs)+1,max(ys)-min(ys)+1
        if 180<=len(queue)<=500 and 18<=bw<=40 and 18<=bh<=40:
            p=((min(xs)+max(xs))/2,(min(ys)+max(ys))/2)
            choices.append((0 if prior is None else (p[0]-prior[0])**2+(p[1]-prior[1])**2,p))
    return min(choices)[1] if choices else None


def clear(a,b):
    dx,dy=b[0]-a[0],b[1]-a[1]
    for x,y,w,h in PROPS:
        aa,bb=(x-16-a[0])/(dx or 1e-10),(x+w+16-a[0])/(dx or 1e-10)
        cc,dd=(y-16-a[1])/(dy or 1e-10),(y+h+16-a[1])/(dy or 1e-10)
        entry=max(0,min(aa,bb),min(cc,dd))
        if entry<=min(max(aa,bb),max(cc,dd)) and entry<=1:return False
    return True


def valid(p):
    x,y=p
    return 39<=x<=921 and 95<=y<=509 and not any(
        x>rx-16 and x<rx+w+16 and y>ry-16 and y<ry+h+16 for rx,ry,w,h in PROPS)


def waypoint(start,goal):
    nodes=[start,goal]
    for x,y,w,h in PROPS:
        for xx in (x-20,x+w+20):
            for yy in (y-20,y+h+20):
                if valid((xx,yy)):nodes.append((xx,yy))
    cost=[float('inf')]*len(nodes);prev=[None]*len(nodes);seen=set();cost[0]=0
    while True:
        candidates=[i for i in range(len(nodes)) if i not in seen]
        if not candidates:return goal
        at=min(candidates,key=lambda i:cost[i])
        if at==1:break
        seen.add(at)
        for i,p in enumerate(nodes):
            value=cost[at]+((p[0]-nodes[at][0])**2+(p[1]-nodes[at][1])**2)**.5
            if i not in seen and value<cost[i] and clear(nodes[at],p):cost[i],prev[i]=value,at
    path=[];at=1
    while at:path.insert(0,nodes[at]);at=prev[at]
    return path[0] if path else goal


def goal_for(next_label,laps_label):
    _,laps=(int(v) for v in re.findall(r'\d+',laps_label)[:2]);order=[0,1] if laps%2==0 else [1,0]
    if 'Finish' in next_label:return ENDS[laps%2]
    match=re.search(r'Gate (\d+)/2',next_label)
    if not match:return GATES[order[0]]
    return GATES[order[int(match.group(1))-1]]


def run(app,out):
    app=app.resolve();out=out.resolve();out.parent.mkdir(parents=True,exist_ok=True)
    before=digest(app)
    evidence={'test':'G04 optional Shutters natural browser run','source':app.name,'source_sha256_before':before,
      'preset':'Guest · 45s','difficulty':'standard','input':'visible setup choices, screenshot-guided arrow keys and Space',
      'offline':True,'http_requests':[],'page_errors':[],'samples':[],
      'started_utc':datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True);evidence['browser']=browser.version
        context=browser.new_context(offline=True,viewport={'width':1350,'height':900},reduced_motion='reduce')
        page=context.new_page();page.set_default_timeout(5000)
        page.on('pageerror',lambda e:evidence['page_errors'].append(str(e)[:160]))
        page.on('request',lambda req:evidence['http_requests'].append(req.url) if req.url.startswith(('http:','https:')) else None)
        evidence['window']=fit_window(context,page)
        page.goto(app.as_uri(),wait_until='load')
        evidence['default_composition']=page.locator('#composition').input_value()
        if evidence['default_composition']!='classic':raise RuntimeError('Classic is no longer the default composition')
        page.locator('#composition').select_option('shutters')
        evidence['composition_note']=text(page.locator('#composition-note'))
        page.get_by_role('button',name='Director',exact=True).click()
        page.get_by_role('button',name='Start chase').click()
        page.locator('#focus').wait_for(state='visible')
        evidence['director_focus_control']=text(page.locator('#focus'))
        evidence['director_snap_control']=text(page.locator('#anchor'))
        page.screenshot(path=str(out.with_name(out.stem+'-controls.png')))
        page.get_by_role('button',name='Pause').click()
        page.get_by_role('button',name='End round & return to setup').click()
        page.get_by_role('button',name='Runner',exact=True).click()
        page.get_by_role('button',name='Guest · 45s').click()
        page.locator('#difficulty').select_option('standard')
        page.locator('#composition').select_option('shutters')
        evidence['role']='Runner vs CPU Director'
        page.get_by_role('button',name='Start chase').click()
        canvas=page.locator('#world');prior=None;held=set();dash_at=0;started=time.monotonic();last_sample=started
        deadline=time.monotonic()+150
        while time.monotonic()<deadline:
            if page.locator('#winner').is_visible():break
            png=canvas.screenshot();center=lion_center(png,prior)
            if center:
                prior=center;width,height=Image.open(io.BytesIO(png)).size;pos=(center[0]*960/width,center[1]*552/height)
                target=goal_for(text(page.locator('#next')),text(page.locator('#laps')))
                wp=waypoint(pos,target);dx,dy=wp[0]-pos[0],wp[1]-pos[1];wanted=set()
                if abs(dx)>7:wanted.add('ArrowRight' if dx>0 else 'ArrowLeft')
                if abs(dy)>7:wanted.add('ArrowDown' if dy>0 else 'ArrowUp')
                for key in held-wanted:page.keyboard.up(key)
                for key in wanted-held:page.keyboard.down(key)
                held=wanted
                if page.locator('#winner').is_visible():break
                if time.monotonic()-dash_at>3.55:page.keyboard.press('Space');dash_at=time.monotonic()
            page.wait_for_timeout(110)
            if time.monotonic()-last_sample>=2:
                evidence['samples'].append({'wall_seconds':round(time.monotonic()-started,1),
                  'clock':text(page.locator('#clock')),'route_goal':text(page.locator('#route-goal')),
                  'shutters':text(page.locator('#composition-status')),'gates_laps':text(page.locator('#laps')),
                  'signal':text(page.locator('#signal')),'avatar_visible':center is not None})
                last_sample=time.monotonic()
        for key in held:page.keyboard.up(key)
        if page.locator('#winner').is_visible():
            evidence['terminal']={'winner':text(page.locator('#winner')),'result':text(page.locator('#result')),
              'clock':text(page.locator('#clock'))}
            canvas.screenshot(path=str(out.with_name(out.stem+'-canvas.png')))
            page.screenshot(path=str(out.with_name(out.stem+'-terminal.png')))
        else:
            evidence['terminal']={'winner':None,'clock':text(page.locator('#clock')),
              'route_goal':text(page.locator('#route-goal')),'shutters':text(page.locator('#composition-status'))}
            canvas.screenshot(path=str(out.with_name(out.stem+'-canvas.png')))
        evidence['source_sha256_after']=digest(app);evidence['source_unchanged']=before==evidence['source_sha256_after']
        evidence['http_requests']=list(dict.fromkeys(evidence['http_requests']))
        evidence['finished_utc']=datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
        context.close();browser.close()
    evidence['http_request_count']=len(evidence['http_requests'])
    result=evidence['terminal'].get('result','')
    goals=re.search(r'Shutters result: (\d+)/(\d+) gates, (\d+)/(\d+) captures;',result)
    valid_terminal=False
    if goals:
        gates,gate_goal,captures,capture_goal=(int(v) for v in goals.groups())
        winner=evidence['terminal'].get('winner')
        valid_terminal=(winner=='Lion wins!' and (gates>=gate_goal or evidence['terminal'].get('clock')=='0:00')) or (winner=='Owl wins!' and captures>=capture_goal)
    evidence['status']='PASS' if valid_terminal and 'undefined' not in result and evidence['source_unchanged'] and not evidence['http_requests'] and not evidence['page_errors'] else 'FAIL'
    out.write_text(json.dumps(evidence,indent=2,ensure_ascii=False)+'\n')
    print(evidence['status'],evidence['terminal'])
    if evidence['status']!='PASS':raise SystemExit(1)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app',type=Path,default=DEFAULT_APP)
    parser.add_argument('--output',type=Path,default=Path(__file__).with_name('natural.json'))
    args=parser.parse_args();run(args.app,args.output)
