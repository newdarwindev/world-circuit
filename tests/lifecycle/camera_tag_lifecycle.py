#!/usr/bin/env python3
"""Offline Camera Tag guest/standalone lifecycle qualification for an integrated app."""
from __future__ import annotations
import argparse, hashlib, json, os, re, sys, time
from pathlib import Path
from playwright.sync_api import expect, sync_playwright

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tests'/'hub'))
import common

VISIBLE_PREFIX='__CAMERA_LIFECYCLE_VISIBLE__'

def parse_score(text):
    m=re.search(r'Lion\s+(\d+)\s*/.*?Owl\s+(\d+)\s*/',text)
    if not m: raise AssertionError({'visible_result':text})
    return [int(m.group(1)),int(m.group(2))]

def observe_finish(page, frame, tag, hold_run=None):
    frame.evaluate("""arg=>{
      const observer=new MutationObserver(()=>{
        const end=document.querySelector('#end'),winner=document.querySelector('#winner'),result=document.querySelector('#result');
        if(!end.hidden && winner.textContent){
          console.info(arg.prefix+JSON.stringify({tag:arg.tag,winner:winner.textContent,result:result.textContent}));
          observer.disconnect();
        }
      });
      observer.observe(document.body,{subtree:true,childList:true,characterData:true,attributes:true});
    }""",{'prefix':VISIBLE_PREFIX,'tag':tag})

def visible_lion(frame):
    return frame.locator('#world').evaluate("""canvas=>{
      const {width,height}=canvas, data=canvas.getContext('2d').getImageData(0,0,width,height).data;
      let x=0,y=0,n=0;
      for(let py=0;py<height;py++)for(let px=0;px<width;px++){
        const i=(py*width+px)*4;
        if(Math.abs(data[i]-255)<=5&&Math.abs(data[i+1]-195)<=8&&Math.abs(data[i+2]-94)<=8&&data[i+3]>180){x+=px;y+=py;n++;}
      }
      return n?{x:x/n,y:y/n,pixels:n,width,height}:null;
    }""")

def chase_first_gate(page,frame):
    target={'x':530,'y':132};path=[]
    for _ in range(60):
        pos=visible_lion(frame)
        if pos is None:raise AssertionError({'lion_face_not_visible':path[-3:]})
        x,y=pos['x']/1.5,pos['y']/1.5
        path.append({'x':round(x,1),'y':round(y,1)})
        if frame.locator('#lion').inner_text()=='10':return {'target':target,'path':path,'method':'canvas color #ffc35e centroid; W/D/S/A key pulses'}
        if y>156:key='w'
        elif x<522:key='d'
        elif x>538:key='a'
        elif y>140:key='w'
        elif y<124:key='s'
        else:
            frame.wait_for_function("()=>document.getElementById('lion').textContent==='10'",timeout=3000)
            return {'target':target,'path':path,'method':'canvas color #ffc35e centroid; target neighborhood reached'}
        page.keyboard.down(key);page.wait_for_timeout(85);page.keyboard.up(key);page.wait_for_timeout(35)
    raise AssertionError({'first_gate_not_scored':path[-8:],'visible_score':frame.locator('#lion').inner_text(),
                          'event':frame.locator('#event').inner_text(),'route_goal':frame.locator('#route-goal').inner_text()})

def play_win(page, frame, seconds, tag):
    expect(frame.locator('#clock')).to_have_text('0:45' if seconds==45 else '1:30')
    frame.locator('[data-value="duo"]').press('Enter')
    frame.locator('#start').press('Enter')
    expect(frame.locator('#live')).to_be_visible()
    page.keyboard.down('j')
    page.keyboard.down('w')
    frame.wait_for_function("t=>document.getElementById('clock').textContent===t",
                            arg='0:44' if seconds==45 else '1:29',timeout=8000)
    page.keyboard.up('w')
    path=chase_first_gate(page,frame)
    page.keyboard.up('j')
    if seconds==45:
        page.wait_for_function('()=>wcSnapshot().guestEffects===1',timeout=65000)
        return {'winner':'visible terminal captured by child observer','result':None,'score':None,'path':path}
    expect(frame.locator('#winner')).to_have_text('Lion wins!',timeout=110000)
    visible=frame.locator('#result').inner_text()
    return {'winner':frame.locator('#winner').inner_text(),'result':visible,'score':parse_score(visible),'path':path}

def install_capture(page, hold_run=None):
    page.evaluate("holdRun=>{window.__cameraHoldRun=holdRun;window.__lateHeld=false}",hold_run)

def early_capture_script():
    return """
      window.__cameraPackets=[];window.__lateHeld=false;window.__cameraHoldRun=null;
      window.addEventListener('message',e=>{
        const outer=e.data, finish=outer?.type==='wc:frame'?outer.data:outer;
        if(finish?.type!=='ndwc:finish')return;
        const saved={outer:structuredClone(outer),finish:structuredClone(finish)};
        window.__cameraPackets.push(saved);
        if(window.__cameraHoldRun&&finish.runId===window.__cameraHoldRun&&!window.__lateHeld){window.__cameraLateR2=saved.finish;window.__lateHeld=true;e.stopImmediatePropagation();}
      },true);
    """

def wait_for_visible_capture(page, evidence, tag):
    deadline=time.monotonic()+3
    while time.monotonic()<deadline:
        for item in evidence['visible_terminals']:
            if item.get('tag')==tag:return item
        page.wait_for_timeout(25)
    raise AssertionError({'terminal_visible_state_not_captured':tag,'seen':evidence['visible_terminals']})

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--app',type=Path,default=ROOT/'dist'/'dev07'/'World-Circuit.html')
    parser.add_argument('--out',type=Path,required=True,help='Fresh JSON evidence file under this lane')
    parser.add_argument('--width',type=int,default=1350)
    parser.add_argument('--height',type=int,default=900)
    args=parser.parse_args();app=args.app if args.app.is_absolute() else ROOT/args.app
    out=args.out if args.out.is_absolute() else ROOT/args.out
    app=app.resolve();out=out.resolve()
    if out.exists():raise FileExistsError(out)
    if not app.is_file():raise FileNotFoundError(app)
    out.parent.mkdir(mode=0o700,parents=True,exist_ok=True);os.umask(0o077)
    digest=hashlib.sha256(app.read_bytes()).hexdigest()
    evidence={'test':'camera-tag-lifecycle-r2','app':app.name,'app_sha256':digest,'status':'RUNNING',
              'offline':True,'natural_gameplay_runs':[],'explicit_transport_injections':[],
              'http_requests':[],'page_errors':[],'console_errors':[],'visible_terminals':[]}
    def write():out.write_text(json.dumps(evidence,indent=2,ensure_ascii=False)+'\n')
    write()
    try:
      with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=common.CHROME,headless=True)
        evidence['browser']=browser.version
        context=browser.new_context(offline=True,viewport={'width':args.width,'height':args.height},
                                   device_scale_factor=1,reduced_motion='reduce')
        context.add_init_script(early_capture_script())
        page=context.new_page();page.set_default_timeout(7000)
        page.on('pageerror',lambda ex:evidence['page_errors'].append(str(ex)[:200]))
        page.on('console',lambda msg: evidence['visible_terminals'].append(json.loads(msg.text[len(VISIBLE_PREFIX):]))
                if msg.type in ('log','info') and msg.text.startswith(VISIBLE_PREFIX) else
                evidence['console_errors'].append(msg.text[:200]) if msg.type=='error' else None)
        page.on('request',lambda req:evidence['http_requests'].append(req.url)
                if req.url.startswith(('http:','https:')) else None)
        evidence['window']=common.fit(page,args.width,args.height)
        page.goto(app.as_uri(),wait_until='load');page.wait_for_timeout(150)
        initial=common.snap(page)
        assert initial['activeMode'] is None and initial['history']==[] and initial['badges']==[],initial

        # r1: open Camera Tag through Portal's visible guest control and win naturally.
        portal=common.enter(page,'portal-arcade')
        portal.get_by_role('button',name='Camera Tag · guest mode').click()
        portal.get_by_role('dialog').get_by_role('button',name='Open Camera Tag').click()
        guest_state=common.wait(page,lambda s:s['activeMode']=='camera-tag' and s['route']=='portal-guest' and s['frameReady'],timeout=10)
        guest=common.child(page);r1=guest_state['activeRunId'];entry1=guest_state['entryId'];guest_serial=guest.evaluate('WCConfig.serial')
        assert r1 and guest_state['modeId']=='camera-tag' and guest_state['modeVersion']=='v1',guest_state
        install_capture(page)
        observe_finish(page,guest,'r1-guest')
        guest_ui=play_win(page,guest,45,'r1-guest')
        after_r1=common.wait(page,lambda s:s['guestEffects']==1 and s['activeMode']=='portal-arcade' and s['resultCount']==1,timeout=10)
        r1saved=page.evaluate('window.__cameraPackets.at(-1)')
        assert r1saved and r1saved['finish']['runId']==r1 and r1saved['finish']['mode_id']=='camera-tag',r1saved
        r1packet=r1saved['finish']
        guest_visible=wait_for_visible_capture(page,evidence,'r1-guest')
        assert guest_visible['winner']=='Lion wins!' and parse_score(guest_visible['result'])==r1packet['score'], (guest_ui,guest_visible,r1packet)
        r1row=after_r1['results'][-1]
        assert r1row['runId']==r1 and r1row['route']=='portal-guest' and r1row['qualifying'] is False,r1row
        assert after_r1['history']==[] and after_r1['badges']==[] and after_r1['profileRevision']==0,after_r1
        expect(portal.locator('#feedback')).to_contain_text('Camera Tag won',timeout=5000)
        feedback=portal.locator('#feedback').inner_text()
        assert 'Camera Tag won' in feedback,feedback
        evidence['natural_gameplay_runs'].append({'label':'r1 natural guest win','launch':{k:guest_state[k] for k in ('modeId','modeVersion','entryId','activeRunId','route')},
          'visible':guest_visible,'chase':guest_ui['path'],'bridge_score':r1row['score'],'profile_history_count':len(after_r1['history']),
          'badge_count':len(after_r1['badges']),'guest_effects':after_r1['guestEffects'],'portal_feedback':feedback})
        write()

        # Explicit duplicate: replay the exact r1 envelope from the now-active Portal child.
        before_dup=common.snap(page);portal_serial=portal.evaluate('WCConfig.serial')
        retired_packet=r1saved['outer'] if r1saved['outer'].get('type')=='wc:frame' else {'type':'wc:frame','serial':guest_serial,'modeId':'camera-tag','tick':0,'data':r1packet}
        portal.evaluate('(packet)=>window.parent.postMessage(packet,"*")',retired_packet)
        page.wait_for_timeout(120);after_dup=common.snap(page)
        duplicate={'label':'explicit duplicate r1','payload':'captured natural ndwc:finish inside stale wc:frame visit envelope',
          'old_mode':r1packet['mode_id'],'active_mode':after_dup['activeMode'],'old_entry':r1packet['entryId'],
          'result_count_before_after':[before_dup['resultCount'],after_dup['resultCount']],
          'guest_effects_before_after':[before_dup['guestEffects'],after_dup['guestEffects']],
          'history_before_after':[len(before_dup['history']),len(after_dup['history'])],
          'profile_revision_before_after':[before_dup['profileRevision'],after_dup['profileRevision']],
          'badges_before_after':[before_dup['badges'],after_dup['badges']],
          'ledger_log_unchanged':before_dup['log']==after_dup['log'],
          'route_guard':'captured Camera Tag result replayed by active Portal frame; receiver was on portal-arcade, so it returned before the ledger',
          'retired_guest_serial':guest_serial,'active_portal_serial':portal_serial,'serial_mismatch':guest_serial!=portal_serial}
        assert duplicate['active_mode']=='portal-arcade' and duplicate['serial_mismatch'] and duplicate['result_count_before_after'][0]==duplicate['result_count_before_after'][1]==1,duplicate
        assert duplicate['guest_effects_before_after']==[1,1] and duplicate['history_before_after']==[0,0],duplicate
        assert duplicate['profile_revision_before_after']==[0,0] and duplicate['ledger_log_unchanged'],duplicate
        evidence['explicit_transport_injections'].append(duplicate);write()

        common.leave(page,'portal-arcade')
        standalone=common.enter(page,'camera-tag')
        r2state=common.wait(page,lambda s:s['activeMode']=='camera-tag' and s['route']=='standalone' and s['frameReady'],timeout=10)
        r2=r2state['activeRunId'];entry2=r2state['entryId']
        assert r2 and r2!=r1 and r2state['modeId']=='camera-tag' and r2state['modeVersion']=='v1',r2state
        install_capture(page,hold_run=r2)
        observe_finish(page,standalone,'r2-natural-terminal-held')
        r2_ui=play_win(page,standalone,90,'r2-natural-terminal-held')
        r2saved=page.evaluate('window.__cameraLateR2')
        assert r2saved and r2saved['runId']==r2,r2saved
        r2packet=r2saved
        r2_visible=wait_for_visible_capture(page,evidence,'r2-natural-terminal-held')
        assert r2_ui['score']==parse_score(r2_visible['result']), (r2_ui,r2_visible)
        held=common.snap(page)
        assert held['activeRunId']==r2 and held['resultCount']==1 and held['profileRevision']==0 and held['history']==[],held
        evidence['natural_gameplay_runs'].append({'label':'r2 standalone natural win, transport held for late-delivery test',
          'launch':{k:r2state[k] for k in ('modeId','modeVersion','entryId','activeRunId','route')},'visible':r2_visible,'chase':r2_ui['path'],
          'host_disposition':'not delivered yet; capture listener held the real envelope before host handler',
          'score':r2packet['score'],'host_result_count_while_held':held['resultCount']})
        write()

        # Host restart cancels r2 and begins r3 on the same mode/version/entry.
        page.locator('#restart').click()
        r3state=common.wait(page,lambda s:s['activeMode']=='camera-tag' and s['activeRunId'] not in (None,r2) and s['frameReady'],timeout=10)
        r3=r3state['activeRunId'];assert r3!=r2 and r3state['entryId']==entry2 and r3state['modeId']=='camera-tag' and r3state['modeVersion']=='v1',r3state
        r3frame=common.child(page)
        before_late=common.snap(page)
        r3frame.evaluate('(packet)=>window.parent.postMessage(packet,"*")',r2packet)
        stale=common.wait(page,lambda s:s['log'] and s['log'][-1]['status']=='stale',timeout=3)
        late={'label':'explicit late r2 while r3 is active','payload':'captured r2 natural terminal envelope',
          'r2':r2,'r3':r3,'active_before_after':[before_late['activeRunId'],stale['activeRunId']],
          'result_count_before_after':[before_late['resultCount'],stale['resultCount']],
          'profile_revision_before_after':[before_late['profileRevision'],stale['profileRevision']],
          'history_count_before_after':[len(before_late['history']),len(stale['history'])],
          'badge_before_after':[before_late['badges'],stale['badges']],'last_disposition':stale['log'][-1]['status']}
        assert late['active_before_after']==[r3,r3] and late['result_count_before_after']==[1,1],late
        assert late['profile_revision_before_after']==[0,0] and late['history_count_before_after']==[0,0] and late['last_disposition']=='stale',late
        evidence['explicit_transport_injections'].append(late);write()

        # r3: natural standalone win is the only qualifying, durable Camera Tag result.
        observe_finish(page,r3frame,'r3-natural-standalone')
        r3_ui=play_win(page,r3frame,90,'r3-natural-standalone')
        final=common.wait(page,lambda s:s['activeRunId'] is None and s['resultCount']==2 and s['profileRevision']==1,timeout=10)
        r3_visible=wait_for_visible_capture(page,evidence,'r3-natural-standalone')
        assert r3_ui['score']==parse_score(r3_visible['result']), (r3_ui,r3_visible)
        r3row=final['history'][-1]
        assert r3row['runId']==r3 and r3row['route']=='standalone' and r3row['modeId']=='camera-tag' and r3row['modeVersion']=='v1',r3row
        assert r3row['score']==r3_ui['score'] and r3row['score']==r3_ui['score'],r3row
        assert final['resultCount']==2 and len(final['history'])==1 and final['badges']==['camera-tag'],final
        assert final['durableWrites']==1 and final['profileWrites']==1,final
        evidence['natural_gameplay_runs'].append({'label':'r3 natural standalone win','launch':{k:r3state[k] for k in ('modeId','modeVersion','entryId','activeRunId','route')},
          'visible':r3_visible,'chase':r3_ui['path'],'saved_score':r3row['score'],'result_count':final['resultCount'],'history_count':len(final['history']),
          'badges':final['badges'],'profile_revision':final['profileRevision']})
        write()

        page.reload(wait_until='load');reloaded=common.snap(page)
        assert reloaded['resultCount']==0 and len(reloaded['history'])==1 and reloaded['badges']==['camera-tag'],reloaded
        saved=reloaded['history'][0]
        assert saved['runId']==r3 and saved['score']==r3_ui['score'] and saved['modeVersion']=='v1',saved
        assert not any(row['runId']==r1 for row in reloaded['history']),reloaded
        evidence['after_reload']={'result_count':reloaded['resultCount'],'history':reloaded['history'],
          'badges':reloaded['badges'],'profile_revision':reloaded['profileRevision'],
          'r3_saved_score':saved['score'],'r3_visible_score':r3_ui['score'],
          'guest_r1_absent_from_durable_history':True}
        evidence['counted_results_before_reload']=final['resultCount']
        evidence['badge_count_before_reload']=len(final['badges'])
        evidence['mode_version_identity']={'modeId':'camera-tag','modeVersion':'v1','r1_r2_r3':[r1,r2,r3],
          'r1_entryId':entry1,'r2_entryId':entry2,'r3_entryId':r3state['entryId'],
          'r3_reuses_r2_entry':r3state['entryId']==entry2}
        evidence['http_requests'][:]=list(dict.fromkeys(evidence['http_requests']))
        assert not evidence['http_requests'] and not evidence['page_errors'] and not evidence['console_errors'],evidence
        assert hashlib.sha256(app.read_bytes()).hexdigest()==digest
        evidence['status']='PASS';evidence['scope']='Natural guest r1, explicit duplicate r1, natural standalone r2 terminal held, host restart r3, explicit late r2 while r3 active, natural standalone r3 finish; reload persistence check.'
        context.close();browser.close()
    except BaseException as exc:
        evidence['status']='FAIL';evidence['failure']=str(exc)[:900]
        try:
            if 'page' in locals() and not page.is_closed():page.screenshot(path=str(out.with_suffix('.error.png')),full_page=True,timeout=3000)
        except Exception:pass
        raise
    finally:
        evidence['ended_utc']=common.now();write()
    print(evidence['status'],out,digest)

if __name__=='__main__':main()
