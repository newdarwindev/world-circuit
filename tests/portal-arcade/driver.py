#!/usr/bin/env python3
"""Natural-control browser checks for Portal Arcade's four toys and ladder."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/portal-arcade/index.html"
GUEST_PARENT = Path(__file__).resolve().parent / "guest-parent.html"
OUT = Path(__file__).resolve().parent / "evidence"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TOYS = ["Frogfall", "Last Light", "Quiet Circuit", "Twin Comets"]
PROMPTS = [
    "Make a frog hop up falling stars.",
    "Light three lanterns in the right order.",
    "Rotate pipes to reconnect a quiet circuit.",
    "Guide two comets to their targets.",
]
PATTERNS = [[0, 1, 4, 2], [3, 4, 2, 5], [1, 3, 5, 2], [0, 4, 5, 3]]


def fitted_window(context, page, width, height):
    cdp = context.new_cdp_session(page)
    data = cdp.send("Browser.getWindowForTarget")
    cdp.send("Browser.setWindowBounds", {
        "windowId": data["windowId"],
        "bounds": {"width": max(width, data["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(100)
    page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")
    css = page.evaluate("[innerWidth,innerHeight]")
    cdp.detach()
    if css != [width, height]:
        raise AssertionError({"expected": [width, height], "actual": css})
    return {"css": css}


def click_exact(page, name):
    page.get_by_role("button", name=name, exact=True).click()


def slow_hop(page):
    click_exact(page, "Hop")
    page.wait_for_timeout(420)


def clear_frog(page):
    # The first two landings cross the wind pad. Follow its displayed direction.
    slow_hop(page)
    slow_hop(page)
    hint = page.locator("#feedback").inner_text()
    if "Aim left" in hint:
        click_exact(page, "← Left")
        steer = "← Left"
    else:
        click_exact(page, "Right →")
        steer = "Right →"
    slow_hop(page)
    click_exact(page, steer)
    slow_hop(page)
def clear_lamps(page):
    text = page.locator("#goal").inner_text()
    digits = "".join(ch for ch in text if ch in "123")
    if len(digits) != 3:
        raise AssertionError({"lamp_goal": text})
    for key in digits:
        page.keyboard.press(key)
def move_cursor(page, start, target):
    row, col = divmod(start, 3)
    dst_row, dst_col = divmod(target, 3)
    while row > dst_row:
        page.keyboard.press("ArrowUp"); row -= 1
    while row < dst_row:
        page.keyboard.press("ArrowDown"); row += 1
    while col > dst_col:
        page.keyboard.press("ArrowLeft"); col -= 1
    while col < dst_col:
        page.keyboard.press("ArrowRight"); col += 1
    return target


def clear_circuit(page, layout):
    cursor = 4
    for order, tile in enumerate(PATTERNS[layout]):
        cursor = move_cursor(page, cursor, tile)
        # init() rotates even pattern entries by -1 and odd entries by +1.
        page.keyboard.press("z" if order % 2 else "Space")
def clear_comets(page):
    targets = [4, 2]
    for idx, target in enumerate(targets):
        if idx:
            # Twin Comets advances to the second ring after the first lock.
            pass
        pos = 0 if idx == 0 else 6
        direction = "ArrowRight" if target > pos else "ArrowLeft"
        for _ in range(abs(target - pos)):
            page.keyboard.press(direction)
        page.keyboard.press("Space")
def clear_visible_toy(page, name, terminal=True):
    if name == "Frogfall":
        clear_frog(page)
    elif name == "Last Light":
        clear_lamps(page)
    elif name == "Quiet Circuit":
        layout_text = page.locator("#mapping").inner_text()
        layout = int(layout_text.split("Layout ", 1)[1].split(" ", 1)[0]) - 1
        clear_circuit(page, layout)
    elif name == "Twin Comets":
        clear_comets(page)
    else:
        raise AssertionError({"unknown_toy": name})
    if terminal:
        if not page.locator("#cover").is_visible() or page.locator("#headline").inner_text() not in ("Cleared!", "Four windows aligned!"):
            raise AssertionError({"toy": name, "result": page.locator("#headline").inner_text(),
                                  "status": page.locator("#feedback").inner_text()})
    elif page.locator("#cover").is_visible():
        raise AssertionError({"toy": name, "expected_ladder_advance": True,
                              "result": page.locator("#headline").inner_text()})


def preview(page, prompt):
    page.locator("#prompt").fill(prompt)
    click_exact(page, "Preview ↗")


def run():
    OUT.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.umask(0o077)
    source_text = APP.read_text(encoding="utf-8")
    guest_anchors = {
        "bridge_marker": source_text.count("<script>/* WC_BRIDGE */</script>"),
        "guest_route": source_text.count("hub('camera-tag')"),
        "resume_listener": source_text.count("e.data?.type!=='ndwc:resume'"),
        "resume_focus": source_text.count("button?.focus({preventScroll:true})"),
    }
    assert guest_anchors == {"bridge_marker": 1, "guest_route": 1,
                             "resume_listener": 1, "resume_focus": 1}, guest_anchors
    digest = hashlib.sha256(APP.read_bytes()).hexdigest()
    result = {"source": str(APP.relative_to(ROOT)), "sha256": digest,
              "desktop": {}, "ladder": {}, "phone": {}, "guest_anchors": guest_anchors,
              "bridge_events": []}
    errors, requests = [], []

    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=CHROME, headless=True)
        context = browser.new_context(offline=True, viewport={"width": 1366, "height": 768}, device_scale_factor=1)
        context.add_init_script("""window.__portalEvents=[];window.WCBridge=Object.freeze({
          begin(){window.__portalEvents.push({action:'begin'})},
          abandon(){window.__portalEvents.push({action:'abandon'})},
          finish(r){window.__portalEvents.push({action:'finish',...r})}
        });""")
        page = context.new_page()
        page.set_default_timeout(5000)
        page.on("pageerror", lambda err: errors.append(str(err)))
        page.on("request", lambda req: requests.append(req.url) if req.url.startswith(("http:", "https:")) else None)
        result["desktop"]["window"] = fitted_window(context, page, 1366, 768)
        page.goto(APP.as_uri(), wait_until="load")
        assert [x.inner_text() for x in page.locator("#presets strong").all()] == TOYS + ["Camera Tag"]
        assert page.locator("#journey [aria-current=step]").get_attribute("aria-current") == "step"
        assert "Draft" in page.locator("#journey [aria-current=step]").inner_text()
        page.screenshot(path=str(OUT / "desktop-start.png"))

        preview(page, "a nebula of unbounded ideas")
        assert page.get_by_role("dialog").is_visible()
        assert [b.inner_text() for b in page.locator("#extra button").all()] == TOYS
        page.get_by_role("dialog").get_by_role("button", name="Frogfall").click()

        observed = []
        for name, prompt in zip(TOYS, PROMPTS):
            if page.locator("#headline").is_visible():
                click_exact(page, "Draft")
            preview(page, prompt)
            assert page.locator("#name").inner_text() == name
            click_exact(page, "▷ Practice")
            retry_observed = None
            if name == "Quiet Circuit":
                # Six legal clockwise turns expire the bounded puzzle without a result award.
                for _ in range(6):
                    page.keyboard.press("Space")
                assert page.locator("#cover").is_visible()
                assert page.locator("#headline").inner_text() == "Round over"
                retry_observed = page.locator("#result").inner_text()
                click_exact(page, "Retry")
            clear_visible_toy(page, name)
            assert page.locator("#stamps").inner_text() == "★ 0 stamps"
            observed.append({"toy": name, "outcome": page.locator("#headline").inner_text(),
                             "practice_stamp_count": 0, "retry_after_failure": retry_observed})
            click_exact(page, "Draft")
        assert page.evaluate("window.__portalEvents") == [], "practice must not begin or finish a result"
        result["desktop"]["practice_toys"] = observed

        preview(page, PROMPTS[1])
        click_exact(page, "Call a vote →")
        click_exact(page, "A · Admit")
        click_exact(page, "Count now")
        assert "Cabinet installed" in page.locator("#headline").inner_text()
        click_exact(page, "4-stop cabinet ladder")
        assert page.locator("#ladderTitle").inner_text().startswith("FOUR WINDOW LADDER · STOP 1 / 4")
        route = []
        clocks = []
        for stage in range(4):
            name = page.locator("#name").inner_text()
            assert name in TOYS and name not in route
            route.append(name)
            title = page.locator("#ladderTitle").inner_text()
            if name == "Quiet Circuit":
                assert "6 TURNS" in title
                clocks.append(None)
            else:
                expected = {"Frogfall": 20, "Last Light": 20, "Twin Comets": 25}[name] - 2 * stage
                assert f"{expected}s" in title, {"name": name, "stage": stage, "title": title}
                clocks.append(expected)
            clear_visible_toy(page, name, terminal=(stage==3))
            if stage < 3:
                assert page.locator("#ladderTitle").inner_text().startswith(
                    f"FOUR WINDOW LADDER · STOP {stage + 2} / 4")
        events = page.evaluate("window.__portalEvents")
        assert route[0] == "Last Light" and set(route) == set(TOYS), route
        assert len([e for e in events if e["action"] == "begin"]) == 1, events
        finishes = [e for e in events if e["action"] == "finish"]
        assert len(finishes) == 1 and finishes[0] == {
            "action": "finish", "outcome": "win", "score": [1, 0], "assisted": False
        }, events
        assert page.locator("#blockMark").is_visible()
        assert "FOUR-WINDOW MOSAIC" in page.locator("#effect").inner_text()
        result["ladder"] = {"route": route, "stops": 4, "time_caps_seconds": clocks,
                            "finish": finishes[0], "blocks_visible": True}
        page.screenshot(path=str(OUT / "desktop-ladder-clear.png"))

        click_exact(page, "Retry same ladder")
        assert page.locator("#name").inner_text() == route[0]
        assert page.locator("#ladderTitle").inner_text().startswith("FOUR WINDOW LADDER · STOP 1 / 4")
        page.keyboard.press("p")
        click_exact(page, "Exit to draft")
        lifecycle = page.evaluate("window.__portalEvents")
        assert [e["action"] for e in lifecycle] == ["begin", "finish", "begin", "abandon"], lifecycle
        result["ladder"]["replay_route_first_toy"] = page.locator("#name").inner_text()
        result["ladder"]["retry_exit_events"] = lifecycle

        yard_context = browser.new_context(offline=True, viewport={"width": 1366, "height": 768}, device_scale_factor=1)
        yard_context.add_init_script((ROOT / "src/core/rules/ballot.js").read_text(encoding="utf-8"))
        yard_context.add_init_script("""window.__portalEvents=[];window.__gameEvents=[];window.__view=null;
          window.WCBridge=Object.freeze({begin(){window.__portalEvents.push({action:'begin'})},
          abandon(){window.__portalEvents.push({action:'abandon'})},finish(r){window.__portalEvents.push({action:'finish',...r})}});
          window.WCGame=Object.freeze({seed:103,now:()=>performance.now(),event(e){window.__gameEvents.push(e)},
          observe(fn){window.__readView=fn}});""")
        yard_page = yard_context.new_page()
        yard_page.set_default_timeout(5000)
        yard_page.on("pageerror", lambda err: errors.append(str(err)))
        yard_page.on("request", lambda req: requests.append(req.url) if req.url.startswith(("http:", "https:")) else None)
        fitted_window(yard_context, yard_page, 1366, 768)
        yard_page.goto(APP.as_uri(), wait_until="load")
        preview(yard_page, PROMPTS[1])
        click_exact(yard_page, "Call a vote →")
        click_exact(yard_page, "A · Admit")
        click_exact(yard_page, "Count now")
        assert yard_page.evaluate("window.__readView().ballotSource") == "WCBallot"
        click_exact(yard_page, "Build 6×6 yard")
        assert yard_page.evaluate("window.__portalEvents") == [], "build-only must not begin an award attempt"
        yard_page.keyboard.press("ArrowRight"); yard_page.keyboard.press("Space")
        assert yard_page.evaluate("window.__readView().yard.cells") == [31]
        yard_page.keyboard.press("Backspace")
        assert yard_page.evaluate("window.__readView().yard.cells") == [], "keyboard reclaim must restore inventory"
        for row, col, cell in [(2, 1, 6), (4, 1, 18), (6, 4, 33)]:
            yard_page.get_by_role("button", name=f"Yard cell row {row} column {col}, fixed route", exact=True).click()
        build_view = yard_page.evaluate("window.__readView()")
        assert build_view["yard"]["cells"] == [6, 18, 33] and build_view["yard"]["blocksLeft"] == 0, build_view
        yard_page.screenshot(path=str(OUT / "desktop-yard-build.png"))
        click_exact(yard_page, "Start · 30 seconds")
        assert [e["action"] for e in yard_page.evaluate("window.__portalEvents")] == ["begin"]
        assert yard_page.locator("#timer").inner_text() == "30s"
        yard_page.wait_for_timeout(1100)
        assert int(yard_page.locator("#timer").inner_text().removesuffix("s")) < 30, yard_page.locator("#timer").inner_text()
        for _ in range(11):
            yard_page.keyboard.press("Space")
        assert yard_page.locator("#headline").inner_text() == "Yard clear!"
        recipe = yard_page.evaluate("window.__gameEvents")
        assert recipe == [{"type": "recipe", "toy": 1, "block": "blink", "cells": [6, 18, 33]}], recipe
        paid = yard_page.evaluate("window.__portalEvents")
        assert paid == [{"action": "begin"}, {"action": "finish", "outcome": "win", "score": [1, 0], "assisted": False}], paid
        result["yard"] = {"win": {"layout": [6, 18, 33], "recipe": recipe[0], "bridge": paid,
                                     "observed_progress": yard_page.evaluate("window.__readView().yard.progress")}}
        yard_page.screenshot(path=str(OUT / "desktop-yard-clear.png"))
        yard_context.close()

        retry_context = browser.new_context(offline=True, viewport={"width": 1366, "height": 768}, device_scale_factor=1)
        retry_context.add_init_script("""window.__portalEvents=[];window.__gameEvents=[];
          window.WCBridge=Object.freeze({begin(){window.__portalEvents.push({action:'begin'})},abandon(){window.__portalEvents.push({action:'abandon'})},finish(r){window.__portalEvents.push({action:'finish',...r})}});
          window.WCGame=Object.freeze({seed:103,now:()=>performance.now(),event(e){window.__gameEvents.push(e)},observe(fn){window.__readView=fn}});""")
        retry_page = retry_context.new_page()
        retry_page.set_default_timeout(5000)
        fitted_window(retry_context, retry_page, 1366, 768)
        retry_page.goto(APP.as_uri(), wait_until="load")
        preview(retry_page, PROMPTS[0])
        click_exact(retry_page, "Call a vote →"); click_exact(retry_page, "A · Admit"); click_exact(retry_page, "Count now")
        click_exact(retry_page, "Build 6×6 yard")
        for row, col in [(1, 2), (1, 3), (1, 6)]:
            retry_page.get_by_role("button", name=f"Yard cell row {row} column {col}, empty", exact=True).click()
        assert retry_page.evaluate("window.__readView().yard.cells") == [1, 2, 5], retry_page.evaluate("window.__readView()")
        click_exact(retry_page, "Start · 30 seconds")
        for _ in range(13): retry_page.keyboard.press("Space")
        assert retry_page.locator("#headline").inner_text() == "Yard needs a repair"
        click_exact(retry_page, "Retry this yard"); click_exact(retry_page, "Start · 30 seconds")
        for _ in range(13): retry_page.keyboard.press("Space")
        assert retry_page.evaluate("window.__readView().yard.failures") == 2
        click_exact(retry_page, "Retry this yard")
        click_exact(retry_page, "Use validated preset")
        preset_view = retry_page.evaluate("window.__readView().yard")
        assert preset_view["cells"] == [6, 18, 33] and preset_view["validated"], preset_view
        click_exact(retry_page, "Start · 30 seconds")
        for _ in range(11): retry_page.keyboard.press("Space")
        assert retry_page.locator("#headline").inner_text() == "Yard clear!"
        retry_bridge = retry_page.evaluate("window.__portalEvents")
        retry_results = [e["outcome"] for e in retry_bridge if e["action"] == "finish"]
        assert retry_results == ["loss", "loss", "win"], retry_bridge
        assert len(retry_page.evaluate("window.__gameEvents")) == 1, retry_page.evaluate("window.__gameEvents")
        result["yard"]["failure_retry_preset"] = {"bridge_outcomes": retry_results,
          "preset": retry_page.evaluate("window.__readView().yard.cells"), "recipe_count": 1}
        retry_context.close()

        guest_context = browser.new_context(offline=True, viewport={"width": 1366, "height": 768}, device_scale_factor=1)
        guest_context.add_init_script((ROOT / "src/core/rules/ballot.js").read_text(encoding="utf-8"))
        guest_context.add_init_script("""window.__portalEvents=[];window.__gameEvents=[];
          window.WCBridge=Object.freeze({begin(){window.__portalEvents.push({action:'begin'})},abandon(){window.__portalEvents.push({action:'abandon'})},finish(r){window.__portalEvents.push({action:'finish',...r})}});
          window.WCGame=Object.freeze({seed:103,now:()=>performance.now(),event(e){window.__gameEvents.push(e)},observe(fn){window.__readView=fn}});""")
        guest_page = guest_context.new_page()
        guest_page.set_default_timeout(5000)
        fitted_window(guest_context, guest_page, 1366, 768)
        guest_page.goto(GUEST_PARENT.as_uri(), wait_until="load")
        guest_page.on("pageerror", lambda err: errors.append(str(err)))
        guest = guest_page.frame_locator("#guestFrame")
        preview(guest, PROMPTS[1]); click_exact(guest, "Call a vote →"); click_exact(guest, "A · Admit"); click_exact(guest, "Count now")
        click_exact(guest, "Build 6×6 yard")
        click_exact(guest, "Ask Camera Tag for one bonus block")
        click_exact(guest, "Open Camera Tag")
        guest_page.wait_for_function("window.__guestOpens===1")
        guest.locator("#mapping").filter(has_text="Camera Tag guest win").wait_for()
        guest_state = guest.locator("body").evaluate("()=>window.__readView()")
        assert guest_state["yard"]["guestBlock"] and guest_state["yard"]["blocksLeft"] == 4, guest_state
        assert "bonus block added to this yard" in guest.locator("#feedback").inner_text()
        for row, col in [(1, 2), (2, 1), (4, 1), (6, 4)]:
            guest.get_by_role("button", name=f"Yard cell row {row} column {col}, {'fixed route' if (row, col)!=(1,2) else 'empty'}", exact=True).click()
        assert guest.locator("body").evaluate("()=>window.__readView().yard.cells") == [1, 6, 18, 33]
        guest.locator("#room").screenshot(path=str(OUT / "desktop-yard-guest.png"))
        click_exact(guest, "Start · 30 seconds")
        for _ in range(10): guest_page.keyboard.press("Space")
        assert guest.locator("#headline").inner_text() == "Yard clear!"
        guest_recipe = guest.locator("body").evaluate("()=>window.__gameEvents")
        guest_bridge = guest.locator("body").evaluate("()=>window.__portalEvents")
        assert guest_recipe == [{"type": "recipe", "toy": 1, "block": "blink", "cells": [1, 6, 18, 33]}], guest_recipe
        assert [e["action"] for e in guest_bridge] == ["begin", "finish"] and guest_bridge[-1]["assisted"] is True, guest_bridge
        result["yard"]["guest_bonus"] = {"blocks": 4, "recipe": guest_recipe[0], "assisted": True,
                                         "guest_routes": guest_page.evaluate("window.__guestOpens")}
        guest_context.close()

        phone_context = browser.new_context(offline=True, viewport={"width": 390, "height": 844}, device_scale_factor=1)
        phone = phone_context.new_page()
        result["phone"]["window"] = fitted_window(phone_context, phone, 390, 844)
        phone.goto(APP.as_uri(), wait_until="load")
        phone.screenshot(path=str(OUT / "phone-start.png"), full_page=True)
        viewport = phone.evaluate("({width:innerWidth,scrollWidth:document.documentElement.scrollWidth,height:innerHeight})")
        assert viewport["width"] == viewport["scrollWidth"] == 390, viewport
        assert phone.locator("#window").is_visible() and phone.locator("#prompt").is_visible()
        result["phone"]["layout"] = viewport
        preview(phone, PROMPTS[0])
        click_exact(phone, "Call a vote →"); click_exact(phone, "A · Admit"); click_exact(phone, "Count now")
        click_exact(phone, "Build 6×6 yard")
        phone.get_by_role("button", name="Yard cell row 2 column 1, fixed route", exact=True).click()
        phone_yard = phone.evaluate("({viewport:innerWidth,scrollWidth:document.documentElement.scrollWidth})")
        assert phone_yard["viewport"] == phone_yard["scrollWidth"] == 390, phone_yard
        assert phone.locator("#game").is_visible() and "Blocks 1 / 3" in phone.locator("#score").inner_text()
        result["phone"]["yard"] = {"viewport": phone_yard["viewport"], "scrollWidth": phone_yard["scrollWidth"], "touch_placed": [6]}
        result["browser_errors"] = errors
        result["external_requests"] = requests
        assert not errors and not requests, {"errors": errors, "requests": requests}
        result["bridge_events"] = events
        (OUT / "results.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        phone_context.close()
        context.close()
        browser.close()
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    run()
