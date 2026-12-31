#!/usr/bin/env python3
"""Natural-input G04 Shutters checks on an offline composed host build."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests" / "hub"))
from common import CHROME, child, enter, fit, snap, wait

NATURAL_PATH = ROOT / "tests" / "camera-tag" / "compose" / "natural.py"
spec = importlib.util.spec_from_file_location("g04_natural_helpers", NATURAL_PATH)
natural = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(natural)

EXPECTED_BUILD = "12dfce551ccade31cfbff716475ce003c8515209ec4987966b1aec42c3ceefb5"


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def snapshot_text(frame, ids):
    return {key: " ".join(frame.locator("#" + key).inner_text().split()) for key in ids}


def route_goal(frame):
    next_label = frame.locator("#next").inner_text()
    laps = int(re.findall(r"\d+", frame.locator("#laps").inner_text())[0])
    if "Finish" in next_label:
        return natural.ENDS[laps % 2]
    match = re.search(r"Gate (\d+)/(\d+)", next_label)
    if not match:
        return natural.GATES[0]
    gate_index, total = int(match.group(1)) - 1, int(match.group(2))
    order = list(range(total))
    if laps % 2:
        order.reverse()
    return natural.GATES[order[gate_index]]


def configure(frame, role="runner"):
    frame.locator("#composition").select_option("shutters")
    if frame.locator(f'#role [data-value="{role}"]').get_attribute("aria-pressed") != "true":
        frame.locator(f'#role [data-value="{role}"]').click()
    assert frame.locator("#composition").input_value() == "shutters"
    assert "Shutters" in frame.locator("#composition-note").inner_text()
    frame.locator("#start").click()
    expect(frame.locator("#live")).to_be_visible(timeout=7000)
    assert "SHUTTERS" in frame.locator("#round").inner_text()
    assert "Shutters" in frame.locator("#composition-status").inner_text()


def run_runner(page, frame, timeout=130):
    """Screenshot-guided visible arrow input; no game state is injected."""
    canvas = frame.locator("#world")
    held: set[str] = set()
    last_dash = 0.0
    started = time.monotonic()
    last_sample = started
    samples = []
    prior = None
    canvas.focus()
    while time.monotonic() - started < timeout:
        if frame.is_detached():
            return {"terminal": None, "frame_closed": True, "samples": samples,
                    "wall_seconds": round(time.monotonic() - started, 1)}
        if frame.locator("#end").is_visible():
            break
        try:
            png = canvas.screenshot()
        except Exception:
            if frame.is_detached():
                return {"terminal": None, "frame_closed": True, "samples": samples,
                        "wall_seconds": round(time.monotonic() - started, 1)}
            raise
        center = natural.lion_center(png, prior)
        wanted: set[str] = set()
        if center:
            prior = center
            image_width, image_height = natural.Image.open(__import__("io").BytesIO(png)).size
            pos = (center[0] * 960 / image_width, center[1] * 552 / image_height)
            if frame.is_detached() or frame.locator("#end").is_visible():
                break
            target = route_goal(frame)
            wp = natural.waypoint(pos, target)
            dx, dy = wp[0] - pos[0], wp[1] - pos[1]
            if abs(dx) > 7: wanted.add("ArrowRight" if dx > 0 else "ArrowLeft")
            if abs(dy) > 7: wanted.add("ArrowDown" if dy > 0 else "ArrowUp")
        for key in held - wanted:
            page.keyboard.up(key)
        for key in wanted - held:
            page.keyboard.down(key)
        held = wanted
        if time.monotonic() - last_dash > 3.55:
            page.keyboard.press("Space")
            last_dash = time.monotonic()
        page.wait_for_timeout(110)
        if time.monotonic() - last_sample >= 2:
            samples.append({"seconds": round(time.monotonic() - started, 1),
                "clock": frame.locator("#clock").inner_text(),
                "next": frame.locator("#next").inner_text(),
                "laps": frame.locator("#laps").inner_text(),
                "shutters": frame.locator("#composition-status").inner_text(),
                "avatar_detected": center is not None})
            last_sample = time.monotonic()
    for key in held:
        page.keyboard.up(key)
    if frame.is_detached():
        return {"terminal": None, "frame_closed": True, "samples": samples,
                "wall_seconds": round(time.monotonic() - started, 1)}
    frame.locator("#end").wait_for(state="visible", timeout=1000)
    result = snapshot_text(frame, ["winner", "result", "clock", "route-goal", "composition-status"])
    return {"terminal": result, "samples": samples, "wall_seconds": round(time.monotonic() - started, 1)}


def wait_idle_terminal(frame, timeout_ms):
    frame.locator("#end").wait_for(state="visible", timeout=timeout_ms)
    return snapshot_text(frame, ["winner", "result", "clock", "route-goal", "composition-status"])


def watch(page, report, label):
    page.on("pageerror", lambda error: report["page_errors"].append(str(error)[:220]))
    page.on("console", lambda message: report["console_errors"].append(message.text[:220])
        if message.type == "error" else None)
    page.on("request", lambda request: report["http_requests"].append(request.url)
        if request.url.startswith(("http:", "https:")) else None)


def new_page(browser, report, label):
    context = browser.new_context(offline=True, viewport={"width": 1350, "height": 900}, reduced_motion="reduce")
    page = context.new_page()
    page.set_default_timeout(6500)
    watch(page, report, label)
    report.setdefault("windows", {})[label] = fit(page, 1350, 900)
    return context, page


def start_guest(page):
    portal = enter(page, "portal-arcade")
    root = snap(page)
    portal_tick = portal.evaluate("WCGame.tick")
    portal.get_by_role("button", name="Camera Tag · guest mode").click()
    portal.get_by_role("button", name="Open Camera Tag").click()
    wait(page, lambda state: state["activeMode"] == "camera-tag" and state["frameReady"])
    guest = child(page)
    assert page.locator("#wc-suspended").count() == 1
    return portal, guest, root, portal_tick


def guest_case(browser, app, report, label, win):
    context, page = new_page(browser, report, label)
    try:
        page.goto(app.as_uri(), wait_until="load")
        portal, guest, before, portal_tick = start_guest(page)
        assert guest.locator('#mode [data-value="guest"]').get_attribute("aria-pressed") == "true"
        configure(guest, "runner")
        report[label] = {"route": "portal-guest", "role": "runner", "preset": "guest",
                         "start": snap(page)["results"][-1:]}
        run = run_runner(page, guest, timeout=85) if win else {
            "terminal": wait_idle_terminal(guest, 52000), "samples": [], "wall_seconds": 0}
        report[label]["run"] = run
        expected = "Lion wins!" if win else "Owl wins!"
        page.wait_for_function("wcSnapshot().activeMode==='portal-arcade' && !wcSnapshot().callerFrozen", timeout=7000)
        after = snap(page)
        assert after["guestEffects"] == before["guestEffects"] + (1 if win else 0), (before, after)
        assert page.locator("#wc-suspended").count() == 0 and page.locator("#player").count() == 1
        tick_after = portal.evaluate("WCGame.tick")
        assert tick_after >= portal_tick, (portal_tick, tick_after)
        rows = [row for row in after.get("results", []) if row.get("modeId") == "camera-tag"]
        assert rows and rows[-1].get("route") == "portal-guest" and rows[-1].get("outcome") == ("win" if win else "loss"), rows[-1:]
        terminal = run.get("terminal")
        if terminal:
            assert terminal["winner"] == expected, terminal
            if win:
                assert "3/3 gates" in terminal["result"] or "Runner survives timeout" in terminal["result"], terminal
            else:
                assert "2/2 captures" in terminal["result"], terminal
        assert run.get("frame_closed") is True, run
        report[label]["return"] = {"guestEffects_before": before["guestEffects"],
            "guestEffects_after": after["guestEffects"], "callerRestored": True,
            "result": rows[-1], "portal_tick_before": portal_tick, "portal_tick_after": tick_after}
        assert not report["page_errors"] and not report["http_requests"]
    finally:
        context.close()


def find_shutters_clip(page):
    values = page.evaluate("""()=>Object.keys(localStorage).filter(k=>k.startsWith('ndwc.film.v1.'))
      .map(k=>{try{return JSON.parse(localStorage.getItem(k))}catch{return null}}).filter(Boolean)""")
    clips = [clip for clip in values if clip.get("attempt", {}).get("modeId") == "camera-tag"]
    assert clips, "no Camera Tag replay was saved"
    clip = max(clips, key=lambda value: value.get("endTick", 0))
    inputs = clip.get("inputs", [])
    selects = [row for row in inputs if row.get("action", {}).get("type") == "select" and
               row.get("target", {}).get("selector") == "#composition" and
               row.get("action", {}).get("value") == "shutters"]
    assert selects, "replay does not register the Shutters selector input"
    states = [checkpoint.get("state", {}).get("game", {}) for checkpoint in clip.get("checkpoints", [])]
    shutter_states = [state.get("round", {}).get("composition") for state in states
                      if state.get("round", {}).get("composition")]
    assert shutter_states, "replay checkpoints omit Shutters state"
    assert all(state.get("preset") == "full" and len(state.get("shutters", [])) >= 1 for state in shutter_states)
    return clip, selects, shutter_states


def standalone_win_replay_reload(browser, app, report):
    context, page = new_page(browser, report, "standalone-win-replay")
    try:
        page.goto(app.as_uri(), wait_until="load")
        frame = enter(page, "camera-tag")
        configure(frame, "runner")
        win = run_runner(page, frame, timeout=125)
        assert win["terminal"]["winner"] == "Lion wins!", win["terminal"]
        assert "5/5 gates" in win["terminal"]["result"] or "Runner survives timeout" in win["terminal"]["result"], win["terminal"]
        page.wait_for_function("wcSnapshot().results.some(r=>r.modeId==='camera-tag'&&r.route==='standalone'&&r.outcome==='win')", timeout=8000)
        state = snap(page)
        assert "camera-tag" in state["badges"] and state["resultCount"] >= 1, state
        clip, selects, shutter_states = find_shutters_clip(page)
        report["standalone_win"] = {"terminal": win["terminal"], "result": state["results"][-1],
            "badge": "camera-tag", "clip_run": clip["attempt"]["runId"], "endTick": clip["endTick"],
            "shutters_select_inputs": len(selects), "shutter_checkpoints": len(shutter_states)}
        page.screenshot(path=str(OUT / "standalone-win.png"), full_page=True)
        page.locator("#leave").click()
        wait(page, lambda value: value["activeMode"] is None)
        replay = page.locator(".watch[aria-label='Watch Camera Tag replay']")
        expect(replay).to_be_visible()
        replay.click()
        wait(page, lambda value: value["replay"] and value["replay"]["status"] in ("playing", "matched", "diverged"))
        playback = child(page)
        assert playback.locator("#composition-status").is_visible()
        assert "Shutters" in playback.locator("#composition-status").inner_text()
        page.wait_for_function("wcSnapshot().replay?.status==='matched'", timeout=min(170000, int((clip["endTick"] / 60 * 1000) + 30000)))
        replay_status = snap(page)["replay"]
        assert replay_status["status"] == "matched" and replay_status["checks"] > 0, replay_status
        page.screenshot(path=str(OUT / "standalone-replay-matched.png"), full_page=True)
        report["standalone_replay"] = replay_status
        page.reload(wait_until="load")
        wait(page, lambda value: value["activeMode"] is None)
        reloaded = snap(page)
        assert "camera-tag" in reloaded["badges"]
        expect(page.locator(".watch[aria-label='Watch Camera Tag replay']")).to_be_visible()
        fresh = enter(page, "camera-tag")
        configure(fresh, "runner")
        assert "Shutters" in fresh.locator("#composition-status").inner_text()
        assert fresh.locator("#composition").input_value() == "shutters"
        report["standalone_reload"] = {"badge_retained": True, "replay_retained": True,
            "fresh_mode": fresh.locator("#round").inner_text(), "fresh_shutters": True}
        page.locator("#leave").click()
        wait(page, lambda value: value["activeMode"] is None)
        assert sha(app) == EXPECTED_BUILD
        assert not report["page_errors"] and not report["http_requests"]
    finally:
        context.close()


def standalone_loss_retry(browser, app, report):
    context, page = new_page(browser, report, "standalone-loss-retry")
    try:
        page.goto(app.as_uri(), wait_until="load")
        frame = enter(page, "camera-tag")
        configure(frame, "director")
        first = wait_idle_terminal(frame, 50000)
        assert first["winner"] == "Lion wins!" and "5/5 gates" in first["result"], first
        prior = snap(page)
        first_run = prior["results"][-1]["runId"]
        frame.locator("#retry").click()
        page.wait_for_function("wcSnapshot().activeRunId && wcSnapshot().activeRunId!==id", arg=first_run, timeout=7000)
        assert frame.locator("#composition").input_value() == "shutters"
        assert "Shutters" in frame.locator("#composition-status").inner_text()
        retry_start = snapshot_text(frame, ["clock", "route-goal", "composition-status"])
        second = wait_idle_terminal(frame, 50000)
        assert second["winner"] == "Lion wins!" and "5/5 gates" in second["result"], second
        after = snap(page)
        assert after["results"][-1]["route"] == "standalone" and after["results"][-1]["outcome"] == "loss"
        report["standalone_loss_retry"] = {"first_terminal": first, "retry_start": retry_start,
            "second_terminal": second, "first_run": first_run,
            "second_run": after["results"][-1]["runId"], "loss_recorded": after["results"][-1]}
        page.screenshot(path=str(OUT / "standalone-retry-loss.png"), full_page=True)
        assert sha(app) == EXPECTED_BUILD
        assert not report["page_errors"] and not report["http_requests"]
    finally:
        context.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", nargs="?", type=Path, default=ROOT / "dist/dev19/World-Circuit.html")
    parser.add_argument("--case", choices=["guest-win", "guest-loss", "standalone", "all"], default="all")
    parser.add_argument("--output", type=Path, default=Path(__file__).with_name("evidence.json"))
    args = parser.parse_args()
    app = args.app.resolve()
    if sha(app) != EXPECTED_BUILD:
        raise SystemExit(f"build pin mismatch: {app} {sha(app)}")
    report = {"test": "G04 natural Shutters composed browser QA", "build": str(app),
        "source_sha256": sha(app), "expected_sha256": EXPECTED_BUILD,
        "started_utc": now(), "offline": True, "browser": None,
        "http_requests": [], "page_errors": [], "console_errors": [], "cases": []}
    global OUT
    OUT = args.output.resolve().parent
    OUT.mkdir(parents=True, exist_ok=True)
    try:
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            report["browser"] = browser.version
            try:
                if args.case in ("all", "guest-win"):
                    guest_case(browser, app, report, "guest_win", True)
                    report["cases"].append("guest-win")
                if args.case in ("all", "guest-loss"):
                    guest_case(browser, app, report, "guest_loss", False)
                    report["cases"].append("guest-loss")
                if args.case in ("all", "standalone"):
                    standalone_win_replay_reload(browser, app, report)
                    standalone_loss_retry(browser, app, report)
                    report["cases"].extend(["standalone-win-replay-reload", "standalone-loss-retry"])
            finally:
                browser.close()
    except BaseException as error:
        report["failure"] = f"{type(error).__name__}: {str(error)[:900]}"
        report["status"] = "FAIL"
        report["http_requests"] = sorted(set(report["http_requests"]))
        report["ended_utc"] = now()
        args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
        raise
    report["http_requests"] = sorted(set(report["http_requests"]))
    report["ended_utc"] = now()
    report["status"] = "PASS" if report["cases"] and not report["http_requests"] and not report["page_errors"] and not report["console_errors"] and sha(app) == EXPECTED_BUILD else "FAIL"
    args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
    print(report["status"], report["cases"], "requests", len(report["http_requests"]), "page_errors", len(report["page_errors"]))
    if report["status"] != "PASS":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
