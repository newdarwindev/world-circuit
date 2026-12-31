#!/usr/bin/env python3
"""Offline browser harness for the WCSource reusable texture API."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import traceback

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "src/presentation/sources.js"
SCENE = ROOT / "src/core/scene/scene.js"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
CANVASES = {
    "G01": ("portal-arcade", "<canvas id='game' width='320' height='180'></canvas>"),
    "G03": ("game-mutation", "<div id='scene'><canvas width='320' height='180'></canvas></div>"),
    "G04": ("camera-tag", "<canvas id='world' width='320' height='180'></canvas>"),
    "G05": ("world-anarchy", "<canvas id='arena' width='320' height='180'></canvas>"),
    "G06": ("windowball", "<canvas id='court' width='320' height='180'></canvas>"),
    "G07": ("perspective-break", "<canvas id='world' width='320' height='180'></canvas>"),
}
DIAGRAMS = {"G02": "zoo-shift", "G08": "director-cut"}
TITLES = {"zoo-shift": "Zoo Shift", "director-cut": "Director’s Cut"}
APP_PAGES = {
    "G01": "portal-arcade", "G02": "zoo-shift", "G03": "game-mutation", "G04": "camera-tag",
    "G05": "world-anarchy", "G06": "windowball", "G07": "perspective-break", "G08": "director-cut",
}


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def fit_window(context, page):
    session = context.new_cdp_session(page)
    info = session.send("Browser.getWindowForTarget")
    session.send("Browser.setWindowBounds", {
        "windowId": info["windowId"],
        "bounds": {"width": max(900, info["bounds"]["width"]), "height": 730},
    })
    page.wait_for_timeout(80)
    measured = session.send("Browser.getWindowForTarget")["bounds"]
    session.detach()
    return measured


def fixture(game):
    tick = 84
    state = {
        "G01": {"mode": "play"},
        "G02": {"state": {"done": 2}},
        "G03": {"phase": "play", "changedClears": 2},
        "G04": {"role": "runner", "round": {"runner": {"x": 480, "y": 210}, "gates": 2, "tags": 1, "moving": True}},
        "G05": {"room": 1, "hp": 2, "ground": False},
        "G06": {"score": [1, 0], "ball": {"xMilli": 600000, "yMilli": 210000, "lastTouch": 0}, "transferCount": 7},
        "G07": {"level": 2, "step": 3, "bridgeTicks": 10},
        "G08": {"monster": True, "index": 2},
    }[game]
    return {"game": game, "seed": 5, "frame": tick, "tick": tick,
            "view": {"width": 640, "height": 360, "split": False, "reduced": False},
            "state": state, "action": {"type": "keydown", "code": "Space", "tick": tick}}


def run_browser(out):
    os.umask(0o077)
    out = out.expanduser().resolve()
    out.mkdir(mode=0o700, parents=True, exist_ok=False)
    report = {
        "schema": "wc-source-texture-browser-harness-v1", "status": "INCOMPLETE",
        "source_sha256": sha(SOURCE), "scene_sha256": sha(SCENE),
        "scope": "Component fixture coverage only. Fake local canvases verify the whitelisted selectors and compositor; no gameplay or product screenshot is claimed.",
        "offline": True, "browser": None, "window_bounds": None, "cases": [],
        "started_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    try:
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            report["browser"] = browser.version
            context = browser.new_context(offline=True, viewport={"width": 900, "height": 560}, reduced_motion="reduce")
            page = context.new_page()
            page_errors = []
            page.on("pageerror", lambda error: page_errors.append(str(error)[:200]))
            report["window_bounds"] = fit_window(context, page)
            page.set_content("<!doctype html><html><body style='margin:0;background:#101525;color:#fff'></body></html>", wait_until="load")
            page.add_script_tag(path=str(SCENE))
            page.add_script_tag(path=str(SOURCE))
            for game, (mode_id, markup) in CANVASES.items():
                page.set_content("<!doctype html><html><body>" + markup + "</body></html>", wait_until="load")
                page.add_script_tag(path=str(SCENE))
                page.add_script_tag(path=str(SOURCE))
                page.locator("canvas").evaluate("canvas => { const c=canvas.getContext('2d'); c.fillStyle='rgb(16,220,140)'; c.fillRect(0,0,canvas.width,canvas.height); }")
                result = page.evaluate("""({modeId, game, shot}) => {
                  const api=WCSource.mount({game:{},modeId});
                  const a=api.sample(WCScene.make(shot),{time:1.25,reduced:false});
                  const b=api.sample(WCScene.make(shot),{time:1.35,reduced:false});
                  const pixel=Array.from(a.source.getContext('2d').getImageData(320,180,1,1).data);
                  const s=api.stats(); const dimensions=[a.source.width,a.source.height];
                  api.destroy(); const destroyed=api.stats(); const after=api.sample(WCScene.make(shot),{time:2,reduced:false});
                  return {kind:a.kind,label:a.label,versions:[a.version,b.version],pixel,dimensions,
                          stats:s,destroyed:destroyed.destroyed,sourceReleased:a.source.width===0&&a.source.height===0,
                          sampleAfterDestroy:after};
                }""", {"modeId": mode_id, "game": game, "shot": fixture(game)})
                passed = (result["kind"] == "game" and result["versions"] == [1, 2]
                          and result["dimensions"] == [640, 360] and result["pixel"][:3] == [16, 220, 140]
                          and result["destroyed"] and result["sourceReleased"] and result["sampleAfterDestroy"] is None)
                report["cases"].append({"modeId": mode_id, "game": game, "expected_selector": markup,
                                        "result": result, "pass": passed})
            for game, mode_id in DIAGRAMS.items():
                page.set_content("<!doctype html><html><body></body></html>", wait_until="load")
                page.add_script_tag(path=str(SCENE))
                page.add_script_tag(path=str(SOURCE))
                result = page.evaluate("""({modeId, shot}) => {
                  const api=WCSource.mount({modeId});
                  const first=api.sample(WCScene.make(shot),{time:0,reduced:true});
                  const checksum=c=>{const d=c.getContext('2d').getImageData(0,0,c.width,c.height).data;let h=2166136261;
                    for(let i=0;i<d.length;i+=31)h=Math.imul(h^d[i],16777619);return h>>>0;};
                  const a=checksum(first.source);
                  const second=api.sample(WCScene.make(shot),{time:4,reduced:true});
                  const b=checksum(second.source);
                  const moving=api.sample(WCScene.make(shot),{time:1.5,reduced:false});
                  return {kind:first.kind,label:first.label,versions:[first.version,second.version,moving.version],
                          reducedChecksums:[a,b],animatedChecksum:checksum(moving.source),stats:api.stats()};
                }""", {"modeId": mode_id, "shot": fixture(game)})
                passed = (result["kind"] == "diagram" and TITLES[mode_id] in result["label"]
                          and result["versions"] == [1, 2, 3] and result["reducedChecksums"][0] == result["reducedChecksums"][1]
                          and result["stats"]["diagram"] == 3)
                report["cases"].append({"modeId": mode_id, "game": game, "result": result, "pass": passed})
            page.set_content("<!doctype html><html><body><canvas id='world' width='320' height='180' style='display:none'></canvas></body></html>", wait_until="load")
            page.add_script_tag(path=str(SOURCE))
            result = page.evaluate("""() => {const api=WCSource.mount({modeId:'camera-tag'});
              const sample=api.sample({game:'G04',tick:12,caption:'complete',pose:'celebrate',emotion:'happy',action:{type:'keydown',code:'__BAD__'},playPoint:[9,-1]},{time:-7,reduced:true});
              return {kind:sample.kind,label:sample.label,version:sample.version,stats:api.stats()};}""")
            passed = result["kind"] == "diagram" and result["version"] == 1 and result["stats"]["unavailableSurface"] == 1
            report["cases"].append({"modeId": "camera-tag hidden fallback", "result": result, "pass": passed})
            selectors = {"G01": "#game", "G03": "#scene canvas", "G04": "#world",
                         "G05": "#arena", "G06": "#court", "G07": "#world"}
            for game, slug in APP_PAGES.items():
                page.goto((ROOT / "src/games" / slug / "index.html").as_uri(), wait_until="load")
                page.add_script_tag(path=str(SCENE))
                page.add_script_tag(path=str(SOURCE))
                selector = selectors.get(game)
                result = page.evaluate("""({modeId, game, selector, shot}) => {
                  const node=selector?document.querySelector(selector):null;
                  const style=node?getComputedStyle(node):null, rect=node?.getBoundingClientRect();
                  const visible=!!node&&node.isConnected&&node.width>0&&node.height>0&&!!rect&&rect.width>0&&rect.height>0&&
                    style.display!=='none'&&style.visibility!=='hidden'&&Number(style.opacity)!==0;
                  const api=WCSource.mount({game:{},modeId});
                  const sample=api.sample(WCScene.make(shot),{time:0,reduced:true});
                  return {visibleCanvas:visible,kind:sample.kind,label:sample.label,version:sample.version,
                    dimensions:[sample.source.width,sample.source.height],stats:api.stats()};
                }""", {"modeId": slug, "game": game, "selector": selector, "shot": fixture(game)})
                expected = "game" if selector and result["visibleCanvas"] else "diagram"
                passed = result["kind"] == expected and result["dimensions"] == [640, 360] and result["version"] == 1
                report["cases"].append({"modeId": slug + " original source surface", "game": game,
                                        "selector": selector, "result": result, "expected_kind": expected, "pass": passed})
            report["page_errors"] = page_errors
            context.close()
            browser.close()
        report["status"] = "PASS" if all(case["pass"] for case in report["cases"]) and not report.get("page_errors") else "FAIL"
    except BaseException as error:
        report["failure"] = str(error)[:700]
        report["trace"] = "".join(traceback.format_tb(error.__traceback__))[-1200:].replace(str(ROOT), "ROOT")
    report["finished_utc"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    output = out / "harness.json"
    output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({"status": report["status"], "cases": len(report["cases"]),
                      "failures": [case["modeId"] for case in report["cases"] if not case["pass"]]}, ensure_ascii=False))
    if report["status"] != "PASS":
        raise SystemExit(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new evidence directory")
    run_browser(parser.parse_args().out)


if __name__ == "__main__":
    main()
