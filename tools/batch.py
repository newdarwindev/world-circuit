"""Run selected offline gates once, one test profile at a time, retaining nonzero exits."""
import argparse
from datetime import datetime,timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]

def now():
    return datetime.now(timezone.utc).isoformat(timespec='seconds')

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def manifest(args):
    app=args.app
    out=args.out
    def hub(name,extra=()):
        return ['tests/hub/'+name+'.py',str(app),str(out/name),'--height','940',*extra]
    def special(name,script):
        return [script,'--app',str(app),'--out',str(out/(name+'.json'))]
    return {
        'navigation':hub('navigation'),
        'settle':['tests/stages/settle.py',str(app),str(out/'settle'),'--height','940'],
        'focus':['tests/stages/return_focus.py',str(app),str(out/'return_focus'),'--height','900'],
        'fit':special('geometry','tests/stages/geometry.py'),
        'pads':special('interlock','tests/seats/interlock.py'),
        'padclick':['tests/stages/pointer_movie.py',str(app),str(out/'pointer'),'--height','940'],
        'padtap':['tests/stages/pointer_movie.py',str(app),str(out/'touch'),'--width','892','--height','690','--touch'],
        'entry':['tests/stages/entry.py',str(app),str(out/'entry'),'--height','940'],
        'decisions':['tests/stages/decisions.py',str(app),str(out/'decisions'),'--height','940'],
        'tour':['tests/stages/tour.py',str(app),str(out/'tour'),'--height','940'],
        'cast':['tests/stages/cast.py',str(app),str(out/'cast'),'--height','940'],
        'simple':['tests/stages/cast.py',str(app),str(out/'simple'),'--no-gl','--width','360','--height','740','--touch'],
        'animation':['tests/stages/live_timing.py',str(app),str(out/'motion'),'--width','1280','--height','720'],
        'sustained':['tests/stages/live_timing.py',str(app),str(out/'motion'),'--sustained','--width','1920','--height','1080'],
        'compact':['tests/hub/navigation.py',str(app),str(out/'compact'),'--width','360','--height','740','--touch'],
        'film':hub('film'),
        'twins':['tests/stages/dual_film.py',str(app),str(out/'dual_film')],
        'guest':hub('parent_replay'),
        'migration':hub('migration'),
        'faults':hub('storage_errors'),
        'race':special('race','tests/independent/stage_a_race_reset.py'),
        'recovery':special('recovery','tests/independent/stage_a_recovery.py'),
        'geometry':special('geometry','tests/input/driver.py'),
        'standalone':hub('standalone',['--quick']),
        'complete-files':hub('standalone'),
        'journey':hub('journey'),
        'together':hub('together')[:3],
        'selection':hub('selection'),
        'retry':hub('camera_retry'),
        'lap':['tests/stages/lap.py',str(app),str(out/'lap'),'--height','940'],
        'lap-files':['tests/stages/lap.py',str(app),str(out/'lap-files'),'--height','940','--alone'],
        'depth':['tests/stages/depth.py',str(app),str(out/'depth'),'--height','940'],
        'depth-files':['tests/stages/depth.py',str(app),str(out/'depth-files'),'--height','940','--alone'],
        'lifecycle':special('lifecycle','tests/lifecycle/camera_tag_lifecycle.py'),
        'timing':['tests/performance/benchmark.py','--app',str(app),'--out',str(out/'timing'),'--standard'],
        'full-timing':['tests/performance/benchmark.py','--app',str(app),'--out',str(out/'full-timing'),'--full'],
    }

def main():
    os.umask(0o077)
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app',type=Path)
    parser.add_argument('out',type=Path)
    parser.add_argument('cases',nargs='+')
    args=parser.parse_args()
    cases=manifest(args)
    assert not set(args.cases)-set(cases) and len(set(args.cases))==len(args.cases)
    assert args.app.exists()
    args.out.mkdir(parents=True)
    report={'started':now(),'app_sha256':sha(args.app),'cases':[]}
    def write():
        (args.out/'batch.json').write_text(json.dumps(report,indent=2)+'\n')
    for name in args.cases:
        command=cases[name]
        script=ROOT/command[0]
        exclusive=name in ('timing','full-timing','animation','sustained','complete-files','lifecycle','journey','depth','depth-files','lap','lap-files')
        run=[sys.executable,'-B','tools/browser_slot.py']+(['--exclusive'] if exclusive else [])
        row={'name':name,'queued':now(),'command':command,'script_sha256':sha(script),'exclusive':exclusive}
        report['cases'].append(row)
        write()
        print(name,'queued',now(),flush=True)
        with (args.out/(name+'.log')).open('x') as log:
            status=subprocess.run(run+[sys.executable,'-B','-u',*command],stdout=log,stderr=subprocess.STDOUT,cwd=ROOT)
        assert sha(args.app)==report['app_sha256']
        row.update(exit=status.returncode,ended=now(),unchanged_driver=sha(script)==row['script_sha256'])
        print(name,'exit',status.returncode,now(),flush=True)
        write()
    report['ended']=now()
    write()
    sys.exit(int(any(c['exit'] or not c['unchanged_driver'] for c in report['cases'])))

if __name__=='__main__':
    main()
