#!/usr/bin/env python3
"""Offline Camera Tag qualification using visible UI and ordinary browser keys."""
import argparse
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import re
import time
import traceback

from PIL import Image
from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[3]
DEFAULT_APP = ROOT / "dist/dev25/World-Circuit.html"
TARGET_SHA = "37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
PROPS = [(140, 164, 166, 64), (654, 164, 166, 64), (364, 268, 114, 65),
         (554, 347, 110, 68), (137, 365, 132, 64), (787, 326, 67, 99)]
GATES = [(530, 132), (888, 465)]
ENDS = [(321, 476), (656, 479)]


def sha(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def visible(locator):
    return " ".join((locator.inner_text() or "").split())


def fitted_window(context, page, width=1350, height=900):
    session = context.new_cdp_session(page)
    info = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": info["windowId"],
        "bounds": {"width": max(width, info["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    measured = session.send("Browser.getWindowForTarget")["bounds"]
    session.detach()
    if measured["height"] < height + 150:
        raise RuntimeError(f"Could not fit browser window: {measured}")
    return {"viewport": [width, height], "native_bounds": measured}


def lion_center(png, prior=None):
    image = Image.open(io.BytesIO(png)).convert("RGB")
    width, height = image.size
    mask = bytearray(width * height)
    pixels = image.load()
    for y in range(height):
        base = y * width
        for x in range(width):
            red, green, blue = pixels[x, y]
            if red >= 245 and 170 <= green <= 225 and 55 <= blue <= 150:
                mask[base + x] = 1
    seen = bytearray(width * height)
    found = []
    for start, active in enumerate(mask):
        if not active or seen[start]:
            continue
        queue = [start]
        seen[start] = 1
        xs, ys = [], []
        for index in queue:
            x, y = index % width, index // width
            xs.append(x)
            ys.append(y)
            neighbors = (index - 1 if x else -1, index + 1 if x + 1 < width else -1,
                         index - width if y else -1, index + width if y + 1 < height else -1)
            for other in neighbors:
                if other >= 0 and mask[other] and not seen[other]:
                    seen[other] = 1
                    queue.append(other)
        box_w, box_h = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
        if 180 <= len(queue) <= 500 and 18 <= box_w <= 40 and 18 <= box_h <= 40:
            point = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2)
            distance = 0 if prior is None else (point[0] - prior[0]) ** 2 + (point[1] - prior[1]) ** 2
            found.append((distance, point))
    return min(found)[1] if found else None


def line_clear(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    for x, y, width, height in PROPS:
        left = (x - 16 - a[0]) / (dx or 1e-10)
        right = (x + width + 16 - a[0]) / (dx or 1e-10)
        top = (y - 16 - a[1]) / (dy or 1e-10)
        bottom = (y + height + 16 - a[1]) / (dy or 1e-10)
        entry = max(0, min(left, right), min(top, bottom))
        if entry <= min(max(left, right), max(top, bottom)) and entry <= 1:
            return False
    return True


def valid_point(point):
    x, y = point
    return 39 <= x <= 921 and 95 <= y <= 509 and not any(
        x > rx - 16 and x < rx + width + 16 and y > ry - 16 and y < ry + height + 16
        for rx, ry, width, height in PROPS)


def next_waypoint(start, goal):
    nodes = [start, goal]
    for x, y, width, height in PROPS:
        for xx in (x - 20, x + width + 20):
            for yy in (y - 20, y + height + 20):
                if valid_point((xx, yy)):
                    nodes.append((xx, yy))
    costs = [float("inf")] * len(nodes)
    parents = [None] * len(nodes)
    seen = set()
    costs[0] = 0
    while True:
        candidates = [index for index in range(len(nodes)) if index not in seen]
        if not candidates:
            return goal
        at = min(candidates, key=lambda index: costs[index])
        if at == 1:
            break
        seen.add(at)
        for index, point in enumerate(nodes):
            distance = ((point[0] - nodes[at][0]) ** 2 + (point[1] - nodes[at][1]) ** 2) ** .5
            if index not in seen and costs[at] + distance < costs[index] and line_clear(nodes[at], point):
                costs[index], parents[index] = costs[at] + distance, at
    route = []
    at = 1
    while at:
        route.insert(0, nodes[at])
        at = parents[at]
    return route[0] if route else goal


def route_goal(next_text, laps_text):
    values = [int(value) for value in re.findall(r"\d+", laps_text)[:2]]
    gates, laps = (values + [0, 0])[:2]
    order = [0, 1] if laps % 2 == 0 else [1, 0]
    if "Finish" in next_text:
        return ENDS[laps % 2]
    match = re.search(r"Gate (\d+)/2", next_text)
    if not match:
        return GATES[order[0]]
    return GATES[order[int(match.group(1)) - 1]]


def release_setup(page, plan):
    if page.locator("#end").is_visible():
        page.locator("#menu").click()
        page.locator("#end").wait_for(state="hidden")
    page.get_by_role("button", name="Guest · 45s", exact=True).click()
    page.get_by_role("button", name="Runner", exact=True).click()
    page.locator("#difficulty").select_option("standard")
    page.locator("#composition").select_option(plan["composition"])
    setup = {
        "preset": "Guest · 45s",
        "room": page.locator("#room").input_value(),
        "role": visible(page.locator("#role")),
        "cpu_challenge": page.locator("#difficulty").input_value(),
        "cpu_note": visible(page.locator("#difficulty-note")),
        "composition": page.locator("#composition").input_value(),
        "composition_note": visible(page.locator("#composition-note")),
        "brief": visible(page.locator("#brief")),
    }
    page.screenshot(path=plan["setup_screenshot"])
    page.locator("#start").click()
    page.locator("#clock").wait_for(state="visible")
    return setup


def sample_hud(page):
    lock_value = page.locator("#lock").get_attribute("aria-valuetext")
    return {
        "clock": visible(page.locator("#clock")),
        "score": {"lion": visible(page.locator("#lion")), "owl": visible(page.locator("#owl"))},
        "pace": visible(page.locator("#pace")),
        "route_goal": visible(page.locator("#route-goal")),
        "gates_laps": visible(page.locator("#laps")),
        "tags_escapes": visible(page.locator("#tags")),
        "cooldowns": visible(page.locator("#cool")),
        "sight_signal": visible(page.locator("#signal")),
        "lock_accessible_value": lock_value,
        "shutters_status": visible(page.locator("#composition-status")) if page.locator("#composition-status").is_visible() else None,
        "last_event": visible(page.locator("#event")),
    }


def play_round(page, plan):
    setup = release_setup(page, plan)
    canvas = page.locator("#world")
    started = time.monotonic()
    last_sample = started
    deadline = started + 74
    prior, held, last_dash = None, set(), 0
    parked = False
    witness = None
    samples = []
    shutters_seen = set()
    while time.monotonic() < deadline:
        if page.locator("#winner").is_visible():
            break
        image = canvas.screenshot()
        center = lion_center(image, prior)
        if center:
            prior = center
            width, height = Image.open(io.BytesIO(image)).size
            position = (center[0] * 960 / width, center[1] * 552 / height)
            if plan["strategy"] == "active-route":
                label, laps = visible(page.locator("#next")), visible(page.locator("#laps"))
                destination = route_goal(label, laps)
                target = next_waypoint(position, destination)
                dx, dy = target[0] - position[0], target[1] - position[1]
                wanted = set()
                if abs(dx) > 7:
                    wanted.add("ArrowRight" if dx > 0 else "ArrowLeft")
                if abs(dy) > 7:
                    wanted.add("ArrowDown" if dy > 0 else "ArrowUp")
                if time.monotonic() - last_dash > 3.55:
                    page.keyboard.press("Space")
                    last_dash = time.monotonic()
            elif plan["strategy"] == "one-gate-then-stop":
                gates = int(re.findall(r"\d+", visible(page.locator("#laps")))[0])
                if gates < 1:
                    target = next_waypoint(position, route_goal(visible(page.locator("#next")), visible(page.locator("#laps"))))
                    dx, dy = target[0] - position[0], target[1] - position[1]
                    wanted = set()
                    if abs(dx) > 7:
                        wanted.add("ArrowRight" if dx > 0 else "ArrowLeft")
                    if abs(dy) > 7:
                        wanted.add("ArrowDown" if dy > 0 else "ArrowUp")
                else:
                    if not witness:
                        witness = {"after_gate": sample_hud(page), "plan": "released movement after first gate"}
                    wanted = set()
            else:
                # No movement after the visible ready interval: the CPU pursuit remains live.
                wanted = set()
            for key in held - wanted:
                page.keyboard.up(key)
            for key in wanted - held:
                page.keyboard.down(key)
            held = wanted
        page.wait_for_timeout(90)
        if time.monotonic() - last_sample >= .75:
            state = sample_hud(page)
            state["wall_seconds"] = round(time.monotonic() - started, 2)
            state["avatar_visible_in_canvas"] = center is not None
            samples.append(state)
            if state["shutters_status"]:
                shutters_seen.add(state["shutters_status"])
            last_sample = time.monotonic()
    for key in held:
        page.keyboard.up(key)
    if not page.locator("#winner").is_visible():
        canvas.screenshot(path=plan["canvas_screenshot"])
        page.screenshot(path=plan["terminal_screenshot"])
        return {
            "name": plan["name"], "setup": setup, "status": "INCOMPLETE",
            "timeout_reason": "No visible terminal by the 74-second browser-time bound",
            "final_visible_hud": sample_hud(page), "camp_witness": witness,
            "samples": samples, "shutters_status_observations": sorted(shutters_seen),
            "screenshot_canvas": str(plan["canvas_screenshot"]),
            "screenshot_full": str(plan["terminal_screenshot"]),
        }
    terminal = {"winner": visible(page.locator("#winner")), "result": visible(page.locator("#result")),
                "clock": visible(page.locator("#clock")), "score": {"lion": visible(page.locator("#lion")),
                "owl": visible(page.locator("#owl"))}, "gates_laps": visible(page.locator("#laps")),
                "tags_escapes": visible(page.locator("#tags")), "route_goal": visible(page.locator("#route-goal"))}
    canvas.screenshot(path=plan["canvas_screenshot"])
    page.screenshot(path=plan["terminal_screenshot"])
    result = {
        "name": plan["name"], "setup": setup, "status": "COMPLETED", "terminal": terminal,
        "camp_witness": witness, "samples": samples,
        "shutters_status_observations": sorted(shutters_seen),
        "screenshot_canvas": str(plan["canvas_screenshot"]),
        "screenshot_full": str(plan["terminal_screenshot"]),
        "wall_seconds": round(time.monotonic() - started, 2),
    }
    return result


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, default=DEFAULT_APP)
    parser.add_argument("--out", type=Path, required=True, help="new evidence directory")
    args = parser.parse_args()
    app = args.app.expanduser().resolve(strict=True)
    out = args.out.expanduser().resolve()
    out.mkdir(mode=0o700, parents=True, exist_ok=False)
    actual = sha(app)
    report = {
        "schema": "wc-camera-standard-qualification-v1",
        "status": "INCOMPLETE", "app": str(app), "app_sha256_before": actual,
        "expected_rc5_sha256": TARGET_SHA, "matches_expected_rc5": actual == TARGET_SHA,
        "browser": None, "offline": True,
        "input_boundary": "Playwright sends ordinary visible keyboard controls; state, clock, scores, gates, outcomes, and storage are not injected or modified.",
        "scope": ["Classic", "Shutters challenge", "Standard CPU", "visible score/gates/tags/sightline HUD", "reload then replay"],
        "http_requests": [], "page_errors": [], "console_errors": [], "rounds": [],
        "started_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    output = out / "qualification.json"
    plans = [
        {"name": "classic-active-route", "composition": "classic", "strategy": "active-route"},
        {"name": "classic-standard-cpu-loss-after-reload", "composition": "classic", "strategy": "one-gate-then-stop"},
        {"name": "shutters-active-route-after-reload", "composition": "shutters", "strategy": "active-route"},
    ]
    for plan in plans:
        plan["setup_screenshot"] = str(out / f"{plan['name']}-setup.png")
        plan["canvas_screenshot"] = str(out / f"{plan['name']}-canvas.png")
        plan["terminal_screenshot"] = str(out / f"{plan['name']}-terminal.png")
    try:
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            report["browser"] = browser.version
            context = browser.new_context(offline=True, viewport={"width": 1350, "height": 900},
                                          reduced_motion="reduce", has_touch=False)
            page = context.new_page()
            page.set_default_timeout(6000)
            page.on("pageerror", lambda error: report["page_errors"].append(str(error)[:240]))
            page.on("console", lambda message: report["console_errors"].append(message.text[:240])
                    if message.type == "error" else None)
            page.on("request", lambda request: report["http_requests"].append(request.url)
                    if request.url.startswith(("http:", "https:")) else None)
            report["geometry"] = fitted_window(context, page)
            page.goto(app.as_uri(), wait_until="load")
            page.locator("#start").wait_for(state="visible")
            report["rounds"].append(play_round(page, plans[0]))
            page.reload(wait_until="load")
            page.locator("#start").wait_for(state="visible")
            report["reload_between_rounds"] = True
            report["rounds"].append(play_round(page, plans[1]))
            page.reload(wait_until="load")
            page.locator("#start").wait_for(state="visible")
            report["rounds"].append(play_round(page, plans[2]))
            report["page_reload_replay"] = "Classic was re-entered after reload; Shutters was then played after a second reload."
            page.close()
            context.close()
            browser.close()
    except BaseException as error:
        report["failure"] = str(error)[:900]
        report["trace"] = "".join(traceback.format_tb(error.__traceback__))[-1600:].replace(str(ROOT), "ROOT")
    report["http_requests"] = list(dict.fromkeys(report["http_requests"]))
    report["http_request_count"] = len(report["http_requests"])
    report["app_sha256_after"] = sha(app)
    report["app_unchanged"] = report["app_sha256_before"] == report["app_sha256_after"]
    report["finished_utc"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    completed = len(report["rounds"]) == 3 and all(round_['status'] == "COMPLETED" for round_ in report["rounds"])
    observed_winners = [round_.get("terminal", {}).get("winner") for round_ in report["rounds"]]
    report["outcome_coverage"] = {
        "classic_runner_win": len(observed_winners) > 0 and observed_winners[0] == "Lion wins!",
        "classic_cpu_win_after_reload": len(observed_winners) > 1 and observed_winners[1] == "Owl wins!",
        "shutters_runner_win_after_reload": len(observed_winners) > 2 and observed_winners[2] == "Lion wins!",
    }
    expected_outcomes = all(report["outcome_coverage"].values())
    report["status"] = "PASS" if completed and expected_outcomes and report["app_unchanged"] and not report["http_requests"] and not report["page_errors"] else "INCOMPLETE"
    output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"status": report["status"], "app_sha256": actual,
                      "rounds": [{"name": r.get("name"), "status": r.get("status"),
                                  "winner": r.get("terminal", {}).get("winner")}
                                 for r in report["rounds"]],
                      "http_requests": report["http_request_count"], "page_errors": report["page_errors"]},
                     ensure_ascii=False))
    if report["status"] != "PASS":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
