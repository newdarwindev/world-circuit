"""A new puzzle document cannot start a round until the user chooses a role."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

def verify(args,p,r):
    mode='perspective-break'
    f=enter(p,mode)
    for attempt in range(3):
        r['active']=mode
        start=f.get_by_role('button',name='Start two players',exact=True)
        practice=f.get_by_role('button',name='Solo practice',exact=True)
        expect(start).to_be_visible()
        assert not snap(p)['activeRunId']
        p.keyboard.press('p')
        p.keyboard.press('r')
        expect(practice).to_be_visible()
        assert not snap(p)['activeRunId']
        p.keyboard.press('Tab')
        expect(start).to_be_focused()
        p.keyboard.press('Tab')
        expect(practice).to_be_focused()
        p.keyboard.press('Tab')
        expect(start).to_be_focused()
        if attempt==0:
            p.keyboard.press('Escape')
            wait(p,lambda x:x['activeMode'] is None and not x['history'])
            f=enter(p,mode)
        elif attempt==1:
            p.keyboard.press('Shift+Tab')
            expect(practice).to_be_focused()
            p.keyboard.press('Enter')
            expect(f.locator('#modal')).to_be_hidden()
            assert not snap(p)['activeRunId']
            p.locator('#restart').click()
            wait(p,lambda x:x['frameReady'])
            f=child(p)
        else:
            p.keyboard.press('Enter')
            state=wait(p,lambda x:x['activeRunId'] and not x['history'])
            p.screenshot(path=args.out/'started.png')
            leave(p,mode)
            assert not snap(p)['history']
            r.update(esc_return=True,practice_no_run=True,restart_and_tab_cycle=True,
                     two_player_run=state['activeRunId'],abandoned_without_result=True)
    r.pop('active')

if __name__=='__main__':
    args=inputs()
    with session(args,'entry') as (p,r):verify(args,p,r)
