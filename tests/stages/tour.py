"""Real actions, votes, receipts, an interrupted run and two local tabs."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *
from depth import puzzle, verify_deep
from journey import portal,take

PORT='portal-arcade'
PLAN=[(PORT,portal),('director-cut',take),('perspective-break',puzzle)]

def start(page,count=2):
    page.locator('#tour').click()
    page.locator('#tour-duo' if count==2 else '#tour-solo').click()
    expect(page.locator('#tour-ballot')).to_be_visible()
    assert len(snap(page)['tour']['state']['poll']['order'])==6+count

def board(p):
    expect(p.locator('#tour-board')).to_be_visible()
    return snap(p)['tour']['state']

def choose(p,mode,n,cli):
    if n!=1:p.locator('#tour-vote').click()
    state=board(p)
    assert state['phase']=='voting'
    assert not {s['modeId'] for s in state['stamps']}.intersection(state['poll']['order'])
    if n==1:
        for key in ('s','f','ArrowDown','j'):p.keyboard.press(key)
        assert [v['option'] for v in board(p)['poll']['votes']]==['zoo-shift']*2
        p.locator('#vote-0-'+mode).click()
        p.screenshot(path=cli.out/'voting.png')
        p.locator('#tour-close').click()
        p.reload()
        p.locator('#tour').click()
        assert [v['option'] for v in board(p)['poll']['votes']]==[PORT,'zoo-shift']
    else:
        for i in [0,1]:p.locator(f'#vote-{i}-'+mode).click()
    expect(p.locator('#tour-launch')).to_be_visible(timeout=10800)
    s=board(p)
    ballot=s['pollHistory'][-1]
    assert s['phase']=='ready' and s['selectedMode']==mode
    assert ballot['result']['closedAt']-ballot['poll']['tick']==480
    assert ballot['result']['counts'][mode]==(1 if n==1 else 2)
    return ballot

def launch(p,mode):
    p.locator('#tour-launch').click()
    wait(p,lambda s:s['activeMode']==mode and s['frameReady'])
    return child(p)

def run(cli,p,r):
    assert not snap(p)['badges']
    r.update(scope='Real timed local tour controlled by one automated driver using two keyboard seats. No event injection.',
             votes=[],attempts=[])
    p.locator('#controls').click()
    p.locator('#speed').select_option('4')
    p.locator('#apply-settings').click()
    start(p)
    for n,(mode,play) in enumerate(PLAN,1):
        print('Stop',n,mode,flush=True)
        r['active']=mode
        r['votes'].append(choose(p,mode,n,cli))
        f=launch(p,mode)
        if n==1:
            for label in ['Call a vote →','A · Admit','Count now','Play cabinet']:
                f.get_by_role('button',name=label,exact=True).click()
            begin=wait(p,lambda s:s['tour']['state']['phase']=='active')['tour']['state']['activeAttempt']
            p.reload()
            p.locator('#tour').click()
            before=board(p)
            assert before['phase']=='choice' and before['points']==0 and len(before['attempts'])==1
            assert not snap(p)['badges']
            f=launch(p,mode)
        facts=play(p,f)
        x=wait(p,lambda s:len(s['journal'])==n)
        result=x['results'][-1]
        verify_deep(mode,result,facts)
        st=x['tour']['state']
        assert st['points']==n and len(st['stamps'])==n and st['stamps'][-1]['resultId']==result['resultId']
        assert st['phase']==('complete' if n==3 else 'between')
        assert x['tour']['earned']==(n==3)
        if n==1:
            a=st['attempts'][-1]['attempt']
            assert a['entryId']==begin['entryId'] and a['seed']==begin['seed']
            assert a['runId']!=begin['runId'] and a['attempt']==2
            r['interrupted']=[begin,a]
        r['attempts'].append(dict(facts=facts,result=result,earned=x['tour']['earned'],badges=x['badges']))
        p.locator('#leave').click()
        assert board(p)['phase']==st['phase']
        if n!=3:
            p.reload()
            p.locator('#tour').click()
            assert board(p)['stamps']==st['stamps']
        emit(cli.out/'tour.json',r)

    p.screenshot(path=cli.out/'won.png')
    p.reload()
    p.locator('#tour').click()
    before=snap(p)
    assert before['tour']['earned'] and before['tour']['persistence']=='local'
    assert len(before['tour']['receipts'])==1 and before['cosmetics'].count('tour-trail')==1
    terminal=board(p)
    emit(cli.out/'itinerary.json',terminal)
    assert p.evaluate('WCTour.replay(wcSnapshot().tour.state).ok')
    p.locator('#tour-shelf summary').click()
    p.locator('#tour-film-'+terminal['id']+'-'+PORT).click()
    replay=wait(p,lambda s:s['replay'] and s['replay']['status']!='playing',timeout=12)
    assert replay['replay']['status']=='matched'
    assert replay['journal']==before['journal'] and replay['tour']==before['tour']
    p.locator('#leave').click()
    r.update(replay=replay['replay'],trail=before['tour']['receipts'],cosmetics=before['cosmetics'])
    if not cli.quick:
        from trail import check_award
        check_award(p,r,cli)
    other=p.context.new_page()
    other.goto(cli.app.resolve().as_uri())
    assert snap(other)['tour']['earned'] and not snap(other)['tour']['state']
    other.locator('#circuit-record summary').click()
    other.locator('#reset-profile').click()
    other.locator('#confirm-reset').click()
    cleared=wait(p,lambda s:not s['tour']['state'] and not s['tour']['earned'])
    assert not cleared['cosmetics'] and not cleared['journal']
    other.close()
    p.reload()
    assert not snap(p)['tour']['earned']
    r.update(cleared=cleared['tour'],resets_from_another_tab=True)

if __name__=='__main__':
    cli=inputs()
    with session(cli,'tour') as (p,r):run(cli,p,r)
