"""Gameplay paths adapted from approved RC1 browser fixtures and independent G05 plan.
The score assertions compare the observed game outcome to the new hub and reload."""
from common import *
import re,unittest
import lava_score
from film import watch_saved

ROUTES=[
    ("The Library Splice",1,[1,-1]),
    ("The Hanging Stair",1,[-2,1]),
    ("The Relay Turn",1,[2,1,-1]),
    ("The Mirror Wing",-1,[1,2,1]),
    ("The Last Meridian",1,[2,2,1,-1]),
]
def roles(fr):return fr.locator("#p0 b,#p1 b").all_inner_texts()

def move(fr,who,direction,times=1):
    pair=(("#a","#d"),("#left","#right"))[roles(fr).index(who)]
    key={'#a':'a','#d':'d','#left':'ArrowLeft','#right':'ArrowRight'}[pair[int(direction>0)]]
    for _ in range(times):fr.page.keyboard.press(key)

def aim(fr,target):
    for _ in range(6):
        current=int(fr.locator("#stops").get_attribute("data-angle").replace("°",""))//15
        if current==target:break
        move(fr,"Lens",1 if target>current else -1)
        fr.wait_for_function("old=>parseInt(document.querySelector('#stops').dataset.angle)!==old",
                             arg=current*15,timeout=2500)
    else:raise AssertionError("Did not reach target angle")
    expect(fr.locator("#state")).to_have_text(re.compile("^SOLID"),timeout=4000)

def room(fr,index,practice=False):
    name,direction,targets=ROUTES[index]
    expect(fr.locator("#room")).to_have_text(name)
    prior=roles(fr)
    for i,target in enumerate(targets,1):
        aim(fr,target)
        expect(fr.locator("#state")).to_have_text(f"SOLID · {i}/{len(targets)}")
        expect(fr.locator("#guide")).to_contain_text("4 more times")
        prior_score=int(fr.locator('#score').inner_text())
        move(fr,"Traveller",direction,4)
        fr.wait_for_function("n=>Number(document.querySelector('#score').textContent)>n",
                             arg=prior_score,timeout=2500)
    title="Practice complete" if practice else ("All rooms crossed!" if index==4 else "Room clear!")
    expect(fr.locator("#modal")).to_be_visible()
    expect(fr.locator("#headline")).to_have_text(title)
    assert roles(fr)==prior[::-1]
    return dict(room=name,roles=prior,after=roles(fr),title=title,sequence=targets,readout=fr.locator("#detail").inner_text())

ACTIONS=["Bow","Hop","Wave","Gasp","Grin","Cut"]

def tap(frame,action):
    frame.wait_for_function("""()=>document.querySelector('#notes').innerText==='Now!' &&
      parseFloat(document.querySelector('#needle').style.left.split('(')[1])>=34""",timeout=4800)
    frame.locator(".pad").nth(ACTIONS.index(action)).click()
    grade=frame.locator("#notes").inner_text()
    assert grade in ("Good +70","Spot on +100"),grade
    return int(grade.split("+")[1])

def score_scene(frame, expected):
    values=[]
    for i,action in enumerate(expected,1):
        expect(frame.locator("#hint")).to_have_text(f"Cue {i} / {len(expected)}",timeout=5500)
        visible=frame.locator("#cue").inner_text()
        if not visible.startswith("Move "):
            assert visible.split(" · ")[-1]==action,visible
        values.append(tap(frame,action))
    return values

def select_and_start(page, mode_index: int, start_label: str):
    page.locator(f'#cards button[data-mode="{mode_index}"]').click()
    page.locator("#actions button").filter(has_text=start_label).click()
    page.locator("#arena").wait_for(state="visible")


def wait_at_room(page, room_index: int):
    positions = {
        0: ("25%", "25%"),
        1: ("75%", "25%"),
        2: ("25%", "75%"),
        3: ("75%", "75%"),
    }
    x, y = positions[room_index]
    runner = page.locator("#runner")
    for _ in range(60):
        if runner.evaluate("el=>[el.style.left,el.style.top]") == [x, y]:
            return
        page.wait_for_timeout(50)
    raise AssertionError(f"runner did not reach room {room_index}: {runner.evaluate('el=>[el.style.left,el.style.top]')}")


def play_pipeline(page):
    select_and_start(page, 0, "Start shift")
    rounds = 0
    deliveries = 0
    while rounds < 3:
        pick = page.locator("#arena button.pick").first
        pick.wait_for(state="visible")
        room = int(pick.get_attribute("id").removeprefix("room"))
        pick.click()
        wait_at_room(page, room)
        page.locator("#arena button.interact").click()

        drop = page.locator("#arena button.drop").first
        drop.wait_for(state="visible")
        room = int(drop.get_attribute("id").removeprefix("room"))
        drop.click()
        wait_at_room(page, room)
        page.locator("#arena button.interact").click()
        deliveries += 1

        if page.locator("#sheet[open]").count():
            headline = page.locator("#headline").inner_text()
            if headline == "Round clear!":
                rounds += 1
                page.locator("#actions button").filter(has_text="Next round").click()
            elif headline == "Shift complete!":
                rounds += 1
                break
            else:
                raise AssertionError(f"Unexpected Pipeline terminal: {headline}")
    assert rounds == 3, f"Pipeline cleared {rounds} rounds"
    assert deliveries == 15, f"Pipeline delivered {deliveries} parcels"

class Lantern(unittest.TestCase):
    def clear_lantern(self, page):
        page.get_by_role("button", name="Lantern Relay").click()
        page.locator("#action").click()  # ready -> play
        self.lantern_actions(page)

    def lantern_actions(self, page):
        # Lamps and pack order are authored, fixed data. Pick the first dark lamp
        # whose symbol matches the currently displayed first pack symbol.
        lamp_shapes = ["Diamond", "Circle", "Star", "Diamond", "Circle"]
        lit = set()
        for _ in range(5):
            hint = page.locator("#feedback").inner_text()
            for _ in range(20):
                if "Pack " in hint:
                    break
                page.wait_for_timeout(100)
                hint = page.locator("#feedback").inner_text()
            self.assertIn("Pack ", hint, "Lantern refill did not settle: " + hint)
            symbol = hint.split("Pack ", 1)[1].split(" ·", 1)[0].split(" / ")[0]
            current = int(hint.split("Lamp ", 1)[1].split(" ", 1)[0]) - 1
            goal = next(i for i, shape in enumerate(lamp_shapes) if shape == symbol and i not in lit)
            delta = (goal - current) % 5
            if delta > 2:
                delta -= 5
            for _ in range(abs(delta)):
                page.locator("#left" if delta < 0 else "#right").click()
            page.locator("#action").click()
            lit.add(goal)
            page.wait_for_timeout(450)  # authored 24-tick refill, about 0.4 s
        page.locator("#modal[open]").wait_for(state="visible", timeout=5000)
        self.assertRegex(page.locator("#heading").inner_text(), "Target reached|Rule Keeper earned")

def camera_win(page, frame):
    expect(frame.locator("#clock")).to_have_text("1:30")
    frame.locator('[data-value="duo"]').press("Enter")
    frame.locator("#start").press("Enter")
    expect(frame.locator("#live")).to_be_visible()
    page.keyboard.down("j")
    page.keyboard.down("w")
    frame.wait_for_function("t=>document.getElementById('clock').textContent===t", arg="1:29", timeout=8000)
    page.keyboard.up("w")
    page.keyboard.down("d")
    expect(frame.locator("#lion")).to_have_text("10", timeout=3000)
    page.keyboard.up("d")
    page.keyboard.up("j")
    expect(frame.locator("#winner")).to_have_text("Lion wins!", timeout=110000)
    expect(frame.locator("#result")).to_contain_text("Lion 10 /")


def play_lava_standard(page, frame, fixture):
    frame.locator("#help").click()
    frame.locator("#course-picker summary").click()
    field = frame.locator("#course-number")
    field.fill(fixture["seed"])
    frame.locator("#load-course").click()
    expect(frame.locator("#menu")).to_be_hidden()
    expect(frame.locator("#seed")).to_contain_text("SEED 0012")
    meter_script = """(el,args)=>new Promise(resolve=>{
      const [goal,finish]=args, first=performance.now();
      function poll(){
        const x=parseFloat(el.style.width)*finish/100;
        if(x>=goal || performance.now()-first>2100 || document.getElementById('menu').open)
          return resolve([x,document.getElementById('hp').textContent,performance.now()-first]);
        requestAnimationFrame(poll);
      }
      poll();
    })"""
    results=[]
    route = fixture["rooms"]
    for gate, row in enumerate(route):
        control = frame.locator("#primary" if gate else "#go")
        if gate:
            expect(control).to_have_text("Next room")
        else:
            expect(control).to_be_visible()
        meter=lava_score.begin(frame)
        listener=lava_score.jumps(frame,row['finish'])
        goals=[]
        control.click()
        page.keyboard.down("ArrowRight")
        try:
            page.keyboard.press(str(row["vote"]))
            for step in row["jump_steps"]:
                goal = fixture["estimated_origin"] + (step-3) * fixture["step_x"]
                goals.append(goal)
                pos, hearts, _ = frame.locator("#track").evaluate(meter_script,[goal-0.01,row["finish"]])
                if pos < goal - 0.01 or hearts != "♥♥♥":
                    measured=lava_score.observations(listener,goals)
                    raise AssertionError((gate+1,step,pos,goal,hearts,measured[-4:]))
                page.keyboard.press("ArrowUp")
            expect(frame.locator("#menu")).to_be_visible(timeout=48000)
        finally:
            page.keyboard.up("ArrowRight")
        expect(frame.locator("#title")).to_have_text("Four gates cleared!" if gate == 3 else "Gate cleared")
        seen=lava_score.observations(listener,goals)
        assert len(seen)==len(goals) and all(r['hp']=='♥♥♥' for r in seen)
        results.append(dict(lava_score.grade(frame,meter,gate),jumps=seen))
    visible_score = int(frame.locator("#desc").inner_text().split(" points")[0].splitlines()[-1].replace(",", ""))
    assert results[0]["start"]==0 and all(a["end"]==b["start"] for a,b in zip(results,results[1:]))
    assert visible_score==sum(room["points"] for room in results), (visible_score,results)
    return visible_score,results

def lantern(page,fr):
    Lantern().clear_lantern(fr)
    seen=[]
    for n in range(1,6):
        fr.get_by_role("button",name=f"Vote for round {n}").click()
        seen.append(fr.locator("#card0").inner_text())
        fr.locator("#card0").click()
        fr.locator("#choices").get_by_role("button",name=f"Start round {n}").click()
        Lantern().lantern_actions(fr)
        expect(fr.locator("#goal")).to_have_text("5 / 5")
    expect(fr.locator("#body")).to_contain_text("Changed rematch clears: 5")
    return dict(cards=seen,recap=fr.locator("#body").inner_text())


def court(page,fr):
    # Use Chrome's own access-key search. select_option fires an untrusted
    # change event, which the recorder deliberately ignores.
    mode=fr.locator("#mode")
    mode.press("2")
    expect(mode).to_have_value("two")
    fr.locator("#center").click()
    expect(fr.locator("#cover")).to_be_hidden()
    page.keyboard.down("ArrowUp")
    try:
        expect(fr.locator("#cover")).to_be_visible(timeout=125000)
    finally:
        page.keyboard.up("ArrowUp")
    expect(fr.locator("#scoreline")).to_contain_text("5 – 4")
    return dict(title=fr.locator("#scoreline").inner_text(),two_seats=True)


def rooms(page,fr):
    seen=[]
    for i in range(5):
        seen.append(room(fr,i))
        if i<4:
            fr.get_by_role("button",name="Next room").click()
    return dict(rooms=seen,two_seats=True)

def take(page,fr):
    fr.locator("#go").click()
    values=score_scene(fr,["Gasp","Wave","Cut","Bow","Hop","Grin"])
    expect(fr.locator("#hint")).to_have_text("Take complete")
    expect(fr.locator("#score")).to_have_text(str(sum(values))+" pts")
    return dict(title=fr.locator("#cue").inner_text(),visible_grades=values)

def frog(fr):
    for right in [False,False,True,True]:
        if right:
            fr.get_by_role("button",name="Right →",exact=True).click()
        fr.get_by_role("button",name="Hop",exact=True).click()
        fr.wait_for_timeout(440)
    expect(fr.locator("#headline")).to_have_text("Cleared!")


def portal(page,fr):
    for name in ['Call a vote →','A · Admit','Count now','Play cabinet']:
        fr.get_by_role('button',name=name,exact=True).click()
    frog(fr)
    return dict(title=fr.locator('#headline').inner_text(),stamps=fr.locator('#stamps').inner_text())

def pipeline(page,fr):
    play_pipeline(fr)
    expect(fr.locator("#headline")).to_have_text("Shift complete!")
    return dict(title=fr.locator("#headline").inner_text(),parcels=15,recap=fr.locator("#brief").inner_text())

def camera(page,fr):
    camera_win(page,fr)
    return dict(title=fr.locator('#winner').inner_text(),score=fr.locator('#result').inner_text(),
                style='Two seats operated by one script. Camera pans away.')

def lava(page,fr):
    plan=json.loads((ROOT/"tests/hub/lava-standard-input-v1.json").read_text())
    actual,observed=play_lava_standard(page,fr,plan)
    return dict(title=fr.locator('#title').inner_text(),recap=fr.locator('#desc').inner_text(),seed=plan['seed'],score=actual,gates=observed)

PLAY=dict(zip(CODES,[portal,pipeline,lantern,camera,lava,court,rooms,take]))
EXPECTED=dict(zip(CODES,[[1,0],None,[5,0],[10,0],None,[5,4],[3450,0],None]))
def verify(mode,row,facts):
    assert row["modeId"]==mode and row["modeVersion"]=="v1" and row["route"]=="standalone",row
    assert row["outcome"]=="win" and row["assisted"] is False,row
    if EXPECTED[mode]:assert row["score"]==EXPECTED[mode],row
    if mode=="world-anarchy":assert row["score"]==[facts["score"],0],row
    if mode=="director-cut":assert row["score"]==[sum(facts['visible_grades']),0],row
    if mode=="zoo-shift":assert str(row["score"][0]) in facts['recap'].replace(',',''),(row,facts)

def journey(cli,page,report,play=PLAY,check=verify):
    chosen=cli.modes.split(",")
    assert len(set(chosen))==len(chosen)
    report.setdefault('scope','Visible game controls and real timers. One driver operates both seats, including a cooperative camera opponent. Seed 0012 jump plan uses the visible meter. No terminal injections.')
    order=sorted(chosen,key=lambda m:['portal-arcade','director-cut','perspective-break','zoo-shift','game-mutation','windowball','camera-tag','world-anarchy'].index(m))
    assert not snap(page)['badges']
    page.locator('#controls').click()
    page.locator('#speed').select_option('4')
    page.locator('#apply-settings').click()
    rows=[]
    for i,mode in enumerate(order,1):
        report['active']=mode
        emit(cli.out/'journey.json',report)
        print('Playing',mode,now(),flush=True)
        fr=enter(page,mode)
        facts=play[mode](page,fr)
        state=wait(page,lambda s:s['resultCount']==i)
        row=state['results'][-1]
        rows.append(row)
        # Redacted game-only input track. Diagnostics can compare the first
        # divergent tick without saving browser storage or raw prompt text.
        film=page.evaluate("""id=>{
          const c=clipCache.get(id);
          if(!c)return null;
          return {pins:c.pins,attempt:c.attempt,setup:c.setup,actions:c.inputs,
             events:c.events,checkpoints:c.checkpoints.map(({tick,stateChecksum,eventChecksum})=>
             ({tick,stateChecksum,eventChecksum})),digest:c.checksum};
        }""",row['resultId'])
        if film:
            emit(cli.out/(mode+'-track.json'),film)
            # This is the recording from this test's new, empty offline profile.
            # No browser store, URLs or user-provided strings are exported.
            record=page.evaluate('id=>clipCache.get(id)',row['resultId'])
            assert record['checksum']==film['digest'] and record['attempt']==film['attempt']
            emit(cli.out/(mode+'-record.json'),record)
        report['modes'].append(dict(mode=mode,visible=facts,terminal=row,badges=state['badges'],
          film=row['resultId'] in state['clips'],replay_issue=state['clipIssue']))
        print(mode,row['score'],state['clipIssue'],flush=True)
        page.screenshot(path=cli.out/(mode+'-result.png'))
        check(mode,row,facts)
        assert state['profileRevision']==state['profileWrites']==state['durableWrites']==i
        assert len(set(x['runId'] for x in rows))==i
        assert state['badges']==sorted(order[:i]) and state['activeRunId'] is None
        assert state['history']==rows and row['resultId']=='result-'+row['runId']
        leave(page,mode)
        expect(page.locator('#achievement-count')).to_have_text(f'{i} / 8 badges')
    report.pop('active')
    page.reload()
    state=snap(page)
    assert state['resultCount']==0 and state['durableWrites']==0
    assert state['history']==rows and state['badges']==sorted(chosen)
    assert state['cosmetics']==(['circuit-frame'] if len(chosen)==8 else [])
    report['after_reload']={k:state[k] for k in ['badges','history','profileRevision','court','cosmetics','clips']}
    page.locator("#circuit-record summary").click()
    expect(page.locator('#result-list li')).to_have_count(len(chosen))
    page.screenshot(path=cli.out/'completed.png',full_page=True)
    report['playback']=[]
    for row in rows:
        report['watching']=row['modeId']
        item={'mode':row['modeId'],'observed':'not recorded'}
        report['playback'].append(item)
        run=row['runId']
        if row['resultId'] not in state['clips']:continue
        folder=cli.out/row['modeId']
        folder.mkdir(exist_ok=True)
        watched=['history','profileRevision','badges','cosmetics','resultCount','court',
            'durableWrites','journal','epoch','block']
        def proof():
            v=snap(page)
            return {k:v[k] for k in watched if k in v}
        item['before_watch']=proof()
        item['observed']=watch_saved(page,run,folder,timeout=65,require_match=False)
        item['after_watch']=proof()
        assert item['before_watch']==item['after_watch']
        emit(cli.out/'journey.json',report)
    report.pop('watching',None)
    assert all(isinstance(row['observed'],dict) and row['observed']['status']=='matched' and row['observed']['checks']>=2 for row in report['playback'])

if __name__=='__main__':
    cli=inputs()
    with session(cli,'journey') as (page,report):journey(cli,page,report)
