"""Spend the real award in Classic and Circuit. Check replay after toggling the cosmetic off."""
from common import *
from journey import court

def check_award(p,r,cli):
    if p.locator('#motion').get_attribute('aria-pressed')=='true':
        p.locator('#motion').click()
    mode='windowball'
    f=enter(p,mode)
    assert f.evaluate("starTrail.enabled && WCConfig.trail")
    f.locator('#challenge').press('w')
    expect(f.locator('#challenge')).to_have_value('circuit')
    f.locator('#center').click()
    for _ in range(80):
        if f.evaluate('starTrail.points.length')>=4:break
        p.wait_for_timeout(60)
    assert f.evaluate('starTrail.points.length')>=4
    r['first_trail']=f.evaluate("({drawn:starTrail.points.length,ball:circuitState.ball.id,venue:circuitState.venue})")
    p.screenshot(path=cli.out/'court-trail.png')
    leave(p,mode)
    assert len(snap(p)['journal'])==3
    f=enter(p,mode)
    facts=court(p,f)
    state=wait(p,lambda s:len(s['journal'])==4)
    item=state['history'][-1]
    assert item['score']==[5,4] and item['outcome']=='win' and item['modeId']==mode
    film=p.evaluate('id=>clipCache.get(id)',item['resultId'])
    assert film['setup']['trail'] is True
    emit(cli.out/'trail-record.json',film)
    leave(p,mode)
    p.locator('#tour').click()
    p.locator('#tour-wear').click()
    expect(p.locator('#tour-wear')).to_have_attribute('aria-pressed','false')
    p.locator('#tour-close').click()
    p.reload()
    f=enter(p,mode)
    assert not f.evaluate('starTrail.enabled') and not f.evaluate('WCConfig.trail')
    leave(p,mode)
    p.locator('#circuit-record summary').click()
    p.locator('button.watch[data-run="'+item['runId']+'"]').click()
    wait(p,lambda s:s['frameReady'] and s['activeMode']==mode)
    g=child(p)
    # An inert movie has its own game clock and may be several ticks into play.
    # Sample the real drawn trail from the loaded frame without assuming an
    # exact display refresh or poll order during a 4x film.
    samples=r['movie_trail_observations']=[]
    for _ in range(60):
        m=g.evaluate('({points:starTrail.points.length,on:starTrail.enabled,reduced:minimal,tick:WCGame.tick})')
        samples.append(m)
        if m['on'] and m['points']>2:break
        p.wait_for_timeout(70)
    assert samples[-1]['on'] and samples[-1]['points']>2,samples[-1]
    p.screenshot(path=cli.out/'trail-replay.png')
    replay=wait(p,lambda s:s['replay'] and s['replay']['status']!='playing',timeout=42)
    assert replay['replay']['status']=='matched' and replay['replay']['checks']==len(film['checkpoints'])
    assert replay['journal']==state['journal'] and replay['cosmetics']==state['cosmetics']
    r['trail_playback']=dict(visual=facts,movie=replay['replay'],earned=True,selected=False,pinned=True)
    p.locator('#leave').click()
