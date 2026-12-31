"""Natural-controls side-rally suspension checks for isolated D builds.

Run one mode per browser slot so every failed attempt keeps its own report:
  python3 -B tools/browser_slot.py python3 -B tests/integration/rally/driver.py APP OUT --modes G01
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
import traceback
from pathlib import Path

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'tests'/'hub'))
from common import CHROME, child, enter, emit, fit, now, sha, snap, wait
from playwright.sync_api import expect
from playwright.sync_api import sync_playwright

MODE_BY_CODE={
    'G01':'portal-arcade','G02':'zoo-shift','G03':'game-mutation','G04':'camera-tag',
    'G05':'world-anarchy','G07':'perspective-break','G08':'director-cut'
}

def poll_frame(frame,expression,predicate,timeout=7):
    deadline=time.monotonic()+timeout
    last=None
    while time.monotonic()<deadline:
        last=frame.evaluate(expression)
        if predicate(last): return last
        frame.page.wait_for_timeout(40)
    raise AssertionError(('frame state deadline',last,timeout))

def arguments():
    parser=argparse.ArgumentParser()
    parser.add_argument('app',type=Path)
    parser.add_argument('out',type=Path)
    parser.add_argument('--width',type=int,default=1350)
    parser.add_argument('--height',type=int,default=900)
    parser.add_argument('--modes',default='G01,G02,G03,G04,G05,G07,G08')
    parser.add_argument('--guest-case',action='store_true')
    cli=parser.parse_args()
    cli.touch=False
    cli.quick=False
    cli.out.mkdir(parents=True,exist_ok=True)
    return cli

def start_parent(frame,mode,page):
    if mode=='portal-arcade':
        frame.locator('#presets button').first.click()
        for attempt in range(3):
            frame.get_by_role('button',name=re.compile('Call a vote|Vote again')).click()
            frame.get_by_role('button',name=re.compile('A · Admit')).click()
            frame.get_by_role('button',name='Count now').click()
            expect(frame.locator('#cover')).to_be_visible()
            if frame.locator('#headline').inner_text()=='Cabinet installed!': break
        else: raise AssertionError('Portal cabinet vote did not install after three normal A votes')
        frame.get_by_role('button',name=re.compile('Play cabinet')).click()
    elif mode=='zoo-shift':
        frame.locator('#cards button[data-mode="0"]').click()
        frame.get_by_role('button',name=re.compile('Start shift')).click()
    elif mode=='game-mutation':
        frame.locator('#action').click()
    elif mode=='camera-tag':
        frame.locator('#start').click()
    elif mode=='world-anarchy':
        frame.locator('#go').click()
    elif mode=='perspective-break':
        start=frame.get_by_role('button',name=re.compile('Start two players'))
        if start.count(): start.click()
        else: frame.locator('#retry').click()
    elif mode=='director-cut':
        frame.locator('#go').click()
    else: raise AssertionError('unknown caller '+mode)
    wait(page,lambda state:state['activeRunId'] is not None,timeout=9)
    poll_frame(frame,'WCGame.tick',lambda tick:tick>2,7)

def score_state(frame):
    return frame.evaluate("""()=>Object.fromEntries([...document.querySelectorAll(
      '[id*="score" i],[id*="point" i],[id="phase"],[id="time"],[id="clock"],[id="state"],[id="done"]'
    )].map((el,i)=>[el.id||String(i),el.textContent.trim()]))""")

def accept_confirmation(page):
    button=page.locator('#pause-rally')
    expect(button).to_be_visible()
    assert button.inner_text().startswith('Confirm rally'),button.inner_text()
    button.click()

def leave_to_lobby(page,mode):
    page.locator('#leave').click()
    wait(page,lambda state:state['activeMode'] is None)
    expect(page.locator(f'#venues article#{mode} button').first).to_be_focused()

def enter_rally(page):
    page.locator('#pause-rally').click()
    wait(page,lambda state:state['activeMode']=='windowball' and state['frameReady'])
    assert page.locator('#wc-suspended').count()==1
    child_frame=child(page)
    poll_frame(child_frame,'WCGame.tick',lambda tick:tick>2,7)
    return child_frame

def wait_rally_terminal(frame):
    # No game state is injected. The child is played and then allowed to reach its
    # authored 30-second terminal, including a possible CPU goal before timeout.
    frame.locator('#center').click()
    poll_frame(frame,"document.querySelector('#readout').dataset.gamePhase",lambda phase:phase=='end',42)
    return frame.evaluate("""()=>({view:WCGame.view(),left:document.querySelector('#left').textContent,
      right:document.querySelector('#right').textContent,time:document.querySelector('#time').textContent,
      phase:document.querySelector('#readout').dataset.gamePhase,
      outcome:document.querySelector('#live').textContent})""")

def common_parent_checks(page,code):
    mode=MODE_BY_CODE[code]
    parent=enter(page,mode)
    start_parent(parent,mode,page)
    before=snap(page)
    assert before['activeRunId'],(code,before)
    assert before['activeMode']==mode
    page.locator('#freeze').click()
    wait(page,lambda state:state['paused'] and state['activeMode']==mode)
    paused_view=parent.evaluate('WCGame.view()')
    paused_state=score_state(parent)
    frozen_tick=paused_view['tick']
    assert paused_view['phase']=='paused',(code,paused_view)
    page.wait_for_timeout(350)
    assert parent.evaluate('WCGame.tick')==frozen_tick,(code,'caller tick advanced while hub paused')
    assert parent.evaluate('WCGame.view()')==paused_view,(code,'caller view changed while paused')

    expect(page.locator('#pause-rally')).to_be_visible()
    copy=page.locator('#pause-rally').inner_text()
    assert copy.startswith('Side rally ·'),(code,copy)
    child_frame=enter_rally(page)
    child_before=child_frame.evaluate('WCGame.view()')
    page.wait_for_timeout(350)
    assert parent.evaluate('WCGame.tick')==frozen_tick,(code,'caller advanced during nested rally')
    assert parent.evaluate('WCGame.view()')==paused_view
    assert score_state(parent)==paused_state

    natural=wait_rally_terminal(child_frame)
    child_snap=snap(page)
    result=child_snap['results'][-1]
    assert result['modeId']=='windowball' and result['route']=='side-rally',result
    assert result['outcome'] in ('win','loss','draw'),result
    assert child_snap['resultCount']==before['resultCount']+1,(before['resultCount'],child_snap['resultCount'])
    assert natural['phase']=='end'

    page.locator('#leave').click()
    wait(page,lambda state:state['activeMode']==mode and state['paused'])
    restored=child(page)
    assert restored.evaluate('WCGame.view()')==paused_view,(code,restored.evaluate('WCGame.view()'),paused_view)
    assert restored.evaluate('WCGame.tick')==frozen_tick
    assert score_state(restored)==paused_state
    after=snap(page)
    assert after['activeRunId']==before['activeRunId'],(code,before['activeRunId'],after['activeRunId'])
    for key in ('profileRevision','badges','history','journal','court','profileWrites','durableWrites'):
        assert after[key]==before[key],(code,key,before[key],after[key])
    assert after['guestEffects']==before['guestEffects']
    assert after['callerFrozen'] is False
    page.locator('#resume').click()
    poll_frame(restored,'WCGame.tick',lambda tick:tick>frozen_tick,5)
    leave_to_lobby(page,mode)
    return {'code':code,'mode':mode,'paused_view':paused_view,'caller_scores':paused_state,
      'side_rally':natural,'result':result,'active_run_restored':after['activeRunId'],
      'profile_unchanged':True}

def camera_guest_queue(page):
    portal=enter(page,'portal-arcade')
    root_before=snap(page)
    portal.get_by_role('button',name='Camera Tag · guest mode').click()
    expect(portal.locator('#dialog')).to_be_visible()
    portal.get_by_role('button',name='Open Camera Tag').click()
    wait(page,lambda state:state['activeMode']=='camera-tag' and state['frameReady'])
    guest=child(page)
    suspended=page.locator('#wc-suspended').element_handle().content_frame()
    guest.locator('#start').click()
    wait(page,lambda state:state['activeMode']=='camera-tag',timeout=4)
    page.locator('#freeze').click()
    wait(page,lambda state:state['paused'] and state['callerFrozen'])
    guest_view=guest.evaluate('WCGame.view()')
    guest_score=score_state(guest)
    portal_view=suspended.evaluate('WCGame.view()')
    portal_score=score_state(suspended)
    page.wait_for_timeout(350)
    assert suspended.evaluate('WCGame.view()')==portal_view
    assert score_state(suspended)==portal_score
    page.locator('#pause-rally').click()
    assert page.locator('#pause-rally').inner_text().startswith('Cancel request')
    assert snap(page)['activeMode']=='camera-tag'
    assert page.locator('#wc-suspended').count()==1
    assert page.locator('#player').count()==1
    page.wait_for_timeout(350)
    assert guest.evaluate('WCGame.view()')==guest_view
    assert score_state(guest)==guest_score
    page.locator('#leave').click()
    wait(page,lambda state:state['activeMode']=='portal-arcade' and state['paused'])
    expect(page.locator('#pause-rally')).to_be_visible()
    assert page.locator('#pause-rally').inner_text().startswith('Confirm rally')
    assert page.locator('#player').count()==1 and page.locator('#wc-suspended').count()==0
    assert portal.evaluate('WCGame.view()')==portal_view
    assert score_state(portal)==portal_score
    paused_root=snap(page)
    accept_confirmation(page)
    wait(page,lambda state:state['activeMode']=='windowball' and state['frameReady'])
    assert page.locator('#wc-suspended').count()==1
    side=child(page)
    natural=wait_rally_terminal(side)
    assert portal.evaluate('WCGame.view()')==portal_view
    assert score_state(portal)==portal_score
    page.locator('#leave').click()
    wait(page,lambda state:state['activeMode']=='portal-arcade' and state['paused'])
    assert portal.evaluate('WCGame.view()')==portal_view
    assert score_state(portal)==portal_score
    after=snap(page)
    assert after['activeRunId']==root_before['activeRunId']
    for key in ('profileRevision','badges','history','journal','court','profileWrites','durableWrites'):
        assert after[key]==paused_root[key],key
    page.locator('#resume').click()
    wait(page,lambda state:state['activeMode']=='portal-arcade' and not state['paused'])
    leave_to_lobby(page,'portal-arcade')
    return {'queued_before_confirm':True,'guest_paused_view':guest_view,'guest_scores':guest_score,
      'portal_paused_view':portal_view,'portal_scores':portal_score,
      'side_rally':natural,'confirmation_required':True}

def main():
    cli=arguments()
    codes=[item.strip().upper() for item in cli.modes.split(',') if item.strip()]
    if cli.guest_case: codes.append('G01-GUEST')
    outcomes=[]
    app=cli.app.resolve()
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True)
        print('Browser',browser.version,flush=True)
        for code in codes:
            print('Starting',code,flush=True)
            name='rally-'+code.lower()
            summary=cli.out/(name+'.json')
            if summary.exists(): raise FileExistsError(summary)
            report=dict(started=now(),app_sha256=sha(app),name=name,status='INCOMPLETE',requests=0,
                        errors=[],console_errors=[],touch=False,modes=[],browser=browser.version)
            emit(summary,report)
            box=None;page=None
            try:
                box=browser.new_context(viewport={'width':cli.width,'height':cli.height},has_touch=False,
                                        offline=True,reduced_motion='reduce')
                def watch(target):
                    target.set_default_timeout(6500)
                    target.on('pageerror',lambda ex:report['errors'].append(str(ex)[:180]))
                    def see(item):
                        if item.type=='error': report['console_errors'].append(item.text[:220])
                    target.on('console',see)
                box.on('page',watch)
                box.on('request',lambda req:report.__setitem__('requests',report['requests']+1)
                       if req.url.startswith(('http:','https:')) else None)
                page=box.new_page()
                report['geometry']=fit(page,cli.width,cli.height)
                page.goto(app.as_uri())
                page.wait_for_timeout(140)
                assert not report['errors'],report['errors']
                if code=='G01-GUEST': outcome=camera_guest_queue(page)
                elif code in MODE_BY_CODE: outcome=common_parent_checks(page,code)
                else: raise ValueError('unsupported mode '+code)
                report['mode_result']=outcome
                assert sha(app)==report['app_sha256']
                faults={k:report[k] for k in ('requests','errors','console_errors') if report[k]}
                assert not faults,faults
                report['status']='PASS'
                outcomes.append({'code':code,'status':'PASS'})
                print('PASS',code,flush=True)
            except Exception as error:
                if page is not None:
                    try: page.screenshot(path=cli.out/(name+'-error.png'),timeout=3000)
                    except Exception: pass
                report.update(failure=str(error)[:900],trace=''.join(traceback.format_tb(error.__traceback__))[-900:].replace(str(ROOT),'ROOT'))
                outcomes.append({'code':code,'status':'FAIL','error':str(error)[:500]})
                print('FAIL',code,str(error)[:250],flush=True)
            finally:
                report['ended']=now();emit(summary,report)
                if box is not None:
                    try: box.close()
                    except Exception as error:
                        outcomes.append({'code':code,'status':'TEARDOWN-FAIL','error':str(error)[:300]})
                        print('CONTEXT CLOSE FAILED',code,str(error)[:180],flush=True)
        browser_error=None
        try: browser.close()
        except Exception as error:
            browser_error=str(error)[:500]
            print('BROWSER CLOSE FAILED',browser_error,flush=True)
    (cli.out/'batch.json').write_text(json.dumps({'results':outcomes,'browser_close_error':browser_error},ensure_ascii=False,indent=2)+'\n')
    if any(item['status']!='PASS' for item in outcomes):
        raise SystemExit('one or more rally scenarios failed; see per-parent reports')

if __name__=='__main__': main()
