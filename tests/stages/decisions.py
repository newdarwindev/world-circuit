"""Play and replay a two-seat vote, a no-vote round, then three solo decisions."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *
from journey import journey,PLAY,Lantern

def decide(page,fr):
    Lantern().clear_lantern(fr)
    polls=[]
    for n in range(1,6):
        fr.get_by_role('button',name=f'Vote for round {n}',exact=True).click()
        if n in (1,2):
            fr.get_by_role('button',name='Open 8-second, 2-seat ballot').click()
            start=fr.evaluate('WCGame.tick')
            labels=[fr.locator('#table-card'+str(i)).inner_text() for i in range(2)]
            if n==1:
                for i in [0,1]:
                    button=fr.locator('#table-card'+str(i))
                    expect(button).to_have_attribute('data-seat',str(i))
                    button.click()
                expect(fr.locator('#table-count')).to_contain_text('2 / 2')
            expect(fr.locator('#heading')).to_have_text('Confirm table result',timeout=13500)
            end=fr.evaluate('WCGame.tick')
            summary=fr.locator('#body').inner_text()
            print('Table result',n,summary[:185],flush=True)
            assert ('2 of 2' if n==1 else '0 of 2') in summary
            polls.append(dict(readouts=[start,end],cards=labels,recap=summary))
            fr.get_by_role('button',name=f'Confirm vote and start round {n}').click()
        else:
            fr.locator('#card0').click()
            fr.locator('#choices').get_by_role('button',name=f'Start round {n}').click()
        Lantern().lantern_actions(fr)
        expect(fr.locator('#goal')).to_have_text('5 / 5')
    expect(fr.locator('#body')).to_contain_text('Changed rematch clears: 5')
    return dict(polls=polls,summary=fr.locator('#body').inner_text())

if __name__=='__main__':
    cli=inputs()
    cli.modes='game-mutation'
    with session(cli,'journey') as (p,r):
        journey(cli,p,r,{'game-mutation':decide})
        film=json.loads((cli.out/'game-mutation-record.json').read_text())
        choices=[e['body'] for e in film['events'] if e['body']['type']=='decision']
        polls=[e for e in film['events'] if e['body']['type']=='pollClosed']
        starts=[e for e in film['events'] if e['body'].get('choice')=='table-open']
        assert len([x for x in choices if x['choice']=='vote-open'])==5
        assert len(polls)==len(starts)==2
        assert all(o['tick']+480<=end['tick']==end['body']['applyTick'] for o,end in zip(starts,polls))
        votes=[x for x in choices if x['choice'].startswith('table-vote-')]
        assert [x['seat'] for x in votes]==[0,1]
        assert polls[0]['body']['winner']==votes[0]['choice'].split('table-vote-0-')[-1]
        assert all(x['action']['type']!='choose' for x in film['inputs'])
        r.update(decisions=choices,closures=polls,scope='Lantern Relay in an empty profile. Ordinary clicks and real timers, two scripted seats, tie, fallback and three solo picks.')
