"""Exercise the actual offline studio renderer with fixed, repeatable poses."""
import argparse
import hashlib
import json
import os
from pathlib import Path
from playwright.sync_api import sync_playwright

def check():
    os.umask(0o077)
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('app',type=Path)
    cli.add_argument('out',type=Path)
    args=cli.parse_args()
    args.out.mkdir(parents=True,exist_ok=False)
    report=dict(status='INCOMPLETE',errors=[],requests=0,app_sha256=hashlib.sha256(args.app.read_bytes()).hexdigest(),samples={})
    try:
        with sync_playwright() as api:
            browser=api.chromium.launch(executable_path=os.environ.get('CHROMIUM','/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'),headless=True)
            p=browser.new_page(offline=True,viewport={'width':890,'height':570},reduced_motion='no-preference')
            report['version']=browser.version
            p.on('pageerror',lambda e:report['errors'].append(str(e)[:96]))
            p.on('request',lambda r:report.update(requests=report['requests']+1) if not r.url.startswith('file:') else None)
            p.set_default_timeout(6500)
            p.goto(args.app.resolve().as_uri())
            p.evaluate("""()=>{
              const c=document.createElement('canvas');
              c.id='rig';c.style.cssText='width:800px;height:450px;position:fixed;left:0;top:0;z-index:999';
              document.body.append(c);
              window.actor=WCStudio.mount(c,{game:'G04',actor:'owl',actors:['owl'],pose:'wave',
                emotion:'delighted',preserveDrawingBuffer:true,detail:'mid',framing:'medium'});
            }""")
            def pose(name,t,action):
                stats=p.evaluate("""async ([t,pose])=>{
                  actor.set({manualTime:t,pose,immediate:true});
                  await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));
                  return actor.stats();
                }""",[t,action])
                data=p.locator('#rig').screenshot(path=args.out/(name+'.png'))
                value=hashlib.sha256(data).hexdigest()
                report['samples'][name]=dict(time=t,pose=action,sha256=value,draws=stats['drawCallsPerFrame'],
                                             triangles=stats['trianglesPerFrame'],renderer=stats['renderer'])
                return value
            start=pose('wave-a',.1,'wave')
            later=pose('wave-b',.69,'wave')
            hold=pose('same-pose',.69,'wave')
            other=pose('reach',.69,'reach')
            back=pose('repeat',.1,'wave')
            report.update(animated=start!=later,stable=later==hold,reactive=later!=other,repeatable=start==back)
            p.evaluate("()=>{actor.destroy();document.getElementById('rig').remove()}")
            browser.close()
        assert all(report[k] for k in ['animated','stable','reactive','repeatable'])
        assert not report['errors'] and not report['requests']
        report['status']='PASS'
    except Exception as ex:
        report.update(status='FAIL',failure=repr(ex)[:130])
        raise
    finally:
        (args.out/'motion.json').write_text(json.dumps(report,indent=2)+'\n')
        print({k:v for k,v in report.items() if k!='samples'})

if __name__=='__main__':
    check()
