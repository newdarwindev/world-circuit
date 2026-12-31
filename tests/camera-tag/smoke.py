#!/usr/bin/env python3
"""Short offline smoke sweep of visible CPU difficulty controls and live play."""
import hashlib
import json
import os
from pathlib import Path
from datetime import datetime, timezone

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/camera-tag/index.html"
OUT = Path(__file__).resolve().parent
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fit_window(context, page, width=1350, height=900):
    session = context.new_cdp_session(page)
    window = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": window["windowId"],
        "bounds": {"width": max(width, window["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))")
    measured = session.send("Browser.getWindowForTarget")["bounds"]
    assert measured["height"] >= height + 150, measured
    session.detach()
    return {"target_content": [width, height], "native_height": measured["height"]}


def text(locator):
    return " ".join(locator.inner_text().split())


def main():
    evidence = {
        "test": "G04 visible solo difficulty smoke sweep",
        "source": APP.name,
        "source_sha256_before": digest(APP),
        "seed_reference": 106,
        "route_preset": "Guest · 45s",
        "role": "Runner; CPU Director",
        "levels": [],
        "http_requests": [],
        "page_errors": [],
        "offline": True,
        "started_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        evidence["browser"] = browser.version
        context = browser.new_context(offline=True, viewport={"width": 1350, "height": 900}, reduced_motion="reduce")
        page = context.new_page()
        page.set_default_timeout(5000)
        page.on("pageerror", lambda err: evidence["page_errors"].append(str(err)[:160]))
        page.on("request", lambda req: evidence["http_requests"].append(req.url)
                if req.url.startswith(("http:", "https:")) else None)
        evidence["window"] = fit_window(context, page)
        page.goto(APP.as_uri(), wait_until="load")
        page.get_by_role("button", name="Full · 90s").click()
        evidence["full_preset"] = {
            "clock": text(page.locator("#clock")),
            "room_enabled": not page.locator("#room").is_disabled(),
        }
        page.get_by_role("button", name="Guest · 45s").click()
        evidence["guest_preset"] = {
            "clock": text(page.locator("#clock")),
            "room_disabled": page.locator("#room").is_disabled(),
        }
        page.get_by_role("button", name="Runner", exact=True).click()
        for level in ("approachable", "standard", "challenge"):
            page.locator("#difficulty").select_option(level)
            label = text(page.locator("#difficulty-note"))
            page.get_by_role("button", name="Start chase").click()
            page.wait_for_timeout(3400)
            page.keyboard.down("ArrowRight")
            page.wait_for_timeout(450)
            page.keyboard.down("ArrowUp")
            page.wait_for_timeout(450)
            page.keyboard.up("ArrowRight")
            page.wait_for_timeout(450)
            page.keyboard.up("ArrowUp")
            page.wait_for_timeout(450)
            item = {
                "difficulty": level,
                "setup_note": label,
                "live_clock": text(page.locator("#clock")),
                "live_score": text(page.locator("#pace")),
                "route_goal": text(page.locator("#route-goal")),
                "gates_and_laps": text(page.locator("#laps")),
                "tags_and_escapes": text(page.locator("#tags")),
                "signal": text(page.locator("#signal")),
            }
            evidence["levels"].append(item)
            page.screenshot(path=str(OUT / (level + "-smoke.png")))
            page.get_by_role("button", name="Pause").click()
            page.get_by_role("button", name="End round & return to setup").click()
        evidence["source_sha256_after"] = digest(APP)
        evidence["source_unchanged"] = evidence["source_sha256_before"] == evidence["source_sha256_after"]
        evidence["http_request_count"] = len(evidence["http_requests"])
        evidence["http_requests"] = list(dict.fromkeys(evidence["http_requests"]))
        evidence["finished_utc"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        context.close()
        browser.close()
    if evidence["http_request_count"] or evidence["page_errors"] or not evidence["source_unchanged"]:
        status = "FAIL"
    elif any(not row["live_clock"] or not row["route_goal"] for row in evidence["levels"]):
        status = "FAIL"
    else:
        status = "PASS"
    evidence["status"] = status
    (OUT / "smoke.json").write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n")
    print(status, evidence["source_sha256_before"], len(evidence["levels"]), "levels")
    if status != "PASS":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
