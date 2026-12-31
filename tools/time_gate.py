"""Cross-check frame percentiles, drops and real-workload evidence from original traces."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
from statistics import quantiles

ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
read=lambda p:json.loads(p.read_text())
TARGET=16.667


def verify_times(samples,summary):
    xs=[e['delta_ms'] for e in samples if e['delta_ms'] is not None]
    cuts=quantiles(xs,n=100,method='inclusive')
    assert all(math.isfinite(v) and v>=0 for v in xs)
    assert summary['target_ms']==TARGET and summary['intervals']==len(xs)
    misses=sum(t>TARGET for t in xs)
    gaps=sum(max(0,int(t/TARGET+.5)-1) for t in xs)
    assert misses==summary['deadline_misses_gt_16_667_ms']
    assert gaps==summary['estimated_dropped_frames']
    out={'n':len(xs),'misses':misses,'estimated_drops':gaps,'max_ms':round(max(xs),4)}
    for q in (50,95,99):
        field=f'p{q}_ms'
        assert abs(summary[field]-cuts[q-1])<1e-7
        out[field]=round(cuts[q-1],4)
    return out


def inspect(record,app,driver):
    r=read(record)
    assert r['app_sha256']==sha(app)
    assert r['benchmark_sha256']==sha(driver)
    assert r['offline'] and not r['page_errors'] and not r['network_requests']
    if 'samples' not in r:
        assert r['profile']=='full' and r['startup_to_hub_ms']>0
        return {'startup_only':True,'startup_ms':r['startup_to_hub_ms']}
    mode=r['activity']
    assert 'Quiet Circuit' in mode['game'] and mode['observed_mode']=='Practice'
    profile=r['profile']
    for phase in ['warmup','idle','measurement']:
        action=mode[phase]
        n=action['actions_sent']
        assert n==action['actions_with_visible_state_change'] and ((phase=='idle')==(n==0))
    lines=record.with_suffix('.jsonl')
    assert r['evidence']['raw_sha256']==sha(lines)
    raw=[json.loads(x) for x in lines.read_text().splitlines()]
    samples=[s for s in raw if s.pop('kind')=='raf']
    assert samples==r['samples']
    for a,b in zip(samples,samples[1:]):
        assert abs(b['at_ms']-a['at_ms']-b['delta_ms'])<.00001
    names=('warmup','idle','playing')
    out={k:r[k] for k in ('viewport','view_label','profile','trace_index','startup_to_hub_ms')}
    out.update(input=mode['game'],verified_actions=mode['measurement']['actions_sent'],
               raw_sha256=sha(lines),all=verify_times(samples,r['summary']))
    for phase in names:
        portion=[x for x in samples if x['phase']==phase]
        out[phase]=verify_times(portion,r['summary']['by_phase'][phase])
        length=mode['measurement' if phase=='playing' else phase]['seconds']
        assert portion[-1]['at_ms']-portion[0]['at_ms']>=length*1000-500
    out['long_entries']={'task':len(r['longtasks']),'frame':len(r['longframes'])}
    out['gaps']=[]
    for s in samples:
        if not s['delta_ms'] or s['delta_ms']<1.5*TARGET:continue
        start=s['at_ms']-s['delta_ms']
        overlaps=[]
        for group in ('longtasks','longframes'):
            for event in r[group]:
                if event['start_ms']<=s['at_ms'] and event['start_ms']+event['duration_ms']>=start:
                    overlaps.append(dict(kind=group,ms=event['duration_ms'],
                        script_durations=[a['duration_ms'] for a in event.get('scripts',[])]))
        out['gaps'].append({'phase':s['phase'],'end_ms':s['at_ms'],'interval_ms':s['delta_ms'],
                            'overlaps':overlaps,'cause':'UNKNOWN'})
    return out


def gate(app,directory,out,driver):
    files=sorted(directory.glob('*.json'))
    traces=[inspect(f,app,driver) for f in files]
    courses=[t for t in traces if not t.get('startup_only')]
    assert len(courses) in (2,6) and len({t['profile'] for t in courses})==1
    full=courses[0]['profile']=='full'
    assert len(courses)==(6 if full else 2)
    assert {(t['viewport']['width'],t['viewport']['height'],t['trace_index']) for t in courses}=={
        (w,h,i) for (w,h) in ((1280,720),(360,640)) for i in range(1,4 if full else 2)}
    assert len(traces)==(10 if full else 2)
    strict=not any(t['all']['misses'] for t in courses)
    report=dict(status='MEASURED',app_sha256=sha(app),driver_sha256=sha(driver),
        audit='Recomputed from raw rAF traces using inclusive quantiles. Measured callback cadence. No compositor counts or physical-device inference.',
        target_ms=TARGET,strict_deadline='PASS' if strict else 'FAIL',traces=traces)
    with out.open('x') as f:json.dump(report,f,indent=2);f.write('\n')
    print('Measured',len(courses),'traces, strict deadline',report['strict_deadline'])


if __name__=='__main__':
    if not __debug__:raise RuntimeError('Enable assertions')
    os.umask(0o077)
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('app','directory','out'):p.add_argument(name,type=Path)
    p.add_argument('--driver',type=Path,default=ROOT/'tests/performance/benchmark.py')
    args=p.parse_args()
    gate(args.app,args.directory,args.out,args.driver)
