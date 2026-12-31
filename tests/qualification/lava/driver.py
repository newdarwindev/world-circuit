#!/usr/bin/env python3
"""Integrated Floor Is Lava standard-route qualification.

Runs only through visible controls and trusted browser keyboard events. It
captures a natural timeout, retries through the game's visible action, clears
the standard four-room 0012 route, then checks the host result, reload, and
saved replay. The app is supplied separately so the same driver can qualify a
later sealed composition without modifying it.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[3]
PIN_RC5 = "37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
sys.path.insert(0, str(ROOT / "tests" / "hub"))
import lava_score  # noqa: E402
from film import watch_saved  # noqa: E402


def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds")


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def emit(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def snap(page):
    return page.evaluate("wcSnapshot()")


def wait(page, predicate, timeout=8):
    end = time.monotonic() + timeout
    state = None
    while time.monotonic() < end:
        state = snap(page)
        if predicate(state):
            return state
        page.wait_for_timeout(35)
    raise AssertionError(("host state deadline", state))


def fit(page, width: int, height: int) -> dict:
    session = page.context.new_cdp_session(page)
    window = session.send("Browser.getWindowForTarget")
    for _ in range(3):
        session.send("Browser.setWindowBounds", {
            "windowId": window["windowId"],
            "bounds": {"width": max(width, window["bounds"]["width"]), "height": height + 170},
        })
        page.wait_for_timeout(130)
        if page.evaluate("[innerWidth,innerHeight]") == [width, height]:
            break
        page.set_viewport_size({"width": width, "height": height})
        page.wait_for_timeout(80)
    actual = page.evaluate("[innerWidth,innerHeight]")
    bounds = session.send("Browser.getWindowForTarget")["bounds"]
    session.detach()
    assert actual == [width, height] and bounds["height"] >= height + 140, (actual, bounds)
    return {"css": actual, "outer": [bounds["width"], bounds["height"]]}


def child(page):
    return page.locator("#player").element_handle().content_frame()


def enter(page):
    page.locator("#venues article#world-anarchy button").first.click()
    wait(page, lambda state: state["activeMode"] == "world-anarchy" and state["frameReady"])
    frame = child(page)
    expect(frame.locator("#go")).to_be_visible()
    return frame


def clear_standard(page, frame, plan: dict, lead: list[list[int]]) -> dict:
    assert len(plan["rooms"]) == len(lead) == 4
    results = []
    for room_index, (row, room_lead) in enumerate(zip(plan["rooms"], lead)):
        assert len(row["jump_steps"]) == len(room_lead) == 23
        control = frame.locator("#go" if room_index == 0 else "#primary")
        if room_index == 0 and frame.locator("#menu").is_visible():
            control = frame.locator("#primary")
        if room_index:
            expect(control).to_have_text("Next room")
        meter = lava_score.begin(frame)
        listener = lava_score.jumps(frame, row["finish"])
        goals = []
        control.click()
        page.keyboard.down("ArrowRight")
        try:
            page.keyboard.press(row["vote"])
            room_result = {"room": room_index + 1, "rule_expected": row["rule"], "vote": row["vote"],
                           "jump_checks": [], "hud_hearts": []}
            for step, ticks in zip(row["jump_steps"], room_lead):
                # The authored route was calibrated at a 3-tick visible lead.
                # A 4–6 tick lead absorbs ordinary scheduler jitter without
                # altering the game's clock or simulation.
                assert 3 <= ticks <= 6
                adjusted = step - (ticks - 3)
                goal = plan["estimated_origin"] + (adjusted - 3) * plan["step_x"]
                goals.append(goal)
                pos, hearts, latency_ms = frame.locator("#track").evaluate(
                    """(el,args)=>new Promise(resolve=>{
                      const [goal,finish]=args,first=performance.now();
                      function poll(){
                        const x=parseFloat(el.style.width)*finish/100;
                        if(x>=goal || performance.now()-first>2400 || document.getElementById('menu').open)
                          return resolve([x,document.getElementById('hp').textContent,performance.now()-first]);
                        requestAnimationFrame(poll);
                      }
                      poll();
                    })""", [goal - 0.01, row["finish"]])
                if pos < goal - 0.01 or hearts != "♥♥♥":
                    measured = lava_score.observations(listener, goals)
                    raise AssertionError({"room": room_index + 1, "step": step, "progress": pos,
                                          "goal": goal, "hearts": hearts, "recent_trusted_keys": measured[-5:]})
                page.keyboard.press("ArrowUp")
                room_result["jump_checks"].append({"source_step": step, "lead_ticks": ticks,
                    "visible_goal": round(goal, 2), "visible_progress": round(pos, 2),
                    "wait_ms": round(latency_ms, 1)})
                room_result["hud_hearts"].append(hearts)
            expect(frame.locator("#menu")).to_be_visible(timeout=48000)
        finally:
            page.keyboard.up("ArrowRight")
        expect(frame.locator("#title")).to_have_text("Four gates cleared!" if room_index == 3 else "Gate cleared")
        observed = lava_score.observations(listener, goals)
        assert len(observed) == 23 and all(item["hp"] == "♥♥♥" for item in observed), observed[-5:]
        score = lava_score.grade(frame, meter, room_index)
        assert score["observations"][0] == 0
        room_result.update({"title": frame.locator("#title").inner_text(),
                            "recap": frame.locator("#desc").inner_text(),
                            "score": score, "trusted_key_observations": observed})
        results.append(room_result)
        if room_index < 3:
            page.screenshot(path=str(OUT / f"room-{room_index + 1}-clear.png"), full_page=True)

    visible_score = int(frame.locator("#desc").inner_text().split(" points")[0].splitlines()[-1].replace(",", ""))
    summed = sum(item["score"]["points"] for item in results)
    assert visible_score == summed, (visible_score, summed)
    return {"seed": plan["seed"], "rooms": results, "jump_count": sum(len(x["trusted_key_observations"]) for x in results),
            "visible_score": visible_score, "recap": frame.locator("#desc").inner_text()}


def replay_saved(page, run_id: str, out: Path) -> dict:
    before = snap(page)
    record = page.locator("#circuit-record")
    if not record.evaluate("el=>el.open"):
        record.locator("summary").click()
    button = page.locator(f'button.watch[data-run="{run_id}"]')
    expect(button).to_be_visible()
    button.click()
    wait(page, lambda state: state["replay"] and state["frameReady"])
    shot = out / "saved-replay.png"
    page.screenshot(path=str(shot), full_page=True)
    after = wait(page, lambda state: state["replay"] and state["replay"]["status"] != "playing", timeout=70)
    assert after["replay"]["status"] == "matched" and after["replay"]["checks"] >= 2, after["replay"]
    for key in ("history", "profileRevision", "badges", "resultCount", "durableWrites"):
        assert before[key] == after[key], (key, before[key], after[key])
    page.locator("#leave").click()
    expect(button).to_be_focused()
    return {"status": after["replay"]["status"], "checks": after["replay"]["checks"],
            "screenshot": shot.name, "screenshot_sha256": sha(shot)}


def main() -> None:
    global OUT
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--expected-sha256", default=PIN_RC5,
                        help="expected sealed app digest (defaults to the RC5 pin)")
    parser.add_argument("--width", default=1350, type=int)
    parser.add_argument("--height", default=900, type=int)
    cli = parser.parse_args()
    app, OUT = cli.app.resolve(), cli.out.resolve()
    OUT.mkdir(mode=0o700, parents=True, exist_ok=True)
    report_path = OUT / "qualification.json"
    if report_path.exists():
        raise FileExistsError(report_path)
    plan = json.loads((ROOT / "tests/hub/lava-standard-input-v1.json").read_text())
    # Empirical visible-input lead schedule from tests/stages/lap.py. It uses
    # ordinary route timing and is pinned to the embedded World Anarchy source.
    lead = json.loads((ROOT / "tests/stages/timing_plan.json").read_text())
    assert lead["course"] == plan["seed"] and lead["method"] == "guided"
    assert all(len(room) == 23 and all(3 <= n <= 6 for n in room) for room in lead["latency_ticks"])
    digest = sha(app)
    report = {"suite": "integrated-floor-is-lava-standard-qualification-v1", "app": str(app),
              "app_sha256": digest, "expected_app_sha256": cli.expected_sha256, "started_utc": now(),
              "status": "INCOMPLETE", "scope": "Offline stock Chrome, visible HUD, visible controls, trusted keyboard events, real clock, standard four-room seed 0012. No game hooks or clock changes.",
              "browser_version": None, "requests": [], "page_errors": [], "console_errors": [],
              "loss": None, "retry": None, "win": None, "reload": None, "replay": None}
    page = None
    try:
        assert digest == cli.expected_sha256, f"app digest mismatch: {digest} != {cli.expected_sha256}"
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            report["browser_version"] = browser.version
            context = browser.new_context(viewport={"width": cli.width, "height": cli.height},
                                          offline=True, reduced_motion="reduce", has_touch=False)
            context.on("request", lambda request: report["requests"].append(request.url)
                        if request.url.startswith(("http:", "https:")) else None)
            page = context.new_page()
            page.set_default_timeout(7000)
            page.on("pageerror", lambda error: report["page_errors"].append(str(error)[:240]))
            page.on("console", lambda message: report["console_errors"].append(message.text[:240])
                    if message.type == "error" else None)
            report["geometry"] = fit(page, cli.width, cli.height)
            page.goto(app.as_uri(), wait_until="load")
            frame = enter(page)
            frame.locator("#help").click()
            expect(frame.locator("#title")).to_have_text("How to play")
            frame.locator("#course-picker summary").click()
            frame.locator("#course-number").fill(plan["seed"])
            frame.locator("#load-course").click()
            expect(frame.locator("#seed")).to_contain_text("SEED 0012")
            page.screenshot(path=str(OUT / "standard-course-selected.png"), full_page=True)

            # Natural timeout, with no gameplay key held and no time acceleration.
            frame.locator("#primary").click()
            wait(page, lambda state: state["resultCount"] == 1, timeout=50)
            loss_state = snap(page)
            expect(frame.locator("#title")).to_have_text("Time ran out")
            loss_shot = OUT / "timeout-loss.png"
            page.screenshot(path=str(loss_shot), full_page=True)
            loss_row = loss_state["results"][-1]
            assert loss_row["modeId"] == "world-anarchy" and loss_row["outcome"] == "loss", loss_row
            assert loss_state["activeRunId"] is None
            report["loss"] = {"title": frame.locator("#title").inner_text(),
                              "recap": frame.locator("#desc").inner_text(), "result": loss_row,
                              "screenshot": loss_shot.name, "screenshot_sha256": sha(loss_shot)}

            frame.locator("#primary").click()  # visible Retry run
            retry_state = wait(page, lambda state: state["activeRunId"] is not None)
            assert retry_state["resultCount"] == 1 and retry_state["history"][-1] == loss_row, retry_state
            expect(frame.locator("#hp")).to_have_text("♥♥♥")
            expect(frame.locator("#time")).to_have_text("0:36")
            expect(frame.locator("#seed")).to_contain_text("SEED 0012")
            report["retry"] = {"visible_action": "Retry run", "hearts": frame.locator("#hp").inner_text(),
                               "time": frame.locator("#time").inner_text(), "seed": frame.locator("#seed").inner_text(),
                               "active_run_id": retry_state["activeRunId"], "prior_loss_preserved": True}

            # Retry reset leaves the course at its first room ready. The same
            # unaccelerated action plan then drives 4×23 trusted ArrowUp events.
            # On the retry screen Retry run is already starting room one.
            # The active run has opened and the HUD is live, so run the first gate
            # through the game's visible pause menu, then resume normally.
            if not frame.locator("#menu").is_visible():
                frame.locator("#pause").click()
            expect(frame.locator("#menu")).to_be_visible()
            report["win"] = clear_standard(page, frame, plan, lead["latency_ticks"])
            win_state = wait(page, lambda state: state["resultCount"] == 2, timeout=10)
            row = win_state["results"][-1]
            assert row["modeId"] == "world-anarchy" and row["outcome"] == "win" and row["assisted"] is False, row
            assert row["score"][0] == report["win"]["visible_score"] and row["score"][1] == 0, (row, report["win"])
            assert win_state["activeRunId"] is None and win_state["badges"] == ["world-anarchy"], win_state
            final_shot = OUT / "four-room-win.png"
            page.screenshot(path=str(final_shot), full_page=True)
            report["win"].update({"result": row, "history": win_state["history"], "badges": win_state["badges"],
                                  "screenshot": final_shot.name, "screenshot_sha256": sha(final_shot)})

            page.reload(wait_until="load")
            refreshed = snap(page)
            assert refreshed["resultCount"] == 0 and refreshed["history"] == win_state["history"], refreshed
            assert refreshed["badges"] == ["world-anarchy"] and len(refreshed["clips"]) == 1, refreshed
            report["reload"] = {key: refreshed[key] for key in ("history", "badges", "profileRevision", "clips", "durableWrites")}
            report["replay"] = replay_saved(page, row["runId"], OUT)
            assert not report["requests"] and not report["page_errors"] and not report["console_errors"], report
            assert sha(app) == digest, "app changed during qualification"
            report["status"] = "PASS"
            context.close()
            browser.close()
    except BaseException as error:
        report["failure"] = {"message": str(error)[:800],
                             "trace": "".join(traceback.format_tb(error.__traceback__))[-1600:]}
        if page:
            try:
                failure_shot = OUT / "failure-screen.png"
                page.screenshot(path=str(failure_shot), full_page=True, timeout=3000)
                report["failure"]["screenshot"] = failure_shot.name
                report["failure"]["screenshot_sha256"] = sha(failure_shot)
            except Exception:
                pass
        raise
    finally:
        report["ended_utc"] = now()
        emit(report_path, report)
        print(report["status"], report_path, flush=True)


if __name__ == "__main__":
    main()
