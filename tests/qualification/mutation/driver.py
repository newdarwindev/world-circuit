#!/usr/bin/env python3
"""Offline visible-control qualification for the assembled Game Mutation build."""
from __future__ import annotations

import argparse
import atexit
import hashlib
import json
import os
import re
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[3]
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
EXPECTED = "37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346"
GAMES = ("Parcel Pinball", "Lantern Relay", "Bridge Parade", "Stack Garden")
ACTIVE_REPORT = None
ACTIVE_PATH = None


def stamp():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def persist_report():
    if ACTIVE_REPORT is not None and ACTIVE_PATH is not None:
        ACTIVE_PATH.write_text(json.dumps(ACTIVE_REPORT, indent=2, ensure_ascii=False) + "\n")


atexit.register(persist_report)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fit(context, page, width=1350, height=900):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    for _ in range(3):
        session.send("Browser.setWindowBounds", {"windowId": win["windowId"],
            "bounds": {"width": max(width, win["bounds"]["width"]), "height": height + 170}})
        page.wait_for_timeout(120)
        if page.evaluate("[innerWidth,innerHeight]") == [width, height]:
            break
        page.set_viewport_size({"width": width, "height": height})
    actual = page.evaluate("[innerWidth,innerHeight]")
    bounds = session.send("Browser.getWindowForTarget")["bounds"]
    session.detach()
    assert actual == [width, height], (actual, bounds)
    return {"viewport": actual, "outer": bounds}


def visible_state(f):
    return {key: f.locator("#" + key).inner_text() for key in
            ("phase", "name", "goal", "score", "time", "feedback", "action")}


def wait_hint(f, prefix, timeout=5):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        value = f.locator("#feedback").inner_text()
        if value.startswith(prefix):
            return value
        time.sleep(0.05)
    raise AssertionError({"waiting_for": prefix, "state": visible_state(f)})


def start_game(f):
    label = f.locator("#action").inner_text()
    if label not in {"Launch", "Light", "Step", "Drop"}:
        # Ready state uses Play baseline / Play practice / Start round N.
        f.locator("#action").click()
    expect(f.locator("#phase")).to_contain_text(re.compile("Baseline|Mutation|Practice"), timeout=3000)


def act(f):
    f.locator("#action").click()


def clear_parcel(f):
    start_game(f)
    rows = []
    for n in range(6):
        deadline = time.monotonic() + 5
        hint = f.locator("#feedback").inner_text()
        while time.monotonic() < deadline and not hint.startswith(("Circle parcel", "Diamond parcel")):
            time.sleep(0.05)
            hint = f.locator("#feedback").inner_text()
        assert hint.startswith(("Circle parcel", "Diamond parcel")), hint
        direction = "right" if hint.startswith("Circle") else "left"
        f.locator("#" + direction).click()
        f.locator("#" + direction).click()
        aimed = f.locator("#feedback").inner_text()
        # If two nudges overshoot, use visible feedback to return toward centre.
        for _ in range(6):
            if "on target" in aimed:
                break
            f.locator("#" + ("left" if direction == "right" else "right")).click()
            aimed = f.locator("#feedback").inner_text()
        assert "on target" in aimed, (hint, aimed)
        prior = int(f.locator("#goal").inner_text().split(" / ")[0])
        act(f)
        expect(f.locator("#goal")).to_have_text(f"{prior + 1} / 6", timeout=5000)
        rows.append({"hint": hint, "aimed": aimed, "goal": f.locator("#goal").inner_text()})
    return rows


def clear_lantern(f):
    start_game(f)
    rows = []
    for _ in range(5):
        hint = wait_hint(f, "Pack ", 6)
        pack = hint.split(" · ", 1)[0].removeprefix("Pack ").split(" / ")[0]
        # Read the currently visible lamps by cycling through five and returning.
        at = int(hint.split("Lamp ", 1)[1].split()[0]) - 1
        desired = None
        for step in range(5):
            current = f.locator("#feedback").inner_text()
            lamp = current.split(" · ", 1)[1].split()[2]
            lit = " lit" in current
            if lamp == pack and not lit:
                desired = at
                break
            f.locator("#right").click()
            at = (at + 1) % 5
        assert desired is not None, {"pack": pack, "state": visible_state(f)}
        aimed = f.locator("#feedback").inner_text()
        act(f)
        expect(f.locator("#score")).not_to_have_text("0", timeout=2500)
        rows.append({"pack": pack, "target": aimed, "goal": f.locator("#goal").inner_text()})
        if f.locator("#goal").inner_text() != "5 / 5":
            time.sleep(0.52)
    return rows


def clear_bridge(f):
    start_game(f)
    rows = []
    for _ in range(32):
        if int(f.locator("#goal").inner_text().split(" / ")[0]) >= 4:
            break
        hint = wait_hint(f, "Lane ")
        lane = int(hint.split(" · ")[0].removeprefix("Lane ")) - 1
        target = int(hint.split(" · ")[1].split()[2]) - 1
        d = (target - lane) % 3
        if d == 1:
            f.locator("#right").click()
        elif d == 2:
            f.locator("#left").click()
        aimed = f.locator("#feedback").inner_text()
        assert f"Lane {target + 1}" in aimed and f"Star in {target + 1}" in aimed, (hint, aimed)
        # A prior correct step occupies the game’s seven-tick input lock. Keep
        # this visible-control driver within the normal action cadence.
        time.sleep(0.18)
        act(f)
        try:
            expect(f.locator("#feedback")).not_to_have_text(aimed, timeout=1800)
        except AssertionError:
            raise AssertionError({"bridge_step_stalled": aimed, "state": visible_state(f)})
        rows.append({"hint": hint, "aimed": aimed, "goal": f.locator("#goal").inner_text()})
    assert f.locator("#goal").inner_text() == "4 / 4", {"rows": rows, "state": visible_state(f)}
    return rows


def clear_stack(f):
    start_game(f)
    rows = []
    idle = 0
    while int(f.locator("#goal").inner_text().split(" / ")[0]) < 4:
        hint = wait_hint(f, "Planter ", 4) if f.locator("#feedback").inner_text().startswith("Planter ") else None
        if hint is None:
            time.sleep(0.07)
            idle += 1
            assert idle < 160, visible_state(f)
            continue
        plant = int(hint.split(" · ")[0].removeprefix("Planter "))
        level = int(hint.split(" · ")[1].split(" / ")[0])
        cap = int(f.locator("#v0").inner_text())
        if level < cap:
            before = int(f.locator("#score").inner_text())
            act(f)
            expect(f.locator("#score")).to_have_text(str(before + int(f.locator("#v1").inner_text())), timeout=2500)
            rows.append({"hint": hint, "goal": f.locator("#goal").inner_text()})
        else:
            time.sleep(0.055)
        idle += 1
        assert idle < 200, visible_state(f)
    return rows


CLEAR = {GAMES[0]: clear_parcel, GAMES[1]: clear_lantern, GAMES[2]: clear_bridge, GAMES[3]: clear_stack}


def choose_patch(f, n):
    f.get_by_role("button", name=f"Vote for round {n}").click()
    cards = [f.locator("#card0").inner_text(), f.locator("#card1").inner_text()]
    # Prefer a change that makes the visible goal easier to reach.
    game = f.locator("#name").inner_text()
    def preference(card, index):
        pair = re.search(r"(\d+)\s*→\s*(\d+)", card)
        before, after = map(int, pair.groups()) if pair else (0, 0)
        if game == GAMES[0]:
            return (100 + after if "WALL BOUNCES" in card else 50 + after if "GATE POINTS" in card else 0)
        if game == GAMES[1]:
            return (100 + after if "CARRY CAPACITY" in card else 50 + after if "LIGHT DURATION" in card else 0)
        if game == GAMES[2]:
            return (100 + after if "STRIPED STEP" in card else 50 + after if "TURN EVERY" in card else 0)
        if "STACK HEIGHT" in card:
            return 100 - after
        if "BLOCK POINTS" in card:
            return 50 + after
        return 0
    pick = max(range(2), key=lambda i: (preference(cards[i], i), -i))
    f.locator(f"#card{pick}").click()
    f.locator("#choices").get_by_role("button", name=f"Start round {n}").click()
    return {"round": n, "cards": cards, "chosen": "A" if pick == 0 else "B",
            "visible_rules": [f.locator(f"#v{i}").inner_text() for i in range(3)]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args()
    app = args.app.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    digest = sha(app)
    assert digest == EXPECTED, {"expected": EXPECTED, "actual": digest, "app": str(app)}
    report = {"started_utc": stamp(), "app": str(app), "app_sha256": digest,
              "mode": "assembled hub, offline Chrome, ordinary visible buttons/keys, natural wall clock",
              "status": "INCOMPLETE", "requests": [], "page_errors": [], "games": []}
    global ACTIVE_REPORT, ACTIVE_PATH
    ACTIVE_REPORT, ACTIVE_PATH = report, out / "report.json"
    persist_report()
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        context = browser.new_context(viewport={"width": 1350, "height": 900}, offline=True,
                                      reduced_motion="reduce")
        page = context.new_page()
        page.set_default_timeout(6000)
        page.on("pageerror", lambda e: report["page_errors"].append(str(e)))
        page.on("request", lambda r: report["requests"].append(r.url) if r.url.startswith(("http:", "https:")) else None)
        report["browser"] = browser.version
        report["window_fit"] = fit(context, page)
        page.goto(app.as_uri(), wait_until="load")
        for name in GAMES:
            page.locator("#venues article#game-mutation button").click()
            expect(page.locator("#player")).to_be_visible()
            f = page.frame_locator("#player")
            expect(f.locator("nav button").filter(has_text=name)).to_be_visible()
            f.get_by_role("button", name=name).click()
            expect(f.locator("#name")).to_have_text(name)
            try:
                baseline = CLEAR[name](f)
            except BaseException:
                page.screenshot(path=out / (name.lower().replace(" ", "-") + "-failure.png"), full_page=True)
                raise
            expect(f.locator("#modal[open]")).to_be_visible(timeout=5000)
            expect(f.locator("#heading")).to_contain_text("Target reached")
            page.screenshot(path=out / (name.lower().replace(" ", "-") + "-baseline.png"))
            game = {"name": name, "baseline": baseline, "baseline_state": visible_state(f)}
            if name == GAMES[0]:
                f.get_by_role("button", name="Vote for round 1").click()
                cards = [f.locator("#card0").inner_text(), f.locator("#card1").inner_text()]
                pick = 0
                f.locator("#card0").click()
                f.locator("#choices").get_by_role("button", name="Start round 1").click()
                changed = CLEAR[name](f)
                expect(f.locator("#modal[open]")).to_be_visible(timeout=5000)
                f.get_by_role("button", name="Undo last patch").click()
                undo = CLEAR[name](f)
                f.get_by_role("button", name="Vote for round 1").click()
                f.get_by_role("button", name="Abstain").click()
                expect(f.locator("#heading")).to_contain_text("Current rules stay active")
                f.get_by_role("button", name="Vote again").click()
                f.locator("#card0").click()
                f.locator("#choices").get_by_role("button", name="Start round 1").click()
                changed_again = CLEAR[name](f)
                expect(f.locator("#modal[open]")).to_be_visible(timeout=5000)
                f.get_by_role("button", name="Practice A").click()
                f.locator("#action").click()
                expect(f.locator("#phase")).to_contain_text("Practice")
                f.locator("#retry").click()
                expect(f.locator("#modal[open]")).to_be_visible(timeout=4000)
                game["mutation_lifecycle"] = {"cards": cards, "initial_changed": changed,
                    "undo_replay": undo, "abstained": True, "replay_after_vote": changed_again,
                    "practice_exit": True}
                for n in range(2, 6):
                    vote = choose_patch(f, n)
                    progress = CLEAR[name](f)
                    expect(f.locator("#modal[open]")).to_be_visible(timeout=5000)
                    game["mutation_lifecycle"].setdefault("later_rounds", []).append({**vote, "progress": progress})
            else:
                vote = choose_patch(f, 1)
                changed = CLEAR[name](f)
                expect(f.locator("#modal[open]")).to_be_visible(timeout=5000)
                game["mutation"] = {**vote, "progress": changed}
                if name == GAMES[3]:
                    f.get_by_role("button", name="Retry round").click()
                    expect(f.locator("#goal")).to_have_text("0 / 4")
                    time.sleep(31)
                    expect(f.locator("#heading")).to_contain_text("Time’s up", timeout=4000)
                    f.get_by_role("button", name="Retry round").click()
                    expect(f.locator("#goal")).to_have_text("0 / 4")
                    game["loss_retry"] = {"loss_heading": "Time’s up", "retry_goal": "0 / 4",
                                           "retry_clock": f.locator("#time").inner_text()}
            report["games"].append(game)
            persist_report()
            page.screenshot(path=out / (name.lower().replace(" ", "-") + "-changed.png"))
            # Return to venue list using the host's visible session control.
            page.locator("#leave").click()
            expect(page.locator("#venues article#game-mutation button")).to_be_visible()
            if name == GAMES[0]:
                record = page.locator("#result-list button.watch").first
                expect(record).to_be_visible(timeout=5000)
                run_id = record.get_attribute("data-run")
                record.click()
                expect(page.locator("#wc-progress")).to_contain_text("Watching replay", timeout=5000)
                expect(page.locator("#wc-progress")).to_contain_text("Replay matched", timeout=30000)
                page.screenshot(path=out / "parcel-pinball-replay.png")
                game["saved_replay"] = {"run_id": run_id, "result": page.locator("#wc-progress").inner_text()}
                page.locator("#leave").click()
        assert not report["requests"], report["requests"]
        assert not report["page_errors"], report["page_errors"]
        context.close()
        browser.close()
    report["ended_utc"] = stamp()
    report["status"] = "PASS"
    persist_report()
    print(json.dumps({"status": report["status"], "out": str(out), "sha256": digest}, indent=2))


if __name__ == "__main__":
    main()
