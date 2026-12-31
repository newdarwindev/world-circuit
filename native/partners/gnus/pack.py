#!/usr/bin/env python3
"""Compile a fixed eight-mode native-Gnus dispatch pack for World Circuit."""

from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import run as baseline


PACK_EL = Path(__file__).resolve().parent / "pack.el"
PROJECT_PACK = baseline.ROOT / "project" / "partners" / "dispatch-pack.json"


def _message(mid: str, author: str, local: str, clock: str, subject: str, body: str, read: bool) -> dict:
    return {
        "id": mid,
        "version": 1,
        "author": author,
        "address": f"{local}@example.invalid",
        "time": clock,
        "subject": subject,
        "body": body,
        "excerpt": body.splitlines()[0],
        "read": read,
        "hints": [],
    }


GUIDES = [
    {
        "id": "portal-arcade", "name": "Portal Arcade", "root": "m-018",
        "subject": "Portal Arcade: read the variant prompt",
        "control": "Arrows aim or select, Space acts. The lamp sequence uses 1-3; circuit tiles use Z to reverse and U to undo.",
        "source": "src/games/portal-arcade/index.html",
        "reply": "There are four local variants. Follow the active prompt: hop pads, enter the lamp order, rotate circuit tiles, or steer and lock the rings.",
        "times": ("10:08", "10:10"), "read": True,
    },
    {
        "id": "zoo-shift", "name": "Zoo Shift", "root": "m-019",
        "subject": "Zoo Shift: delivery route controls",
        "control": "In Hot Potato Pipeline, arrows or WASD move. Space picks up, passes, or deposits; 1-3 switches crew; Shift dashes.",
        "source": "src/games/zoo-shift/index.html",
        "reply": "Zoo Shift has four activities, each with its own Guide. Check the active activity before using its controls; the pipeline controls above are not shared by the other activities.",
        "times": ("10:12", "10:14"), "read": True,
    },
    {
        "id": "game-mutation", "name": "Game Mutation", "root": "m-020",
        "subject": "Game Mutation: act and retry",
        "control": "Arrows move or aim, Space acts, P pauses, and R retries. Tab moves through choices and Enter selects.",
        "source": "src/games/game-mutation/index.html",
        "reply": "Fast solo picks are optional. Mutation choices change the current round only; Reset to baseline restores its authored rules.",
        "times": ("10:16", "10:18"), "read": True,
    },
    {
        "id": "camera-tag", "name": "Camera Tag", "root": "m-021",
        "subject": "Camera Tag: run and aim",
        "control": "Lion runs with WASD or arrows and dashes with Space. Owl pans with J/L or drag, holds F to focus, and presses K to move or snap the anchor.",
        "source": "src/games/camera-tag/index.html",
        "reply": "Furniture blocks the beam. Cross behind cover, then follow the gold gates to the flag; pause with P or Escape.",
        "times": ("10:20", "10:22"), "read": False,
    },
    {
        "id": "world-anarchy", "name": "Floor Is Lava", "root": "m-022",
        "subject": "Floor Is Lava: jump the route",
        "control": "Arrows or A/D move; Space or Up jumps. X or Shift dashes, E lays a bridge, and 1/2 cast the local vote.",
        "source": "src/games/world-anarchy/index.html",
        "reply": "Reach all four gates before the room timer ends. P or Escape pauses; a bridge is temporary, so use it for the next shelf.",
        "times": ("10:24", "10:26"), "read": False,
    },
    {
        "id": "windowball", "name": "Windowball", "root": "m-023",
        "subject": "Windowball: return through the window",
        "control": "Cat moves with W/S; Owl uses Up/Down. D or Left powers a return. In Circuit, Q/E or comma/period selects a window.",
        "source": "src/games/windowball/index.html",
        "reply": "Meet the ball to return it and angle above or below paddle center. Space starts or pauses; P pauses; R resets.",
        "times": ("10:28", "10:30"), "read": False,
    },
    {
        "id": "perspective-break", "name": "Perspective Break", "root": "m-024",
        "subject": "Perspective Break: align the fold",
        "control": "Seat 0 rotates with A/D, holds W, and signals ready with S. Seat 1 uses Left/Right, holds Up, and signals with Down.",
        "source": "src/games/perspective-break/index.html",
        "reply": "Line up both glowing platform tips before holding Primary to lock the bridge. P or Escape pauses; R retries the room; H toggles hints.",
        "times": ("10:32", "10:34"), "read": False,
    },
    {
        "id": "director-cut", "name": "Director's Cut", "root": "m-025",
        "subject": "Director Cut: take one cue at a time",
        "control": "Tap one on-screen action for each cue; keys 1-6 choose the six local actions. P or Escape pauses the take.",
        "source": "src/games/director-cut/index.html",
        "reply": "Follow the current shot cue and take only the requested action. The local replay is a review; it does not submit anything.",
        "times": ("10:36", "10:38"), "read": False,
    },
]

# These scenario messages are synthetic offline task mail in animal-role voice.
# Facts come from the documented local project handoffs listed in each source.
TASKS = [
    {
        "id": "meetings-lab-amber", "name": "Meetings Lab · Amber checklist", "root": "m-030",
        "subject": "Meetings Lab: return offline #04 Amber and counter checklist",
        "control": "Eagle relayed the Meetings Lab offline #04 Amber/counter checklist to Lion. Lion's reply records the counter checklist for review; this thread represents no meeting invite or live service.",
        "source": "native/models/boards/ (offline board scenarios; synthetic correspondence)",
        "reply": "Lion: #04 Amber is returned with the counter checklist in this offline review. Keep the mock activity local.",
        "times": ("11:02", "11:04"), "authors": ("Eagle", "Lion"), "locals": ("eagle", "lion"), "read": False,
    },
    {
        "id": "stean-harbor-review", "name": "Stean Harbor · revision check", "root": "m-031",
        "subject": "Stean Harbor: R18 Amber accepted; R19 rejected",
        "control": "Lion reports the offline Harbor tile accepted R18 Amber, rejected the duplicate R19, and restored the R17 blue exit. This is fixture review, not workstation access or live execution.",
        "source": "native/partners/stean/export_adapter.py: graph validation (R17→R18, duplicate R19 rejection, R17 exit)",
        "reply": "Lion: R18 is the reviewed Amber revision; R19 remains a rejected duplicate. The final blue view restores R17.",
        "times": ("11:08", "11:10"), "authors": ("Lion", "Lion"), "locals": ("lion", "lion"), "read": False,
    },
    {
        "id": "controller-evidence", "name": "Input evidence · controller check", "root": "m-032",
        "subject": "Controller sighting is not physical-input proof",
        "control": "Bear reminds Lion that seeing a controller is not proof of physical input. A controller can appear in the scene while no accepted physical-input evidence exists; keep those evidence fields separate.",
        "source": "native/partners/stean/export_adapter.py: rights_and_scope records physical_controller_acceptance as NOT RUN",
        "reply": "Lion: confirmed. The offline model records no accepted physical controller input, and mock activities remain offline.",
        "times": ("11:14", "11:16"), "authors": ("Bear", "Lion"), "locals": ("bear", "lion"), "read": False,
    },
]

ALL_THREADS = GUIDES + TASKS


def build_fixture() -> dict:
    threads = []
    for guide in ALL_THREADS:
        root = guide["root"]
        authors = guide.get("authors", ("Mira", "Sol"))
        locals_ = guide.get("locals", ("mira", "sol"))
        threads.append({
            "id": guide["id"],
            "group": "Emacs",
            "root": root,
            "refs": [],
            "phase": "Guide",
            "observed": guide["times"][0],
            "messages": [
                _message(root, authors[0], locals_[0], guide["times"][0], guide["subject"], guide["control"], guide["read"]),
                _message(root + "-2", authors[1], locals_[1], guide["times"][1], "Re: " + guide["subject"], guide["reply"], guide["read"]),
            ],
        })
    return {"threads": threads}


def _section_id(guide_id: str, position: int) -> str:
    return guide_id if position == 0 else f"{guide_id}-reply-{position}"


def main() -> int:
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, help="private output directory under native/out/gnus/capsules")
    args = parser.parse_args()
    os.umask(0o077)
    baseline.verify_vendor()
    out = baseline.safe_output_path(args.out)
    emacs = Path("/opt/homebrew/bin/emacs")
    if not emacs.is_file():
        found = shutil.which("emacs")
        if not found:
            raise RuntimeError("GNU Emacs with bundled Gnus is required")
        emacs = Path(found)
    fixture = build_fixture()
    fixture_path = out / ".dispatch-fixture.json"
    raw_path = out / ".dispatch-raw.json"
    fixture_path.write_text(json.dumps(fixture, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.chmod(fixture_path, 0o600)
    home = Path(tempfile.mkdtemp(prefix=".gnus-pack-home-", dir=out))
    os.chmod(home, 0o700)
    env = {
        "HOME": str(home),
        "GFW_LAB_HOME": str(home),
        "WC_GNUS_FIXTURE": str(fixture_path),
        "WC_GNUS_RAW_OUT": str(raw_path),
        "PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        "LANG": "en_US.UTF-8",
        "LC_ALL": "en_US.UTF-8",
    }
    try:
        proc = subprocess.run(
            [str(emacs), "-Q", "--batch", "-L", str(baseline.VENDOR / "native"), "-l", str(PACK_EL)],
            cwd=home, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, encoding="utf-8", errors="replace",
            timeout=60, check=False,
        )
        if proc.returncode != 0 or not raw_path.is_file():
            raise RuntimeError("Isolated dispatch Emacs run failed\n" + "\n".join((proc.stdout + "\n" + proc.stderr).splitlines()[-80:]))
        native = json.loads(raw_path.read_text(encoding="utf-8"))
        sections = native.get("sections", [])
        section_map = {section["id"]: section for section in sections}
        expected_sections = {"summary", "sorted", "triage", "unread"}
        expected_sections.update(_section_id(g["id"], i) for g in ALL_THREADS for i in range(2))
        if set(section_map) != expected_sections:
            raise RuntimeError(f"Dispatch output section mismatch: {sorted(set(section_map) ^ expected_sections)}")
        blank = [section.get("id") for section in sections if not section.get("text")]
        unread = section_map["unread"]
        if blank:
            raise RuntimeError("Unexpected empty native Gnus sections: " + repr(blank))
        if not unread.get("thread_ids") or len(unread.get("thread_ids", [])) >= len(ALL_THREADS):
            raise RuntimeError("Native Gnus unread filter did not retain a proper subset of threads")

        threads = []
        for guide in ALL_THREADS:
            root_section = section_map[guide["id"]]
            reply_section = section_map[guide["id"] + "-reply-1"]
            row = {
                "id": guide["id"], "name": guide["name"],
                "title": guide["subject"], "control": guide["control"],
                "source": guide["source"], "initially_unread": not guide["read"],
                "root_section": root_section["id"], "reply_section": reply_section["id"],
                "message_ids": [root_section["message_id"], reply_section["message_id"]],
            }
            if guide in GUIDES:
                row["mode_id"] = guide["id"]
                row["kind"] = "guide"
            else:
                row["kind"] = "task-mail"
            threads.append(row)
        state_rows = []
        for state_id in ("summary", "sorted", "triage", "unread"):
            state = section_map[state_id]
            state_rows.append({
                "id": state_id,
                "label": {"summary": "Inbox", "sorted": "A–Z", "triage": "Triage", "unread": "Unread"}[state_id],
                "operation": {"summary": "native Gnus inbox", "sorted": "gnus-summary-sort-by-subject", "triage": "gnus-summary-mark-article-as-read", "unread": "gnus-summary-limit-to-unread"}[state_id],
                "text": state["text"],
                "empty_label": "No rows returned by the native unread limit." if state_id == "unread" and not state["text"] else "",
                "thread_ids": state.get("thread_ids", []),
                "read_mode_ids": state.get("read_mode_ids", []),
            })
        payload = {
            "schema": "world-circuit.gnus.dispatch.v1",
            "provider": "Gnus Fleet Workbench",
            "release": baseline.VERSION,
            "package": {
                "source_revision": baseline.REVISION,
                "verification_revision": baseline.VERIFICATION_REVISION,
                "archive_sha256": baseline.ARCHIVE_SHA256,
                "native_manifest_sha256": baseline.MANIFEST_SHA256,
                "license_status": "No license field or license file is present in the supplied package. Private local integration only; no license is inferred or assigned.",
            },
            "runtime": native["runtime"],
            "offline": True,
            "network": False,
            "sending": False,
            "synthetic_messages": 22,
            "unread_threads": unread["thread_ids"],
            "threads": threads,
            "task_threads": [row["id"] for row in threads if row["kind"] == "task-mail"],
            "states": state_rows,
            "transitions": [
                {"from": "summary", "action": "sort-subject", "to": "sorted", "native_operation": "gnus-summary-sort-by-subject"},
                {"from": "summary", "action": "mark-camera-tag-read", "to": "triage", "native_operation": "gnus-summary-mark-article-as-read"},
                {"from": "triage", "action": "limit-unread", "to": "unread", "native_operation": "gnus-summary-limit-to-unread"},
                {"from": "summary", "action": "open-thread", "to": "selected-article", "native_operation": "gnus-summary-select-article"},
                {"from": "selected-article", "action": "back", "to": "summary", "native_operation": "gnus-summary-goto-subject"},
            ],
            "sections": sections,
            "ui": {
                "selectable_ids": [g["id"] for g in GUIDES],
                "task_ids": [task["id"] for task in TASKS],
                "default_state": "summary",
                "play_returns": "the selected mode_id",
            },
        }
        out_file = out / "gnus-pack.json"
        out_file.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        os.chmod(out_file, 0o600)
        PROJECT_PACK.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        PROJECT_PACK.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        os.chmod(PROJECT_PACK, 0o600)
        print(f"Wrote {out_file} and {PROJECT_PACK} ({len(threads)} modes, {len(sections)} genuine Gnus sections).")
        return 0
    finally:
        for path in (fixture_path, raw_path):
            try:
                path.unlink()
            except FileNotFoundError:
                pass
        shutil.rmtree(home, ignore_errors=True)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, ValueError, json.JSONDecodeError) as exc:
        print(f"Gnus dispatch pack: {exc}", file=sys.stderr)
        raise SystemExit(1)
