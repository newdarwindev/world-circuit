"""Inspect every court from the hub without awarding any badges."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'hub'))
from common import *

STOPS=['Canopy','Desk','Mirror','Lantern','Cinder','Aperture','Fold','Echo']
args=inputs()
with session(args,'map') as (p,r):
    dialog=p.locator('#circuit-map')
    assert len(CODES)==len(STOPS) and not snap(p)['history']
    for i,(mode,name) in enumerate(zip(CODES,STOPS)):
        if i==4:p.set_viewport_size({'width':360,'height':740})
        opener=p.locator('#medal-'+mode)
        opener.click()
        expect(dialog).to_be_visible()
        expect(p.locator('#map-court')).to_have_text(name)
        assert dialog.evaluate('d=>d.scrollWidth<=d.clientWidth+1')
        if i in (0,4):p.screenshot(path=args.out/('map.png' if i==0 else 'small.png'))
        p.locator('#map-serve').click()
        wait(p,lambda s:s['activeMode']=='windowball' and s['frameReady'])
        f=child(p)
        expect(f.locator('#challenge')).to_have_value('circuit')
        expect(f.locator('#circuitVenue')).to_contain_text(name)
        expect(f.locator('#readout')).to_have_attribute('data-venue',name.lower())
        assert f.evaluate('WCGame.venue')==name.lower()==f.evaluate('circuitState.venue')
        if i==0:p.screenshot(path=args.out/'court.png')
        r['modes'].append(dict(mode=mode,label=f.locator('#circuitVenue').inner_text(),viewport=p.viewport_size))
        p.locator('#leave').click()
        expect(opener).to_be_focused()
        emit(args.out/'map.json',r)
    p.locator('#map-open').click()
    expect(p.locator('#map-court')).to_have_text('Canopy')
    p.keyboard.press('ArrowLeft')
    expect(p.locator('#map-court')).to_have_text('Echo')
    p.locator('#map-play').click()
    wait(p,lambda s:s['activeMode']==CODES[-1] and s['frameReady'])
    expect(child(p).locator('#go')).to_be_visible()
    p.locator('#leave').click()
    expect(p.locator('#map-open')).to_be_focused()
    assert not snap(p)['history'] and not snap(p)['badges']
    r.update(focus=True,wrap=True,no_awards=True)
