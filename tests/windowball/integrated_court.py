"""Stage B integrated Windowball journey using only hub UI and game controls."""
from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path
import sys
import time

HUB_TESTS=Path(__file__).resolve().parents[1]/'hub'
sys.path.insert(0,str(HUB_TESTS))
from common import inputs,session,enter,leave,expect,wait,snap,sha,emit
from film import watch_saved

PIN='579e368c6d67e903b4e3bb0dcdf567eca8d2ed84e6ed592329230e0cee6a24bd'

def frame_state(frame):
    return frame.locator('#readout').evaluate("""e=>({
      phase:e.dataset.gamePhase,tick:Number(e.dataset.tick),clock:Number(e.dataset.gameClock),
      rule:e.dataset.rule,venue:e.dataset.venue,ball:e.dataset.ballId,
      x:Number(e.dataset.ballX),y:Number(e.dataset.ballY),vx:Number(e.dataset.ballVx),
      vy:Number(e.dataset.ballVy),score:[Number(e.dataset.score0),Number(e.dataset.score1)],
      possession:e.dataset.possession,armed:e.dataset.goalArmed,transfers:Number(e.dataset.transferIndex)})""")

def wait_tick(frame,target,timeout=5):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        state=frame_state(frame)
        if state['tick']>=target or state['phase']=='end':return state
        frame.page.wait_for_timeout(20)
    raise AssertionError(('simulation tick stalled',target,frame_state(frame)))

def press_for_ticks(page,frame,keys,ticks):
    start=frame_state(frame)['tick']
    for key in keys:page.keyboard.down(key)
    try:wait_tick(frame,start+ticks,timeout=max(4,ticks/30+2))
    finally:
        for key in reversed(keys):page.keyboard.up(key)

def select_native(select,label):
    key={'circuit':'w','two':'2'}[label]
    select.press(key)
    expect(select).to_have_value(label)

def start_circuit(page,frame,report):
    select_native(frame.locator('#challenge'),'circuit')
    select_native(frame.locator('#mode'),'two')
    frame.locator('#center').click()
    expect(frame.locator('#readout')).to_have_attribute('data-game-phase','play')
    first=wait_tick(frame,1)
    assert first['rule']=='windowball@v1' and isinstance(first['ball'],str) and first['ball'],first
    report['initial_state']=first
    report['ball_identity']=first['ball']
    page.screenshot(path=Path(report['evidence_dir'])/'circuit-start.png',full_page=True)

    # Reproduce one bounded, ordinary two-seat input sequence used for the
    # reducer's natural scoring path, without changing simulation time/state.
    press_for_ticks(page,frame,['w','ArrowDown'],25)
    press_for_ticks(page,frame,['ArrowDown'],6)
    before_transfer=frame_state(frame)
    wait_tick(frame,55)
    press_for_ticks(page,frame,['e'],1)
    report['initial_paddle_estimate']=[85,362]
    state=frame_state(frame)
    report['ball_identity']=before_transfer['ball']
    return state

def readout_controller(page,frame,deadline,report,paddle_start):
    """Two-seat paddle steering from read-only court telemetry; keys are real input."""
    paddle=[float(paddle_start[0]),float(paddle_start[1])]
    last=frame_state(frame)['tick']
    trace=[]
    while time.monotonic()<deadline:
        state=frame_state(frame)
        if state['phase']=='end':break
        now=state['tick']
        # Advance local paddle estimates for elapsed ticks during the previous held key.
        elapsed=max(0,now-last)
        last=now
        if not elapsed:
            page.wait_for_timeout(20);continue
        # Poll every few simulation frames. Project the live ball to the seat's
        # strike plane, folding vertical wall bounces, then aim at its chosen window.
        vx,vy,x,y=state['vx'],state['vy'],state['x'],state['y']
        if abs(vx)<.01:
            page.wait_for_timeout(40);continue
        choices=[]
        for seat,(paddle_x,gate_x,gate_y) in enumerate(((92.0,400.0,15.0),(1108.0,800.0,405.0))):
            toward=(vx<0) if seat==0 else (vx>0)
            if not toward:
                continue
            eta=max(0.0,abs(paddle_x-x)/abs(vx))
            raw=y+vy*eta
            span=390.0;fold=(raw-15.0)%(2*span)
            contact_y=15.0+fold if fold<=span else 405.0-(fold-span)
            travel=abs(gate_x-paddle_x)
            desired_vy=max(-5.5,min(5.5,(gate_y-contact_y)*abs(vx)/max(180,travel)))
            wanted=max(58.0,min(362.0,contact_y-desired_vy/.12))
            choices.append((seat,wanted))
        key_for={(0,-1):'w',(0,1):'s',(1,-1):'ArrowUp',(1,1):'ArrowDown'}
        held=[];steps=0;directions=[]
        for seat,wanted in choices:
            delta=wanted-paddle[seat]
            if abs(delta)<4:continue
            direction=1 if delta>0 else -1
            count=max(1,min(8,int(abs(delta)/5)))
            steps=max(steps,count);directions.append((seat,direction,count))
        for seat,direction,_ in directions:held.append(key_for[(seat,direction)])
        if held:
            for key in held:page.keyboard.down(key)
            before=frame_state(frame)['tick']
            try:wait_tick(frame,before+steps,timeout=4)
            finally:
                for key in reversed(held):page.keyboard.up(key)
            for seat,direction,count in directions:
                paddle[seat]=max(58.0,min(362.0,paddle[seat]+direction*5*steps))
            if len(trace)<180:
                trace.append({'tick':before+steps,'ball':[state['x'],state['y'],state['vx'],state['vy']],
                              'inputs':held,'paddle_estimate':[round(v) for v in paddle]})
        else:
            page.wait_for_timeout(60)
        if state['tick']%600<12 and len(trace)<181:
            report['controller_samples']=trace.copy()
    for key in ('w','s','ArrowUp','ArrowDown','d','ArrowLeft','e','q'):
        page.keyboard.up(key)
    return {'samples':trace,'terminal_tick':frame_state(frame)['tick']}

def run(cli,page,report):
    assert sha(cli.app)==PIN,(str(cli.app),sha(cli.app),PIN)
    report['scope']='Actual hub launch, Circuit selection, ordinary two-seat input, real transfer and terminal, reload/history/replay.'
    report['evidence_dir']=str(cli.out)
    initial=snap(page)
    assert initial['resultCount']==0 and initial['history']==[] and initial['badges']==[],initial
    report['fresh_profile']={k:initial[k] for k in ('resultCount','history','badges','profileRevision','durableWrites')}

    frame=enter(page,'windowball')
    report['entry']={'mode':'windowball','title':frame.locator('h1').inner_text(),
                     'back_visible':frame.locator('#back').is_visible()}
    state=start_circuit(page,frame,report)
    first_venue=report['initial_state']['venue']
    deadline=time.monotonic()+170
    while time.monotonic()<deadline:
        state=frame_state(frame)
        if state['transfers']>=1:break
        page.wait_for_timeout(25)
    assert state['transfers']>=1 and state['venue']!=first_venue,state
    assert state['ball']==report['ball_identity'],(state,report['ball_identity'])
    report['first_transfer']={'from':first_venue,'after':state,'tick':state['tick']}
    page.screenshot(path=cli.out/'live-transfer.png',full_page=True)

    # Follow the live court for a natural terminal. The controller only reads the
    # game readout and sends standard keyboard input; it never writes game state.
    deadline=time.monotonic()+165
    run_facts=readout_controller(page,frame,deadline,report,report['initial_paddle_estimate'])
    state=frame_state(frame)
    if state['phase']!='end':
        # The real 120-second Circuit clock plus 30-second sudden-death path gets
        # a bounded natural wait; it is never accelerated or rewritten.
        end=time.monotonic()+35
        while time.monotonic()<end and state['phase']!='end':
            page.wait_for_timeout(100)
            state=frame_state(frame)
    assert state['phase']=='end',('no natural terminal within real-time window',state)
    report['terminal_observed']={**state,'controller':run_facts}
    page.screenshot(path=cli.out/'terminal-in-frame.png',full_page=True)

    hub=wait(page,lambda s:s['resultCount']==1 and s['activeRunId'] is None,timeout=10)
    row=hub['history'][-1]
    assert row['modeId']=='windowball' and row['route']=='standalone',row
    assert row['score']==state['score'] and row['outcome'] in ('win','loss','draw'),(row,state)
    assert row['resultId'] in hub['clips'],(row,hub['clipIssue'])
    report['hub_result']={'row':row,'clipIssue':hub['clipIssue'],'history':hub['history'],
                          'badges':hub['badges'],'durableWrites':hub['durableWrites']}
    page.screenshot(path=cli.out/'hub-result.png',full_page=True)

    leave(page,'windowball')
    before_reload=snap(page)
    assert before_reload['history']==[row] and row['resultId'] in before_reload['clips'],before_reload
    page.reload()
    after_reload=snap(page)
    assert after_reload['history']==[row] and row['resultId'] in after_reload['clips'],after_reload
    assert after_reload['resultCount']==0 and after_reload['durableWrites']==0,after_reload
    report['after_reload']={'history':after_reload['history'],'clips':after_reload['clips'],
                            'badges':after_reload['badges'],'profileRevision':after_reload['profileRevision']}
    report['replay_speed']='real time (fresh profile default; no clock adjustment)'
    report['replay']=watch_saved(page,row['runId'],cli.out,timeout=180,require_match=True)
    final=snap(page)
    assert final['history']==[row] and final['badges']==after_reload['badges'],final
    report['after_replay']={'history':final['history'],'badges':final['badges'],
                            'durableWrites':final['durableWrites'],'replay':final['replay']}

if __name__=='__main__':
    cli=inputs()
    with session(cli,'integrated-windowball') as (page,report):run(cli,page,report)
