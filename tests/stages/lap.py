"""Full gameplay gate. Preserve the original timer and the keyboard and HUD score assertions."""
from depth import inputs,session,PLAY,puzzle,verify_deep,journey,tour,sys,Path
from journey import ROOT,json,play_lava_standard

def run_shelves(page,frame):
    # Select earlier *human-visible* approach markers within the fixed-input jump
    # windows. The public keyboard actions, real simulation and HUD checks are the
    # same. No gameplay time, movement or player assistance is injected.
    config=json.loads(Path(__file__).with_name('timing_plan.json').read_text())
    base=json.loads((ROOT/'tests/hub/lava-standard-input-v1.json').read_text())
    assert base['seed']==config['course']
    assert len(config['latency_ticks'])==len(base['rooms'])==4
    for room,lead in zip(base['rooms'],config['latency_ticks']):
        assert len(lead)==len(room['jump_steps'])==23 and all(3<=t<=6 for t in lead)
        # play_lava_standard already leads by three ticks.
        room['jump_steps']=[j-(t-3) for j,t in zip(room['jump_steps'],lead)]
    score,observed=play_lava_standard(page,frame,base)
    return dict(title=frame.locator('#title').inner_text(),recap=frame.locator('#desc').inner_text(),
                seed=base['seed'],score=score,gates=observed,input_plan=config)

if __name__=='__main__':
    alone='--alone' in sys.argv
    recover='--recover' in sys.argv
    if alone:sys.argv.remove('--alone')
    if recover:sys.argv.remove('--recover')
    args=inputs()
    meta=json.loads((args.app.resolve().parent/'build.json').read_text())
    assert meta['stage']>='B'
    pin=next(m for m in meta['games'] if m['mode_id']=='world-anarchy')['source_sha256']
    assert pin==json.loads(Path(__file__).with_name('timing_plan.json').read_text())['source']
    PLAY['world-anarchy']=run_shelves
    PLAY['perspective-break']=lambda p,f:puzzle(p,f,recover=recover)
    with session(args,'standalone' if alone else 'journey') as (p,r):
        if alone:tour(args,p,r)
        else:journey(args,p,r,PLAY,verify_deep)
