"""Stage F natural-input Windowball circuit qualification.

This driver reads public readout telemetry and sends only ordinary keyboard
events. It never writes game, clock, storage, or replay state.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
HUB_TESTS = ROOT / "tests" / "hub"
WINDOWBALL_TESTS = ROOT / "tests" / "windowball"
sys.path.insert(0, str(HUB_TESTS))
sys.path.insert(0, str(WINDOWBALL_TESTS))

from common import enter, leave, session, snap, wait
from film import watch_saved
from integrated_court import frame_state, readout_controller, start_circuit, wait_tick


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--width", default=1350, type=int)
    parser.add_argument("--height", default=900, type=int)
    cli = parser.parse_args()
    cli.out.mkdir(exist_ok=True, parents=True)
    cli.touch = False
    cli.quick = False
    return cli


def run(cli, page, report):
    report["scope"] = (
        "Actual hub entry, ordinary Circuit selection, two local keyboard seats, "
        "cross-world transfer, natural terminal, saved result, reload, and replay."
    )
    report["evidence_dir"] = str(cli.out.resolve())
    report["input_provenance"] = "Playwright keyboard down/up only; no page.evaluate writes or clock/storage/action injection."
    report["candidate_digest_policy"] = "Recorded by shared session; no exact digest gate, so this driver can assess later candidates unchanged."
    initial = snap(page)
    assert initial["resultCount"] == 0 and initial["history"] == [] and initial["badges"] == [], initial
    report["fresh_profile"] = {k: initial[k] for k in ("resultCount", "history", "badges", "profileRevision", "durableWrites")}

    frame = enter(page, "windowball")
    report["entry"] = {"mode": "windowball", "title": frame.locator("h1").inner_text(),
                       "back_visible": frame.locator("#back").is_visible()}
    state = start_circuit(page, frame, report)
    start_venue = report["initial_state"]["venue"]
    ball_id = report["ball_identity"]
    report["local_seat_inputs"] = {
        "seat_0": ["w", "s"], "seat_1": ["ArrowUp", "ArrowDown"],
        "initial_simultaneous_input": ["w", "ArrowDown"],
        "input_method": "actual browser keyboard events",
    }

    transfer_deadline = time.monotonic() + 170
    while time.monotonic() < transfer_deadline:
        state = frame_state(frame)
        if state["transfers"] >= 1:
            break
        page.wait_for_timeout(25)
    assert state["transfers"] >= 1 and state["venue"] != start_venue, (start_venue, state)
    assert state["ball"] == ball_id, (ball_id, state)
    report["first_transfer"] = {"from": start_venue, "after": state, "tick": state["tick"],
                                "same_ball_id": state["ball"] == ball_id}
    page.screenshot(path=cli.out / "live-transfer.png", full_page=True)

    # This controller reads the rendered game's own readout and moves both real
    # seats through keyboard input. The simulation remains at its native rate.
    controller_deadline = time.monotonic() + 165
    controller = readout_controller(page, frame, controller_deadline, report,
                                     report["initial_paddle_estimate"])
    state = frame_state(frame)
    if state["phase"] != "end":
        end_deadline = time.monotonic() + 35
        while time.monotonic() < end_deadline and state["phase"] != "end":
            page.wait_for_timeout(100)
            state = frame_state(frame)
    assert state["phase"] == "end", ("no natural terminal in bounded real-time window", state)
    report["terminal_observed"] = {**state, "controller": controller}
    page.screenshot(path=cli.out / "terminal-in-frame.png", full_page=True)

    hub = wait(page, lambda s: s["resultCount"] == 1 and s["activeRunId"] is None, timeout=12)
    row = hub["history"][-1]
    assert row["modeId"] == "windowball" and row["route"] == "standalone", row
    assert row["score"] == state["score"] and row["outcome"] in ("win", "loss", "draw"), (row, state)
    assert row["resultId"] in hub["clips"], (row, hub["clipIssue"])
    report["hub_result"] = {"row": row, "clipIssue": hub["clipIssue"], "history": hub["history"],
                            "badges": hub["badges"], "durableWrites": hub["durableWrites"]}
    page.screenshot(path=cli.out / "hub-result.png", full_page=True)

    leave(page, "windowball")
    before_reload = snap(page)
    assert before_reload["history"] == [row] and row["resultId"] in before_reload["clips"], before_reload
    page.reload()
    after_reload = snap(page)
    assert after_reload["history"] == [row] and row["resultId"] in after_reload["clips"], after_reload
    assert after_reload["resultCount"] == 0 and after_reload["durableWrites"] == 0, after_reload
    report["after_reload"] = {"history": after_reload["history"], "clips": after_reload["clips"],
                              "badges": after_reload["badges"], "profileRevision": after_reload["profileRevision"]}
    report["replay_speed"] = "ordinary native rate; no clock adjustment"
    report["replay"] = watch_saved(page, row["runId"], cli.out, timeout=180, require_match=True)
    final = snap(page)
    assert final["history"] == [row] and final["badges"] == after_reload["badges"], final
    report["after_replay"] = {"history": final["history"], "badges": final["badges"],
                              "durableWrites": final["durableWrites"], "replay": final["replay"]}


if __name__ == "__main__":
    cli = parse_args()
    with session(cli, "stage-f-windowball") as (page, report):
        run(cli, page, report)
