"""Browser check of shared localStorage convergence without the hub or game UI."""
import json
import hashlib
import os
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
SOURCE = (ROOT / "src/core/persistence/ledger.js").read_text()
MODES = ["portal-arcade", "zoo-shift", "game-mutation", "camera-tag", "world-anarchy", "windowball", "perspective-break", "director-cut"]


def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {"windowId": win["windowId"], "bounds": {"width": max(width, win["bounds"]["width"]), "height": height + 170}})
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"target_content": [width, height], "native_height": after["height"]}


def run():
    evidence = {"test": "save-ledger-multitab", "scope": "Two local pages, same origin/storage, independent ledgers; direct synthetic lifecycle calls, no game UI or network.", "ledger_sha256": hashlib.sha256(SOURCE.encode()).hexdigest()}
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        evidence["browser_version"] = browser.version
        context = browser.new_context(offline=True, viewport={"width": 1280, "height": 720})
        pages = [context.new_page(), context.new_page()]
        fixture = (ROOT / "tests/save/ledger.test.js").as_uri()
        launches = []
        for page in pages:
            evidence.setdefault("bounds", []).append(fit_window(context, page, 1280, 720))
            page.goto(fixture)
            page.add_script_tag(content=SOURCE)
            assert page.evaluate("typeof localStorage") == "object"
            page.evaluate(f"window.l = createCircuitLedger(localStorage, {json.dumps(MODES)}, null)")
        launches.append(pages[0].evaluate("l.begin('standalone', null, 'camera-tag')"))
        launches.append(pages[1].evaluate("l.begin('standalone', null, 'zoo-shift')"))
        for page, launch in zip(pages, launches):
            page.evaluate("x => l.finish({type:'ndwc:finish', mode_id:x.modeId, modeVersion:x.modeVersion, entryId:x.entryId, runId:x.runId, resultId:'result-'+x.runId, outcome:'win', score:[1,0], assisted:false}, null, 60)", launch)
        states = [page.evaluate("l.refresh()") for page in pages]
        assert all(sorted(s["badges"]) == ["camera-tag", "zoo-shift"] for s in states), states
        assert [s["resultCount"] for s in states] == [1, 1], states
        reloaded = context.new_page()
        reloaded.goto(fixture)
        reloaded.add_script_tag(content=SOURCE)
        reload_state = reloaded.evaluate(f"createCircuitLedger(localStorage, {json.dumps(MODES)}, null).snapshot()")
        assert sorted(reload_state["badges"]) == ["camera-tag", "zoo-shift"]
        assert reload_state["resultCount"] == 0 and reload_state["durableWrites"] == 0

        stale = pages[0].evaluate("l.begin('standalone', null, 'camera-tag')")
        assert pages[1].evaluate("l.reset()") is True
        disposition = pages[0].evaluate("x => { const result={type:'ndwc:finish',mode_id:x.modeId,modeVersion:x.modeVersion,entryId:x.entryId,runId:x.runId,resultId:'result-'+x.runId,outcome:'win',score:[1,0],assisted:false}; return l.finish(result) }", stale)
        assert disposition == "stale", disposition
        assert pages[0].evaluate("l.refresh().badges") == []
        evidence.update({"shared_profile_badges_before_reset": states[0]["badges"], "page_result_counts": [s["resultCount"] for s in states], "reload_page_result_count": reload_state["resultCount"], "reset_fenced_old_run": disposition, "no_network": True})
        context.close()
        browser.close()
    print(json.dumps(evidence, sort_keys=True))
    (ROOT / "tests/save/multitab-evidence.json").write_text(json.dumps(evidence, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    run()
