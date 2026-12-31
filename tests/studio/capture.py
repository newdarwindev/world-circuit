from pathlib import Path
import json
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tests" / "studio"
GAMES = [f"G{i:02d}" for i in range(1, 9)]

def settle(page):
    page.wait_for_timeout(80)

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True, executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    context = browser.new_context(viewport={"width": 1350, "height": 900}, device_scale_factor=1, offline=True)
    page = context.new_page()
    page_errors = []
    remote_requests = []
    page.on("pageerror", lambda error: page_errors.append(str(error)))
    page.on("request", lambda request: remote_requests.append(request.url) if request.url.startswith(("http://", "https://")) else None)
    page.goto((OUT / "sample.html").as_uri())
    page.wait_for_function("window.studio && window.studio.stats().renderer === 'webgl1'")

    cards = []
    per_game = {}
    for game in GAMES:
        page.evaluate("g => window.studio.set({game:g,detail:'mid',framing:'medium',split:false,actorOnly:false,transparent:false,shadows:false,reducedMotion:true,paused:false,pose:'present'})", game)
        settle(page)
        stats = page.evaluate("window.studio.stats()")
        per_game[game] = stats
        path = OUT / f"{game.lower()}-render.png"
        page.locator("canvas#stage").screenshot(path=str(path))
        image = Image.open(path).convert("RGB")
        image.thumbnail((640, 360))
        tile = Image.new("RGB", (640, 390), "#101c2a")
        tile.paste(image, ((640-image.width)//2, 24))
        ImageDraw.Draw(tile).text((14, 5), f"{game}  /  {stats['actor']}  /  {stats['renderer']}", fill="#e8f2ed")
        cards.append(tile)

    sheet = Image.new("RGB", (2560, 780), "#101c2a")
    for i, tile in enumerate(cards):
        sheet.paste(tile, ((i % 4) * 640, (i // 4) * 390))
    sheet.save(OUT / "contact-sheet.png", optimize=True)

    lod_stats = {}
    for detail in ["near", "mid", "far"]:
        page.evaluate("d => window.studio.set({game:'G08',actors:['owl','cat','beetle'],actor:'owl',detail:d,framing:'medium',reducedMotion:true,split:false,actorOnly:false})", detail)
        page.evaluate("window.studio.resetStats()")
        settle(page)
        lod_stats[detail] = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({game:'G08',actors:['fox','cat'],actor:'cat',framing:'medium',pose:'mimic',direction:'left',reducedMotion:true,detail:'near'})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "pair.png"))
    pair_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actors:['owl','cat','beetle'],actor:'beetle',pose:'reach',split:true,transparent:true,actorOnly:false})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "split-transparent-room.png"))
    split_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actorOnly:true,transparent:true,split:false,framing:'close',pose:'celebrate'})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "actor-only-transparent.png"))
    overlay_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actorOnly:false,transparent:false,split:false,reducedMotion:false,manualTime:null,paused:false,detail:'near'});window.studio.resetStats()")
    page.wait_for_timeout(900)
    runtime_stats = page.evaluate("window.studio.stats()")
    page.locator("canvas#stage").screenshot(path=str(OUT / "animated-runtime.png"))
    page.evaluate("window.studio.set({split:true});window.studio.resetStats()")
    page.wait_for_timeout(700)
    split_runtime_stats = page.evaluate("window.studio.stats()")
    page.locator("canvas#stage").screenshot(path=str(OUT / "split-runtime.png"))

    page.evaluate("document.querySelector('canvas#stage').dispatchEvent(new Event('webglcontextlost',{cancelable:true}))")
    settle(page)
    page.screenshot(path=str(OUT / "synthetic-context-loss-fallback.png"))
    lost_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actorOnly:false,transparent:false,split:false,reducedMotion:true,manualTime:1.25});window.studio.resetStats()")
    settle(page)
    frozen_before = page.evaluate("window.studio.stats()")
    page.wait_for_timeout(240)
    frozen_after = page.evaluate("window.studio.stats()")
    page.evaluate("window.studio.setVisible(false)")
    hidden_frames = page.evaluate("window.studio.stats().renderedFrames")
    page.wait_for_timeout(120)
    hidden_frames_after = page.evaluate("window.studio.stats().renderedFrames")
    page.evaluate("window.studio.setVisible(true)")
    settle(page)
    visible_frames_after = page.evaluate("window.studio.stats().renderedFrames")
    page.evaluate("window.studio.destroy()")
    page.wait_for_timeout(100)
    disposed_frames = page.evaluate("window.studio.stats().renderedFrames")

    # Initial no-WebGL path: browser-level getContext interception only for this isolated page fixture.
    fallback = page.evaluate("""async () => {
      const original = HTMLCanvasElement.prototype.getContext;
      HTMLCanvasElement.prototype.getContext = function(type, ...args) {
        if (type === 'webgl') return null;
        return original.call(this, type, ...args);
      };
      const c = document.createElement('canvas'); c.id = 'fallback-proof'; c.width = 640; c.height = 360; document.body.appendChild(c);
      const x = WCStudio.mount(c, {game:'G04',detail:'far',reducedMotion:true}); window.fallbackHandle = x;
      await new Promise(resolve => requestAnimationFrame(resolve));
      const result = x.stats(); HTMLCanvasElement.prototype.getContext = original;
      return result;
    }""")
    page.locator("canvas#fallback-proof").screenshot(path=str(OUT / "no-webgl-fallback.png"))
    page.evaluate("window.fallbackHandle.destroy()")

    assert set(per_game) == set(GAMES)
    assert all(v["renderer"] == "webgl1" and v["drawCallsPerFrame"] == 1 for v in per_game.values())
    assert lod_stats["near"]["trianglesPerFrame"] > lod_stats["mid"]["trianglesPerFrame"] > lod_stats["far"]["trianglesPerFrame"]
    assert lod_stats["near"]["shadows"] and not lod_stats["far"]["shadows"]
    assert split_stats["drawCallsPerFrame"] == 2
    assert split_stats["trianglesPerFrame"] <= 90000
    assert overlay_stats["actorOnly"] and overlay_stats["transparent"]
    assert lost_stats["renderer"] == "2d-fallback"
    assert fallback["renderer"] == "2d-fallback"
    assert fallback["renderedFrames"] >= 1
    assert frozen_before["renderedFrames"] == frozen_after["renderedFrames"]
    assert hidden_frames == hidden_frames_after
    assert visible_frames_after > hidden_frames_after
    assert disposed_frames == visible_frames_after
    assert not page_errors
    assert not remote_requests

    (OUT / "studio-stats.json").write_text(json.dumps({
        "qualification": "offline local Chrome screenshot fixture; synthetic scene presentation only",
        "games": per_game,
        "lods": lod_stats,
        "pair": pair_stats,
        "splitTransparent": split_stats,
        "actorOnlyTransparent": overlay_stats,
        "syntheticContextLossFallback": lost_stats,
        "runtimeAnimated": runtime_stats,
        "runtimeSplit": split_runtime_stats,
        "reducedMotionFrameCounts": [frozen_before["renderedFrames"], frozen_after["renderedFrames"]],
        "hiddenFrameCounts": [hidden_frames, hidden_frames_after],
        "visibleFramesAfterResume": visible_frames_after,
        "disposedFrames": disposed_frames,
        "noWebGLFallback": fallback,
        "contextLossTest": "synthetic webglcontextlost event; not a physical GPU fault",
        "pageErrors": page_errors,
        "remoteRequests": remote_requests
    }, indent=2) + "\n")
    browser.close()
