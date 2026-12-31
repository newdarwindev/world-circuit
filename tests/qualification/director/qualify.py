"""Integrated Director’s Cut browser qualification; invoke through browser_slot.py."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import time

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/hub"))
from common import child, enter, leave, snap, wait
from film import watch_saved

TARGET_SHA = "37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346"
CHROME = os.environ.get("CHROMIUM", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
ACTIONS = ["Bow", "Hop", "Wave", "Gasp", "Grin", "Cut"]
POSE_ACTIONS = ["Cut", "Wave", "Bow", "Cut", "Wave", "Hop", "Cut", "Wave", "Grin"]


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def text(scope, selector):
    return (scope.locator(selector).text_content() or "").strip()


def wait_dom(scope, selector, predicate, timeout=8.0):
    deadline = time.monotonic() + timeout
    latest = ""
    while time.monotonic() < deadline:
        latest = text(scope, selector)
        if predicate(latest):
            return latest
        time.sleep(0.025)
    raise AssertionError((selector, latest))


def center_pad(frame, action, expected_prefix):
    expect(frame.locator("#hint")).to_have_text(expected_prefix, timeout=8000)
    frame.wait_for_function("""()=>{
      const s=document.querySelector('#needle')?.style.left||'';
      const m=s.match(/calc\\(([0-9.]+)%/);
      return !!m && Number(m[1])>=47 && Number(m[1])<=53;
    }""", timeout=6500)
    pad = frame.locator("#pads .pad").nth(ACTIONS.index(action))
    assert not pad.is_disabled(), (expected_prefix, action, text(frame, "#notes"))
    pad.click()
    note = text(frame, "#notes")
    assert note in ("Spot on +100", "Good +70"), (expected_prefix, action, note)
    assert "Spot on +100" == note, (expected_prefix, action, note)
    return note


def watched_sequence(frame, count):
    result = []
    visible = []
    for i in range(1, count + 1):
        expect(frame.locator("#hint")).to_have_text(f"Watch {i} / {count}", timeout=5000)
        cue = text(frame, "#cue")
        assert cue.startswith("Ollo · "), cue
        result.append(cue.split(" · ", 1)[1])
        visible.append(frame.locator("#alt").text_content() or "")
    return result, visible


def finish_phrase(frame, expected_total, round_number):
    if round_number < 3:
        expect(frame.locator("#cue")).to_have_text("Pattern matched!", timeout=4000)
        note = text(frame, "#notes")
        assert note == f"{expected_total} points so far", note
        expect(frame.locator("#go")).to_have_text("Next pattern")
        frame.locator("#go").click()
    else:
        expect(frame.locator("#cue")).to_have_text("Three clear!", timeout=4000)
        expect(frame.locator("#score")).to_have_text("1200 pts")
        note = text(frame, "#score")
    return note


def play_ordinary_mimic(frame, wrong_first=False):
    if frame.locator("#mimic").get_attribute("aria-pressed") != "true":
        frame.locator("#mimic").click()
    if text(frame, "#go") == "Watch Ollo":
        frame.locator("#go").click()
    phrases = []
    visible_demonstrations = []
    progression = []
    for round_number, size in enumerate((3, 4, 5), 1):
        pattern, demonstration = watched_sequence(frame, size)
        phrases.append(pattern)
        visible_demonstrations.extend(demonstration)
        first_hint = f"Cue 1 / {size}"
        expect(frame.locator("#hint")).to_have_text(first_hint, timeout=6000)
        if wrong_first and round_number == 1:
            chosen = ACTIONS[(ACTIONS.index(pattern[0]) + 1) % 5]
            expect(frame.locator("#hint")).to_have_text(first_hint)
            frame.wait_for_function("""()=>{
              const s=document.querySelector('#needle')?.style.left||'';
              const m=s.match(/calc\\(([0-9.]+)%/);
              return !!m && Number(m[1])>=47 && Number(m[1])<=53;
            }""", timeout=6500)
            frame.locator("#pads .pad").nth(ACTIONS.index(chosen)).click()
            assert text(frame, "#notes").startswith("Wanted "), text(frame, "#notes")
            expect(frame.locator("#cue")).to_have_text("New arena!", timeout=4000)
            loss_note = text(frame, "#description")
            assert "Try the same pattern" in loss_note, loss_note
            return {"phrases": phrases, "demonstration": visible_demonstrations,
                    "loss": {"note": loss_note, "visible_pattern": pattern}}
        score = 0
        for i, action in enumerate(pattern, 1):
            grade = center_pad(frame, action, f"Cue {i} / {size}")
            score += int(grade.split("+")[-1])
        assert score == size * 100, (round_number, score)
        total = sum(len(p) for p in phrases[:round_number]) * 100
        progression.append(finish_phrase(frame, total, round_number))
    expect(frame.locator("#cue")).to_have_text("Three clear!")
    expect(frame.locator("#score")).to_have_text("1200 pts")
    return {"phrases": phrases, "demonstration": visible_demonstrations,
            "progression": progression, "final_score": text(frame, "#score")}


def natural_long_cut_loss(frame):
    frame.locator("#main").click()
    expect(frame.locator("#title")).to_have_text("Three-shot director edit")
    frame.locator("#scene").select_option("3")
    expect(frame.locator("#track")).to_have_text("Three-shot timeline")
    frame.locator("#go").click()
    observed = []
    for i in range(9):
        hint = text(frame, "#hint")
        if i == 0:
            expect(frame.locator("#hint")).to_contain_text("Check 1 / 3", timeout=8000)
        else:
            expect(frame.locator("#hint")).to_contain_text(f"Check {i % 3 + 1} / 3", timeout=8000)
        shot = frame.locator("#stage").get_attribute("data-shot")
        assert shot == str(i // 3 + 1), (i, shot, hint)
        observed.append({"check": i + 1, "hint": text(frame, "#hint"),
                         "shot": shot, "cue": text(frame, "#cue")})
        if i < 8:
            expect(frame.locator("#hint")).to_contain_text(f"Check {(i + 1) % 3 + 1} / 3", timeout=8000)
    expect(frame.locator("#cue")).to_have_text("Cut needs another take", timeout=9000)
    expect(frame.locator("#score")).to_have_text("0 / 9 checks")
    return observed


def replay_saved(page, run_id, out_dir, expected_status, frame_count=9):
    record = page.locator("#circuit-record")
    if not record.evaluate("el=>el.open"):
        record.locator("summary").click()
    watch = page.locator(f'button.watch[data-run="{run_id}"]')
    expect(watch).to_be_visible()
    watch.click()
    wait(page, lambda state: state["replay"] and state["frameReady"])
    page.screenshot(path=out_dir / f"replay-{expected_status}-{run_id[:8]}.png")
    frame = child(page)
    frames = []
    for i in range(1, frame_count + 1):
        expect(frame.locator("#hint")).to_have_text(f"Replay {i} / {frame_count}", timeout=5000)
        frames.append({"n": i, "cue": text(frame, "#cue"),
                       "shot": frame.locator("#stage").get_attribute("data-shot")})
        page.wait_for_timeout(150)
    after = wait(page, lambda state: state["replay"] and state["replay"]["status"] != "playing", timeout=25)
    assert after["replay"]["status"] == expected_status, after["replay"]
    page.locator("#leave").click()
    return after["replay"], frames


def wait_result(page, expected_count):
    return wait(page, lambda state: state["resultCount"] == expected_count, timeout=8)


def run_natural_defeat_retry(frame):
    failed = play_ordinary_mimic(frame, wrong_first=True)
    expect(frame.locator("#score")).to_have_text("0 pts")
    expect(frame.locator("#go")).to_have_text("Try again")
    frame.locator("#go").click()
    won = play_ordinary_mimic(frame, wrong_first=False)
    return {"defeat": failed, "retry": won}


def play_attached_edit(frame):
    # Save the edit selection before entering the optional take mode.
    frame.locator("#scene").select_option("3")
    frame.locator("#mimic").click()
    frame.get_by_label(re.compile("Beat take")).check()
    frame.locator("#go").click()
    take = []
    for round_number, size in enumerate((3, 4, 5), 1):
        phrase, _ = watched_sequence(frame, size)
        take.extend(phrase)
        expect(frame.locator("#hint")).to_have_text("Beat 1 · tick 30 (15–45)", timeout=7000)
        for i, action in enumerate(phrase, 1):
            expect(frame.locator("#hint")).to_have_text(f"Beat {i} · tick 30 (15–45)", timeout=4000)
            frame.wait_for_function("""()=>{
              const s=document.querySelector('#notes')?.textContent||'';
              const m=s.match(/Beat window · tick (\\d+)/);
              return !!m && Number(m[1])>=17 && Number(m[1])<=23;
            }""", timeout=2500)
            frame.locator("#pads .pad").nth(ACTIONS.index(action)).click()
            hit = text(frame, "#notes")
            assert re.fullmatch(r"Beat hit · tick (1[5-9]|[234][0-9]|4[0-5])", hit), hit
            if i < size:
                expect(frame.locator("#hint")).to_have_text(f"Beat {i+1} · tick 30 (15–45)", timeout=2500)
        if round_number < 3:
            expect(frame.locator("#cue")).to_have_text(f"Phrase {round_number} complete")
            frame.locator("#go").click()
    expect(frame.locator("#cue")).to_have_text("Three clear!")
    expect(frame.locator("#score")).to_have_text("12 pts")
    frame.locator("#main").click()
    expect(frame.locator("#title")).to_have_text("Three-shot director edit")
    assert frame.locator("#scene").input_value() == "3"
    frame.get_by_label(re.compile("Attach 12-pose take")).check()
    frame.locator("#go").click()
    observed = []
    for i, action in enumerate(POSE_ACTIONS):
        expect(frame.locator("#hint")).to_have_text(f"Check {i % 3 + 1} / 3 · {['Framing','Visibility','Pose'][i % 3]}", timeout=8500)
        frame.wait_for_function("""()=>{
          const s=document.querySelector('#needle')?.style.left||'';
          const m=s.match(/calc\\(([0-9.]+)%/);
          return !!m && Number(m[1])>=47 && Number(m[1])<=53;
        }""", timeout=6500)
        frame.locator("#pads .pad").nth(ACTIONS.index(action)).click()
        note = text(frame, "#notes")
        observed.append({"check": i + 1, "action": action, "note": note,
                         "shot": frame.locator("#stage").get_attribute("data-shot"),
                         "frame": text(frame, "#shot")})
        assert "Clear check" in note, note
        if i == 2:
            assert "Ollo take attached" in note, note
            assert frame.locator("#attachLabel").is_hidden()
    expect(frame.locator("#cue")).to_have_text("Cut clear!", timeout=9000)
    expect(frame.locator("#score")).to_have_text("9 / 9 checks")
    return {"mimic_take": take, "edit_checks": observed, "score": text(frame, "#score")}


def replay_attached_from_hub(page, run_id, out_dir):
    before = snap(page)
    record = page.locator("#circuit-record")
    if not record.evaluate("el=>el.open"):
        record.locator("summary").click()
    watch = page.locator(f'button.watch[data-run="{run_id}"]')
    expect(watch).to_be_visible()
    watch.click()
    wait(page, lambda state: state["replay"] and state["frameReady"])
    page.screenshot(path=out_dir / "attached-edit-replay.png")
    seen = []
    frame = child(page)
    for i in range(1, frame_count + 1):
        expect(frame.locator("#hint")).to_have_text(f"Replay {i} / {frame_count}", timeout=5000)
        if i == 3:
            assert "OLLO TAKE" in text(frame, "#cueCard strong")
            assert "12 recorded poses" in text(frame, "#cueCard span")
            for _ in range(12):
                seen.append((frame.locator("#alt").text_content() or "").rsplit(" · ", 1)[-1])
                page.wait_for_timeout(70)
        else:
            page.wait_for_timeout(1000)
    after = wait(page, lambda state: state["replay"] and state["replay"]["status"] != "playing", timeout=25)
    assert after["replay"]["status"] == "matched", after["replay"]
    assert len(set(seen)) >= 3, seen
    for key in ("history", "profileRevision", "badges", "cosmetics", "resultCount", "durableWrites"):
        assert before[key] == after[key], (key, before[key], after[key])
    page.locator("#leave").click()
    return after["replay"], seen


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--expected-sha", default=TARGET_SHA)
    parser.add_argument("--width", type=int, default=1350)
    parser.add_argument("--height", type=int, default=900)
    cli = parser.parse_args()
    app = cli.app.resolve()
    cli.out = cli.out.resolve()
    if cli.out.exists() and any(cli.out.iterdir()):
        raise FileExistsError(cli.out)
    cli.out.mkdir(exist_ok=True, parents=True)
    app_hash = sha(app)
    if cli.expected_sha:
        assert app_hash == cli.expected_sha, (app_hash, cli.expected_sha)
    evidence = {"started_utc": datetime.now(timezone.utc).isoformat(), "app": str(app),
                "app_sha256": app_hash, "requests": 0, "page_errors": [], "status": "INCOMPLETE"}
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        evidence["browser_version"] = browser.version
        context = browser.new_context(viewport={"width": cli.width, "height": cli.height},
                                      offline=True, reduced_motion="no-preference")
        page = context.new_page()
        page.set_default_timeout(8000)
        page.on("request", lambda req: evidence.__setitem__("requests", evidence["requests"] + int(req.url.startswith(("http:", "https:")))))
        page.on("pageerror", lambda error: evidence["page_errors"].append(str(error)[:180]))
        page.goto(app.as_uri())
        page.locator("#venues article#director-cut button").first.wait_for(state="visible")

        frame = enter(page, "director-cut")
        ordinary = play_ordinary_mimic(frame)
        page.screenshot(path=cli.out / "mimic-3-4-5-win.png")
        state = wait_result(page, 1)
        mimic_win = state["results"][-1]
        assert mimic_win["modeId"] == "director-cut" and mimic_win["outcome"] == "win"
        assert mimic_win["score"] == [1200, 0] and mimic_win["assisted"] is False, mimic_win
        assert state["durableWrites"] == 1 and len(state["clips"]) == 1, state
        leave(page, "director-cut")
        page.reload()
        reload_state = snap(page)
        assert reload_state["resultCount"] == 0 and reload_state["history"][-1]["runId"] == mimic_win["runId"]
        mimic_replay, mimic_replay_frames = replay_saved(page, mimic_win["runId"], cli.out, "matched", frame_count=12)

        frame = enter(page, "director-cut")
        defeat_retry = run_natural_defeat_retry(frame)
        page.screenshot(path=cli.out / "mimic-retry-win.png")
        state = wait_result(page, 3)
        mimic_loss, retry_win = state["results"][-2:]
        assert mimic_loss["outcome"] == "loss" and mimic_loss["score"] == [0, 0], mimic_loss
        assert retry_win["outcome"] == "win" and retry_win["score"] == [1200, 0], retry_win
        assert state["durableWrites"] == 3, state
        leave(page, "director-cut")

        # Let each visible check cue expire on the real RAF timer, for the full 60-second loss.
        frame = enter(page, "director-cut")
        timed_out_timeline = natural_long_cut_loss(frame)
        page.screenshot(path=cli.out / "timeline-natural-loss.png")
        state = wait_result(page, 4)
        timeline_loss = state["results"][-1]
        assert timeline_loss["outcome"] == "loss" and timeline_loss["score"] == [0, 9], timeline_loss
        assert timeline_loss["assisted"] is False and state["durableWrites"] == 4, timeline_loss
        leave(page, "director-cut")
        timeline_replay, timeline_replay_frames = replay_saved(page, timeline_loss["runId"], cli.out, "matched")

        frame = enter(page, "director-cut")
        attached = play_attached_edit(frame)
        page.screenshot(path=cli.out / "beat-take-attached-cut-win.png")
        state = wait_result(page, 5)
        attached_win = state["results"][-1]
        assert attached_win["outcome"] == "win" and attached_win["score"] == [9, 9], attached_win
        assert state["durableWrites"] == 5 and attached_win["resultId"] in state["clips"], state
        leave(page, "director-cut")
        page.reload()
        persisted = snap(page)
        assert persisted["resultCount"] == 0 and persisted["history"][-1]["runId"] == attached_win["runId"]
        attached_replay, attached_frames = replay_saved(page, attached_win["runId"], cli.out, "matched")
        assert not evidence["requests"] and not evidence["page_errors"], evidence
        assert sha(app) == app_hash
        evidence.update({
            "ordinary_mimic": ordinary,
            "mimic_win_terminal": mimic_win,
            "mimic_saved_replay": mimic_replay,
            "mimic_replay_frames": mimic_replay_frames,
            "mimic_wrong_response_and_retry": defeat_retry,
            "mimic_loss_terminal": mimic_loss,
            "mimic_retry_terminal": retry_win,
            "natural_60_second_timeline": timed_out_timeline,
            "timeline_loss_terminal": timeline_loss,
            "timeline_saved_replay": timeline_replay,
            "timeline_replay_frames": timeline_replay_frames,
            "beat_take_and_attached_cut": attached,
            "attached_cut_terminal": attached_win,
            "attached_cut_saved_replay": attached_replay,
            "attached_cut_replay_frames": attached_frames,
            "final_history": state["history"],
            "status": "PASS",
            "finished_utc": datetime.now(timezone.utc).isoformat(),
        })
        (cli.out / "qualification.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n")
        print("Integrated Director’s Cut: ordinary Mimic 3+4+5 win, wrong response loss/retry, natural 60s timeline loss/replay, beat take, 9/9 attached cut/replay PASS", flush=True)
        context.close()
        browser.close()


if __name__ == "__main__":
    main()
