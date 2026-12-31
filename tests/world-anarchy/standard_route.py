#!/usr/bin/env python3
"""Real keyboard route and timeout/retry checks for the local G05 source."""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import time

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
APP = ROOT / "src/games/world-anarchy/index.html"
EVIDENCE = HERE / "evidence"
CHROME = os.environ.get("CHROMIUM") or shutil.which("google-chrome") or shutil.which("chromium")

# Captured from the previously accepted 0012 standard route. These are horizontal
# takeoff ticks from its fixed-step source model, converted to visible progress.
ROOMS = [
    {"finish": 7288, "vote": "1", "rule": "Glass crack", "jumps": [33,94,148,201,255,309,362,423,485,538,591,637,687,737,798,844,890,936,990,1036,1081,1135,1189]},
    {"finish": 7112, "vote": "2", "rule": "Quiet skies", "jumps": [33,83,129,178,232,286,347,408,458,508,561,611,657,707,756,806,860,913,967,1013,1074,1120,1166]},
    {"finish": 7024, "vote": "2", "rule": "Gold rush", "jumps": [33,87,140,197,247,309,370,431,477,523,584,636,682,732,782,832,878,924,966,1012,1062,1104,1158]},
    {"finish": 6760, "vote": "2", "rule": "Glass crack", "jumps": [33,94,148,197,247,289,339,393,454,507,553,599,641,691,737,779,821,871,917,967,1012,1054,1104]},
]
ORIGIN = 115
STEP_X = 5.75

METER = """(el,args)=>new Promise(resolve=>{
 const [goal,finish]=args,first=performance.now();
 function poll(){
  const x=parseFloat(el.style.width)*finish/100;
  if(x>=goal||performance.now()-first>2400||document.getElementById('menu').open)
   return resolve([x,document.getElementById('hp').textContent,performance.now()-first]);
  requestAnimationFrame(poll)
 }
 poll()
})"""


def now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fit_window(context, page, width: int, height: int) -> dict:
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    bounds = win["bounds"]
    session.send("Browser.setWindowBounds", {
        "windowId": win["windowId"],
        "bounds": {"width": max(width, bounds["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"originalHeight": bounds["height"], "nativeHeight": after["height"],
            "targetContent": [width, height]}


def launch():
    pw = sync_playwright().start()
    options = {"headless": True}
    if CHROME:
        options["executable_path"] = CHROME
    browser = pw.chromium.launch(**options)
    context = browser.new_context(offline=True, viewport={"width": 1350, "height": 940},
                                  reduced_motion="reduce")
    page = context.new_page()
    page.set_default_timeout(8000)
    page.goto(APP.as_uri(), wait_until="load")
    fit = fit_window(context, page, 1350, 940)
    return pw, browser, context, page, fit


def pick_seed(frame, seed: str) -> None:
    frame.locator("#course-picker summary").click()
    frame.locator("#course-number").fill(seed)
    frame.locator("#load-course").click()
    expect(frame.locator("#seed")).to_contain_text("SEED " + seed)


def standard_route(assist_mode: bool = False) -> dict:
    source_hash = sha256(APP.read_bytes()).hexdigest()
    slug = "assist-guided-route" if assist_mode else "standard-route"
    run = {"test": "G05 seed 0012 standard visible-input four-gate route",
           "source_sha256": source_hash, "started_utc": now(), "seed": "0012",
           "viewport": [1350, 940], "assist": assist_mode, "assist_was_checked": assist_mode,
           "input_method": ("Assist checked; ArrowRight and Space held; 1/2 ballot keys" if assist_mode else
                            "ArrowRight held; ArrowUp taps at visible progress targets; 1/2 ballot keys"),
           "rooms": [], "page_errors": [], "http_requests": []}
    pw, browser, context, page, bounds = launch()
    run.update(browser=browser.version, bounds=bounds)
    page.on("pageerror", lambda error: run["page_errors"].append(str(error)[:180]))
    page.on("request", lambda req: run["http_requests"].append(req.url)
            if req.url.startswith(("http:", "https:")) else None)
    try:
        frame = page.main_frame
        expect(frame.locator("#go")).to_be_visible()
        expect(frame.locator("#slow")).not_to_be_checked()
        run["visible_seed_before_picker"] = frame.locator("#seed").inner_text().strip()
        frame.locator("#help").click()
        expect(frame.locator("#title")).to_have_text("How to play")
        run["intro_text"] = frame.locator("#guide").inner_text().strip()
        page.screenshot(path=str(EVIDENCE / ("assist-intro.png" if assist_mode else "intro.png")), full_page=True)
        if assist_mode:
            frame.locator("#slow").check()
        pick_seed(frame, "0012")
        run["visible_seed"] = frame.locator("#seed").inner_text().strip()
        assert "0012" in run["visible_seed"]
        for room_index, row in enumerate(ROOMS):
            start = frame.locator("#go") if room_index == 0 else frame.locator("#primary")
            if room_index:
                expect(start).to_have_text("Next room")
            start.click()
            expect(frame.locator("#room")).to_contain_text(f"{room_index+1}/4")
            expect(frame.locator("#hp")).to_have_text("∞ Assist" if assist_mode else "♥♥♥")
            try:
                page.keyboard.down("ArrowRight")
                page.keyboard.press(row["vote"])
                record = {"room": room_index + 1, "vote_type": frame.locator("#phase").inner_text().split()[0],
                          "vote": row["vote"], "rule_expected": row["rule"], "jumps": [],
                          "hearts_after_each_jump": []}
                run["rooms"].append(record)
                if assist_mode:
                    page.keyboard.down("Space")
                    page.wait_for_timeout(1600)
                    progress = float(frame.locator("#track").evaluate("e=>parseFloat(e.style.width)"))
                    if progress <= 0:
                        raise AssertionError("Assist did not move from the start shelf")
                    record["guided_progress_after_1600ms"] = progress
                    expect(frame.locator("#menu")).to_be_visible(timeout=40000)
                else:
                    for index, tick in enumerate(row["jumps"], 1):
                        goal = ORIGIN + tick * STEP_X
                        position, hearts, wait_ms = frame.locator("#track").evaluate(METER, [goal - .01, row["finish"]])
                        if position < goal - .01:
                            raise AssertionError(f"room {room_index+1} jump {index} missed x goal {goal:.2f}: {position:.2f}")
                        page.keyboard.press("ArrowUp")
                        record["jumps"].append({"number": index, "planned_tick": tick,
                                                "target_x": round(goal, 2), "observed_x": round(position, 2),
                                                "wait_ms": round(wait_ms, 1)})
                        record["hearts_after_each_jump"].append(hearts)
                        if hearts != "♥♥♥":
                            raise AssertionError(f"room {room_index+1} jump {index} hearts={hearts}")
                    expect(frame.locator("#menu")).to_be_visible(timeout=5000)
            finally:
                page.keyboard.up("ArrowRight")
                page.keyboard.up("Space")
            record["title"] = frame.locator("#title").inner_text().strip()
            record["recap"] = frame.locator("#desc").inner_text().strip()
            assert record["title"] == ("Four gates cleared!" if room_index == 3 else "Gate cleared"), record
            assert ("Rules: " + " → ".join([r["rule"] for r in ROOMS[:room_index+1]])) in record["recap"], record
            assert ("Assist" in record["recap"]) == assist_mode, record["recap"]
            shot = EVIDENCE / f"{'assist-' if assist_mode else ''}gate-{room_index+1}.png"
            frame.locator("#arena").screenshot(path=str(shot), animations="disabled")
            record["screenshot"] = shot.name
        run["ended_utc"] = now()
        run["result"] = {"visible_outcome": "win", "score_text": run["rooms"][-1]["recap"].splitlines()[0],
                         "assist": assist_mode, "host_snapshot": "unavailable in standalone source fixture"}
        run["status"] = "PASS"
    except Exception as exc:
        run["status"] = "FAIL"
        run["failure"] = f"{type(exc).__name__}: {exc}"
        run["ended_utc"] = now()
    finally:
        page.keyboard.up("ArrowRight")
        if sha256(APP.read_bytes()).hexdigest() != source_hash:
            run["status"] = "FAIL"
            run["failure"] = "source changed during browser run"
        (EVIDENCE / f"{slug}.json").write_text(json.dumps(run, indent=2, ensure_ascii=False) + "\n")
        context.close(); browser.close(); pw.stop()
    return run


def timeout_retry() -> dict:
    source_hash = sha256(APP.read_bytes()).hexdigest()
    result = {"test": "G05 visible timeout, loss feedback, and retry reset",
              "source_sha256": source_hash, "started_utc": now(), "seed": "0012",
              "method": "idle until the visible tide begins; hold ArrowRight during the visible rising-lava drop; unaccelerated clock",
              "page_errors": [], "http_requests": []}
    pw, browser, context, page, bounds = launch()
    result.update(browser=browser.version, bounds=bounds)
    page.on("pageerror", lambda error: result["page_errors"].append(str(error)[:180]))
    page.on("request", lambda req: result["http_requests"].append(req.url)
            if req.url.startswith(("http:", "https:")) else None)
    try:
        frame = page.main_frame
        frame.locator("#help").click()
        expect(frame.locator("#title")).to_have_text("How to play")
        frame.locator("#course-picker summary").click()
        frame.locator("#course-number").fill("0012")
        frame.locator("#load-course").click()
        frame.locator("#go").click()
        expect(frame.locator("#phase")).to_contain_text("LAVA RISING", timeout=35000)
        page.keyboard.down("ArrowRight")
        try:
            expect(frame.locator("#toast")).to_contain_text("Rising lava", timeout=5000)
        finally:
            page.keyboard.up("ArrowRight")
        result["surge_drop"] = {"reason_toast": frame.locator("#toast").inner_text().strip(),
                                "hearts_after_drop": frame.locator("#hp").inner_text().strip()}
        assert "Rising lava" in result["surge_drop"]["reason_toast"]
        assert result["surge_drop"]["hearts_after_drop"] == "♥♥♡", result["surge_drop"]
        page.screenshot(path=str(EVIDENCE / "surge-drop.png"), full_page=True)
        deadline = time.monotonic() + 42
        while time.monotonic() < deadline and not frame.locator("#menu").is_visible():
            page.wait_for_timeout(100)
        expect(frame.locator("#menu")).to_be_visible()
        result["loss_title"] = frame.locator("#title").inner_text().strip()
        result["loss_recap"] = frame.locator("#desc").inner_text().strip()
        assert result["loss_title"] == "Time ran out", result
        page.screenshot(path=str(EVIDENCE / "timeout-loss.png"), full_page=True)
        frame.locator("#primary").click()
        expect(frame.locator("#hp")).to_have_text("♥♥♥")
        expect(frame.locator("#time")).to_have_text("0:36")
        expect(frame.locator("#seed")).to_contain_text("SEED 0012")
        result["retry_visible"] = {"hearts": frame.locator("#hp").inner_text().strip(),
                                   "timer": frame.locator("#time").inner_text().strip(),
                                   "seed": frame.locator("#seed").inner_text().strip()}
        result["status"] = "PASS"
        result["ended_utc"] = now()
    except Exception as exc:
        result["status"] = "FAIL"
        result["failure"] = f"{type(exc).__name__}: {exc}"
        result["ended_utc"] = now()
    finally:
        if sha256(APP.read_bytes()).hexdigest() != source_hash:
            result["status"] = "FAIL"
            result["failure"] = "source changed during browser run"
        (EVIDENCE / "timeout-retry.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
        context.close(); browser.close(); pw.stop()
    return result


def seed_repeat() -> dict:
    source_hash = sha256(APP.read_bytes()).hexdigest()
    result = {"test": "G05 seed 0012 course and WORLD vote repeatability",
              "source_sha256": source_hash, "seed": "0012", "started_utc": now(),
              "page_errors": [], "http_requests": []}
    pw, browser, context, page, bounds = launch()
    result.update(browser=browser.version, bounds=bounds, observations=[])
    page.on("pageerror", lambda error: result["page_errors"].append(str(error)[:180]))
    page.on("request", lambda req: result["http_requests"].append(req.url)
            if req.url.startswith(("http:", "https:")) else None)
    preview_hashes = []
    try:
        frame = page.main_frame
        for attempt in range(2):
            if attempt:
                page.reload(wait_until="load")
                frame = page.main_frame
            frame.locator("#help").click()
            frame.locator("#course-picker summary").click()
            frame.locator("#course-number").fill("0012")
            frame.locator("#load-course").click()
            expect(frame.locator("#seed")).to_contain_text("SEED 0012")
            image = frame.locator("#arena").screenshot(animations="disabled")
            preview_hashes.append(sha256(image).hexdigest())
            frame.locator("#go").click()
            page.keyboard.press("1")
            expect(frame.locator("#phase")).to_have_text("WORLD rule active", timeout=16000)
            winner = frame.locator("button.won strong").inner_text().strip()
            result["observations"].append({"attempt": attempt + 1, "visible_seed": frame.locator("#seed").inner_text().strip(),
                                           "world_vote": frame.locator("#a strong").inner_text().strip(),
                                           "winner": winner, "visible_tally": frame.locator("#tally").inner_text().strip()})
            page.screenshot(path=str(EVIDENCE / f"seed0012-vote-{attempt+1}.png"), full_page=True)
        result["preview_sha256"] = preview_hashes
        assert preview_hashes[0] == preview_hashes[1], preview_hashes
        assert result["observations"][0]["winner"] == result["observations"][1]["winner"], result
        result["status"] = "PASS"
        result["ended_utc"] = now()
    except Exception as exc:
        result["status"] = "FAIL"
        result["failure"] = f"{type(exc).__name__}: {exc}"
        result["ended_utc"] = now()
    finally:
        if sha256(APP.read_bytes()).hexdigest() != source_hash:
            result["status"] = "FAIL"
            result["failure"] = "source changed during browser run"
        (EVIDENCE / "seed-repeat.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
        context.close(); browser.close(); pw.stop()
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("standard", "assist", "timeout", "seed"))
    args = parser.parse_args()
    EVIDENCE.mkdir(mode=0o700, exist_ok=True)
    result = (standard_route(assist_mode=args.mode == "assist") if args.mode in ("standard", "assist")
              else timeout_retry() if args.mode == "timeout" else seed_repeat())
    print(args.mode, result.get("status"), result.get("failure", ""), flush=True)
    return 0 if result.get("status") == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
