"""Black-box reproduction of the RC1 two-tab identity and save failure."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[2]
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
PROFILE_KEY = "ndwc.c1.cosmetics.v1"


def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def snap(page):
    return page.evaluate("wcSnapshot()")


def wait_for(page, pred, label, timeout_ms=10000):
    end = time.monotonic() + timeout_ms / 1000
    last = None
    while time.monotonic() < end:
        last = snap(page)
        if pred(last):
            return last
        page.wait_for_timeout(40)
    raise AssertionError({"wait_for": label, "last_snapshot": last})


def enter_portal(page):
    page.locator("#venues article#portal-arcade button").click()
    frame = page.locator("#player").element_handle().content_frame()
    expect(frame.get_by_label("Game prompt")).to_be_visible()
    frame.get_by_label("Game prompt").fill("frog")
    for label in ("Preview ↗", "Call a vote →", "A · Admit", "Count now", "Play cabinet"):
        frame.get_by_role("button", name=label, exact=True).click()
    return frame


def win_frog(frame):
    for to_right in (False, False, True, True):
        if to_right:
            frame.get_by_role("button", name="Right →", exact=True).click()
        frame.get_by_role("button", name="Hop", exact=True).click()
        frame.page.wait_for_timeout(460)
    expect(frame.locator("#headline")).to_have_text("Cleared!")


def result_summary(s):
    return {k: s[k] for k in ("persistence", "identityScope", "profileRevision", "profileWrites",
                               "durableWrites", "badges", "history", "results")}


def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": win["windowId"],
        "bounds": {"width": max(width, win["bounds"]["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"originalHeight": win["bounds"]["height"], "nativeHeight": after["height"],
            "targetContent": [width, height]}


def run(app: Path, out: Path):
    app = app.resolve()
    assert hashlib.sha256(app.read_bytes()).hexdigest() == "bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec", "input is not exact RC1"
    out = out.resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    evidence = {
        "test": "independent-rc1-multitab-baseline",
        "started_utc": now(),
        "app_file": app.name,
        "app_sha256": hashlib.sha256(app.read_bytes()).hexdigest(),
        "scope": "Two initially fresh pages in one browser context; sequential foreground wins with ordinary visible controls; no storage edits or message injections.",
        "expected_product_invariant": "Both separately earned portal wins persist with unique result identities and one portal badge.",
        "http_requests": [],
        "page_errors": [],
        "console_errors": [],
    }

    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        evidence["browser"] = browser.version
        ctx = browser.new_context(offline=True, viewport={"width": 1350, "height": 900})
        pages = [ctx.new_page(), ctx.new_page()]
        for page in pages:
            page.on("pageerror", lambda err: evidence["page_errors"].append(str(err)[:180]))
            page.on("request", lambda req: evidence["http_requests"].append(req.url) if req.url.startswith(("http:", "https:")) else None)
            page.on("console", lambda msg: evidence["console_errors"].append(msg.text[:180]) if msg.type == "error" else None)
            page.set_default_timeout(8000)
            evidence.setdefault("bounds", []).append(fit_window(ctx, page, 1350, 900))
            page.goto(app.as_uri())
            assert page.evaluate("[innerWidth,innerHeight]") == [1350, 900]
            assert snap(page)["resultCount"] == 0
            assert page.evaluate(f"localStorage.getItem('{PROFILE_KEY}')") is None
        evidence["first_snapshots"] = [result_summary(snap(pages[0])), result_summary(snap(pages[1]))]

        first = pages[0]
        first.bring_to_front()
        frame1 = enter_portal(first)
        win_frog(frame1)
        title1 = frame1.locator("#headline").inner_text()
        state1 = wait_for(first, lambda s: s["resultCount"] == 1, "first portal result")
        expect(first.locator("#leave")).to_be_visible()
        first.locator("#leave").click()
        expect(first.locator("#achievement-count")).to_contain_text("1 / 8")
        raw1 = first.evaluate(f"localStorage.getItem('{PROFILE_KEY}')")
        assert raw1
        evidence["first_win"] = {"visible_title": title1,
                                 "result": state1["results"][-1], "summary": result_summary(state1),
                                 "journal_sha256": hashlib.sha256(raw1.encode()).hexdigest()}

        second = pages[1]
        second.bring_to_front()
        assert second.evaluate(f"localStorage.getItem('{PROFILE_KEY}')") == raw1
        frame2 = enter_portal(second)
        win_frog(frame2)
        title2 = frame2.locator("#headline").inner_text()
        state2 = wait_for(second, lambda s: s["resultCount"] == 1, "second portal result")
        second.locator("#leave").click()
        evidence["second_win"] = {"visible_title": title2,
                                  "result": state2["results"][-1], "summary": result_summary(state2),
                                  "profile_warning_visible": second.locator("#profile-warning").is_visible(),
                                  "profile_warning_text": second.locator("#profile-warning").inner_text() if second.locator("#profile-warning").is_visible() else None,
                                  "journal_sha256": hashlib.sha256(second.evaluate(f"localStorage.getItem('{PROFILE_KEY}')").encode()).hexdigest()}
        evidence["identifiers_reused"] = state2["results"][-1]["resultId"] == state1["results"][-1]["resultId"]
        evidence["journal_unchanged_by_second_page"] = second.evaluate(f"localStorage.getItem('{PROFILE_KEY}')") == raw1

        second.reload()
        reload_state = snap(second)
        evidence["second_page_after_reload"] = result_summary(reload_state)
        evidence["reloaded_history_count"] = len(reload_state["history"])
        evidence["expected_history_count"] = 2
        evidence["second_result_not_durable"] = len(reload_state["history"]) != 2
        evidence["baseline_failure_reproduced"] = bool(
            evidence["identifiers_reused"]
            and evidence["second_win"]["summary"]["persistence"] == "session-only"
            and evidence["second_win"]["summary"]["durableWrites"] == 0
            and evidence["second_result_not_durable"]
        )
        evidence["ended_utc"] = now()
        evidence["status"] = "BASELINE_FAILURE_REPRODUCED" if evidence["baseline_failure_reproduced"] else "BASELINE_CHANGED"
        assert evidence["baseline_failure_reproduced"], evidence
        assert not evidence["http_requests"] and not evidence["page_errors"] and not evidence["console_errors"], evidence
        assert hashlib.sha256(app.read_bytes()).hexdigest() == evidence["app_sha256"], "app changed during run"
        out.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n")
        print(evidence["status"], evidence["app_sha256"], evidence["ended_utc"], flush=True)
        ctx.close()
        browser.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", default="reference/rc1/World-Circuit.html")
    parser.add_argument("--out", default="tests/independent/results/rc1-multitab-baseline.json")
    args = parser.parse_args()
    run(ROOT / args.app if not Path(args.app).is_absolute() else Path(args.app),
        ROOT / args.out if not Path(args.out).is_absolute() else Path(args.out))


if __name__ == "__main__":
    main()
