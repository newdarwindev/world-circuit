#!/usr/bin/env python3
"""End-to-end QA for controller loss interlock in an integrated build.

Gamepad slots are synthetic local API test doubles; no physical device or game
state is injected. Ordinary UI clicks and keyboard input drive the app.
"""
from __future__ import annotations
import argparse, hashlib, json, os, sys, traceback
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import expect, sync_playwright
sys.path.insert(0,str(Path(__file__).resolve().parent))
from browser_window import fit_window

ROOT=Path(__file__).resolve().parents[2]
CHROME=os.environ.get('CHROMIUM','/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def pad(x=0,y=0,menu=False):
    buttons=[{'pressed':False} for _ in range(10)]
    buttons[9]={'pressed':menu}
    return {'connected':True,'axes':[x,y],'buttons':buttons}
def install_pads(page):
    page.add_init_script("""Object.defineProperty(navigator,'getGamepads',{configurable:true,value:()=>window.__seatPads||[]});
      window.__seatPads=[null,null,null,null];
      window.__setSeatPads=(pads)=>{window.__seatPads=pads};""")
def set_pads(page,p0,p1):
    page.evaluate('([a,b])=>window.__setSeatPads([a,b,null,null])',[p0,p1])
def frame_of(page): return next(f for f in page.frames if f!=page.main_frame)
def paddle_y(frame,seat):
    return frame.locator('#court').evaluate('''(canvas,seat)=>{
      const w=canvas.width,h=canvas.height,d=canvas.getContext('2d').getImageData(0,0,w,h).data;
      const rgb=seat===0?[112,249,214]:[255,149,127];let sum=0,n=0;
      for(let y=0;y<h;y++)for(let x=seat===0?0:940;x<(seat===0?260:w);x++){
        const i=(y*w+x)*4;if(Math.abs(d[i]-rgb[0])<3&&Math.abs(d[i+1]-rgb[1])<3&&Math.abs(d[i+2]-rgb[2])<3&&d[i+3]>200){sum+=y;n++}}
      return {mean:n?sum/n:null,pixels:n};
    }''',seat)
def enable_pads(page):
    page.locator('#controls').click();page.locator('#pads').check();page.locator('#apply-settings').click()
    expect(page.locator('#settings')).to_be_hidden()
def lobby_load(page,app):
    page.goto(app.as_uri(),wait_until='load');expect(page.locator('#venues article:visible')).to_have_count(8)
def start_two(page):
    page.locator('#windowball button').first.click();page.locator('#transition').wait_for(state='hidden')
    f=frame_of(page);expect(f.locator('#mode')).to_be_visible()
    f.locator('#mode').select_option('two');f.locator('#center').click()
    expect(f.locator('#center')).to_have_text('Pause Ⅱ')
    return f
def tick(frame): return frame.evaluate('window.WCGame.tick')
def game_paused(frame,paused):
    frame.wait_for_function('v=>window.WCGame.paused===v',arg=paused,timeout=3000)
def clock(frame): return frame.locator('#time').inner_text()
def connected_zero(): return pad(0,0,False)
def observe_case(page,app):
    install_pads(page);lobby_load(page,app);enable_pads(page);f=start_two(page)
    base=[paddle_y(f,i) for i in (0,1)]
    # Both sticks create real seat-specific input so the session records both seats.
    set_pads(page,pad(0,-1),pad(0,1));page.wait_for_timeout(180)
    joined=[paddle_y(f,i) for i in (0,1)]
    assert joined[0]['mean']<base[0]['mean']-20 and joined[1]['mean']>base[1]['mean']+20, (base,joined)
    # Let the serve settle, then release sticks before seat 2 disappears.
    set_pads(page,connected_zero(),connected_zero());page.wait_for_timeout(2200)
    page.evaluate('''()=>window.__setSeatPads([window.__seatPads[0],null,null,null])''')
    expect(page.locator('#paused')).to_be_visible()
    expect(page.locator('#pause-title')).to_have_text('Controller disconnected')
    expect(page.locator('#pause-copy')).to_contain_text('Reconnect player 2')
    game_paused(f,True)
    freeze_ack={'tick':tick(f),'clock':clock(f),'title':page.locator('#pause-title').inner_text(),
      'message':page.locator('#pause-copy').inner_text(),
      'buttons':{'freeze':{'text':page.locator('#freeze').inner_text(),'disabled':page.locator('#freeze').is_disabled()},
        'resume':{'text':page.locator('#resume').inner_text(),'disabled':page.locator('#resume').is_disabled()},
        'restart':{'text':page.locator('#restart').inner_text(),'disabled':page.locator('#restart').is_disabled()},
        'exitDisabled':page.locator('#pause-exit').is_disabled()}}
    assert freeze_ack['buttons']['freeze']['disabled'] and freeze_ack['buttons']['resume']['disabled'] and freeze_ack['buttons']['restart']['disabled'],freeze_ack
    page.wait_for_timeout(260)
    freeze_after={'tick':tick(f),'clock':clock(f),'paused':f.evaluate('window.WCGame.paused')}
    assert freeze_after['tick']==freeze_ack['tick'] and freeze_after['clock']==freeze_ack['clock'] and freeze_after['paused'],(freeze_ack,freeze_after)
    # Reconnect with seat 2 deflected. Host stays paused and requires neutral first.
    set_pads(page,connected_zero(),pad(0,1));expect(page.locator('#pause-copy')).to_contain_text('Release the buttons')
    expect(page.locator('#resume')).to_be_disabled();expect(page.locator('#restart')).to_be_disabled()
    deflected={'title':page.locator('#pause-title').inner_text(),'message':page.locator('#pause-copy').inner_text(),
      'resumeDisabled':page.locator('#resume').is_disabled(),'restartDisabled':page.locator('#restart').is_disabled(),
      'hostPaused':page.evaluate('wcSnapshot().paused'),'childPaused':f.evaluate('window.WCGame.paused')}
    assert deflected['hostPaused'] and deflected['childPaused'] and deflected['resumeDisabled'] and deflected['restartDisabled'],deflected
    tick_deflected=tick(f);page.wait_for_timeout(160)
    assert tick(f)==tick_deflected,(tick_deflected,tick(f))
    # Neutral both pads; wait for the UI to expose explicit resume, but do not resume yet.
    set_pads(page,connected_zero(),connected_zero())
    expect(page.locator('#pause-copy')).to_have_text('Controller ready. Resume when both players are ready.')
    expect(page.locator('#resume')).to_be_enabled();expect(page.locator('#restart')).to_be_enabled()
    ready={'message':page.locator('#pause-copy').inner_text(),'resumeEnabled':page.locator('#resume').is_enabled(),
      'paused':page.evaluate('wcSnapshot().paused'),'tick':tick(f)}
    page.wait_for_timeout(160);assert tick(f)==ready['tick'] and page.evaluate('wcSnapshot().paused')
    page.locator('#resume').click();expect(page.locator('#paused')).to_be_hidden();game_paused(f,False)
    # Both seats still control the actual game after explicit resume.
    resume_base=[paddle_y(f,i) for i in (0,1)]
    set_pads(page,pad(0,-1),pad(0,1));page.wait_for_timeout(220)
    resume_move=[paddle_y(f,i) for i in (0,1)]
    assert resume_move[0]['mean']<resume_base[0]['mean']-20 and resume_move[1]['mean']>resume_base[1]['mean']+20,(resume_base,resume_move)
    # Menu button 9 pauses on the edge once; holding it does not toggle repeatedly.
    set_pads(page,pad(0,0,True),pad(0,0,False));expect(page.locator('#paused')).to_be_visible();game_paused(f,True)
    page.wait_for_timeout(180)
    menu_held={'paused':page.evaluate('wcSnapshot().paused'),'freezeText':page.locator('#freeze').inner_text()}
    assert menu_held['paused'] and menu_held['freezeText']=='Resume',menu_held
    # A fresh menu edge resumes, proving edge debounce across release.
    set_pads(page,connected_zero(),connected_zero());page.wait_for_timeout(90)
    set_pads(page,pad(0,0,True),connected_zero());expect(page.locator('#paused')).to_be_hidden();game_paused(f,False)
    # End this visit while manually paused, then leave to the hub.
    page.locator('#freeze').click();expect(page.locator('#paused')).to_be_visible();game_paused(f,True)
    page.locator('#pause-exit').click();expect(page.locator('#lobby')).to_be_visible()
    # Start a distinct visit; stale interlock/paused state must not carry over.
    set_pads(page,connected_zero(),connected_zero())
    fresh=start_two(page)
    fresh_start={'paused':fresh.evaluate('window.WCGame.paused'),'hostPaused':page.evaluate('wcSnapshot().paused'),
      'hostTitle':page.locator('#freeze').inner_text(),'phase':fresh.locator('#center').inner_text(),'tick':tick(fresh)}
    assert not fresh_start['paused'] and not fresh_start['hostPaused'] and fresh_start['hostTitle']=='Pause',fresh_start
    fresh_base=[paddle_y(fresh,i) for i in (0,1)]
    page.keyboard.down('w');page.keyboard.down('ArrowDown');page.wait_for_timeout(180)
    fresh_keyboard=[paddle_y(fresh,i) for i in (0,1)]
    page.keyboard.up('w');page.keyboard.up('ArrowDown')
    fresh_tick=tick(fresh)
    assert fresh_tick>fresh_start['tick'] and fresh_keyboard[0]['mean']<fresh_base[0]['mean']-20 and fresh_keyboard[1]['mean']>fresh_base[1]['mean']+20,(fresh_start,fresh_base,fresh_keyboard,fresh_tick)
    # Alternate layout remains a UI-owned preference and text fields receive literal E.
    page.locator('#freeze').click();expect(page.locator('#paused')).to_be_visible()
    page.locator('#pause-exit').click();expect(page.locator('#lobby')).to_be_visible()
    page.locator('#controls').click();page.locator('#layout').select_option('alternate');page.locator('#apply-settings').click()
    page.reload(wait_until='load');expect(page.locator('#venues article:visible')).to_have_count(8)
    page.locator('#controls').click();layout=page.locator('#layout').input_value();page.locator('#settings').locator('button').first.click()
    page.locator('#portal-arcade button').first.click();page.locator('#transition').wait_for(state='hidden')
    portal=frame_of(page);inp=portal.locator('#prompt');inp.fill('');inp.press('e');text_value=inp.input_value()
    assert layout=='alternate' and text_value=='e',(layout,text_value)
    page.locator('#leave').click();expect(page.locator('#lobby')).to_be_visible()
    remapped=start_two(page);remap_base=[paddle_y(remapped,i) for i in (0,1)]
    page.keyboard.down('e');page.keyboard.down('ArrowDown');page.wait_for_timeout(180)
    remap_move=[paddle_y(remapped,i) for i in (0,1)]
    page.keyboard.up('e');page.keyboard.up('ArrowDown')
    assert remap_move[0]['mean']<remap_base[0]['mean']-20 and remap_move[1]['mean']>remap_base[1]['mean']+20,(remap_base,remap_move)
    return {'initialTwoSeatMovement':{'before':base,'during':joined},'freezeAcknowledged':freeze_ack,
      'freezeAfterPropagation':freeze_after,'deflectedReconnect':deflected,'readyNeutralNoAutoResume':ready,
      'gameplayAfterExplicitResume':{'before':resume_base,'during':resume_move},'menuEdgeHeld':menu_held,
      'manualPausedExit':True,'separateVisit':{'start':fresh_start,'keyboardBaseline':fresh_base,'simultaneousKeyboardAfterReturn':fresh_keyboard,'tickAfterKeyboard':fresh_tick},
      'alternateLayoutAfterReload':layout,'textFieldPreservedLiteralE':text_value,
      'remappedTwoSeatGameplay':{'before':remap_base,'after':remap_move,'eMovesSeat0Up':remap_move[0]['mean']<remap_base[0]['mean'],'arrowDownMovesSeat1Down':remap_move[1]['mean']>remap_base[1]['mean']}}

def main():
    p=argparse.ArgumentParser();p.add_argument('--app',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
    app=(ROOT/a.app).resolve() if not a.app.is_absolute() else a.app.resolve();out=(ROOT/a.out).resolve() if not a.out.is_absolute() else a.out.resolve()
    if out.exists():p.error(f'refusing to overwrite evidence {out}')
    digest=sha(app);data={'app':os.path.relpath(app,ROOT),'appSha256':digest,
      'startedUtc':datetime.now(timezone.utc).isoformat(timespec='seconds'),
      'qualification':'Offline Chrome; controller slots are local synthetic Gamepad API test doubles, not physical devices.', 'status':'INCOMPLETE'}
    out.parent.mkdir(parents=True,exist_ok=True)
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(headless=True,executable_path=CHROME)
            context=browser.new_context(viewport={'width':1366,'height':768},offline=True,reduced_motion='reduce')
            page=context.new_page();page.set_default_timeout(5000);data['nativeFit']=fit_window(context,page,1366,768);data['chrome']=browser.version
            data['result']=observe_case(page,app)
            context.close();browser.close()
        data['unchangedApp']=sha(app)==digest;assert data['unchangedApp']
        data['status']='PASS'
    except Exception as exc:
        data['error']=str(exc)[:1800];data['traceback']=traceback.format_exc()[-2400:]
        data['unchangedApp']=sha(app)==digest
        raise
    finally:
        data['endedUtc']=datetime.now(timezone.utc).isoformat(timespec='seconds')
        out.write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
    print(json.dumps({'evidence':str(out),'status':data['status'],'appSha256':digest,'chrome':data.get('chrome')},indent=2))
if __name__=='__main__':main()
