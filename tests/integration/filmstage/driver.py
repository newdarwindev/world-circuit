"""Natural G08 hub filmstage qualification; invoke through browser_slot.py."""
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

TARGET_SHA = "828c9e8d5c5068ef3ff040f5ed353c1b0ad3b4d7b84b778964a9426a87517353"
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
    expect(frame.locator("#cue")).to_have_text("Pattern matched!", timeout=4000)
    note = text(frame, "#notes")
    assert note == f"{expected_total} points so far", note
    if round_number < 3:
        expect(frame.locator("#go")).to_have_text("Next pattern")
        frame.locator("#go").click()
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
    for i in range(1, 10):
        expect(frame.locator("#hint")).to_have_text(f"Replay {i} / 9", timeout=5000)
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
        first = play_ordinary_mimic(frame)
        expect(frame.locator("#cue")).to_have_text("Three clear!")
        state = wait_result(page, 1)
        first_row = state["results"][-1]
        assert first_row["modeId"] == "director-cut" and first_row["outcome"] == "win"
        assert first_row["score"] == [1200, 0] and first_row["assisted"] is False, first_row
        assert state["durableWrites"] == 1 and len(state["clips"]) == 1, state
        leave(page, "director-cut")
        page.reload()
        reloaded = snap(page)
        assert reloaded["resultCount"] == 0 and reloaded["history"][-1]["runId"] == first_row["runId"]
        mimic_replay_dir = cli.out / "mimic-win-replay"
        mimic_replay_dir.mkdir(parents=True, exist_ok=True)
        replay, replay_check = watch_saved(page, first_row["runId"], mimic_replay_dir)

        frame = enter(page, "director-cut")
        retry = run_natural_defeat_retry(frame)
        state = wait_result(page, 2)
        loss_row, retry_row = state["results"][-2:]
        assert loss_row["outcome"] == "loss" and loss_row["score"] == [0, 0], loss_row
        assert retry_row["outcome"] == "win" and retry_row["score"] == [1200, 0], retry_row
        assert state["durableWrites"] == 3, state
        leave(page, "director-cut")

        frame = enter(page, "director-cut")
        attached = play_attached_edit(frame)
        state = wait_result(page, 3)
        edit_row = state["results"][-1]
        assert edit_row["outcome"] == "win" and edit_row["score"] == [9, 9], edit_row
        assert state["durableWrites"] == 4 and edit_row["resultId"] in state["clips"], state
        leave(page, "director-cut")
        page.reload()
        persisted = snap(page)
        assert persisted["resultCount"] == 0 and persisted["history"][-1]["runId"] == edit_row["runId"]
        attached_replay, attached_moves = replay_attached_from_hub(page, edit_row["runId"], cli.out)
        assert not evidence["requests"] and not evidence["page_errors"], evidence
        assert sha(app) == app_hash
        evidence.update({
            "ordinary_mimic": first,
            "ordinary_mimic_terminal": first_row,
            "reload_replay": replay,
            "reload_replay_check": replay_check,
            "defeat_retry": retry,
            "loss_terminal": loss_row,
            "retry_terminal": retry_row,
            "attached_edit": attached,
            "attached_edit_terminal": edit_row,
            "attached_hub_replay": attached_replay,
            "attached_hub_replay_moves": attached_moves,
            "final_history": state["history"],
            "status": "PASS",
            "finished_utc": datetime.now(timezone.utc).isoformat(),
        })
        (cli.out / "filmstage.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n")
        print("G08 dev20 hub filmstage: ordinary Mimic win/reload replay, natural loss/retry, attached 9/9 edit/reload replay PASS", flush=True)
        context.close()
        browser.close()


if __name__ == "__main__":
    main()
