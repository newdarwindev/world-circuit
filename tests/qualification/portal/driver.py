#!/usr/bin/env python3
"""Offline visible-action qualification for the sealed Portal Arcade composition."""
from __future__ import annotations
import argparse, hashlib, json, os, sys, time, traceback
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tests' / 'hub'))
from common import CHROME, child, enter, fit, now, sha, snap, wait

sys.path.insert(0, str(ROOT / 'tests' / 'portal-arcade'))

TOYS = ['Frogfall', 'Last Light', 'Quiet Circuit', 'Twin Comets']
PROMPTS = ['Make a frog hop up falling stars.', 'Light three lanterns in the right order.',
           'Rotate pipes to reconnect a quiet circuit.', 'Guide two comets to their targets.']
EXPECTED = '37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346'

def args():
    p=argparse.ArgumentParser()
    p.add_argument('--app',type=Path,required=True)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--width',type=int,default=1350)
    p.add_argument('--height',type=int,default=900)
    return p.parse_args()

def button(frame, name):
    frame.get_by_role('button',name=name,exact=True).click()

def clear_toy(frame,name):
    key=frame.page.keyboard
    if name=='Frogfall':
        for _ in range(2): button(frame,'Hop'); frame.page.wait_for_timeout(420)
        hint=frame.locator('#feedback').inner_text()
        steer='← Left' if 'Aim left' in hint else 'Right →'
        button(frame,steer); button(frame,'Hop'); frame.page.wait_for_timeout(420)
        button(frame,steer); button(frame,'Hop')
    elif name=='Last Light':
        digits=''.join(c for c in frame.locator('#goal').inner_text() if c in '123')
        assert len(digits)==3
        for c in digits: key.press(c)
    elif name=='Quiet Circuit':
        layouts=[[0,1,4,2],[3,4,2,5],[1,3,5,2],[0,4,5,3]]
        layout=int(frame.locator('#mapping').inner_text().split('Layout ',1)[1].split(' ',1)[0])-1
        row,col=1,1
        for order,tile in enumerate(layouts[layout]):
            dr,dc=divmod(tile,3)
            for k in ['ArrowUp']*(row>dr)+['ArrowDown']*(row<dr)+['ArrowLeft']*(col>dc)+['ArrowRight']*(col<dc): key.press(k)
            row,col=dr,dc
            key.press('z' if order%2 else 'Space')
    elif name=='Twin Comets':
        for start,target in [(0,4),(6,2)]:
            for _ in range(abs(target-start)): key.press('ArrowRight' if target>start else 'ArrowLeft')
            key.press('Space')
    else: raise AssertionError(name)
    expect(frame.locator('#cover')).to_be_visible(timeout=5000)
    assert frame.locator('#headline').inner_text() in ('Cleared!','Four windows aligned!')

def replay_from_hub(page, result, state, stem):
    evidence={'cached':result['resultId'] in state.get('clips',[]), 'visible_control':False}
    if not evidence['cached']:
        evidence['status']='no_saved_replay'; return evidence
    box=page.locator('#circuit-record')
    if box.count() and not box.evaluate('el=>el.open'):
        box.locator('summary').click()
    control=page.locator(f'button.watch[data-run="{result["runId"]}"]')
    evidence['visible_control']=bool(control.count() and control.is_visible())
    if not evidence['visible_control']:
        evidence['status']='saved_but_no_visible_watch_control'
        page.screenshot(path=str(OUT/(stem+'-replay-control-unavailable.png')))
        return evidence
    before=snap(page); control.click()
    wait(page,lambda s:s['replay'] and s['replay']['status']!='playing',timeout=90)
    after=snap(page); evidence['observation']=after['replay']
    evidence['history_unchanged']=before['history']==after['history']
    page.screenshot(path=str(OUT/(stem+'-replay-terminal.png')))
    page.locator('#leave').click(); wait(page,lambda s:s['activeMode'] is None)
    return evidence

def open_portal(page):
    card=page.locator('#venues article#portal-arcade button').first
    card.scroll_into_view_if_needed()
    card.click()
    wait(page,lambda s:s['activeMode']=='portal-arcade' and s['frameReady'])
    fr=child(page)
    expect(fr.locator('#presets button').first).to_be_visible()
    return fr

def toy_practice(page, fr, name, prompt, failure=False):
    if fr.locator('#headline').is_visible(): button(fr,'Draft')
    fr.locator('#prompt').fill(prompt)
    button(fr,'Preview ↗')
    assert fr.locator('#name').inner_text()==name
    button(fr,'▷ Practice')
    failed=None
    if failure:
        # Six legal rotations are the authored Quiet Circuit failure condition.
        for _ in range(6): page.keyboard.press('Space')
        expect(fr.locator('#cover')).to_be_visible()
        failed=fr.locator('#headline').inner_text()
        assert failed=='Round over', failed
        fr.page.screenshot(path=str(OUT/'quiet-circuit-failure.png'))
        button(fr,'Retry')
    clear_toy(fr,name)
    fr.page.screenshot(path=str(OUT/(name.lower().replace(' ','-')+'-practice-clear.png')))
    return {'toy':name,'practice_terminal':fr.locator('#headline').inner_text(),
            'failure_then_retry':failed}

def guest_rally_and_return(page):
    portal=open_portal(page)
    pre=snap(page)
    button(portal,'Camera Tag · guest mode')
    expect(portal.locator('#dialog')).to_be_visible()
    button(portal,'Open Camera Tag')
    guest=child(page)
    wait(page,lambda s:s['activeMode']=='camera-tag' and s['frameReady'])
    guest.locator('#role button[data-value="director"]').click()
    guest.locator('#start').click()
    queued_active=wait(page,lambda s:s['activeMode']=='camera-tag' and s['activeRunId'])
    page.screenshot(path=str(OUT/'camera-guest-rally-request.png'))
    # Queue the side rally from the paused guest and confirm it after returning to
    # Portal. This is the authored guest → Windowball → Portal route.
    page.locator('#freeze').click()
    paused=wait(page,lambda s:s['paused'] and s['callerFrozen'])
    assert page.locator('#pause-rally').inner_text().startswith('Queue side rally')
    page.locator('#pause-rally').click()
    page.locator('#leave').click()
    wait(page,lambda s:s['activeMode']=='portal-arcade' and s['paused'])
    assert page.locator('#pause-rally').inner_text().startswith('Confirm rally')
    page.locator('#pause-rally').click()
    wait(page,lambda s:s['activeMode']=='windowball' and s['frameReady'])
    side=child(page); side.locator('#center').click()
    end=time.monotonic()+42
    while time.monotonic()<end:
        if side.locator('#readout').get_attribute('data-game-phase')=='end': break
        page.wait_for_timeout(160)
    assert side.locator('#readout').get_attribute('data-game-phase')=='end','Windowball guest rally missed its terminal'
    rally=side.evaluate("""()=>({phase:document.querySelector('#readout').dataset.gamePhase,
      score:[document.querySelector('#left').textContent,document.querySelector('#right').textContent],
      clock:document.querySelector('#time').textContent,readout:document.querySelector('#live').textContent})""")
    side_state=snap(page); side_result=side_state['results'][-1]
    assert side_result['modeId']=='windowball' and side_result['route']=='side-rally'
    page.screenshot(path=str(OUT/'windowball-side-terminal.png'))
    page.locator('#leave').click()
    wait(page,lambda s:s['activeMode']=='portal-arcade' and s['paused'])
    page.locator('#resume').click()
    wait(page,lambda s:s['activeMode']=='portal-arcade' and not s['paused'])
    portal=child(page)
    page.screenshot(path=str(OUT/'portal-after-guest-rally.png'))

    # Reopen Camera Tag and observe an authored full-round outcome via the CPU
    # runner. The host automatically resumes Portal when the guest result lands.
    button(portal,'Camera Tag · guest mode')
    button(portal,'Open Camera Tag')
    wait(page,lambda s:s['activeMode']=='camera-tag' and s['frameReady'])
    guest=child(page)
    guest.locator('#role button[data-value="director"]').click()
    guest.locator('#start').click()
    guest_active=wait(page,lambda s:s['activeMode']=='camera-tag' and s['activeRunId'])
    page.screenshot(path=str(OUT/'camera-guest-running.png'))
    # A terminal camera result can auto-resume the suspended Portal frame. Poll
    # the host snapshot so the real result remains observable after child removal.
    deadline=time.monotonic()+58; returned=None
    while time.monotonic()<deadline:
        state=snap(page)
        camera_rows=[r for r in state['results'] if r.get('modeId')=='camera-tag']
        if state['activeMode']=='portal-arcade' and camera_rows:
            returned=state; break
        page.wait_for_timeout(180)
    assert returned is not None, 'Camera Tag guest did not finish and return to Portal'
    portal=child(page)
    assert portal.locator('#presets').is_visible()
    camera_rows=[r for r in returned['results'] if r.get('modeId')=='camera-tag']
    camera=camera_rows[-1]
    page.screenshot(path=str(OUT/'camera-guest-terminal-return.png'))
    replay={'supported':camera['resultId'] in returned.get('clips',[]),
            'clip_issue':returned.get('clipIssue','')}
    if replay['supported']:
        page.locator('#leave').click(); wait(page,lambda s:s['activeMode'] is None)
        replay=replay_from_hub(page,camera,returned,'camera-guest')
    return {'guest_started':bool(guest_active['activeRunId']),'queued_guest_run':bool(queued_active['activeRunId']),
            'camera_terminal':camera,'portal_returned':True,'portal_result_count':returned['resultCount'],
            'initial_result_count':pre['resultCount'],'side_rally':rally,'side_result':side_result,
            'replay':replay,'guest_queue_confirmed':bool(paused['callerFrozen'])}

def cabinet_win_retry(page):
    state=snap(page)
    if state['activeMode']=='portal-arcade' and state['frameReady']:
        portal=child(page)
    else:
        if state['activeMode'] is not None:
            page.locator('#leave').click(); wait(page,lambda s:s['activeMode'] is None)
        portal=open_portal(page)
    portal.locator('#prompt').fill(PROMPTS[0]);button(portal,'Preview ↗')
    for n in ['Call a vote →','A · Admit','Count now','Play cabinet']:
        button(portal,n)
    wait(page,lambda s:s['activeRunId'] is not None)
    clear_toy(portal,'Frogfall')
    won=wait(page,lambda s:s['resultCount']>=1)
    assert won['results'][-1]['outcome']=='win'
    page.screenshot(path=str(OUT/'portal-cabinet-win.png'))
    if portal.get_by_role('button',name='Retry').count(): button(portal,'Retry')
    else: button(portal,'Retry same ladder')
    clear_toy(portal,'Frogfall')
    retried=wait(page,lambda s:s['resultCount']>=2)
    assert retried['results'][-1]['outcome']=='win'
    page.screenshot(path=str(OUT/'portal-cabinet-retry-win.png'))
    page.locator('#leave').click()
    wait(page,lambda s:s['activeMode'] is None)
    replay=replay_from_hub(page,retried['results'][-1],retried,'portal-cabinet')
    portal=open_portal(page)
    assert portal.locator('#name').inner_text()=='Frogfall'
    return {'first':won['results'][-1],
            'retry':retried['results'][-1],'result_count':retried['resultCount'],
            'replay':replay,'cabinet_reentered':True}

def main():
    global OUT
    cli=args(); os.umask(0o077); cli.out.mkdir(mode=0o700,parents=True,exist_ok=True)
    OUT=cli.out
    app=cli.app.resolve(); output=cli.out/'portal-qualification.json'
    if output.exists(): raise FileExistsError(output)
    digest=sha(app)
    report={'started':now(),'app':str(app),'app_sha256':digest,'expected_sha256':EXPECTED,
            'status':'INCOMPLETE','browser':None,'requests':[],'errors':[],'console_errors':[],
            'games':[],'portal_route':None,'cabinet':None}
    output.write_text(json.dumps(report,indent=2)+'\n')
    try:
      assert digest==EXPECTED, f'wrong sealed app hash: {digest}'
      with sync_playwright() as pw:
       browser=pw.chromium.launch(executable_path=CHROME,headless=True)
       report['browser']=browser.version
       context=browser.new_context(viewport={'width':cli.width,'height':cli.height},offline=True,
                                   reduced_motion='reduce',has_touch=False)
       def watch(p):
        p.set_default_timeout(7000)
        p.on('pageerror',lambda e:report['errors'].append(str(e)[:240]))
        p.on('console',lambda m:report['console_errors'].append(m.text[:240]) if m.type=='error' else None)
       context.on('page',watch)
       context.on('request',lambda r:report['requests'].append(r.url) if r.url.startswith(('http:','https:')) else None)
       page=context.new_page(); report['geometry']=fit(page,cli.width,cli.height)
       page.goto(app.as_uri(),wait_until='load'); page.wait_for_timeout(200)
       portal=open_portal(page)
       for name,prompt in zip(TOYS,PROMPTS):
        report['games'].append(toy_practice(page,portal,name,prompt,failure=(name=='Quiet Circuit')))
       assert snap(page)['resultCount']==0,'practice unexpectedly wrote a result'
       page.locator('#leave').click(); wait(page,lambda s:s['activeMode'] is None)
       report['portal_route']=guest_rally_and_return(page)
       report['cabinet']=cabinet_win_retry(page)
       assert not report['requests'],report['requests']
       assert not report['errors'],report['errors']
       report['status']='PASS'; context.close(); browser.close()
    except BaseException as e:
       report['failure']=str(e)[:900]
       report['trace']=''.join(traceback.format_tb(e.__traceback__))[-1200:].replace(str(ROOT),'ROOT')
       report['status']='FAIL'
       try: page.screenshot(path=str(cli.out/'portal-qualification-error.png'),timeout=3000)
       except Exception: pass
       raise
    finally:
       report['ended']=now(); output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
       print(report['status'],output,flush=True)

if __name__=='__main__': main()
