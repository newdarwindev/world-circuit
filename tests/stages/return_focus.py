"""Observe native cancellation in the Lava Help dialog and the deliberate focus after a course load."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

def trial(args,p,r):
    mode='world-anarchy'
    f=enter(p,mode)
    r['trials']=[]
    peek='()=>document.activeElement.id'
    dialog=f.locator('#menu')
    opener=f.locator('#help')
    for turn in range(4):
        opener.focus()
        p.keyboard.press('Enter')
        expect(dialog).to_be_visible()
        assert dialog.evaluate('d=>d.contains(document.activeElement)')
        p.keyboard.press('Shift+Tab')
        captured=dialog.evaluate_handle("""d=>{
          const seen=[];
          const read=()=>document.activeElement.id;
          d.addEventListener('cancel',()=>seen.push(['handler',read()]),{once:true});
          d.addEventListener('close',()=>seen.push(['close',read()]),{once:true});
          return seen;
        }""")
        p.keyboard.press('Escape')
        expect(dialog).to_be_hidden()
        immediate=f.evaluate(peek)
        p.wait_for_timeout(95)
        r['trials'].append(dict(events=captured.json_value(),observed_after_escape=immediate,
                                settled=f.evaluate(peek)))
        captured.dispose()
    opener.focus()
    p.keyboard.press('Enter')
    f.locator('#course-picker summary').click()
    f.locator('#course-number').fill('0012')
    f.locator('#load-course').click()
    expect(dialog).to_be_hidden()
    expect(f.locator('#seed')).to_contain_text('SEED 0012')
    p.wait_for_timeout(150)
    r['course_start_focus']=f.evaluate(peek)
    p.screenshot(path=args.out/'ready.png')
    leave(p,mode)
    assert not snap(p)['activeRunId'] and not snap(p)['history']
    bad=[t for t in r['trials'] if t['events']!=[['handler','help'],['close','help']] or
         t['observed_after_escape']!=t['settled'] or t['settled']!='help']
    assert not bad and r['course_start_focus']=='go',(bad,r['course_start_focus'])

if __name__=='__main__':
    args=inputs()
    with session(args,'return_focus') as (p,r):trial(args,p,r)
