#!/usr/bin/env python3
"""Offline integrated G05 browser QA for the World Circuit hub.

Inputs are ordinary visible controls. The only source-derived planner call
uses the displayed seed and public deterministic layout function to choose a
safe path to a visible lava tile; it never reads or writes live game state.
"""
from __future__ import annotations

import argparse
from hashlib import sha256
import json
import math
from pathlib import Path
import sys

from common import ROOT, child, enter, expect, fit, leave, session, snap, wait
from film import watch_saved

DEFAULT_APP = ROOT / "dist/dev18/World-Circuit.html"
EXPECTED_SHA = "07fce49f919db2ecaa7468c652829e898712148cefedc78e704dde4320ce7bcb"
ROUTE = [1, 1, -9, -9, 1, 1, 9, 9, 9, 9, 1, 1, -9, -9, -9, -9, -1, -1, 9, 9]


def parse_cli():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", type=Path, default=DEFAULT_APP)
    ap.add_argument("--output", type=Path,
                    default=ROOT / "tests/integration/quarry/evidence")
    ap.add_argument("--expected-sha", default=EXPECTED_SHA)
    return ap.parse_args()


def open_guide(frame):
    frame.locator("#help").click()
    frame.locator("#menu[open]").wait_for()
    frame.locator("#guide").wait_for(state="visible")


def start_world_poll(frame, seed_out):
    frame.get_by_role("button", name="Open Quarry / Orchard challenge").click()
    frame.locator("#quarry-dialog[open]").wait_for()
    status = frame.locator("#quarry-status")
    seed_text = status.inner_text().splitlines()[0]
    seed = int(seed_text.split()[1])
    seed_out.append(seed)
    frame.locator('#quarry-votes button[data-choice="quarry"]').click()
    expect(status).to_contain_text("WORLD · closes in", timeout=2000)
    expect(status).to_contain_text("READY · quarry", timeout=12000)
    expect(frame.locator("#quarry-start")).to_be_visible()
    return seed


def public_lava_plan(frame, seed):
    """Plan from displayed seed using the public source generator algorithm."""
    route = [36]
    for target in (20, 58, 24, 40):
        x, y = route[-1] % 9, route[-1] // 9
        tx, ty = target % 9, target // 9
        while x != tx:
            x += 1 if tx > x else -1
            route.append(y * 9 + x)
        while y != ty:
            y += 1 if ty > y else -1
            route.append(y * 9 + x)
    route_set = set(route)
    rand_state = seed ^ 0x5F3759DF

    def rand():
        nonlocal rand_state
        rand_state = (1664525 * rand_state + 1013904223) & 0xFFFFFFFF
        return rand_state / 4294967296

    safe = []
    for cell in range(81):
        x, y = cell % 9, cell // 9
        wave = math.sin(x * .68) * math.cos(y * .63)
        height = max(0, min(3, math.floor(1.1 + wave * .9 + rand() * .8 + .5)))
        safe.append(height > 0 or cell in route_set)

    queue, previous = [36], {36: None}
    target = None
    for at in queue:
        for direction in (-9, -1, 1, 9):
            nxt = at + direction
            if nxt < 0 or nxt >= 81 or (direction == 1 and at % 9 == 8) or (direction == -1 and at % 9 == 0):
                continue
            if not safe[nxt]:
                target = (at, direction, nxt)
                break
        if target:
            break
        for nxt in (at - 9, at - 1, at + 1, at + 9):
            if nxt < 0 or nxt >= 81 or (nxt == at - 1 and at % 9 == 0) or (nxt == at + 1 and at % 9 == 8):
                continue
            if safe[nxt] and nxt not in previous:
                previous[nxt] = at
                queue.append(nxt)
    if target is None:
        raise AssertionError("No reachable visible lava tile for displayed seed")
    at, into, lava = target
    cells = []
    while previous[at] is not None:
        cells.append(at)
        at = previous[at]
    cells.reverse()
    last = 36
    dirs = []
    for cell in cells:
        dirs.append(cell - last)
        last = cell
    return {"dirs": dirs, "into": into, "from": target[0], "lava": lava}


def move(frame, direction, delay=285):
    keys = {-9: "ArrowUp", -1: "ArrowLeft", 1: "ArrowRight", 9: "ArrowDown"}
    frame.page.keyboard.press(keys[direction])
    frame.page.wait_for_timeout(delay)


def lose_and_retry(frame, seed):
    frame.locator("#quarry-start").click()
    plan = public_lava_plan(frame, seed)
    falls = []
    for hearts_left in (2, 1, 0):
        for d in plan["dirs"]:
            move(frame, d)
        move(frame, plan["into"])
        if hearts_left:
            frame.wait_for_timeout(2150)
        falls.append(frame.locator("#quarry-status").inner_text())
        assert f"♥ {hearts_left}" in falls[-1], falls[-1]
    expect(frame.locator("#quarry-retry")).to_be_visible(timeout=5000)
    terminal_status = frame.locator("#quarry-status").inner_text()
    assert "RUN ENDED · LOSS" in terminal_status, terminal_status
    frame.locator("#quarry-retry").click()
    expect(frame.locator("#quarry-status")).to_contain_text("WORLDVOTE", timeout=2000)
    return {"plan": plan, "falls": falls, "loss_status": terminal_status,
            "retry_status": frame.locator("#quarry-status").inner_text()}


def win_route(frame):
    # Public route: start 36, ordered beacons 20/58/24, then exit 40.
    expect(frame.locator("#quarry-status")).to_contain_text("READY · quarry", timeout=12000)
    frame.locator("#quarry-start").click()
    for d in ROUTE:
        move(frame, d)
    expect(frame.locator("#quarry-retry")).to_be_visible(timeout=5000)
    visible = frame.locator("#quarry-status").inner_text()
    assert "QUARRY CLEARED · WIN" in visible, visible
    lines = visible.splitlines()
    score = int(next(x.split("Score", 1)[1].strip() for x in lines if "Score" in x))
    return {"terminal_status": visible, "visible_score": score, "route_actions": len(ROUTE)}


def main():
    cli = parse_cli()
    app = cli.app.resolve()
    out = cli.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    app_sha = sha256(app.read_bytes()).hexdigest()
    if app_sha != cli.expected_sha:
        raise SystemExit(f"App SHA mismatch: expected {cli.expected_sha}, got {app_sha}")

    with session(type("CLI", (), {"app": app, "out": out, "width": 1350,
                                  "height": 900, "touch": False})(), "quarry") as (page, report):
        report.update(scope="Integrated G05 UI; visible input and visible terminal state; offline local Chrome",
                      expected_app_sha256=cli.expected_sha, source_app_sha256=app_sha,
                      checks={}, planner="visible seed + public deterministic layout; keyboard input only")
        assert page.locator("#venues article").count() == 8
        assert snap(page)["resultCount"] == 0

        # Verify entry and baseline route controls from the hub.
        frame = enter(page, "world-anarchy")
        expect(frame.locator("#go")).to_contain_text("Start run")
        frame.locator("#go").click()
        expect(frame.locator("#go")).to_contain_text("Pause", timeout=3000)
        expect(frame.locator("#pause")).to_be_visible()
        page.keyboard.press("p")
        frame.locator("#menu[open]").wait_for()
        paused_accessible = frame.get_by_role("button", name="Open Quarry / Orchard challenge").is_visible()
        report["checks"]["paused_active_challenge_accessible"] = paused_accessible
        # Return to hub before the challenge journey so its saved result starts clean.
        leave(page, "world-anarchy")
        page.reload()
        assert snap(page)["resultCount"] == 0

        frame = enter(page, "world-anarchy")
        open_guide(frame)
        seeds = []
        seed = start_world_poll(frame, seeds)
        report["checks"]["visible_seed"] = seed
        loss = lose_and_retry(frame, seed)
        report["checks"]["loss_retry"] = loss
        won = win_route(frame)
        report["checks"]["win"] = won
        assert won["visible_score"] == 800, won

        # Closing the challenge returns to the in-game guide; host result is visible.
        frame.locator("#quarry-close").click()
        frame.locator("#quarry-dialog").wait_for(state="hidden")
        state = wait(page, lambda s: s["resultCount"] == 2, timeout=7)
        loss_row, row = state["results"]
        assert loss_row["outcome"] == "loss" and loss_row["modeId"] == "world-anarchy", loss_row
        assert row["modeId"] == "world-anarchy" and row["modeVersion"] == "v1", row
        assert row["outcome"] == "win" and row["score"] == [won["visible_score"], 0], row
        assert state["badges"] == ["world-anarchy"], state["badges"]
        assert state["durableWrites"] == 2 and len(state["clips"]) == 2, state
        report["checks"]["result_before_reload"] = {"rows": state["results"], "badges": state["badges"],
            "durableWrites": state["durableWrites"], "clipIssue": state["clipIssue"]}
        page.screenshot(path=out / "win.png")
        leave(page, "world-anarchy")
        expect(page.locator("#achievement-count")).to_have_text("1 / 8 badges")
        page.locator("#circuit-record summary").click()
        expect(page.locator("#result-list li")).to_have_count(2)
        visible_rows = page.locator("#result-list li").all_inner_texts()
        assert any("800" in item for item in visible_rows), visible_rows
        report["checks"]["visible_badge_and_score"] = {
            "badge_count": page.locator("#achievement-count").inner_text(),
            "history_rows": visible_rows,
            "terminal_score": won["visible_score"]}
        page.reload()
        after = snap(page)
        assert after["history"] == state["results"] and after["badges"] == ["world-anarchy"], after
        assert len(after["clips"]) == 2, after
        page.locator("#circuit-record summary").click()
        expect(page.locator("#result-list li")).to_have_count(2)
        report["checks"]["reload"] = {"history": after["history"], "badges": after["badges"],
                                      "clips": len(after["clips"]), "result_rows": len(after["history"])}
        (out / "replay").mkdir(exist_ok=True)
        report["checks"]["replay"] = watch_saved(page, row["runId"], out / "replay",
                                                   timeout=70, require_match=True)
        assert sha256(app.read_bytes()).hexdigest() == app_sha
        report["checks"]["paused_active_challenge_defect"] = paused_accessible
        if paused_accessible:
            report["status"] = "DEFECT: challenge reachable from paused active course"
            (out / "quarry-findings.json").write_text(json.dumps(report, indent=2) + "\n")
            raise AssertionError("Quarry challenge is visible in the paused active course menu")
        report["status"] = "PASS"


if __name__ == "__main__":
    main()
