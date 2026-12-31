from pathlib import Path
import json
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tests" / "studio"
GAMES = [f"G{i:02d}" for i in range(1, 9)]
EMOTIONS = {"G01":"delighted", "G02":"concerned", "G03":"curious", "G04":"focused", "G05":"delighted", "G06":"happy", "G07":"curious", "G08":"focused"}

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
        page.evaluate("window.studio.resetStats()")
        page.evaluate("({game,emotion}) => window.studio.set({game,emotion,detail:'mid',framing:'medium',split:false,actorOnly:false,transparent:false,shadows:true,reducedMotion:false,paused:false,manualTime:null,pose:'present'})", {"game":game,"emotion":EMOTIONS[game]})
        page.wait_for_timeout(240)
        stats = page.evaluate("window.studio.stats()")
        per_game[game] = stats
        path = OUT / f"c-final-{game.lower()}-render.png"
        page.locator("canvas#stage").screenshot(path=str(path))
        image = Image.open(path).convert("RGB")
        image.thumbnail((640, 360))
        tile = Image.new("RGB", (640, 390), "#101c2a")
        tile.paste(image, ((640-image.width)//2, 24))
        ImageDraw.Draw(tile).text((14, 5), f"{game}  /  {stats['actor']}  /  {stats['renderer']}", fill="#e8f2ed")
        cards.append(tile)
        page.evaluate("d => {window.studio.resetStats();window.studio.set({detail:d,reducedMotion:true,pose:'idle'});}", "far")
        settle(page)
        per_game[game]["lowDetail"] = page.evaluate("window.studio.stats()")

    sheet = Image.new("RGB", (2560, 780), "#101c2a")
    for i, tile in enumerate(cards):
        sheet.paste(tile, ((i % 4) * 640, (i // 4) * 390))
    sheet.save(OUT / "c-final-contact-sheet.png", optimize=True)

    lod_stats = {}
    for detail in ["near", "mid", "far"]:
        page.evaluate("d => window.studio.set({game:'G08',actors:['owl','cat','beetle'],actor:'owl',detail:d,framing:'medium',reducedMotion:true,split:false,actorOnly:false})", detail)
        page.evaluate("window.studio.resetStats()")
        settle(page)
        lod_stats[detail] = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({game:'G08',actors:['fox','cat'],actor:'cat',framing:'medium',pose:'mimic',direction:'left',reducedMotion:true,detail:'near'})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-pair.png"))
    pair_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({game:'G08',room:'game',actors:['beetle','ollo'],actor:'beetle',pose:'mimic',direction:'right',emotion:'focused',framing:'medium',detail:'near',split:false,actorOnly:false,transparent:false,reducedMotion:true})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-monster-mimic.png"))
    monster_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actors:['owl','cat','beetle'],actor:'beetle',pose:'reach',split:true,transparent:true,actorOnly:false})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-split-transparent-room.png"))
    split_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({actorOnly:true,transparent:true,split:false,framing:'close',pose:'celebrate'})")
    settle(page)
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-actor-only-transparent.png"))
    overlay_stats = page.evaluate("window.studio.stats()")

    page.evaluate("window.studio.set({game:'G08',room:'game',actors:['director','ollo'],actor:'director',framing:'medium',pose:'wave',emotion:'delighted',actorOnly:false,transparent:false,split:false,reducedMotion:false,manualTime:null,paused:false,detail:'near'});window.studio.resetStats()")
    page.wait_for_timeout(900)
    runtime_stats = page.evaluate("window.studio.stats()")
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-animated-runtime.png"))
    page.evaluate("window.studio.set({split:true});window.studio.resetStats()")
    page.wait_for_timeout(700)
    split_runtime_stats = page.evaluate("window.studio.stats()")
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-split-runtime.png"))

    page.evaluate("window.studio.set({game:'G01',room:'studio',actors:['owl','cat','beetle'],actor:'owl',pose:'think',emotion:'curious',detail:'near',framing:'wide',split:false,reducedMotion:true,transparent:false})")
    settle(page)
    office_stats = page.evaluate("window.studio.stats()")
    page.locator("canvas#stage").screenshot(path=str(OUT / "c-final-studio-office.png"))
    page.evaluate("window.studio.set({room:'game',action:'win',timeSeconds:2.5})")
    settle(page)
    action_state = page.evaluate("(({pose,emotion,time,room})=>({pose,emotion,time,room}))(window.studio.stats())")

    page.evaluate("document.querySelector('canvas#stage').dispatchEvent(new Event('webglcontextlost',{cancelable:true}))")
    settle(page)
    page.screenshot(path=str(OUT / "c-final-synthetic-context-loss-fallback.png"))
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
    manual_visibility = page.evaluate("""async () => {
      const prior = Object.getOwnPropertyDescriptor(document, 'hidden');
      window.studio.set({reducedMotion:false,manualTime:null,paused:false});
      window.studio.resetStats();
      window.studio.hide();
      const hiddenStart = window.studio.stats();
      const framesStart = hiddenStart.renderedFrames;
      const frozenTime = hiddenStart.time;
      Object.defineProperty(document, 'hidden', {configurable:true,value:true});
      document.dispatchEvent(new Event('visibilitychange'));
      await new Promise(resolve => setTimeout(resolve,120));
      const pageHidden = window.studio.stats();
      Object.defineProperty(document, 'hidden', {configurable:true,value:false});
      document.dispatchEvent(new Event('visibilitychange'));
      await new Promise(resolve => setTimeout(resolve,120));
      const pageShown = window.studio.stats();
      window.studio.show();
      await new Promise(resolve => requestAnimationFrame(resolve));
      const explicitlyShown = window.studio.stats();
      if (prior) Object.defineProperty(document, 'hidden', prior); else delete document.hidden;
      document.dispatchEvent(new Event('visibilitychange'));
      return {hiddenStart:framesStart,pageHiddenVisible:pageHidden.visible,pageShownVisible:pageShown.visible,
        framesWhileHidden:pageShown.renderedFrames,timeBeforeHide:frozenTime,timeAfterPageCycle:pageShown.time,
        shownVisible:explicitlyShown.visible,framesAfterShow:explicitlyShown.renderedFrames};
    }""")
    disposed_frames_before = page.evaluate("window.studio.stats().renderedFrames")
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
      const x = WCStudio.mount(c, {game:'G04',room:'studio',detail:'far',reducedMotion:true}); window.fallbackHandle = x;
      await new Promise(resolve => requestAnimationFrame(resolve));
      const result = x.stats(); HTMLCanvasElement.prototype.getContext = original;
      return result;
    }""")
    page.locator("canvas#fallback-proof").screenshot(path=str(OUT / "c-final-no-webgl-fallback.png"))
    page.evaluate("window.fallbackHandle.destroy()")

    assert set(per_game) == set(GAMES)
    assert all(v["renderer"] == "webgl1" and v["drawCallsPerFrame"] == 1 for v in per_game.values())
    assert all(v["lowDetail"]["trianglesPerFrame"] < v["trianglesPerFrame"] and v["lowDetail"]["drawCallsPerFrame"] == 1 for v in per_game.values())
    assert lod_stats["near"]["trianglesPerFrame"] > lod_stats["mid"]["trianglesPerFrame"] > lod_stats["far"]["trianglesPerFrame"]
    assert lod_stats["near"]["gpuBufferBytes"] > lod_stats["mid"]["gpuBufferBytes"] > lod_stats["far"]["gpuBufferBytes"]
    assert lod_stats["near"]["shadows"] and not lod_stats["far"]["shadows"]
    assert lod_stats["mid"]["shadows"]
    assert split_stats["drawCallsPerFrame"] == 2
    assert split_stats["trianglesPerFrame"] <= 90000
    assert monster_stats["actor"] == "beetle" and monster_stats["actors"] == ["beetle", "ollo"] and monster_stats["pose"] == "mimic"
    assert overlay_stats["actorOnly"] and overlay_stats["transparent"]
    assert lost_stats["renderer"] == "2d-fallback"
    assert fallback["renderer"] == "2d-fallback"
    assert fallback["renderedFrames"] >= 1
    assert action_state == {"pose": "celebrate", "emotion": "delighted", "time": 2.5, "room": "game"}
    assert frozen_before["renderedFrames"] == frozen_after["renderedFrames"]
    assert hidden_frames == hidden_frames_after
    assert visible_frames_after > hidden_frames_after
    assert not manual_visibility["pageHiddenVisible"] and not manual_visibility["pageShownVisible"]
    assert manual_visibility["framesWhileHidden"] == manual_visibility["hiddenStart"]
    assert manual_visibility["timeAfterPageCycle"] == manual_visibility["timeBeforeHide"]
    assert manual_visibility["shownVisible"] and manual_visibility["framesAfterShow"] > manual_visibility["framesWhileHidden"]
    assert disposed_frames == disposed_frames_before
    assert not page_errors
    assert not remote_requests

    (OUT / "c-final-stats.json").write_text(json.dumps({
        "qualification": "offline local Chrome screenshot fixture; synthetic scene presentation only",
        "games": per_game,
        "studioOffice": office_stats,
        "actionControl": action_state,
        "lods": lod_stats,
        "pair": pair_stats,
        "monsterMimic": monster_stats,
        "splitTransparent": split_stats,
        "actorOnlyTransparent": overlay_stats,
        "syntheticContextLossFallback": lost_stats,
        "runtimeAnimated": runtime_stats,
        "runtimeSplit": split_runtime_stats,
        "reducedMotionFrameCounts": [frozen_before["renderedFrames"], frozen_after["renderedFrames"]],
        "hiddenFrameCounts": [hidden_frames, hidden_frames_after],
        "visibleFramesAfterResume": visible_frames_after,
        "manualVisibilityLifecycle": manual_visibility,
        "disposedFrames": disposed_frames,
        "disposedFramesBeforeWait": disposed_frames_before,
        "noWebGLFallback": fallback,
        "contextLossTest": "synthetic webglcontextlost event; not a physical GPU fault",
        "pageErrors": page_errors,
        "remoteRequests": remote_requests
    }, indent=2) + "\n")
    browser.close()
