"""All approved doors at the new rules pin. Only visible UI and standard inputs."""
from pathlib import Path
import sys
import re
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import inputs,expect,session
from journey import PLAY,journey,verify
from standalone import tour

PUZZLES=[
    ('The Library Splice',[2]),
    ('The Hanging Stair',[1,3]),
    ('The Relay Turn',[4,6,0]),
    ('The Mirror Wing',[5,7,3]),
    ('The Last Meridian',[6,0,2,4])
]


def puzzle(page,f,*,recover=False):
    """One script operates both seats. Use the visible lock grade to resolve the mirrored seed."""
    key=page.keyboard
    f.get_by_role('button',name='Start two players',exact=True).click()
    totals=0
    completed=[]
    offset=None
    roles=f.locator('#p0 b,#p1 b')
    state=f.locator('#state')
    guide=f.locator('#guide')
    for level,(room,angles) in enumerate(PUZZLES):
        expect(f.locator('#room')).to_have_text(room)
        lens=level%2
        pair=['Lens','Traveller'] if lens==0 else ['Traveller','Lens']
        expect(roles).to_have_text(pair)
        lt,rt,hold=[('a','d','w'),('ArrowLeft','ArrowRight','ArrowUp')][lens]
        walk=['ArrowRight','d'][lens]
        view=0
        route=[]
        if level==1 and recover:
            key.press('r')
            expect(roles).to_have_text(pair)
        for i,angle in enumerate(angles):
            target=(angle+(offset or 0))%8 if level>=3 else angle
            delta=(target-view)%8
            for _ in range(min(delta,8-delta)):
                key.press(rt if delta<=4 else lt)
                page.wait_for_timeout(42)
            if level==3 and i==0:
                page.wait_for_timeout(90)
                offset=0 if 'HOLD' in state.inner_text() else 1
                if offset:key.press(rt)
                target=(target+offset)%8
            view=target
            expect(state).to_contain_text('HOLD',timeout=1800)
            key.down(hold)
            try:expect(state).to_contain_text('SOLID',timeout=2500)
            finally:key.up(hold)
            expect(guide).to_contain_text('4 more times')
            for n in range(1,5):
                key.press(walk)
                if n<4:
                    expect(guide).to_contain_text(f'{4-n} more time',timeout=1800)
                if recover and level==0 and n==1:
                    key.press(rt)
                    expect(state).to_contain_text('GRACE',timeout=1100)
                    key.press(lt)
                    expect(state).to_contain_text('SOLID',timeout=1100)
            totals+=100+(0 if recover and level==0 else 25)+(250 if i==len(angles)-1 else 50)
            expect(f.locator('#score')).to_have_text(f'{totals:04d}')
            route.append(target*45)
        expect(f.locator('#modal')).to_be_visible()
        final=level==4
        expect(f.locator('#headline')).to_have_text('All rooms crossed!' if final else 'Room clear!')
        expect(f.locator('#detail')).to_contain_text('Team score')
        expect(f.locator('#detail')).to_contain_text(str(totals))
        completed.append(dict(room=room,lens_seat=lens,angles=route,points=totals))
        if not final:f.get_by_role('button',name='Next room').click()
    total=3250 if recover else 3275
    assert totals==total
    return dict(rooms=completed,score=total,variation=offset,swapped=True,grace_recovery=recover)


def verify_deep(mode,row,facts):
    if mode=='perspective-break':
        assert row['modeId']==mode and row['modeVersion']=='v1' and row['route']=='standalone'
        assert row['outcome']=='win' and row['assisted'] is False
        assert row['score']==[facts['score'],0] and facts['swapped']
        assert sum(len(r['angles']) for r in facts['rooms'])==13
    else:
        verify(mode,row,facts)


if __name__=='__main__':
    individual='--alone' in sys.argv
    recover='--recover' in sys.argv
    if individual:sys.argv.remove('--alone')
    if recover:sys.argv.remove('--recover')
    args=inputs()
    app_dir=args.app.resolve().parent
    from common import json
    live=json.loads((app_dir/'build.json').read_text())['live_modes']
    if 'perspective-break' in live:
        PLAY['perspective-break']=lambda p,f:puzzle(p,f,recover=recover)
    if individual:
        with session(args,'standalone') as (p,r):tour(args,p,r)
    else:
        with session(args,'journey') as (p,r):journey(args,p,r,PLAY,verify_deep)
