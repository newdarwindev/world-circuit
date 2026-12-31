#!/usr/bin/env python3
"""Offline couch-controls regression against an integrated World Circuit build.

All keyboard actions are normal Playwright keyboard input. Gamepad cases use a
clearly synthetic local Gamepad API test double, never a physical controller.
"""
from __future__ import annotations
import argparse, hashlib, json, os
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
sys_path=str(Path(__file__).resolve().parent)
import sys
sys.path.insert(0,sys_path)
from browser_window import fit_window

ROOT=Path(__file__).resolve().parents[2]
CHROME=os.environ.get('CHROMIUM','/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')

def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def child(page): return next(f for f in page.frames if f!=page.main_frame)
def load(page,app):
    page.goto(app.as_uri(),wait_until='load')
    expect(page.locator('#venues article:visible')).to_have_count(8)
def enter(page,mode):
    page.locator(f'#{mode} button').first.click()
    page.locator('#transition').wait_for(state='hidden')
    f=child(page); f.locator('body').wait_for(state='visible'); return f
def start_two(frame):
    frame.locator('#mode').select_option('two')
    frame.locator('#center').click()
    try: expect(frame.locator('#center')).to_have_text('Pause Ⅱ')
    except AssertionError as exc:
        raise AssertionError({'startButton':frame.locator('#center').inner_text(),
          'live':frame.locator('#live').inner_text(),'mode':frame.locator('#mode').input_value(),
          'pauseEnabled':frame.locator('#pause').is_enabled(),'body':frame.locator('body').inner_text()[:700]}) from exc
def paddle_y(frame,seat):
    # Read visible rendered paddle pixels from the game canvas, not a hidden state hook.
    return frame.locator('#court').evaluate('''(canvas,seat)=>{
      const c=canvas.getContext('2d'),w=canvas.width,h=canvas.height,d=c.getImageData(0,0,w,h).data;
      const rgb=seat===0?[112,249,214]:[255,149,127];
      let sum=0,n=0;
      for(let y=0;y<h;y++)for(let x=seat===0?0:940;x<(seat===0?260:w);x++){
        const i=(y*w+x)*4;
        if(Math.abs(d[i]-rgb[0])<3&&Math.abs(d[i+1]-rgb[1])<3&&Math.abs(d[i+2]-rgb[2])<3&&d[i+3]>200){sum+=y;n++}
      }
      return {mean:n?sum/n:null,pixels:n};
    }''',seat)
def settings(page,layout=None,pads=None):
    page.locator('#controls').click()
    if layout is not None: page.locator('#layout').select_option(layout)
    if pads is not None:
        box=page.locator('#pads')
        if box.is_checked()!=pads: box.check() if pads else box.uncheck()
    page.locator('#apply-settings').click()
    expect(page.locator('#settings')).to_be_hidden()

def keyboard_pair(page,app):
    load(page,app); f=enter(page,'windowball'); start_two(f)
    before=[paddle_y(f,i) for i in (0,1)]
    page.keyboard.down('w'); page.keyboard.down('ArrowDown'); page.wait_for_timeout(420)
    during=[paddle_y(f,i) for i in (0,1)]
    page.keyboard.up('w'); page.keyboard.up('ArrowDown'); page.wait_for_timeout(120)
    assert all(x['pixels']>0 for x in before+during),{'before':before,'during':during}
    assert during[0]['mean']<before[0]['mean']-20,{'seat0':(before[0],during[0])}
    assert during[1]['mean']>before[1]['mean']+20,{'seat1':(before[1],during[1])}
    return {'synthetic':False,'start':'Windowball 2 players; normal visible game start','paddleCentroidBefore':before,'paddleCentroidDuringSimultaneousKeys':during,'seat0Up':during[0]['mean']<before[0]['mean'],'seat1Down':during[1]['mean']>before[1]['mean']}

def blur_pause(page,app):
    load(page,app); f=enter(page,'windowball'); start_two(f)
    before=paddle_y(f,0); page.keyboard.down('w'); page.wait_for_timeout(180)
    held=paddle_y(f,0)
    # Focusing the real host Pause control naturally blurs the game iframe.
    page.locator('#freeze').click(); expect(page.locator('#paused')).to_be_visible()
    paused=paddle_y(f,0); page.wait_for_timeout(260); paused_later=paddle_y(f,0)
    page.locator('#resume').click(); expect(page.locator('#paused')).to_be_hidden(); page.wait_for_timeout(240)
    resumed=paddle_y(f,0); page.keyboard.up('w')
    return {'synthetic':False,'before':before,'held':held,'pause':paused,'pauseAfterWait':paused_later,'resumedWhileBrowserKeyStillHeld':resumed,'hostPaused':True,
      'frozenDuringPause':abs(paused_later['mean']-paused['mean'])<1,
      'inputReleasedOnBlur':abs(resumed['mean']-paused_later['mean'])<4}

def remap_reload_text(page,app):
    load(page,app); settings(page,'alternate',False)
    page.reload(wait_until='load'); expect(page.locator('#venues article:visible')).to_have_count(8)
    page.locator('#controls').click(); persisted=page.locator('#layout').input_value(); page.locator('#settings').locator('button').first.click()
    portal=enter(page,'portal-arcade'); inp=portal.locator('#prompt'); inp.click(); inp.fill(''); inp.press('e')
    value=inp.input_value()
    page.locator('#leave').click(); expect(page.locator('#lobby')).to_be_visible()
    return {'layoutSavedAcrossReload':persisted=='alternate','layoutAfterReload':persisted,'textFieldTypedKey':'e','textFieldValue':value,
      'remappedTextWasPreserved':value=='e'}

def pads_test(page,app):
    page.add_init_script('''Object.defineProperty(navigator,'getGamepads',{configurable:true,value:()=>window.__wcVirtualPads||[]});
      window.__wcVirtualPads=[null,null,null,null];
      window.__wcSetPads=(pads)=>{window.__wcVirtualPads=pads};''')
    load(page,app); settings(page,'native',True)
    f=enter(page,'windowball'); start_two(f)
    base=[paddle_y(f,i) for i in (0,1)]
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,-1],buttons:[{pressed:false}]},
      {connected:true,axes:[0,1],buttons:[{pressed:false}]},null,null])''')
    page.wait_for_timeout(120); connected=[paddle_y(f,i) for i in (0,1)]
    # Move seat 1 up to a safe serve position, then release both controls.
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},
      {connected:true,axes:[0,-1],buttons:[{pressed:false}]},null,null])''')
    page.wait_for_timeout(240)
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},null,null])''')
    page.wait_for_timeout(2200)
    # Tap seat 1 down just after the serve, then disconnect while that axis is held.
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},
      {connected:true,axes:[0,1],buttons:[{pressed:false}]},null,null])''')
    page.wait_for_timeout(80); held_before_disconnect=paddle_y(f,1)
    before_disconnect_clock=f.locator('#time').inner_text()
    tick_before_disconnect=f.evaluate('window.WCGame.tick')
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},null,null,null])''')
    page.wait_for_timeout(1250); disconnected=[paddle_y(f,i) for i in (0,1)]
    after_disconnect_clock=f.locator('#time').inner_text()
    tick_after_disconnect=f.evaluate('window.WCGame.tick')
    pause_ui={'button':page.locator('#freeze').inner_text(),'overlayVisible':page.locator('#paused').is_visible(),
      'snapshotPaused':page.evaluate('wcSnapshot().paused')}
    # Reconnect seat 1 with the opposite direction and verify it independently moves up.
    page.evaluate('''()=>window.__wcSetPads([
      {connected:true,axes:[0,0],buttons:[{pressed:false}]},
      {connected:true,axes:[0,-1],buttons:[{pressed:false}]},null,null])''')
    page.wait_for_timeout(360); reconnected=[paddle_y(f,i) for i in (0,1)]
    return {'syntheticGamepadTestDouble':True,'paddlesBeforeConnect':base,'seat0AndSeat1ConnectedOppositeAxes':connected,
      'paddleBeforeDisconnect':held_before_disconnect,
      'clockBeforeDisconnect':before_disconnect_clock,'clockAfterDisconnect':after_disconnect_clock,
      'tickBeforeDisconnect':tick_before_disconnect,'tickAfterDisconnect':tick_after_disconnect,
      'hostPauseUiDuringDisconnect':pause_ui,
      'seat1AfterDisconnect':disconnected,'seat1AfterReconnectOppositeDirection':reconnected,
      'seat0MovedUp':connected[0]['mean']<base[0]['mean']-20,
      'seat1MovedDown':connected[1]['mean']>base[1]['mean']+20,
      'seat1StoppedOnDisconnect':abs(disconnected[1]['mean']-held_before_disconnect['mean'])<4,
      'seat1MovedAfterReconnect':reconnected[1]['mean']<disconnected[1]['mean']-20,
      'missingControllerPausedWholeMatch':before_disconnect_clock==after_disconnect_clock and tick_before_disconnect==tick_after_disconnect and pause_ui['snapshotPaused']}

def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--app',type=Path,required=True); ap.add_argument('--out',type=Path,required=True)
    ap.add_argument('--case',choices=('all','keyboard-seats','blur-pause-resume','remap-reload-text-field','synthetic-gamepad-disconnect-reconnect'),default='all')
    a=ap.parse_args(); app=(ROOT/a.app).resolve() if not a.app.is_absolute() else a.app.resolve(); out=(ROOT/a.out).resolve() if not a.out.is_absolute() else a.out.resolve()
    if out.exists(): ap.error(f'refusing to overwrite evidence {out}')
    digest=sha(app); data={'app':os.path.relpath(app,ROOT),'appSha256':digest,'startedUtc':datetime.now(timezone.utc).isoformat(timespec='seconds'),'qualification':'Offline browser emulation. Keyboard is ordinary browser input; Gamepad API cases use labeled synthetic local test doubles, not physical controllers.','cases':{}}
    with sync_playwright() as p:
        b=p.chromium.launch(headless=True,executable_path=CHROME)
        cases=[('keyboard-seats',keyboard_pair),('blur-pause-resume',blur_pause),('remap-reload-text-field',remap_reload_text),('synthetic-gamepad-disconnect-reconnect',pads_test)]
        for name,fn in cases:
            if a.case!='all' and name!=a.case: continue
            c=b.new_context(viewport={'width':1366,'height':768},offline=True,reduced_motion='reduce'); page=c.new_page(); page.set_default_timeout(5000)
            fitted=fit_window(c,page,1366,768)
            data['cases'][name]={'nativeFit':fitted,'result':fn(page,app)}; c.close()
        data['chrome']=b.version; b.close()
    data['appSha256After']=sha(app); data['unchangedApp']=data['appSha256After']==digest; data['endedUtc']=datetime.now(timezone.utc).isoformat(timespec='seconds')
    assert data['unchangedApp']; out.parent.mkdir(parents=True,exist_ok=True); out.write_text(json.dumps(data,indent=2)+'\n'); print(json.dumps({'evidence':str(out),'appSha256':digest,'cases':list(data['cases']),'chrome':data['chrome']},indent=2))
if __name__=='__main__': main()
