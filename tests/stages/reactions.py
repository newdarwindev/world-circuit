"""Observe the optional live cast while using actual controls. Never mutate a game object."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *
from journey import portal,take
from film import watch_saved

def view(p):
    return p.evaluate('WCCast.stats()')

def show(p):
    if not view(p)['live']:p.locator('#cast-action').click()
    p.wait_for_function('()=>WCCast.stats().scene?.v===1&&WCCast.stats().render?.renderedFrames>0')
    assert view(p)['live']

def track(p,r,cli):
    f=enter(p,'windowball')
    show(p)
    f.locator('#mode').press('2')
    expect(f.locator('#mode')).to_have_value('two')
    f.locator('#center').click()
    expect(f.locator('#cover')).to_be_hidden()
    p.wait_for_function('()=>WCCast.stats().scene?.playPoint!==null&&WCCast.stats().received>8')
    rows=r['points']=[]
    for _ in range(16):
        p.wait_for_timeout(120)
        stats=view(p)
        s=stats['scene']
        t=stats['render']
        assert s['playPoint'] and s['playPoint']==t['playPoint']
        assert t['game']==s['game']=='G06'
        assert all(0<=v<=1 for v in s['playPoint'])
        assert len([entity for entity in s['views'][0]['entities'] if entity['id']=='ball-1'])==1
        rows.append(dict(tick=s['tick'],point=s['playPoint'],draw=t['renderedFrames'],
                         label=s['readout'],renderer=t['renderer']))
    assert len({tuple(v['point']) for v in rows})>=4,rows
    assert rows[-1]['draw']>rows[0]['draw']
    p.screenshot(path=cli.out/'tracking.png')
    p.locator('#cast-split').click()
    p.wait_for_function('()=>WCCast.stats().scene.views.length===2')
    multi=view(p)
    assert multi['render']['split']
    assert [v['entities'][0]['asset']['id'] for v in multi['scene']['views']]==['striker','striker2']
    p.locator('#freeze').click()
    f.wait_for_function("WCGame.paused")
    p.wait_for_timeout(160)
    tick=f.evaluate('WCGame.tick')
    m=view(p)
    p.wait_for_timeout(240)
    assert view(p)['render']['renderedFrames']==m['render']['renderedFrames']
    assert f.evaluate('WCGame.tick')==tick
    p.locator('#resume').click()
    p.wait_for_function("n=>WCCast.stats().scene.tick>n",arg=tick)
    p.screenshot(path=cli.out/'paired.png')
    r.update(split=multi,held_tick=tick)
    p.locator('#cast-split').click()
    leave(p,'windowball')
    assert not snap(p)['journal']

def film(p,r,cli,mode,play):
    f=enter(p,mode)
    show(p)
    if mode=='director-cut':
        toggle=f.locator('#studioToggle')
        expect(toggle).to_be_visible()
        toggle.click()
        expect(toggle).to_have_attribute('aria-pressed','true')
        expect(f.locator('#picture')).to_be_hidden()
        expect(f.locator('#studioCanvas')).to_be_visible()
        f.wait_for_function('studioView.stats().renderedFrames>0')
        r['transparent']=f.evaluate('studioView.stats()')
        assert r['transparent']['transparent'] and r['transparent']['game']=='G08'
        p.screenshot(path=cli.out/'film-set.png')
    facts=play(p,f)
    state=wait(p,lambda s:mode in s['badges'])
    item=state['history'][-1]
    assert item['modeId']==mode and item['outcome']=='win'
    if mode=='director-cut':assert item['score']==[sum(facts['visible_grades']),0]
    else:assert item['score']==[1,0]
    p.wait_for_function("()=>WCCast.stats().scene?.terminal?.outcome==='win'")
    t=view(p)
    assert t['render']['pose']=='celebrate' and t['scene']['terminal']['score']==item['score']
    expect(p.locator('#cast-status')).to_have_text('Victory')
    p.screenshot(path=cli.out/(mode+'.png'))
    clip=p.evaluate("id=>clipCache.get(id)",item['resultId'])
    assert clip['attempt']['runId']==item['runId']
    emit(cli.out/(mode+'-record.json'),clip)
    leave(p,mode)
    result=watch_saved(p,item['runId'],cli.out)
    assert result['checks']==len(clip['checkpoints'])
    (cli.out/'replay.png').rename(cli.out/(mode+'-replay.png'))
    r['modes'].append(dict(mode=mode,win=item,cast=t,facts=facts,replay=result))

if __name__=='__main__':
    args=inputs()
    with session(args,'reactions') as (p,r):
        r['scope']='One desktop browser using an optional cast view. Canvas draw counters and live state, not physical presentation.'
        track(p,r,args)
        for name,play in [('portal-arcade',portal),('director-cut',take)]:
            r['active']=name
            film(p,r,args,name,play)
        del r['active']
        assert len(snap(p)['journal'])==2 and len(snap(p)['badges'])==2
