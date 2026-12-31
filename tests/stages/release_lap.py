"""One clean profile, eight wins via game controls, reload, then play the eight films."""
from depth import PLAY, journey, verify_deep, puzzle, inputs, session
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'integration/quarry'))
import browser_test as quarry_ui

def quarry(p, f):
    quarry_ui.open_guide(f)
    seed = quarry_ui.start_world_poll(f, [])
    won = quarry_ui.win_route(f)
    assert won['visible_score']==800, won
    f.locator('#quarry-close').click()
    f.locator('#quarry-dialog').wait_for(state='hidden')
    return dict(score=won['visible_score'],seed=seed,**won)

if __name__=='__main__':
    args=inputs()
    controls=dict(PLAY)
    controls.update({'world-anarchy': quarry,'perspective-break': puzzle})
    with session(args,'journey') as (p,r):
        r['scope']='Real timers and visible controls. One driver operates both seats, including a cooperative camera opponent. Lava uses the Quarry ballot and three beacons. No terminal injections.'
        journey(args,p,r,controls,verify_deep)
