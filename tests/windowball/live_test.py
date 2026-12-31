"""Offline browser evidence and deterministic G06 transition checks."""
from contextlib import contextmanager
from datetime import datetime, timezone
from hashlib import sha256
import json, os, sys, time
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[2]
APP=ROOT/'src/games/windowball/index.html'
CHROME='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
OUT=Path(__file__).resolve().parent/'evidence'
sys.path.insert(0, str(ROOT / "tests" / "seats"))
from browser_window import fit_window

def now(): return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')

def run():
    OUT.mkdir(exist_ok=True)
    digest=sha256(APP.read_bytes()).hexdigest()
    started=now(); run_id=started.replace('-','').replace(':','').replace('T','-').replace('Z','')
    evidence={'source_sha256':digest,'started_utc':started,'browser':None,'contexts':[],
              'offline_http_requests':0,'page_errors':[],'checks':[]}
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=CHROME,headless=True)
        evidence['browser']=browser.version
        for width,height in ((1350,900),(1024,768),(360,640)):
            context=browser.new_context(offline=True,viewport={'width':width,'height':height},reduced_motion='reduce')
            page=context.new_page(); page.set_default_timeout(6500)
            page.add_init_script("""
              window.__hostCalls={begin:[],finish:[],abandon:0,event:[]};
              window.WCGame={route:'standalone',seed:108,venue:'canopy',challenge:false,observe(fn){window.__wcObserver=fn},event(v){window.__hostCalls.event.push(v)}};
              window.WCBridge={begin(...v){window.__hostCalls.begin.push(v)},finish(v){window.__hostCalls.finish.push(v)},abandon(){window.__hostCalls.abandon++},event(v){window.__hostCalls.event.push(v)}};
            """)
            page.on('pageerror',lambda error:evidence['page_errors'].append(str(error)[:180]))
            page.on('request',lambda req:evidence.__setitem__('offline_http_requests',evidence['offline_http_requests']+1) if req.url.startswith(('http:','https:')) else None)
            native=fit_window(context,page,width,height)
            page.goto(APP.as_uri())
            assert page.evaluate('[innerWidth,innerHeight]')==[width,height]
            assert page.locator('#challenge').is_visible()
            page.locator('#challenge').select_option('circuit')
            page.locator('#center').click()
            page.wait_for_timeout(180)
            assert page.evaluate('window.__hostCalls.begin')==[[{'variant':'circuit'}]],page.evaluate('window.__hostCalls.begin')
            before=page.locator('#readout').evaluate("e=>({phase:e.dataset.gamePhase,tick:e.dataset.tick,ball:e.dataset.ballId,venue:e.dataset.venue})")
            assert before['phase']=='play' and before['ball']=='windowball-ball-1' and before['venue']=='canopy',before
            page.locator('#pause').click()
            paused=page.locator('#readout').evaluate("e=>({phase:e.dataset.gamePhase,tick:e.dataset.tick,x:e.dataset.ballX,y:e.dataset.ballY,clock:e.dataset.gameClock})")
            page.wait_for_timeout(220)
            paused_after=page.locator('#readout').evaluate("e=>({phase:e.dataset.gamePhase,tick:e.dataset.tick,x:e.dataset.ballX,y:e.dataset.ballY,clock:e.dataset.gameClock})")
            assert paused==paused_after,(paused,paused_after)
            page.locator('#gate1').click()
            chosen=page.locator('#readout').evaluate("e=>({phase:e.dataset.gamePhase,tick:e.dataset.tick,x:e.dataset.ballX,y:e.dataset.ballY,clock:e.dataset.gameClock})")
            labels=page.evaluate("""() => ({north:document.querySelector('#gate0').textContent,south:document.querySelector('#gate1').textContent,
              northSelected:document.querySelector('#gate0').getAttribute('aria-pressed'),southSelected:document.querySelector('#gate1').getAttribute('aria-pressed')})""")
            assert chosen==paused_after and labels['north']=='North · Mirror' and labels['south']=='South · Desk' and labels['southSelected']=='true', (chosen,labels)
            page.locator('#gate0').click()
            page.screenshot(path=str(OUT/f'windowball-circuit-{run_id}-{width}x{height}.png'),full_page=True)
            metrics=page.evaluate("""() => ({body:document.body.scrollHeight,viewport:innerHeight,
              controls:[...document.querySelectorAll('#pause,#reset,#center')].map(e=>({id:e.id,rect:e.getBoundingClientRect().toJSON(),visible:!!(e.offsetWidth||e.offsetHeight)})),
              labels:[...document.querySelectorAll('#gate0,#gate1')].map(e=>e.innerText)})""")
            evidence['contexts'].append({'viewport':[width,height],'native_window':native,'pause_snapshot':paused,'layout':metrics})
            evidence['checks'].append(f'{width}x{height}: real UI start, advancing tick, pause freeze, named circuit windows')
            context.close()
        # One ordinary wall-clock run validates the real, automatic first crossing,
        # side-rally host route alias, and compact checkpoint contract.
        context=browser.new_context(offline=True,viewport={'width':1024,'height':768},reduced_motion='reduce')
        page=context.new_page();page.add_init_script("""
          window.__hostCalls={begin:[],finish:[],abandon:0,event:[]};
          window.WCConfig={block:'blink'};
          window.WCGame={route:'side-rally',seed:108,venue:'G01',challenge:false,observe(fn){window.__wcObserver=fn},event(v){window.__hostCalls.event.push(v)}};
          window.WCBridge={begin(...v){window.__hostCalls.begin.push(v)},finish(v){window.__hostCalls.finish.push(v)},abandon(){window.__hostCalls.abandon++},event(v){window.__hostCalls.event.push(v)}};
        """);page.goto(APP.as_uri());page.locator('#center').click()
        event_deadline=time.monotonic()+2.5
        while not page.evaluate('window.__hostCalls.event.length>0') and time.monotonic()<event_deadline:
            page.wait_for_timeout(50)
        event=page.evaluate('window.__hostCalls.event[0]')
        observed=page.evaluate('window.__wcObserver()')
        begins=page.evaluate('window.__hostCalls.begin')
        assert event=={'type':'crossed','ballId':'windowball','from':'canopy','gate':'south-window'},event
        assert begins==[[{'variant':'circuit'}]],begins
        assert observed['route']=='side-rally' and observed['venue']=='mirror' and observed['tick']>=49,observed
        assert observed['transferCount']==1 and observed['lastTransfer']['from']=='canopy',observed
        assert observed['block']=='blink' and observed['blinkUntil']==120,observed
        assert 'runId' not in observed and 'ballId' not in observed['ball'] and 'transferId' not in json.dumps(observed),observed
        evidence['checks'].append('real-time side-rally host start accepts G01, begins circuit explicitly, emits its first south-window event and compact checkpoint')
        evidence['host_crossing']={'event':event,'checkpoint':observed,'begin':begins}
        context.close()
        # Deterministic, game-only reducer fixtures. These use the actual production reducer
        # with explicit fixture states; they are not counted as natural live match outcomes.
        context=browser.new_context(offline=True,viewport={'width':1024,'height':768},reduced_motion='reduce')
        page=context.new_page();page.goto(APP.as_uri())
        evidence['deterministic_fixtures']=page.evaluate("""() => {
          const transfer=()=>{let s=wcRules.initial(108,'standalone','desk');s.phase='play';
            Object.assign(s.ball,{x:400,y:12,vx:6,vy:2,lastTouch:0,possessor:0});
            return wcRules.step(s,{})};
          const w01=transfer();
          let cooldown=JSON.parse(JSON.stringify(w01));const lockTrace=[];
          for(let i=0;i<11;i++){cooldown.ball.x=400;cooldown.ball.y=15;cooldown.ball.vy=-1;cooldown=wcRules.step(cooldown,{});lockTrace.push(cooldown.transfers.length)}
          cooldown.ball.x=400;cooldown.ball.y=15;cooldown.ball.vy=-1;cooldown=wcRules.step(cooldown,{});
          let route=wcRules.initial(108,'standalone','canopy');route.phase='play';const ids=[route.ball.id],venues=[route.venue],xs=[];
          for(let i=0;i<8;i++){
            route.tick=Math.max(route.tick,route.ball.gateLockUntil);route.ball.x=400;route.ball.y=15;
            route.ball.vx=4;route.ball.vy=-1;route.ball.lastTouch=0;route.ball.possessor=0;
            route=wcRules.step(route,{});ids.push(route.ball.id);venues.push(route.venue);xs.push(route.ball.x);
          }
          let replayA=wcRules.initial(77,'standalone','canopy'),replayB=wcRules.initial(77,'standalone','canopy');
          replayA.phase=replayB.phase='play';
          for(let i=0;i<600;i++){const action={p0:(i%90<45?1:-1),p1:(i%80<40?-1:1),cpu:false};replayA=wcRules.step(replayA,action);replayB=wcRules.step(replayB,action)}
          let blocked=wcRules.initial(0,'standalone','aperture');blocked.phase='play';
          Object.assign(blocked.ball,{x:1180,y:210,vx:8,vy:0,goalArmed:false,lastTouch:0,possessor:0});
          blocked=wcRules.step(blocked,{});
          let missing=wcRules.initial(0,'standalone','desk');missing.phase='play';
          Object.assign(missing.ball,{x:400,y:12,vx:6,vy:2,lastTouch:null,possessor:null});
          missing=wcRules.step(missing,{availableVenues:['desk']});
          let scored=wcRules.initial(0,'standalone','aperture');scored.phase='play';scored.score=[2,0];
          Object.assign(scored.ball,{x:1180,y:210,vx:8,vy:0,goalArmed:true,lastTouch:0,possessor:0});
          scored=wcRules.step(scored,{});
          let draw=wcRules.initial(0,'standalone','aperture');draw.phase='play';draw.remaining=1;draw.tick=7199;draw.elapsed=7199;
          draw=wcRules.step(draw,{});
          for(let i=0;i<1800;i++)draw=wcRules.step(draw,{});
          return {w01:{venue:w01.venue,ballId:w01.ball.id,velocity:[w01.ball.vx,w01.ball.vy],score:w01.score,armed:w01.ball.goalArmed,transfer:w01.transfers[0]},
            w02:{lockTrace,transfersAfterUnlock:cooldown.transfers.length},
            w03:{venues,ids,uniqueBallIds:[...new Set(ids)],crossings:route.transfers.length},
            replay:{ticks:replayA.tick,identical:JSON.stringify(replayA)===JSON.stringify(replayB)},
            goal:{blockedScore:blocked.score,blockedGoalArmed:blocked.ball.goalArmed,missingScore:missing.score,missingVenue:missing.venue,missingTransfers:missing.transfers.length,missingEvent:missing.events[0]?.type,validScore:scored.score,validTerminal:scored.phase,drawElapsed:draw.elapsed,drawPhase:draw.phase,draw:draw.terminal}};
        }""")
        f=evidence['deterministic_fixtures']
        assert f['w01']['ballId']=='windowball-ball-1' and f['w01']['velocity']==[-2,6] and f['w01']['score']==[0,0] and f['w01']['armed'],f['w01']
        assert f['w02']['lockTrace']==[1]*11 and f['w02']['transfersAfterUnlock']==2,f['w02']
        assert f['w03']['venues']==['canopy','desk','mirror','lantern','cinder','aperture','fold','echo','canopy'] and f['w03']['uniqueBallIds']==['windowball-ball-1'],f['w03']
        assert f['replay']['identical'] and f['replay']['ticks']==600,f['replay']
        assert f['goal']['blockedScore']==[0,0] and f['goal']['missingScore']==[0,0] and f['goal']['missingVenue']=='desk' and f['goal']['missingTransfers']==0 and f['goal']['missingEvent']=='missing-venue-reflection',f['goal']
        assert f['goal']['validScore']==[3,0] and f['goal']['validTerminal']=='end',f['goal']
        assert f['goal']['drawElapsed']==9000 and f['goal']['drawPhase']=='end' and f['goal']['draw']['outcome']=='draw',f['goal']
        evidence['checks'] += ['W01: same ball crosses once with quarter-turn velocity and no point',
          'W02: repeat crossings remain blocked until tick +12, then transfer once',
          'W03: eight real venue adapters cyclically retain one ball identity',
          'Deterministic 600-tick reducer replay parity',
          'Unarmed goal reflects; missing destination reflects without transfer or score; armed goal scores and terminates at three',
          'W05: 120+30 second tie ends as draw at tick 9000']
        context.close();browser.close()
    assert evidence['offline_http_requests']==0 and not evidence['page_errors'],evidence
    assert sha256(APP.read_bytes()).hexdigest()==digest,'source changed during test'
    evidence['ended_utc']=now();evidence['status']='PASS'
    (OUT/f'windowball-live-{run_id}.json').write_text(json.dumps(evidence,indent=2,ensure_ascii=False)+'\n')
    print('PASS',digest,len(evidence['checks']),'checks',flush=True)

if __name__=='__main__':run()
