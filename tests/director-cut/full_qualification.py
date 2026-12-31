"""Natural G08 end-to-end qualification; run only through browser_slot.py."""
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import tempfile
import time

from playwright.sync_api import sync_playwright

from playwright_helpers import click_action, text, wait_beat_center, wait_for_center, wait_hint, wait_replay_frame, wait_for_text

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "src/games/director-cut/index.html"
OUT = Path(__file__).resolve().parent / "natural-full-qualification.json"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
LONG_ACTIONS = ["Cut", "Wave", "Bow", "Cut", "Wave", "Hop", "Cut", "Wave", "Grin"]


def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    window = session.send("Browser.getWindowForTarget")
    before = window["bounds"]
    session.send("Browser.setWindowBounds", {
        "windowId": window["windowId"],
        "bounds": {"width": max(width, before["width"]), "height": height + 170},
    })
    page.wait_for_timeout(150)
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"native_before": before, "native_fitted": after, "content": [width, height]}


def collect_phrase(scope, count):
    moves = []
    for beat in range(1, count + 1):
        wait_hint(scope, f"Watch {beat} / {count}")
        shown = text(scope, "#cue")
        assert shown.startswith("Ollo · "), shown
        moves.append(shown.split(" · ", 1)[1])
    return moves


def play_beat_take(scope):
    scope.get_by_label(re.compile("Beat take")).check()
    scope.get_by_role("button", name="Watch Ollo").click()
    phrases = []
    for round_no, size in enumerate((3, 4, 5), 1):
        moves = collect_phrase(scope, size)
        phrases.append(moves)
        wait_hint(scope, "Beat 1 · tick 30")
        for beat_no, move in enumerate(moves, 1):
            wait_hint(scope, f"Beat {beat_no} · tick 30")
            wait_beat_center(scope)
            pad = scope.locator("#pads").get_by_role("button", name=re.compile(rf"\b{re.escape(move)}$"))
            if pad.is_disabled():
                raise AssertionError(f"visible beat pad disabled before input: beat={beat_no}; cue={text(scope, '#cue')!r}; hint={text(scope, '#hint')!r}; notes={text(scope, '#notes')!r}; score={text(scope, '#score')!r}")
            click_action(scope, move)
            hit = re.search(r"Beat hit · tick (\d+)", text(scope, "#notes"))
            assert hit and 15 <= int(hit.group(1)) <= 45, text(scope, "#notes")
            if beat_no < size:
                wait_hint(scope, f"Beat {beat_no + 1} · tick 30", timeout=2.2)
        if round_no < 3:
            wait_for_text(scope, "#cue", lambda value: value == f"Phrase {round_no} complete", 3.0)
            scope.get_by_role("button", name="Next phrase").click()
    wait_for_text(scope, "#cue", lambda value: value == "Three clear!", 4.0)
    assert text(scope, "#score") == "12 pts", text(scope, "#score")
    return phrases


def observe_empty_long_take(scope):
    observed = []
    for i in range(9):
        hint = wait_hint(scope, f"Check {i % 3 + 1} / 3", timeout=8.0)
        shot = scope.locator("#stage").get_attribute("data-shot")
        assert shot == str(i // 3 + 1), (hint, shot)
        observed.append({"cue": text(scope, "#cue"), "hint": hint, "shot": shot})
        if i < 8:
            wait_hint(scope, f"Check {(i + 1) % 3 + 1} / 3", timeout=8.0)
    wait_for_text(scope, "#cue", lambda value: value == "Cut needs another take", timeout=9.0)
    assert text(scope, "#score") == "0 / 9 checks", text(scope, "#score")
    return observed


def direct_long_take(scope, attach):
    if attach:
        scope.get_by_label(re.compile("Attach 12-pose take")).check()
    go = scope.locator("#go")
    if (go.text_content() or "").strip() == "Start scene":
        go.click()
    else:
        assert "Check 1 / 3" in text(scope, "#hint") or text(scope, "#hint") == "Stand by", text(scope, "#hint")
    observed = []
    for i, action in enumerate(LONG_ACTIONS):
        hint = wait_hint(scope, f"Check {i % 3 + 1} / 3", timeout=8.0)
        assert action in text(scope, "#cue"), (action, text(scope, "#cue"))
        shot = scope.locator("#stage").get_attribute("data-shot")
        wait_for_center(scope)
        click_action(scope, action)
        alt = scope.locator("#alt").text_content() or ""
        framing = text(scope, "#shot")
        observed.append({"hint": hint, "action": action, "stage_shot": shot, "visible_actor_pose": alt, "visible_framing_actor": framing})
        if action == "Cut":
            expected_framing = "Single" if i in (0, 6) else "Wide"
            expected_actor = "Pip" if i in (0, 6) else "Moss"
            assert expected_framing in framing and expected_actor in framing, framing
        else:
            assert action in alt, alt
        if attach and i == 2:
            assert "Ollo take attached" in text(scope, "#notes"), text(scope, "#notes")
            assert scope.locator("#attachLabel").is_hidden()
        if i < 8:
            wait_hint(scope, f"Check {(i + 1) % 3 + 1} / 3", timeout=8.0)
    wait_for_text(scope, "#cue", lambda value: value == "Cut clear!", timeout=9.0)
    assert text(scope, "#score") == "9 / 9 checks", text(scope, "#score")
    return observed


def read_bridge(page):
    return json.loads(page.locator("html").get_attribute("data-wcbridge") or "[]")


def main():
    original = APP.read_bytes()
    source_hash = sha256(original).hexdigest()
    page_html = original.decode("utf-8")
    marker = "<script>/* WC_BRIDGE */</script>"
    observer = """<script>/* WC_BRIDGE */
window.WCBridge={calls:[],log(){document.documentElement.setAttribute('data-wcbridge',JSON.stringify(this.calls))},begin(){this.calls.push(['begin']);this.log()},finish(record){this.calls.push(['finish',record]);this.log()},abandon(){this.calls.push(['abandon']);this.log()}};
</script>"""
    assert page_html.count(marker) == 1
    page_html = page_html.replace(marker, observer, 1)
    evidence = {
        "test": "g08-natural-full-timeline-mimic-take-attach",
        "source_sha256": source_hash,
        "scope": "offline headless Chrome, real RAF timers, visible controls, no source clock/game-state hooks",
        "network_requests": 0,
        "page_errors": [],
    }
    with tempfile.TemporaryDirectory(prefix="g08-full-", dir=Path(__file__).resolve().parent) as temp:
        page_file = Path(temp) / "directors-cut.html"
        page_file.write_text(page_html, encoding="utf-8")
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            context = browser.new_context(offline=True, viewport={"width": 390, "height": 844}, reduced_motion="no-preference")
            page = context.new_page()
            page.set_default_timeout(8000)
            page.on("pageerror", lambda err: evidence["page_errors"].append(str(err)[:200]))
            page.on("request", lambda req: evidence.__setitem__("network_requests", evidence["network_requests"] + int(req.url.startswith(("http:", "https:")))))
            evidence["browser_version"] = browser.version
            evidence["bounds"] = fit_window(context, page, 390, 844)
            page.goto(page_file.as_uri(), wait_until="load")

            # Pick and preserve the edit before entering Monster Mimic.
            scene = page.get_by_label("Scene or arena")
            scene.select_option("3")
            assert text(page, "#title") == "Three-shot director edit"
            page.get_by_role("button", name="Monster Mimic").click()
            phrases = play_beat_take(page)
            take_calls = read_bridge(page)
            assert take_calls[-1][0] == "finish" and take_calls[-1][1]["outcome"] == "win", take_calls
            page.get_by_role("button", name="Direct a scene").click()
            assert scene.input_value() == "3" and text(page, "#title") == "Three-shot director edit"
            assert page.locator("#attachLabel").is_visible()

            # Intentional natural miss: every six-and-two-thirds second check expires.
            page.get_by_label(re.compile("Attach 12-pose take")).check()
            page.get_by_role("button", name="Start scene").click()
            loss_cues = observe_empty_long_take(page)
            calls_after_loss = read_bridge(page)
            loss = calls_after_loss[-1]
            assert loss[0] == "finish" and loss[1] == {"outcome": "loss", "score": [0, 9], "assisted": False}, loss
            page.get_by_role("button", name="Replay").click()
            for n in range(1, 10):
                wait_replay_frame(page, n)
                if n == 1:
                    assert "Awkward silence" in text(page, "#cue")
                page.wait_for_timeout(1000)
            assert read_bridge(page) == calls_after_loss, "loss replay emitted another terminal result"

            # Retry the same cut and consume the attached take at the first Pose check.
            page.get_by_role("button", name="Play again").click()
            assert page.locator("#attachLabel").is_visible()
            success_cues = direct_long_take(page, attach=True)
            calls_after_win = read_bridge(page)
            win = calls_after_win[-1]
            assert win[0] == "finish" and win[1] == {"outcome": "win", "score": [9, 9], "assisted": False}, win
            assert page.locator("#attachLabel").is_hidden()
            page.screenshot(path=str(Path(__file__).resolve().parent / "natural-attached-result.png"))

            page.get_by_role("button", name="Replay").click()
            attached_moves = []
            for n in range(1, 10):
                wait_replay_frame(page, n)
                if n == 3:
                    assert "OLLO TAKE" in text(page, "#cueCard strong")
                    assert "12 recorded poses" in text(page, "#cueCard span")
                    for _ in range(12):
                        attached_moves.append((page.locator("#alt").text_content() or "").rsplit(" · ", 1)[-1])
                        page.wait_for_timeout(70)
                else:
                    page.wait_for_timeout(1000)
            assert len(set(attached_moves)) >= 3, attached_moves
            assert read_bridge(page) == calls_after_win, "win replay emitted another terminal result"

            # Cancel an ordinary Mimic watch and confirm the saved long edit returns intact.
            page.get_by_role("button", name="Setup").click()
            page.get_by_role("button", name="Monster Mimic").click()
            page.get_by_role("button", name="Watch Ollo").click()
            wait_hint(page, "Watch 1 / 3")
            page.get_by_role("button", name="Setup").click()
            assert scene.input_value() == "3" and text(page, "#title") == "Three-shot director edit"
            calls_after_cancel = read_bridge(page)
            assert calls_after_cancel[-1][0] == "abandon", calls_after_cancel
            assert len([call for call in calls_after_cancel if call[0] == "finish"]) == 3, calls_after_cancel
            assert evidence["network_requests"] == 0 and not evidence["page_errors"], evidence
            assert sha256(APP.read_bytes()).hexdigest() == source_hash
            evidence.update({
                "phrases": phrases,
                "lost_timeline": loss_cues,
                "retry_timeline": success_cues,
                "attached_take_replay_moves_observed": attached_moves,
                "bridge_calls": calls_after_cancel,
                "status": "PASS",
                "finished_utc": datetime.now(timezone.utc).isoformat(),
            })
            OUT.write_text(json.dumps(evidence, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
            print("G08 full natural qualification: 3+4+5 Mimic take, 60s loss/replay/retry win, take attach/consume/replay, setup cancel: PASS")
            context.close()
            browser.close()


if __name__ == "__main__":
    main()
