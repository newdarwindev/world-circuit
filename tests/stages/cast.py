"""Inspect visible cast previews, measured renderer counters and the live child connection."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

def read(p):
    return p.evaluate('WCCast.stats()')

def run(args,p,r,no_gl):
    if no_gl:
        p.add_init_script("""const wcContext=HTMLCanvasElement.prototype.getContext;
          HTMLCanvasElement.prototype.getContext=function(name,...rest){
            if(/webgl/i.test(name))return null;
            return wcContext.call(this,name,...rest);
          };""")
        p.reload()
        expect(p.locator('#cast-open')).to_be_visible()
    r.update(context='Deliberate WebGL unavailability' if no_gl else 'Chrome default',
        purpose='Visible previews, state-driven companion, telemetry. No sustained render-rate claim.',
        reduced_motion=True,gallery=[])
    p.locator('#cast-open').click()
    expect(p.locator('#cast-gallery')).to_be_visible()
    for n in range(8):
        i=(n+5)%8
        game='G0'+str(i+1)
        r['active']=game
        p.wait_for_function("id=>WCCast.stats().render?.game===id",arg=game)
        p.wait_for_timeout(150)
        shot=read(p)
        assert shot['game']==game and shot['visible'] and not shot['live'],shot
        current=shot['render']
        assert current['renderedFrames']>0 and all(x>0 for x in current['canvas']),current
        if no_gl:assert current['renderer']=='2d-fallback',current['renderer']
        if current['renderer']=='webgl1':
            assert current['trianglesPerFrame']>0 and current['drawCallsPerFrame']>0
        assert not p.evaluate("document.documentElement.scrollWidth>innerWidth+1")
        r['gallery'].append(current)
        p.locator('#cast-image').screenshot(path=args.out/(game+'.png'))
        if n!=7:p.locator('#next-cast').click()
    p.locator('#cast-room').click()
    p.locator('#cast-split').click()
    p.locator('#cast-quality').select_option('far')
    p.wait_for_function("()=>{const s=WCCast.stats().render;return s.room==='studio'&&s.split&&s.detail==='far'}")
    p.wait_for_timeout(180)
    r['workshop']=read(p)
    p.screenshot(path=args.out/'workshop.png')
    p.locator('#cast-room').click()
    p.locator('#cast-close').click()
    expect(p.locator('#cast-gallery')).to_be_hidden()
    assert not read(p)['visible']
    for mode in args.modes.split(','):
        r['active']=mode
        fr=enter(p,mode)
        if args.width<1120:
            p.locator('#freeze').click()
            fr.wait_for_function('WCGame.paused')
            p.locator('#paused-cast').click()
        elif not read(p)['live']:
            p.locator('#cast-action').click()
        p.wait_for_function("()=>WCCast.stats().scene?.views.length===2")
        shot=read(p)
        game='G0'+str(CODES.index(mode)+1)
        assert shot['scene']['game']==game and shot['game']==game and shot['render']['game']==game
        assert shot['scene']['seed']==fr.evaluate('WCGame.seed')
        assert shot['scene']['tick']<=fr.evaluate('WCGame.tick')
        assert shot['scene']['views'][0]['observer']==0 and shot['scene']['views'][1]['observer']==1
        initial=fr.evaluate('WCGame.tick')
        p.wait_for_timeout(220)
        now=fr.evaluate('WCGame.tick')
        if args.width<1120:
            assert initial==now and read(p)['paused']
            p.screenshot(path=args.out/(mode+'-pause.png'))
            p.locator('#cast-close').click()
            p.locator('#resume').click()
            fr.wait_for_function('n=>WCGame.tick>n',arg=initial)
        else:
            assert now>initial
            assert read(p)['received']>1
            region=p.locator('#cast-rail').bounding_box()
            gamebox=p.locator('#player').bounding_box()
            assert gamebox['x']+gamebox['width']<=region['x']+.5
            p.screenshot(path=args.out/(mode+'-live.png'))
        r['modes'].append(dict(mode=mode,at_open=shot,ticks=[initial,now]))
        leave(p,mode)
        assert not read(p)['visible']
        emit(args.out/'cast.json',r)
    r.pop('active')
    assert not snap(p)['history'] and not snap(p)['badges']
    assert len(set(sha(x) for x in args.out.glob('G0?.png')))==8

if __name__=='__main__':
    fallback='--no-gl' in sys.argv
    if fallback:sys.argv.remove('--no-gl')
    args=inputs()
    with session(args,'cast') as (p,r):run(args,p,r,fallback)
