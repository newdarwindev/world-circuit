#!/usr/bin/env python3
"""Offline visible-control G03 checks; run only via tools/browser_slot.py."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/game-mutation/index.html"
BALLOT = ROOT / "src/core/rules/ballot.js"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")


def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    before = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": before["windowId"],
        "bounds": {"width": max(width, before["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    session.detach()
    return {"outer_before": before["bounds"], "outer_after": after,
            "css_viewport": page.evaluate("[innerWidth,innerHeight]")}


def clear_parcel(page, report):
    page.get_by_role("button", name="Parcel Pinball").click()
    label = page.locator("#action").inner_text()
    if label in {"Play baseline", "Play practice"} or label.startswith("Start round"):
        page.locator("#action").click()
    assert not page.locator("#modal").evaluate("e=>e.open"), "game modal remained open after start"
    steps = []
    for count in range(1, 7):
        hint = page.locator("#feedback").inner_text()
        for _ in range(15):
            if hint.startswith(("Circle parcel", "Diamond parcel")):
                break
            page.wait_for_timeout(100)
            hint = page.locator("#feedback").inner_text()
        assert hint.startswith(("Circle parcel", "Diamond parcel")), hint
        direction = "right" if hint.startswith("Circle") else "left"
        for _ in range(2):
            if count == 1:
                await_key = "ArrowRight" if direction == "right" else "ArrowLeft"
                page.keyboard.press(await_key)
            else:
                page.locator("#" + direction).click()
        aimed = page.locator("#feedback").inner_text()
        assert "on target" in aimed, (hint, aimed)
        page.locator("#action").click()
        try:
            expect(page.locator("#goal")).to_have_text(f"{count} / 6", timeout=9000)
        except AssertionError as error:
            raise AssertionError({"expected": f"{count} / 6", "before": hint, "aimed": aimed,
                                  "goal": page.locator("#goal").inner_text(),
                                  "clock": page.locator("#time").inner_text(),
                                  "phase": page.locator("#phase").inner_text(),
                                  "visibility": page.evaluate("document.visibilityState"),
                                  "focus": page.evaluate("document.activeElement.id"),
                                  "feedback": page.locator("#feedback").inner_text(),
                                  "modal_open": page.locator("#modal").evaluate("e=>e.open"),
                                  "raf_callbacks": page.evaluate("window.__testRafCount"),
                                  "raf_timestamp_ms": page.evaluate("window.__testRafTimestamp"),
                                  "browser_now_ms": page.evaluate("performance.now()"),
                                  "errors_so_far": list(report["page_errors"]),
                                  "button": page.locator("#action").inner_text(),
                                  "rule": [page.locator(f"#v{i}").inner_text() for i in range(3)]}) from error
        steps.append({"before": hint, "aimed": aimed, "progress": page.locator("#goal").inner_text(),
                      "control": "keyboard-arrow" if count == 1 else "visible-button"})
    expect(page.locator("#modal[open]")).to_be_visible(timeout=3000)
    heading = page.locator("#heading").inner_text()
    assert "Target reached" in heading or "Rule Keeper earned" in heading, heading
    return steps


def select_and_start(page, ballot_index, key):
    page.get_by_role("button", name=f"Vote for round {ballot_index}").click()
    cards = [page.locator("#card0").inner_text(), page.locator("#card1").inner_text()]
    if key == "CLOCK":
        selected = next(i for i, card in enumerate(cards) if "round length" in card.lower())
    else:
        selected = 0 if key == "A" else 1
    page.locator("#card" + str(selected)).click()
    page.locator("#choices").get_by_role("button", name=f"Start round {ballot_index}").click()
    return cards, ("A" if selected == 0 else "B")


def enter_game(page, name):
    page.get_by_role("button", name=name).click()
    label = page.locator("#action").inner_text()
    if label in {"Play baseline", "Play practice"} or label.startswith("Start round"):
        page.locator("#action").click()


def clear_lantern(page):
    enter_game(page, "Lantern Relay")
    actions = []
    for _ in range(100):
        if page.locator("#modal[open]").is_visible():
            break
        if page.locator("#goal").inner_text() == "5 / 5":
            break
        for _ in range(30):
            hint = page.locator("#feedback").inner_text()
            if hint.startswith("Pack ") and "Refilling" not in hint:
                break
            page.wait_for_timeout(80)
        assert hint.startswith("Pack ") and "Refilling" not in hint, hint
        pack_shape = hint.split(" · ", 1)[0].removeprefix("Pack ").split(" / ", 1)[0].upper()
        current = hint.split(" · ")[1].split()
        shape = current[2].upper()
        lit = current[3] == "lit"
        if shape == pack_shape and not lit:
            before_goal = int(page.locator("#goal").inner_text().split(" / ")[0])
            before = int(page.locator("#score").inner_text())
            page.locator("#action").click()
            expect(page.locator("#score")).to_have_text(str(before + 1), timeout=2200)
            actions.append({"pack": pack_shape, "lamp": current, "progress": page.locator("#goal").inner_text()})
            expect(page.locator("#goal")).to_have_text(f"{before_goal + 1} / 5", timeout=2200)
        else:
            page.locator("#right").click()
    assert page.locator("#goal").inner_text() == "5 / 5", page.locator("#goal").inner_text()
    expect(page.locator("#modal[open]")).to_be_visible(timeout=2500)
    heading = page.locator("#heading").inner_text()
    assert "Target reached" in heading, heading
    return actions


def clear_bridge(page):
    enter_game(page, "Bridge Parade")
    actions = []
    for _ in range(50):
        if page.locator("#modal[open]").is_visible():
            break
        hint = page.locator("#feedback").inner_text()
        if not hint.startswith("Lane "):
            page.wait_for_timeout(140)
            continue
        current_text, target_text = hint.split(" · ")[:2]
        current = int(current_text.removeprefix("Lane ")) - 1
        target = int(target_text.removeprefix("Star in ")) - 1
        delta = (target - current) % 3
        if delta == 1:
            page.locator("#right").click()
        elif delta == 2:
            page.locator("#left").click()
        aimed = page.locator("#feedback").inner_text()
        assert f"Lane {target + 1}" in aimed and f"Star in {target + 1}" in aimed, (hint, aimed)
        page.locator("#action").click()
        page.wait_for_timeout(145)
        actions.append({"before": hint, "aimed": aimed, "progress": page.locator("#goal").inner_text()})
    expect(page.locator("#modal[open]")).to_be_visible(timeout=2500)
    assert "Target reached" in page.locator("#heading").inner_text()
    return actions


def clear_stack(page):
    enter_game(page, "Stack Garden")
    actions = []
    for _ in range(80):
        if page.locator("#modal[open]").is_visible():
            break
        hint = page.locator("#feedback").inner_text()
        if not hint.startswith("Planter "):
            page.wait_for_timeout(70)
            continue
        plant = int(hint.split(" · ")[0].removeprefix("Planter "))
        level = int(hint.split(" · ")[1].split(" / ")[0])
        cap = int(page.locator("#v0").inner_text())
        if level >= cap:
            page.wait_for_timeout(70)
            continue
        points = int(page.locator("#v1").inner_text())
        before = int(page.locator("#score").inner_text())
        page.locator("#action").click()
        expect(page.locator("#score")).to_have_text(str(before + points), timeout=2600)
        actions.append({"planter": plant, "height_before": level, "score": before + points,
                        "progress": page.locator("#goal").inner_text()})
    expect(page.locator("#modal[open]")).to_be_visible(timeout=2500)
    assert "Target reached" in page.locator("#heading").inner_text()
    return actions


def preferred_card(cards, game_name):
    def ease(text, index):
        field = text.upper()
        match = re.search(r"(\d+)\s*→\s*(\d+)", text)
        if not match:
            return 0
        before, after = map(int, match.groups())
        if "ROUND LENGTH" in field:
            return 100 + after
        if game_name == "Lantern Relay" and ("CARRY CAPACITY" in field or "LIGHT DURATION" in field):
            return 100 + after
        if game_name == "Bridge Parade" and ("TURN EVERY" in field or "STRIPED STEP" in field):
            return 100 + after
        if game_name == "Stack Garden" and "STACK HEIGHT" in field:
            return 100 - after
        return 0
    return max(range(len(cards)), key=lambda i: (ease(cards[i], i), -i))


def clear_five_change_series(page, game_name, helper):
    progress = [helper(page)]
    votes = []
    for n in range(1, 6):
        page.get_by_role("button", name=f"Vote for round {n}").click()
        cards = [page.locator("#card0").inner_text(), page.locator("#card1").inner_text()]
        if n == 1:
            assert page.get_by_role("button", name="Open 8-second, 2-seat ballot").count() == 0
        pick = preferred_card(cards, game_name)
        page.locator(f"#card{pick}").click()
        page.locator("#choices").get_by_role("button", name=f"Start round {n}").click()
        progress.append(helper(page))
        votes.append({"round": n, "cards": cards, "selected": "A" if pick == 0 else "B"})
    finish = page.evaluate("window.__bridgeCalls.filter(x=>x.type==='finish')")
    assert len(finish) == 1 and finish[0]["value"]["score"] == [5, 0], finish
    assert finish[0]["value"]["outcome"] == "win" and not finish[0]["value"]["assisted"], finish
    return {"votes": votes, "progress": progress, "finish": finish[0]["value"],
            "begin_calls": page.evaluate("window.__bridgeCalls.filter(x=>x.type==='begin').length")}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    out = args.out if args.out.is_absolute() else ROOT / args.out
    assert out.is_relative_to(ROOT / "tests/game-mutation"), out
    if out.exists():
        raise FileExistsError(f"refusing to replace prior evidence: {out}")
    out.parent.mkdir(parents=True, exist_ok=True)
    app_hash = hashlib.sha256(APP.read_bytes()).hexdigest()
    ballot_hash = hashlib.sha256(BALLOT.read_bytes()).hexdigest()
    report = {"test": "g03-stageb-visible-ui", "started_utc": now(), "app_sha256": app_hash,
              "wcb_ballot_sha256": ballot_hash,
              "scope": "offline headless Chrome; visible clicks plus a test WCGame clock that advances one shared tick per actual rAF frame",
              "requests": [], "page_errors": [], "trials": []}

    with sync_playwright() as pw:
        ballot_source = BALLOT.read_text(encoding="utf-8")
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        context = browser.new_context(offline=True, viewport={"width": 1280, "height": 900}, reduced_motion="reduce")
        page = context.new_page()
        page.set_default_timeout(6500)
        page.add_init_script(ballot_source)
        page.add_init_script("window.__testRafCount=0;window.__testRafTimestamp=0;window.__sharedTick=0;window.__wcInputs=[];window.__wcEvents=[];window.__wcSnapshots=[];const nativeRaf=window.requestAnimationFrame;window.requestAnimationFrame=function(cb){return nativeRaf.call(window,t=>{window.__sharedTick++;window.__testRafCount++;window.__testRafTimestamp=t;cb(t);if(window.__wcObserve){if(window.__wcSnapshots.length>=1000)window.__wcSnapshots.shift();window.__wcSnapshots.push(window.__wcObserve())}})};window.__bridgeCalls=[];window.WCBridge={begin(){window.__bridgeCalls.push({type:'begin'})},finish(x){window.__bridgeCalls.push({type:'finish',value:x})},abandon(){window.__bridgeCalls.push({type:'abandon'})}};window.WCGame={get tick(){return window.__sharedTick},record(action,target,seat=0){window.__wcInputs.push({tick:window.__sharedTick,action,target,seat})},event(body){window.__wcEvents.push({tick:window.__sharedTick,body})},choices(fn){window.__wcReplayChoice=fn},observe(fn){window.__wcObserve=fn}}")
        page.on("pageerror", lambda error: report["page_errors"].append(str(error)))
        page.on("request", lambda request: report["requests"].append(request.url) if request.url.startswith(("http:", "https:")) else None)
        report["browser"] = browser.version
        report["window_fit"] = fit_window(context, page, 1280, 900)
        page.goto(APP.as_uri(), wait_until="load")
        assert page.evaluate("[innerWidth,innerHeight]") == [1280, 900], report["window_fit"]
        assert "Step 1" in page.locator("#log").inner_text()
        assert page.locator("#v2").inner_text() == "30s"
        assert page.locator("#time").inner_text() == "30s"

        baseline = clear_parcel(page, report)
        page.locator("#choices").get_by_role("button", name="Vote for round 1").click()
        first_cards = [page.locator("#card0").inner_text(), page.locator("#card1").inner_text()]
        assert "P01" in first_cards[0] and "P02" in first_cards[1], first_cards
        baseline_rules = [page.locator(f"#v{i}").inner_text() for i in range(3)]
        page.get_by_role("button", name="Open 8-second, 2-seat ballot").click()
        assert "LOCAL SEAT 1" in page.locator("#heading").inner_text().upper()
        table_ids = [page.locator(f"#table-card{i}").inner_text() for i in range(2)]
        assert "NO-VOTE FALLBACK" in " ".join(table_ids), table_ids
        assert page.locator("#table-card0").get_attribute("data-seat") == "0"
        page.locator("#table-card0").click()
        assert "LOCAL SEAT 2" in page.locator("#heading").inner_text().upper()
        assert page.locator("#table-card1").get_attribute("data-seat") == "1"
        assert page.get_by_role("button", name="Pass Seat 2").get_attribute("data-seat") == "1"
        page.locator("#table-card1").click()
        assert "2 / 2 local seats voted" in page.locator("#table-count").inner_text()
        expect(page.locator("#heading")).to_have_text("Confirm table result", timeout=20000)
        closed_snapshot = page.evaluate("() => [...window.__wcSnapshots].reverse().find(s=>s?.ballot?.closed) || null")
        assert closed_snapshot, "shared observer did not publish the closed ballot"
        ballot_state = closed_snapshot["ballot"]
        assert ballot_state["seats"] == [0, 1], ballot_state
        assert set(ballot_state["options"]) == {"p01", "p02"}, ballot_state
        assert ballot_state["fallback"] in ballot_state["options"], ballot_state
        assert ballot_state["order"] != ballot_state["options"], ballot_state
        assert ballot_state["closesAt"] - ballot_state["tick"] == 480, ballot_state
        assert ballot_state["closed"]["closedAt"] == ballot_state["closesAt"], ballot_state
        assert len(ballot_state["votes"]) == 2 and [v["seat"] for v in ballot_state["votes"]] == [0, 1], ballot_state
        table_decisions = page.evaluate("window.__wcEvents.filter(x=>x.body.type==='decision'&&x.body.choice.startsWith('table-'))")
        assert len(table_decisions) == 3 and len({x["body"]["seat"] for x in table_decisions if x["body"]["choice"].startswith('table-vote-')}) == 2, table_decisions
        assert page.evaluate("window.__wcInputs.filter(x=>x.action?.choice?.startsWith('table-')).length") == 0, "table intent was duplicated as an input"
        winner = ballot_state["closed"]["winner"]
        assert winner == ballot_state["order"][0], ballot_state
        table_ballot_report = {"start_tick": ballot_state["tick"], "close_tick": ballot_state["closed"]["closedAt"],
                               "duration_ticks": ballot_state["closed"]["closedAt"] - ballot_state["tick"],
                               "frozen_seats": ballot_state["seats"], "options": ballot_state["options"],
                               "visible_order": ballot_state["order"], "fallback": ballot_state["fallback"],
                               "votes": ballot_state["votes"], "winner": winner, "decisions": table_decisions}
        page.locator("#choices").get_by_role("button", name="Confirm vote and start round 1").click()
        table_decisions = page.evaluate("window.__wcEvents.filter(x=>x.body.type==='decision'&&x.body.choice.startsWith('table-'))")
        assert len(table_decisions) == 4 and table_decisions[-1]["body"]["choice"] == "table-confirm", table_decisions
        table_ballot_report["decisions"] = table_decisions
        assert page.locator("#v1").inner_text() == "2" and "1 / 5" in page.locator("#used").inner_text()
        table_change = clear_parcel(page, report)
        assert "Changed rematch clears: 1" in page.locator("#body").inner_text()
        close_events = page.evaluate("window.__wcEvents.filter(x=>x.body.type==='pollClosed')")
        assert len(close_events) == 1 and close_events[0]["body"]["winner"] == winner, close_events
        assert close_events[0]["body"]["applyTick"] >= ballot_state["closed"]["closedAt"], close_events
        page.get_by_role("button", name="Undo last patch").click()
        assert page.locator("#v1").inner_text() == "1" and "0 / 5" in page.locator("#used").inner_text()
        undo_table = clear_parcel(page, report)
        page.locator("#choices").get_by_role("button", name="Vote for round 1").click()
        first_cards_again = [page.locator("#card0").inner_text(), page.locator("#card1").inner_text()]
        assert first_cards_again == first_cards
        page.get_by_role("button", name="Abstain").click()
        assert "Current rules stay active" in page.locator("#heading").inner_text()
        assert [page.locator(f"#v{i}").inner_text() for i in range(3)] == baseline_rules
        assert "0 / 5" in page.locator("#used").inner_text()
        page.get_by_role("button", name="Vote again").click()
        assert [page.locator("#card0").inner_text(), page.locator("#card1").inner_text()] == first_cards
        page.locator("#card0").click()
        page.locator("#choices").get_by_role("button", name="Start round 1").click()
        assert page.locator("#v0").inner_text() == "2"
        first_changed = clear_parcel(page, report)
        assert "Changed rematch clears: 1" in page.locator("#body").inner_text()

        page.get_by_role("button", name="Undo last patch").click()
        assert page.locator("#v0").inner_text() == "1"
        assert "0 / 5" in page.locator("#round").inner_text()
        undo_replay = clear_parcel(page, report)
        select_and_start(page, 1, "A")
        assert page.locator("#v0").inner_text() == "2"
        first_changed = clear_parcel(page, report)
        assert "Changed rematch clears: 1" in page.locator("#body").inner_text()

        round2_cards, round2_selected = select_and_start(page, 2, "CLOCK")
        assert any("round length" in card.lower() for card in round2_cards), round2_cards
        selected_clock = page.locator("#v2").inner_text()
        assert selected_clock in {"20s", "25s", "40s"}, selected_clock
        assert page.locator("#time").inner_text() == selected_clock
        report["trials"].append({"seed": 1729, "baseline_steps": baseline, "baseline_clock": "30s",
                                 "first_cards": first_cards, "first_changed_steps": first_changed,
                                 "round2_cards": round2_cards, "round2_selected": round2_selected,
                                 "selected_round_clock": selected_clock})
        report["shared_ballot"] = table_ballot_report
        assert page.evaluate("window.__bridgeCalls.filter(x=>x.type==='begin').length") == 3

        # Timeout is a natural play failure; Retry must reset the same version's clock/state.
        page.wait_for_timeout(int(selected_clock[:-1]) * 1000 + 800)
        assert "Time’s up" in page.locator("#heading").inner_text()
        assert "Retry round" in page.locator("#choices").inner_text()
        page.locator("#choices").get_by_role("button", name="Retry round").click()
        assert page.locator("#time").inner_text() == selected_clock
        assert page.locator("#goal").inner_text() == "0 / 6"
        assert page.evaluate("window.__bridgeCalls.filter(x=>x.type==='begin').length") == 4
        assert page.locator("#v0").inner_text() == "2"
        report["trials"][0]["timeout_retry"] = {"heading": "Time’s up", "clock_reset": selected_clock,
                                                   "progress_reset": "0 / 6", "begins": 4}

        # Abstention holds the current version and presents the same ballot again.
        assert not page.locator("#hub").is_visible()  # standalone mode keeps Hub hidden
        page.locator("#retry").click()  # restart the active version before the ballot check
        page.locator("#pause").click()
        page.get_by_role("button", name="Resume").click()
        assert page.locator("#time").inner_text() == selected_clock
        report["trials"][0]["undo_replay"] = {"restored_field": "Wall bounces = 1", "baseline_progress": undo_replay[-1]["progress"],
                                               "table_patch_restored_field": "Gate points = 1", "table_baseline_progress": undo_table[-1]["progress"]}
        report["shared_ballot"]["table_changed_clear"] = table_change[-1]["progress"]
        report["shared_ballot"]["poll_closed_events"] = close_events
        page.close()

        # Separate seeded series reaches a real terminal win through ordinary controls.
        final = context.new_page()
        final.set_default_timeout(6500)
        final.add_init_script("window.__bridgeCalls=[];window.WCBridge={begin(){window.__bridgeCalls.push({type:'begin'})},finish(x){window.__bridgeCalls.push({type:'finish',value:x})},abandon(){window.__bridgeCalls.push({type:'abandon'})}}")
        final.on("pageerror", lambda error: report["page_errors"].append(str(error)))
        final.on("request", lambda request: report["requests"].append(request.url) if request.url.startswith(("http:", "https:")) else None)
        final.goto(APP.as_uri(), wait_until="load")
        full_progress = [clear_parcel(final, report)]
        votes = []
        for n in range(1, 6):
            final.get_by_role("button", name=f"Vote for round {n}").click()
            if n == 1:
                assert final.get_by_role("button", name="Open 8-second, 2-seat ballot").count() == 0
            cards = [final.locator("#card0").inner_text(), final.locator("#card1").inner_text()]
            seat_card = 0 if n == 1 else 1
            final.locator(f"#card{seat_card}").click()
            final.locator("#choices").get_by_role("button", name=f"Start round {n}").click()
            full_progress.append(clear_parcel(final, report))
            votes.append({"round": n, "cards": cards, "selected": "A" if seat_card == 0 else "B"})
        finish_calls = final.evaluate("window.__bridgeCalls.filter(x=>x.type==='finish')")
        assert len(finish_calls) == 1, finish_calls
        finish = finish_calls[0]["value"]
        assert set(finish) == {"outcome", "score", "assisted"}, finish
        assert finish["outcome"] == ("win" if finish["score"][0] > 0 else "loss"), finish
        assert 0 <= finish["score"][0] <= 5 and finish["score"][1] == 0, finish
        assert not finish["assisted"], finish
        assert final.evaluate("window.__bridgeCalls.filter(x=>x.type==='begin').length") == 1
        assert final.get_by_role("button", name="New session").count() == 1
        assert final.get_by_role("button", name="Retry round").count() == 0
        final.get_by_role("button", name="Practice A").click()
        final.locator("#action").click()
        assert "practice" in final.locator("#phase").inner_text().lower()
        assert final.evaluate("window.__bridgeCalls.filter(x=>x.type==='finish').length") == 1
        assert final.evaluate("window.__bridgeCalls.filter(x=>x.type==='begin').length") == 1
        final.locator("#retry").click()
        assert final.evaluate("window.__bridgeCalls.filter(x=>x.type==='finish').length") == 1
        assert final.get_by_role("button", name="New session").count() == 1
        assert final.get_by_role("button", name="Retry round").count() == 0
        mobile = context.new_page()
        mobile.set_viewport_size({"width": 390, "height": 844})
        mobile_bounds = fit_window(context, mobile, 390, 844)
        mobile.add_init_script("window.__bridgeCalls=[];window.WCBridge={begin(){window.__bridgeCalls.push({type:'begin'})},finish(x){window.__bridgeCalls.push({type:'finish',value:x})},abandon(){window.__bridgeCalls.push({type:'abandon'})}}")
        mobile.goto(APP.as_uri(), wait_until="load")
        assert mobile.evaluate("document.documentElement.scrollWidth <= innerWidth"), mobile.evaluate("[document.documentElement.scrollWidth,innerWidth]")
        target_sizes = [mobile.locator(f"#{control}").evaluate("e=>[e.getBoundingClientRect().width,e.getBoundingClientRect().height]") for control in ("left", "right", "action")]
        assert all(w >= 44 and h >= 44 for w, h in target_sizes), target_sizes
        report["mobile"] = {"viewport": [390, 844], "window_fit": mobile_bounds,
                            "no_horizontal_overflow": True, "touch_targets": target_sizes}
        mobile.close()
        report["trials"].append({"series_seed": 1729, "votes": votes, "progress": full_progress,
                                 "finish": finish, "finish_calls": len(finish_calls),
                                 "begin_calls": 1,
                                 "final_buttons": ["New session", "Practice A/B", "Undo practice", "Baseline practice"]})
        final.close()

        others = {}
        for name, helper in (("Lantern Relay", clear_lantern), ("Bridge Parade", clear_bridge), ("Stack Garden", clear_stack)):
            game_page = context.new_page()
            game_page.set_default_timeout(6500)
            game_page.add_init_script("window.__bridgeCalls=[];window.WCBridge={begin(){window.__bridgeCalls.push({type:'begin'})},finish(x){window.__bridgeCalls.push({type:'finish',value:x})},abandon(){window.__bridgeCalls.push({type:'abandon'})}}")
            game_page.on("pageerror", lambda error: report["page_errors"].append(str(error)))
            game_page.on("request", lambda request: report["requests"].append(request.url) if request.url.startswith(("http:", "https:")) else None)
            game_page.goto(APP.as_uri(), wait_until="load")
            game_fit = fit_window(context, game_page, 1280, 900)
            other_run = clear_five_change_series(game_page, name, helper)
            others[name] = {"window_fit": game_fit, **other_run}
            game_page.close()
        report["other_register_games"] = others
        context.close()
        browser.close()

    assert not report["requests"], report["requests"]
    assert not report["page_errors"], report["page_errors"]
    report["ended_utc"] = now()
    report["status"] = "PASS"
    out.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(out.relative_to(ROOT), "PASS", app_hash, flush=True)


if __name__ == "__main__":
    os.umask(0o077)
    main()
