"""Paired 2D / live Studio workload. Counts host browser callbacks and actual cast draws separately."""
from pathlib import Path
import sys
import time
import re
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'performance'))
from common import *
from benchmark import summarize

INSTALL="""()=>{
  const trace={frames:[],long:[],recording:true};
  const observers=[];
  const board=document.querySelector('canvas#game');
  const read=()=>[...document.querySelectorAll('#game,#feedback')]
    .map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ');
  const key=e=>{
    if(!e.isTrusted||e.repeat||!['ArrowLeft','ArrowRight'].includes(e.code))return;
    const entry={code:e.code,receipt:performance.now(),before:read(),frame:trace.frames.length};
    trace.moves.push(entry);
    function check(){
      if(!trace.recording)return;
      const value=read();
      if(value!==entry.before){
        entry.observed=performance.now();entry.after=value;entry.afterFrame=trace.frames.length;
      }else if(performance.now()-entry.receipt<1500)requestAnimationFrame(check);
    }
    requestAnimationFrame(check);
  };
  if(board){
    trace.moves=[];trace.initial=read();
    addEventListener('keydown',key,true);
  }
  for(const type of ['longtask','long-animation-frame']){
    if(!PerformanceObserver.supportedEntryTypes.includes(type))continue;
    const observer=new PerformanceObserver(list=>{
      for(const e of list.getEntries()){
        trace.long.push({start:e.startTime,duration:e.duration,type,
          blocking:e.blockingDuration??null,scripts:e.scripts?.map(s=>({
            start:s.startTime,elapsed:s.duration,kind:s.invokerType,
            forced:s.forcedStyleAndLayoutDuration??null
          }))||[]});
      }
    });
    observer.observe({type});
    observers.push(observer);
  }
  function sample(ts){
    if(!trace.recording)return;
    trace.frames.push(ts);
    requestAnimationFrame(sample);
  }
  window.finishTrace=()=>{
    trace.recording=false;
    if(board){removeEventListener('keydown',key,true);trace.final=read()}
    for(const ob of observers)ob.disconnect();
    return trace;
  };
  requestAnimationFrame(sample);
}"""
READ="()=>[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')"

def sample(args,page,frame,variant,seconds):
    print('Measuring',variant,seconds,'seconds',flush=True)
    path=args.out/(variant+'-frames.json')
    page.wait_for_timeout(1200)
    low=page.evaluate('WCCast.stats()')
    start=frame.evaluate('WCGame.tick')
    page.evaluate(INSTALL)
    frame.evaluate(INSTALL)
    t0=time.perf_counter()
    late=[]
    # Constant 2 actions per second. No test clock or synthetic game events.
    for i in range(seconds*2):
        schedule=t0+i/2
        remaining=schedule-time.perf_counter()
        if remaining>.001:page.wait_for_timeout(remaining*1000)
        before=frame.evaluate(READ)
        assert before
        late.append(1000*(time.perf_counter()-schedule))
        frame.locator('body').press(['ArrowLeft','ArrowRight'][i%2])
        frame.wait_for_function('old=>('+READ+')()!==old',arg=before,timeout=1800)
        if i%10==0:expect(frame.locator('#mode')).to_have_text('Practice')
    remain=t0+seconds-time.perf_counter()
    if remain>0:page.wait_for_timeout(remain*1000)
    raw={'hub':page.evaluate('finishTrace()'),'game':frame.evaluate('finishTrace()')}
    after=page.evaluate('WCCast.stats()')
    end=frame.evaluate('WCGame.tick')
    assert not snap(page)['history'] and end>start
    expect(frame.locator('#mode')).to_have_text('Practice')
    moves=raw['game']['moves']
    for i,m in enumerate(moves):
        m['scheduled_offset_ms']=500*i
        m['driver_skew_ms']=late[i] if i<len(late) else None
    emit(path,raw)
    assert len(moves)==seconds*2
    assert all(m['code']==['ArrowLeft','ArrowRight'][i%2] and m.get('after')
        and m['before']!=m['after'] and m['observed']>=m['receipt'] for i,m in enumerate(moves))
    view={'workload':variant,'duration_requested_s':seconds,'scripted_moves_verified':len(late),
          'actions_late_50ms':sum(delta>50 for delta in late),'simulation_ticks':[start,end],
          'raw':path.name,'trace_sha256':sha(path)}
    view['input_trace_sha256']=hashlib.sha256(json.dumps([[m['code'],m['before'],m['after']]
        for m in moves],ensure_ascii=True,separators=(',',':')).encode()).hexdigest()
    view['largest_gap_error_ms']=max(abs(b['receipt']-a['receipt']-500) for a,b in zip(moves,moves[1:]))
    view['max_observer_delay_ms']=max(m['observed']-m['receipt'] for m in moves)
    for name,trace in raw.items():
        times=trace['frames']
        assert len(times)>10
        stats=summarize([{'delta_ms':(t-times[i-1]) if i>0 else None} for i,t in enumerate(times)])
        stats['actual_ms']=times[-1]-times[0]
        stats['long_tasks']=sum(row['type']=='longtask' for row in trace['long'])
        stats['long_animation_frames']=sum(row['type']=='long-animation-frame' for row in trace['long'])
        stats['strict_p95_within_16_667_ms']=stats['p95_ms']<=16.667
        view[name]=stats
    if variant=='base':
        assert not after['live'] and not after['visible']
    else:
        assert low['live'] and after['live'] and after['received']>low['received']
        a,b=low['render'],after['render']
        assert a['game']==b['game']=='G01' and b['detail']==variant
        draws=b['renderedFrames']-a['renderedFrames']
        assert draws>0 and b['renderer'] in ['webgl1','2d-fallback']
        assert not after['paused']
        view.update(frames_drawn=draws,renderer=b['renderer'],cast_size=b['canvas'],
            samples_received=after['received']-low['received'],split=after['split'],
            geometry={k:b[k] for k in ['trianglesPerFrame','drawCallsPerFrame',
                'gpuBufferPayloadBytes','cpuGeometryBytesEstimate',
                'cpuBatchStagingBytesEstimate','sampledTextureBytes','geometryBytesEstimate']})
    page.screenshot(path=args.out/(variant+'.png'))
    return view

def run(args,p,r,seconds):
    assert args.width>=1120 and args.height>=590
    if p.locator('#motion').get_attribute('aria-pressed')=='true':
        p.locator('#motion').click()
    expect(p.locator('#motion')).to_have_text('Hub motion on')
    f=enter(p,'portal-arcade')
    f.get_by_role('button',name=re.compile('Quiet Circuit',re.I)).click()
    f.get_by_role('button',name=re.compile('Practice',re.I)).first.click()
    expect(f.locator('#mode')).to_have_text('Practice')
    r.update(scope='Browser callback intervals and Studio draw delta. Two matched cursor actions per second. Geometry bytes are estimates. Hardware GPU, peak memory and presented frames unmeasured.',
             seconds=seconds,traces=[])
    for variant in ('base','far','mid'):
        if variant!='base':
            if variant=='far':p.locator('#cast-action').click()
            p.locator('#cast-quality').select_option(variant)
            p.wait_for_function("d=>WCCast.stats().render?.detail===d",arg=variant)
        r['traces'].append(sample(args,p,f,variant,seconds))
        emit(args.out/'live_timing.json',r)
    r['identical_visible_action_streams']=len(set(row['input_trace_sha256'] for row in r['traces']))==1
    r['timing_limits']='Receipt and first observable DOM change, not input-to-display latency. The scheduling offsets quantify deviations from the 500 ms cadence.'
    p.locator('#hide-cast').click()
    p.wait_for_timeout(250)
    count=p.evaluate('WCCast.stats().render.renderedFrames')
    p.wait_for_timeout(380)
    assert count==p.evaluate('WCCast.stats().render.renderedFrames')
    leave(p,'portal-arcade')
    r.update(verified_hidden_idle=True,no_game_results=not snap(p)['resultCount'])
    assert r['no_game_results']

if __name__=='__main__':
    long='--sustained' in sys.argv
    if long:sys.argv.remove('--sustained')
    args=inputs()
    with session(args,'live_timing') as (page,r):
        run(args,page,r,120 if long else 8 if args.quick else 30)
