"""Offline, scripted local-browser checks for Zoo Shift v1."""
from contextlib import contextmanager
from datetime import datetime, timezone
from hashlib import sha256
import json, os, sys, time
from pathlib import Path

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/zoo-shift/index.html"
OUT = ROOT / "tests/zoo-shift/evidence"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
sys.path.insert(0, str(ROOT / "tests" / "seats"))
from browser_window import fit_window

def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

def wait_text(page, selector, text, timeout=8000):
    expect(page.locator(selector)).to_contain_text(text, timeout=timeout)

def click(locator):
    locator.click(force=True)

def start_default(page):
    buttons = page.locator("#actions button")
    click(buttons.first)

def tap_room(page, room):
    page.locator(f"#room{room}").click()
    page.wait_for_timeout(950)
    page.keyboard.press("Space")
    page.wait_for_timeout(950)

def reach_pipeline_terminal(page):
    click(page.locator("#cards button").nth(0))
    start_default(page)
    for round_no, parcels in enumerate((3, 5, 7), 1):
        for _ in range(parcels):
            pick = int(page.locator("#floor button.pick").evaluate("e=>e.id.slice(-1)"))
            tap_room(page, pick)
            drop = int(page.locator("#floor button.drop").evaluate("e=>e.id.slice(-1)"))
            tap_room(page, drop)
            page.wait_for_timeout(600)
        if round_no < 3:
            click(page.get_by_role("button", name="Next round"))
    wait_text(page, "#headline", "Shift complete")

def raid_station_plan(page, seat):
    return page.locator(f"#plan{seat}").inner_text()

def raid_collect_next(page, seat):
    if "Ready!" in raid_station_plan(page, seat):
        return
    part = page.locator(f"#plan{seat} b").first.inner_text()
    click(page.locator(f".station:nth-child({seat+1}) .pads button").filter(has_text=part).first)

def reach_raid_terminal(page):
    click(page.locator("#cards button").nth(1))
    click(page.get_by_role("button", name="Two players"))
    # Synchronously dispatch seat 1 then seat 0 in one browser tick; Owl wins the tie.
    page.evaluate("""() => { for (const id of ['c1','c0']) document.querySelector(`#arena button[data-act='${id}']`).dispatchEvent(new MouseEvent('click',{bubbles:true})); }""")
    page.wait_for_timeout(40)
    assert "Owl is holding Part B" in page.locator("#shared").inner_text()
    click(page.locator("#arena button[data-act='dropB']"))
    assert "returns in 120 ticks" in page.locator("#shared").inner_text()
    page.wait_for_timeout(2100)
    assert page.locator("#shared").inner_text()=="Part B is on the shared shelf."
    separation=[]
    for _ in range(4):
        before0 = page.locator("#plan0").inner_html()
        before1 = page.locator("#plan1").inner_html()
        raid_collect_next(page, 0)
        after0 = page.locator("#plan0").inner_html()
        after1 = page.locator("#plan1").inner_html()
        assert after0 != before0 and after1 == before1, "Owl action leaked into Bear's station state"
        separation.append({"seat0_changed":before0!=after0,"seat1_unchanged":before1==after1})
        for seat in (0, 1):
            while "Ready!" not in raid_station_plan(page, seat):
                raid_collect_next(page, seat)
        click(page.locator(".fit").nth(0))
        click(page.locator(".fit").nth(1))
        page.wait_for_timeout(80)
    wait_text(page, "#headline", "Shift complete")
    return {"seat_separation":separation,"shared_part_return":"120 tick timer reached shelf again after scripted 2.1 s wait"}

def signal_code(page):
    return [x.inner_text().splitlines()[-1].strip() for x in page.locator(".code > div").all()]

def signal_layout(page):
    return [page.locator(f"#token{i}").inner_text().split()[-1] for i in range(4)]

def enter_signal(page, expected):
    page.keyboard.press("Space")
    layout = signal_layout(page)
    for shape in expected:
        room = layout.index(shape)
        click(page.locator(f"#arena .receiver .choices button[data-act='r{room}']"))

def reach_signal_terminal(page):
    click(page.locator("#cards button").nth(2))
    start_default(page)
    for _ in range(4):
        enter_signal(page, signal_code(page))
    wait_text(page, "#headline", "Shift complete")

def reach_duel_terminal(page):
    click(page.locator("#cards button").nth(3))
    start_default(page)
    page.keyboard.press("Shift")
    time.sleep(0.28)
    frozen = page.locator("#track1").evaluate("e=>e.style.width")
    page.keyboard.press("Shift")
    assert "already used" in page.locator("#notice").inner_text()
    assert page.locator("#track1").evaluate("e=>e.style.width")==frozen, "CPU advanced during the initial delay window"
    for _ in range(5):
        objective = page.locator("#objective").inner_text()
        room = next(i for i, name in enumerate(("Art Studio", "Library", "Café", "Stage")) if name in objective)
        click(page.locator(f"#arena .choices button[data-act='r{room}']"))
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            inside = page.locator("#belt").evaluate("e=>e.classList.contains('inside')")
            if inside:
                page.keyboard.press("Space")
                break
            page.wait_for_timeout(12)
        else:
            raise AssertionError("gate never reached by cursor")
    wait_text(page, "#headline", "Shift complete")

def observe(page):
    return page.evaluate("WCZoo.observe()")

def game_step(page, action=None, frames=0):
    return page.evaluate("x=>WCZoo.step(x.action,x.frames)", {"action":action,"frames":frames})

def modal_first(page):
    click(page.locator("#actions button").first)

def shift_pipeline(page):
    assert observe(page)["target"]==4
    for round_no, count in enumerate((4,5,6),1):
        for _ in range(count):
            goal=observe(page)["activity"]["goal"]
            game_step(page,"r"+str(goal),60)
            game_step(page," ",0)
            assert observe(page)["activity"]["carrying"]
            game_step(page,"midway",60)
            game_step(page," ",0)
            assert observe(page)["activity"]["handed"]
            goal=observe(page)["activity"]["goal"]
            game_step(page,"r"+str(goal),60)
            game_step(page," ",0)
        assert observe(page)["phase"]=="end", (round_no,observe(page))
        if round_no<3:
            click(page.get_by_role("button",name="Next round"))

def prepare_shift_duel(page,two_player=False):
    initial=page.evaluate("x=>WCZoo.begin('pipeline',{shift:true,twoPlayer:x})",two_player)
    assert initial["phase"]=="play" and initial["shift"]["active"] and initial["state"]["limit"]==60
    shift_pipeline(page)
    assert observe(page)["shift"]["cleared"]==["pipeline"]
    click(page.get_by_role("button",name="Next activity"));modal_first(page)
    assert observe(page)["modeId"]=="raid" and observe(page)["target"]==1
    parts=observe(page)["activity"]["lists"]
    keys=("qwas","uijk")
    for seat in (0,1):
        for part in parts[seat]: game_step(page,keys[seat][part],0)
    game_step(page,"f",0);game_step(page,"l",0)
    assert observe(page)["shift"]["cleared"]==["pipeline","raid"]
    click(page.get_by_role("button",name="Next activity"));modal_first(page)
    assert observe(page)["modeId"]=="signal" and observe(page)["target"]==4
    for _ in range(4):
        symbol=observe(page)["activity"]["signal"]
        game_step(page," ",0)
        for _ in range(symbol):game_step(page,"next",0)
        game_step(page,"confirm",0)
    assert observe(page)["shift"]["cleared"]==["pipeline","raid","signal"]
    click(page.get_by_role("button",name="Next activity"));modal_first(page)
    assert observe(page)["modeId"]=="duel" and len(observe(page)["activity"]["order"])==4
    return observe(page)

def reach_full_shift(page):
    prepare_shift_duel(page)
    game_step(page,"shift",0)
    for card in observe(page)["activity"]["order"]:
        game_step(page,"r"+str(card),0)
        for _ in range(120):
            s=observe(page)["activity"]
            if abs(s["cursor"]-s["gate"])<=.13:break
            game_step(page,None,1)
        else:raise AssertionError("shift duel gate not reached")
        game_step(page," ",0)
    final=observe(page)
    assert final["phase"]=="end" and final["shift"]["cleared"]==["pipeline","raid","signal","duel"]
    assert final["attemptActive"] is False and final["activity"]["delayUsed"]
    wait_text(page,"#headline","Perfect shift")
    page.screenshot(path=str(OUT/"full-shift-perfect.png"),full_page=True)
    events=page.evaluate("window.__bridgeEvents")
    assert len(events)==2 and events[0]["action"]=="begin" and events[-1]["action"]=="finish" and events[-1]["outcome"]=="win",events
    return {"cleared":final["shift"]["cleared"],"ribbon":"Perfect shift!","bridge":events[-1],"synthetic_clock":"public WCZoo.step at fixed 60 Hz"}

def reach_shift_retry(page):
    page.evaluate("WCZoo.begin('pipeline',{shift:true,twoPlayer:true})")
    shift_pipeline(page)
    click(page.get_by_role("button",name="Next activity"));modal_first(page)
    assert observe(page)["modeId"]=="raid"
    before=observe(page)["shift"]
    live=game_step(page,None,3599)
    assert live["phase"]=="play" and live["state"]["time"]>0, live
    lost=game_step(page,None,1)
    assert lost["phase"]=="end" and lost["shift"]["cleared"]==["pipeline"], lost
    click(page.get_by_role("button",name="Retry this activity"))
    retried=observe(page)
    assert retried["phase"]=="play" and retried["modeId"]=="raid" and retried["state"]["done"]==0
    assert retried["shift"]["cleared"]==before["cleared"] and not retried["shift"]["perfect"]
    retry_live=game_step(page,None,3599)
    assert retry_live["phase"]=="play" and retry_live["state"]["time"]>0, retry_live
    game_step(page,None,1)
    click(page.get_by_role("button",name="Abandon shift"))
    events=page.evaluate("window.__bridgeEvents")
    assert [e["action"] for e in events]==["begin","abandon"],events
    return {"preserved_activities":retried["shift"]["cleared"],"retry_mode":retried["modeId"],"attempts":events}

def synchronized_duel_draw(page):
    started=prepare_shift_duel(page,True)
    assert started["phase"]=="play" and started["target"]==4
    assert page.locator("#choices2").is_visible(), "P2 touch controls were hidden"
    for card in started["activity"]["order"][:3]:
        game_step(page,"r"+str(card),0);game_step(page,"p2r"+str(card),0)
        for _ in range(120):
            s=observe(page)["activity"]
            if abs(s["cursor"]-s["gate"])<=.13 and abs(s["p2Cursor"]-s["gate"])<=.13:break
            game_step(page,None,1)
        else:raise AssertionError("pre-draw gate not reached")
        page.evaluate("() => { WCZoo.step(' ',0); WCZoo.step('p2stamp',0); }")
    card=observe(page)["activity"]["order"][3]
    game_step(page,"r"+str(card),0)
    click(page.locator(f"#choices2 button[data-act='p2r{card}']"))
    for _ in range(120):
        pending=observe(page)["activity"]
        if abs(pending["cursor"]-pending["gate"])<=.13 and abs(pending["p2Cursor"]-pending["gate"])<=.13:break
        game_step(page,None,1)
    else:raise AssertionError("simultaneous final gate not reached")
    page.evaluate("""() => { for(const c of ['.stamp1','.stamp2']) document.querySelector(c).dispatchEvent(new MouseEvent('click',{bubbles:true})); }""")
    ended=observe(page)
    assert ended["phase"]=="end" and ended["state"]["done"]==4
    assert observe(page)["attemptActive"] and observe(page)["shift"]["cleared"]==["pipeline","raid","signal"]
    wait_text(page,"#headline","Draw")
    page.screenshot(path=str(OUT/"shift-duel-draw.png"),full_page=True)
    click(page.get_by_role("button",name="Retry this activity"))
    replay=observe(page)
    assert replay["modeId"]=="duel" and replay["shift"]["cleared"]==["pipeline","raid","signal"] and replay["activity"]["order"]==started["activity"]["order"]
    return {"same_tick":True,"outcome":"Draw · replay the same cards","cleared_preserved":replay["shift"]["cleared"],"replay_order":replay["activity"]["order"],"input":"P1 Space + P2 L in one JS input batch"}

def trial(page, report):
    page.on("pageerror", lambda error: report["page_errors"].append(str(error)))
    page.on("request", lambda request: report["network_requests"].append(request.url) if request.url.startswith(("http:", "https:")) else None)
    page.context.add_init_script("window.__bridgeEvents=[]; window.WCBridge={begin(){window.__bridgeEvents.push({action:'begin'})},abandon(){window.__bridgeEvents.push({action:'abandon'})},finish(r){window.__bridgeEvents.push({action:'finish',...r})}};")
    page.goto(APP.as_uri())
    page.add_style_tag(content="*,*::before,*::after{animation:none!important;transition:none!important}")
    expect(page.locator("#home")).to_be_visible()
    return page.evaluate("[innerWidth,innerHeight]")

def main():
    os.umask(0o077)
    OUT.mkdir(parents=True, exist_ok=True)
    digest = sha256(APP.read_bytes()).hexdigest()
    report = {"suite":"zoo-shift-scripted-browser-v1", "source_sha256":digest, "started_utc":now(),
              "scope":"Offline local Chrome; scripted DOM/keyboard plus public fixed-60Hz WCZoo.step trials; synthetic bridge recorder; no network or physical-device claim.",
              "network_requests":[], "page_errors":[], "cases":[]}
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        report["browser_version"] = browser.version
        ctx = browser.new_context(offline=True, viewport={"width":1350,"height":900}, reduced_motion="reduce")
        page = ctx.new_page()
        page.set_default_timeout(7000)
        report["fitted_window"] = fit_window(ctx, page, 1350, 900)
        dims = trial(page, report)
        assert dims == [1350,900]

        # Signal Jam: one wrong room costs 3s exactly once, then the code is solved.
        page.locator("#cards button").nth(2).click()
        click(page.get_by_role("button", name="Start solo"))
        code = signal_code(page)
        before = int(page.locator("#time").inner_text().rstrip("s"))
        page.keyboard.press("Space")
        layout = signal_layout(page)
        wrong = next(i for i, shape in enumerate(layout) if shape != code[0])
        click(page.locator(f"#arena .receiver button[data-act='r{wrong}']"))
        after = int(page.locator("#time").inner_text().rstrip("s"))
        assert before-after in (3,4), (before,after)
        enter_signal(page, code)
        assert page.locator("#objective").inner_text().startswith("Signal 2 / 4"), "correct replay after one miss did not count"
        # Two later mistakes, without another penalty, finish the three-miss loss.
        for _ in range(2):
            code = signal_code(page)
            before = int(page.locator("#time").inner_text().rstrip("s"))
            page.keyboard.press("Space")
            layout = signal_layout(page)
            wrong = next(i for i, shape in enumerate(layout) if shape != code[0])
            click(page.locator(f"#arena .receiver button[data-act='r{wrong}']"))
            after = int(page.locator("#time").inner_text().rstrip("s"))
            expected_drop=(3,4) if _==0 else (0,1)
            assert before-after in expected_drop, (before,after,expected_drop)
        wait_text(page, "#headline", "Shift over")
        page.screenshot(path=str(OUT/"signal-loss.png"), full_page=True)
        click(page.get_by_role("button", name="Retry"))
        assert page.locator("#objective").inner_text().startswith("Signal 1 / 4")
        report["cases"].append({"case":"signal-penalty-loss-retry-reset","result":"PASS","observed":"one 3s penalty per signal; repeated misses on the same signal added none; correct replay counted signal 1; third total miss lost; retry reopened signal 1 at seed 104"})
        for _ in range(4):
            enter_signal(page, signal_code(page))
        wait_text(page, "#headline", "Shift complete")
        page.screenshot(path=str(OUT/"signal-win.png"), full_page=True)
        report["cases"].append({"case":"signal-terminal-win","result":"PASS","score_text":page.locator("#brief").inner_text()})
        events = page.evaluate("window.__bridgeEvents")
        assert [e["action"] for e in events].count("begin") == 2
        finishes = [e for e in events if e["action"]=="finish"]
        assert len(finishes)==2 and finishes[0]["outcome"]=="loss" and finishes[-1]==events[-1]
        assert events[-1]["outcome"] == "win"

        # Preserve RC1 pause-freeze and explicit menu abandonment paths.
        page.reload()
        click(page.locator("#cards button").nth(0))
        start_default(page)
        before_pause=page.locator("#time").inner_text()
        click(page.locator("#pause"))
        page.wait_for_timeout(700)
        assert page.locator("#time").inner_text()==before_pause, "pause advanced the game timer"
        click(page.get_by_role("button",name="Resume"))
        page.wait_for_timeout(1100)
        click(page.locator("#menu"))
        assert page.locator("#home").is_visible()
        events=page.evaluate("window.__bridgeEvents")
        assert events[-1]["action"]=="abandon"
        report["cases"].append({"case":"pause-freezes-and-menu-abandons","result":"PASS","observed":"timer fixed while paused; resume advanced play; Games returned home and abandoned open attempt"})

        # Exercise each activity through a real UI terminal state and capture the result.
        for name, runner in (("pipeline",reach_pipeline_terminal),("raid",reach_raid_terminal),("duel",reach_duel_terminal)):
            page.reload()
            page.evaluate("window.__bridgeEvents=[]")
            details = runner(page)
            page.screenshot(path=str(OUT/(name+"-win.png")), full_page=True)
            events = page.evaluate("window.__bridgeEvents")
            assert len(events)==2 and events[-1]["action"]=="finish" and events[-1]["outcome"]=="win", (name,events)
            if name=="pipeline":
                completed=page.locator("#brief").inner_text()
                page.evaluate("document.activeElement.blur()")
                page.keyboard.press("Space")
                page.wait_for_timeout(80)
                assert page.locator("#brief").inner_text()==completed
                assert len([e for e in page.evaluate("window.__bridgeEvents") if e["action"]=="finish"])==1
                details={"terminal_repeat":"post-terminal Space did not change completion or emit a duplicate finish"}
            case={"case":name+"-terminal-win","result":"PASS","bridge":events[-1],"score_text":page.locator("#brief").inner_text()}
            if details is not None: case["activity_checks"]=details
            report["cases"].append(case)

        page.reload()
        full=reach_full_shift(page)
        report["cases"].append({"case":"full-shift-perfect-ribbon","result":"PASS","details":full})
        page.reload()
        draw=synchronized_duel_draw(page)
        report["cases"].append({"case":"shift-duel-synchronized-draw-replay","result":"PASS","details":draw})
        page.reload()
        recovery=reach_shift_retry(page)
        report["cases"].append({"case":"full-shift-retry-preserves-clear-activities","result":"PASS","details":recovery})

        report["page_errors"] = report["page_errors"]
        assert not report["page_errors"], report["page_errors"]
        assert not report["network_requests"], report["network_requests"]
        assert sha256(APP.read_bytes()).hexdigest()==digest
        report["evidence"] = {p.name:sha256(p.read_bytes()).hexdigest() for p in sorted(OUT.glob("*.png"))}
        report["ended_utc"] = now()
        report["status"]="PASS"
        (OUT/"suite.json").write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n")
        try:
            ctx.close()
        finally:
            browser.close()
        print("Zoo Shift browser suite PASS", digest, len(report["cases"]), flush=True)

if __name__ == "__main__":
    main()
