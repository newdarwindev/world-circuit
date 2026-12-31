"""Offline UI-only Zoo Shift integration run against a pinned composed hub."""
from __future__ import annotations

import hashlib
import json
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/hub"))
from common import child, enter, expect, inputs, leave, session, snap, wait
from film import watch_saved

PIN = "12dfce551ccade31cfbff716475ce003c8515209ec4987966b1aec42c3ceefb5"


def wait_room(frame, room):
    positions = {0: ("25%", "25%"), 1: ("75%", "25%"),
                 2: ("25%", "75%"), 3: ("75%", "75%"),
                 4: ("50%", "50%")}
    expected = list(positions[room])
    end = time.monotonic() + 5
    while time.monotonic() < end:
        got = frame.locator("#runner").evaluate("e=>[e.style.left,e.style.top]")
        if got == expected:
            return
        frame.page.wait_for_timeout(35)
    raise AssertionError(("runner did not reach room", room, got))


def pipeline(frame):
    rounds, deliveries = 0, 0
    for count in (4, 5, 6):
        for _ in range(count):
            pick = frame.locator("#arena button.pick").first
            pick.wait_for(state="visible")
            origin = int(pick.get_attribute("id").removeprefix("room"))
            pick.click()
            wait_room(frame, origin)
            frame.page.keyboard.press("Space")
            frame.locator("#midway").click()
            wait_room(frame, 4)
            frame.page.keyboard.press("Space")
            drop = frame.locator("#arena button.drop").first
            drop.wait_for(state="visible")
            destination = int(drop.get_attribute("id").removeprefix("room"))
            drop.click()
            wait_room(frame, destination)
            frame.page.keyboard.press("Space")
            deliveries += 1
        rounds += 1
        if rounds < 3:
            expect(frame.locator("#headline")).to_have_text("Round clear!")
            frame.get_by_role("button", name="Next round", exact=True).click()
    expect(frame.locator("#headline")).to_have_text("Activity clear!")
    assert deliveries == 15
    return {"rounds": rounds, "deliveries": deliveries, "visible_terminal": "Activity clear!"}


def raid(frame):
    observed = []
    for seat in (0, 1):
        plan = frame.locator(f"#plan{seat}")
        while "Ready!" not in plan.inner_text():
            next_part = plan.locator("b").first.inner_text()
            frame.locator(f".station:nth-child({seat + 1}) .pads button").filter(has_text=next_part).click()
        frame.locator(".fit").nth(seat).click()
        observed.append({"seat": seat, "parts": "three distinct visible ordered parts", "fit": True})
    expect(frame.locator("#headline")).to_have_text("Activity clear!", timeout=6000)
    return {"seats": observed, "visible_terminal": "Activity clear!"}


def signal(frame):
    rounds = []
    for _ in range(4):
        code = frame.locator(".code > div").inner_text().splitlines()[-1].strip()
        frame.get_by_role("button", name="Pass to receiver · Space", exact=True).click()
        expect(frame.locator(".receiver")).to_be_visible()
        start_room = frame.locator(".local-symbol").inner_text()
        for _ in range(4):
            if code in frame.locator(".local-symbol").inner_text():
                break
            frame.get_by_role("button", name="Next room →", exact=True).click()
        assert code in frame.locator(".local-symbol").inner_text(), (code, frame.locator(".local-symbol").inner_text())
        frame.get_by_role("button", name="Confirm local symbol · Space", exact=True).click()
        rounds.append({"called_symbol": code, "runner_started_at": start_room})
    expect(frame.locator("#headline")).to_have_text("Activity clear!", timeout=6000)
    return {"rounds": rounds, "visible_terminal": "Activity clear!"}


def duel(frame):
    rooms = ("Art Studio", "Library", "Café", "Stage")
    completed = []
    for _ in range(4):
        hint = frame.locator("#hint").inner_text()
        name = next(room for room in rooms if room in hint)
        card = rooms.index(name)
        frame.locator(f"#choices1 button[data-act='r{card}']").click()
        frame.locator(f"#choices2 button[data-act='p2r{card}']").click()
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            belt = frame.locator("#belt")
            if belt.evaluate("e=>e.classList.contains('inside') && e.classList.contains('inside2')"):
                break
            frame.page.wait_for_timeout(12)
        else:
            raise AssertionError("both visible cursor markers did not enter the stamp gate")
        frame.get_by_role("button", name="Fox stamp now · Space", exact=True).click()
        frame.get_by_role("button", name="Bear stamp now · L", exact=True).click()
        completed.append(name)
    expect(frame.locator("#headline")).to_have_text("Activity clear!", timeout=6000)
    return {"cards": completed, "visible_terminal": "Activity clear!"}


def play_shift(page):
    frame = enter(page, "zoo-shift")
    frame.locator("#fullShift").click()
    frame.get_by_role("button", name="Two local players", exact=True).click()
    wait(page, lambda state: state["activeRunId"] is not None)
    facts = {"activities": []}
    facts["activities"].append({"name": "Hot Potato Pipeline", **pipeline(frame)})
    for name, play in (("Desk Raid", raid), ("Signal Jam", signal), ("Deadline Duel", duel)):
        frame.get_by_role("button", name="Next activity", exact=True).click()
        frame.get_by_role("button", name=f"Start {name}", exact=True).click()
        facts["activities"].append({"name": name, **play(frame)})
    expect(frame.locator("#headline")).to_have_text("Perfect shift!", timeout=8000)
    facts["recap"] = frame.locator("#detail").inner_text() if frame.locator("#detail").count() else frame.locator("#sheet").inner_text()
    expect(frame.locator("#sheet")).to_contain_text("Perfect-shift ribbon earned!")
    state = wait(page, lambda value: value["resultCount"] == 1)
    row = state["results"][0]
    assert row["modeId"] == "zoo-shift" and row["outcome"] == "win" and row["assisted"] is False, row
    assert state["badges"] == ["zoo-shift"] and state["durableWrites"] == 1, state
    assert len(state["clips"]) == 1, state["clipIssue"]
    facts["result"] = row
    facts["parent_journal"] = state["history"]
    facts["bridge_run_closed"] = state["activeRunId"] is None
    leave(page, "zoo-shift")
    return facts, row


def main():
    cli = inputs()
    app = cli.app.resolve()
    digest = hashlib.sha256(app.read_bytes()).hexdigest()
    assert digest == PIN, ("pinned composed artifact changed", digest)
    with session(cli, "zoo-perfect-shift") as (page, report):
        facts, row = play_shift(page)
        report["scope"] = "Fresh offline Chrome context; ordinary visible browser controls operated both local player seats; no game test hooks or synthetic terminal inputs."
        report["perfect_shift"] = facts
        page.reload()
        refreshed = snap(page)
        assert refreshed["resultCount"] == 0 and refreshed["history"] == [row], refreshed
        assert refreshed["badges"] == ["zoo-shift"] and len(refreshed["clips"]) == 1, refreshed
        report["after_reload"] = {key: refreshed[key] for key in ("history", "badges", "profileRevision", "clips", "durableWrites")}
        replay = watch_saved(page, row["runId"], cli.out / "zoo-perfect-shift", timeout=65, require_match=True)
        report["replay"] = replay
        report["status"] = "PASS"


if __name__ == "__main__":
    main()
