#!/usr/bin/env python3
"""Run the explicit, fast, headless Godot core room QA suite."""

from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Iterable
from uuid import uuid4


REPO = Path(__file__).resolve().parents[2]
NATIVE = REPO / "native"
PROJECT = NATIVE / "project"
OUTPUT_ROOT = REPO / "out" / "studio-qa"
APP_GODOT = Path("/Applications/Godot.app/Contents/MacOS/Godot")
REQUIRED_FLAGS = ("--headless", "--audio-driver", "Dummy")


@dataclass(frozen=True)
class QaCase:
    name: str
    script: str
    pass_marker: str
    summary: str
    timeout_s: int = 35


# Deliberately explicit: these are in-memory or synthetic-fixture checks. The
# suite excludes screen capture, browser, microphone, optional Conduit/Wasm,
# WAV/model fixtures, private-room, long studies, and release/evidence writers.
CORE_CASES = (
    QaCase(
        "interview-playback",
        "interview_playback.gd",
        r"INTERVIEW_SELFTEST_OK",
        "synthetic interview playback and exact-turn grouping",
    ),
    QaCase(
        "take-reader",
        "take_reader.gd",
        r"TAKE_READER_QA_OK",
        "synthetic ordered-take checksums and schema rejection",
    ),
    QaCase(
        "shift-board",
        "shift_board.gd",
        r"SHIFT_BOARD_DONE\s+failures=\[\]",
        "headless room projection layout and simulated labels",
    ),
    QaCase(
        "shift-case",
        "shift_case.gd",
        r"SHIFT_CASES_DONE\s+failures=\[\]",
        "core Zoo Shift contest transitions and offline evidence",
    ),
    QaCase(
        "proposal-desk",
        "proposal_desk.gd",
        r'"status"\s*:\s*"PASS"',
        "proposal source revisions and fictional in-game receipts",
    ),
)
LOGIC_CASES = (
    QaCase("cards-check", "cards_check.gd", r"CARDS CHECK\s+\[\]", "fictional printed itinerary variants and deck placement"),
    QaCase("line-cards", "line_cards.gd", r"LINE_CARDS_QA_OK", "synthetic interview choice and layout model"),
    QaCase(
        "interview-duet",
        "interview_duet.gd",
        r"INTERVIEW_DUET_QA_OK",
        "synthetic speaker-cue, exact-turn, omission, and pagination state machine",
    ),
    QaCase(
        "line-acting",
        "line_acting.gd",
        r'LINE_ACTING\s+\{"angle_degrees":.*?"checks":[1-9]\d*,"issues":\[\]\}',
        "deterministic character line-acting response and quiet-mode checks",
        timeout_s=75,
    ),
    QaCase(
        "ensemble-smoke",
        "ensemble_smoke.gd",
        r"ensemble smoke: low=false frames=120 actors=2 .* beads=27",
        "headless two-character prop, gesture, and contact smoke check",
        timeout_s=60,
    ),
    QaCase(
        "insert-player",
        "insert_player.gd",
        r"insert player QA: still, fade, pause, resume, skip, silent reel, highlight and missing-input checks passed",
        "synthetic still, silent insert, pause, resume, and rejection paths",
    ),
    QaCase(
        "voice-router",
        "voice_router.gd",
        r'(?=.*"audio_driver":"Dummy")(?=.*"failures":\[\])(?=.*"microphone_used":false)',
        "typed and synthetic recognizer-intent routing, seat ownership, and confirmation expiry",
    ),
    QaCase(
        "voice-targets",
        "voice_targets.gd",
        r'(?=.*"audio_driver":"Dummy")(?=.*"failures":\[\])(?=.*"microphone_used":false)',
        "synthetic voice target binding, station selection, and scored-action confirmation",
    ),
    QaCase(
        "speech-level",
        "speech_level.gd",
        r"SPEECH_LEVEL_QA_OK",
        "synthetic PCM and WAV speech-energy meter checks without playback or microphone capture",
    ),
    QaCase(
        "gnus-challenge",
        "gnus_challenge.gd",
        r"GNUS_CHALLENGE\s+\d+\s+checks passed, 0 failed",
        "synthetic reviewed-excerpt challenge through the local offline Gnus service",
        timeout_s=150,
    ),
    QaCase(
        "shift-replay",
        "shift_replay.gd",
        r"SHIFT REPLAY\s+\d+\s+checks\s+\[\]",
        "deterministic Zoo Shift state-machine and durable replay reconstruction",
        timeout_s=60,
    ),
    QaCase(
        "public-relay",
        "public_relay.gd",
        r'"status":"PASS"',
        "bounded public rehearsal packet schema, shadow replay, and slot replacement",
    ),
    QaCase(
        "relay-tape",
        "relay_tape.gd",
        r"RELAY_TAPE\s+37\s+checks\s+/\s+\[\]",
        "late joins, ordered cuts, interrupted copies and closed takes",
    ),
    QaCase(
        "duel-slip",
        "duel_slip.gd",
        r"DUEL_SLIP_DONE\s+failures=\[\]",
        "active and blocked evidence inspection through the session handler",
    ),
    QaCase(
        "partner-set",
        "partner_set.gd",
        r"PARTNER_SET_DONE\s+palettes=4\s+errors=0",
        "bounded geometry and two palette variants for each participant camera",
    ),
    QaCase(
        "duel-comparison",
        "duel_comparison.gd",
        r"DUEL_COMPARE_DONE\s+failures=\[\]",
        "headless camera-comparison panel contract with generated in-memory textures",
    ),
    QaCase(
        "script-director",
        "script_director.gd",
        r'DIRECTOR_QA\s+\{"checks":.*?"failures":\[\]\}',
        "fictional Director Cut evidence and rehearsal state transitions",
    ),
    QaCase(
        "solo-partner",
        "solo_partner_check.gd",
        r"SOLO_PARTNER_CHECK checks=\d+ failures=\[\]",
        "proposal-only assistant choices across rehearsal and Zoo Shift states",
    ),
    QaCase(
        "game-pads",
        "game_pads.gd",
        r'"schema":"world-circuit-game-pads/1"',
        "synthetic gamepad mapping, deduplication, mode changes, and invalid-seat checks",
    ),
    QaCase(
        "director-lens",
        "director_lens.gd",
        r'DIRECTOR_LENS_QA\s+\{"checks":.*?"failures":\[\]',
        "headless three-angle Director lens composition and pose-preservation checks",
        timeout_s=60,
    ),
    QaCase(
        "panda-grip",
        "panda_grip.gd",
        r"PANDA FLOOR SUMMARY .* errors \[\]",
        "headless Panda tablet grip, wrist alignment, and seek-idempotence measurements",
        timeout_s=60,
    ),
)
ALL_CASES = CORE_CASES + LOGIC_CASES
SUITES = {"core": CORE_CASES, "logic": LOGIC_CASES, "full": ALL_CASES}
CASES_BY_NAME = {case.name: case for case in ALL_CASES}

GODOT_ERROR_RE = re.compile(r"(?im)^\s*(?:SCRIPT ERROR:|ERROR:)")
SCRIPT_ERROR_RE = re.compile(r"(?im)^\s*SCRIPT ERROR:")
RID_LEAK_RE = re.compile(
    r"(?im)^.*(?:RID allocations?.*(?:leak|still in use)|RID.*(?:leak|still in use)|"
    r"ObjectDB instances leaked|resources? still in use at exit|orphaned? RID).*$"
)


class RunStudioError(Exception):
    """A strict CLI or runner setup error."""


def resolve_godot(env: dict[str, str] | None = None, which=None) -> Path:
    """Select WC_GODOT, then PATH Godot, then the maintained pinned binary."""
    environment = os.environ if env is None else env
    find = shutil.which if which is None else which
    configured = environment.get("WC_GODOT", "").strip()
    candidates: list[Path] = []
    if configured:
        resolved = find(configured) if not Path(configured).is_absolute() else configured
        if resolved:
            candidates.append(Path(resolved).expanduser().resolve())
        else:
            raise RunStudioError("WC_GODOT is set but does not resolve to an executable.")
    else:
        on_path = find("godot")
        if on_path:
            candidates.append(Path(on_path).resolve())
        candidates.append(APP_GODOT)

    for candidate in candidates:
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return candidate
    searched = ", ".join(str(item) for item in candidates) or "WC_GODOT"
    raise RunStudioError(f"No executable Godot binary is available; checked {searched}.")


def validate_case_name(name: str) -> QaCase:
    try:
        return CASES_BY_NAME[name]
    except KeyError as exc:
        raise RunStudioError(f"Unknown QA case {name!r}; choose one of: {', '.join(CASES_BY_NAME)}.") from exc


def build_command(godot: Path, case: QaCase, shadow_project: Path, log_path: Path) -> list[str]:
    """Build one strict command; test flags precede project/script arguments."""
    if case not in ALL_CASES:
        raise RunStudioError("Only an explicit allowlisted QA case may run.")
    if Path(case.script).name != case.script or not case.script.endswith(".gd"):
        raise RunStudioError("QA case script name is not a direct allowlisted GDScript.")
    return [
        str(godot),
        *REQUIRED_FLAGS,
        "--log-file",
        str(log_path),
        "--path",
        str(shadow_project),
        "--script",
        f"res://qa/{case.script}",
    ]


def classify_output(
    returncode: int | None,
    output: str,
    pass_marker: str,
    *,
    timed_out: bool = False,
) -> list[str]:
    """Return every detected failure classification, never a silent pass."""
    failures: list[str] = []
    if timed_out:
        failures.append("timeout")
    if returncode is None or returncode != 0:
        failures.append("nonzero-exit")
    if SCRIPT_ERROR_RE.search(output):
        failures.append("script-error")
    if GODOT_ERROR_RE.search(output):
        failures.append("godot-error")
    if RID_LEAK_RE.search(output):
        failures.append("rid-or-resource-leak")
    if not re.search(pass_marker, output):
        failures.append("pass-marker-missing")
    return list(dict.fromkeys(failures))


def _project_shadow(run_dir: Path, run_id: str) -> Path:
    """Make an isolated project shell with a per-run Godot user-data name."""
    shadow_root = run_dir / "world-circuit"
    shadow_native = shadow_root / "native"
    shadow_project = shadow_native / "project"
    shadow_project.mkdir(parents=True)
    shadow_partners = shadow_native / "partners"
    shadow_partners.mkdir()
    for partner_path in (NATIVE / "partners").iterdir():
        destination = shadow_partners / partner_path.name
        if partner_path.name == "gnus":
            # The local service derives its output root from __file__. Keep a
            # private copy in the shadow so its synthetic sessions and fixture
            # files stay under this run directory instead of the owner's tree.
            shutil.copytree(partner_path, destination, symlinks=True)
        else:
            destination.symlink_to(partner_path, target_is_directory=partner_path.is_dir())
    shadow_native.joinpath("models").symlink_to(NATIVE / "models", target_is_directory=True)
    shadow_root.joinpath("src").symlink_to(REPO / "src", target_is_directory=True)

    for child in PROJECT.iterdir():
        if child.name in {".godot", "out", "project.godot"}:
            continue
        shadow_project.joinpath(child.name).symlink_to(child, target_is_directory=child.is_dir())

    project_text = (PROJECT / "project.godot").read_text(encoding="utf-8")
    unique_user_dir = f"WorldCircuitStudio-QA-{run_id}"
    project_text, count = re.subn(
        r'(?m)^config/custom_user_dir_name="[^"]*"$',
        f'config/custom_user_dir_name="{unique_user_dir}"',
        project_text,
        count=1,
    )
    if count != 1:
        raise RunStudioError("project.godot is missing its custom user-data directory setting.")
    (shadow_project / "project.godot").write_text(project_text, encoding="utf-8")
    return shadow_project


def _user_data_dir(unique_name: str) -> Path | None:
    home = Path.home()
    if sys.platform == "darwin":
        return home / "Library" / "Application Support" / "Godot" / "app_userdata" / unique_name
    if sys.platform.startswith("linux"):
        return home / ".local" / "share" / "godot" / "app_userdata" / unique_name
    return None


def _run_case(godot: Path, case: QaCase, shadow_project: Path, log_path: Path) -> dict:
    command = build_command(godot, case, shadow_project, log_path)
    started = time.monotonic()
    timed_out = False
    returncode: int | None = None
    stdout = ""
    stderr = ""
    launch_error = ""
    try:
        completed = subprocess.run(
            command,
            cwd=REPO,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=case.timeout_s,
            check=False,
        )
        returncode = completed.returncode
        stdout = completed.stdout
        stderr = completed.stderr
    except subprocess.TimeoutExpired as exc:
        timed_out = True
        stdout = exc.stdout.decode("utf-8", "replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        stderr = exc.stderr.decode("utf-8", "replace") if isinstance(exc.stderr, bytes) else (exc.stderr or "")
    except OSError as exc:
        launch_error = f"Could not launch Godot: {exc}"
        stderr = launch_error

    log_text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
    combined = "\n".join(part for part in (stdout, stderr, log_text) if part)
    classifications = classify_output(returncode, combined, case.pass_marker, timed_out=timed_out)
    if launch_error and "launch-error" not in classifications:
        classifications.append("launch-error")
    return {
        "name": case.name,
        "script": case.script,
        "summary": case.summary,
        "status": "PASS" if not classifications else "FAIL",
        "exit_code": returncode,
        "duration_ms": round((time.monotonic() - started) * 1000, 2),
        "command": command,
        "classifications": classifications,
        "pass_marker": case.pass_marker,
        "pass_marker_seen": bool(re.search(case.pass_marker, combined)),
        "timed_out": timed_out,
        "stdout_tail": stdout[-5000:],
        "stderr_tail": stderr[-3000:],
        "log_tail": log_text[-3000:],
    }


def run_cases(
    cases: Iterable[QaCase],
    *,
    godot: Path,
    timeout_s: int | None = None,
    suite: str = "custom",
) -> dict:
    """Run selected cases under a temporary project and task-specific user dir."""
    selected = tuple(cases)
    if not selected:
        raise RunStudioError("At least one explicit QA case must be selected.")
    if len({case.name for case in selected}) != len(selected):
        raise RunStudioError("A QA case may be selected only once.")
    if any(case not in ALL_CASES for case in selected):
        raise RunStudioError("The selected list contains a non-allowlisted QA case.")

    run_id = uuid4().hex
    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)
    run_dir = Path(tempfile.mkdtemp(prefix=f"run-{run_id[:10]}-", dir=OUTPUT_ROOT))
    (run_dir / "logs").mkdir()
    unique_user_dir = f"WorldCircuitStudio-QA-{run_id}"
    shadow_project = _project_shadow(run_dir, run_id)

    # A temporary project plus a unique custom Godot user-data name prevents
    # test state from sharing the owner's interactive profile. The selected
    # synthetic tests clean their own files; final cleanup removes that name.
    report_path = OUTPUT_ROOT / f"report-{run_id}.json"
    cases_out: list[dict] = []
    try:
        for case in selected:
            effective_case = case
            if timeout_s is not None:
                effective_case = QaCase(case.name, case.script, case.pass_marker, case.summary, timeout_s)
            log_path = run_dir / "logs" / f"{case.name}.log"
            cases_out.append(_run_case(godot, effective_case, shadow_project, log_path))
        status = "PASS" if all(item["status"] == "PASS" for item in cases_out) else "FAIL"
        report = {
            "schema": "wc-studio-headless-qa/1",
            "suite": suite,
            "status": status,
            "godot": str(godot),
            "project_revision": "worktree",
            "required_flags": list(REQUIRED_FLAGS),
            "user_data_isolation": {
                "shadow_project": str(shadow_project),
                "unique_custom_user_dir": unique_user_dir,
                "suite_scope": "local synthetic fixtures only",
            },
            "cases": cases_out,
            "report_path": str(report_path),
        }
        temporary_report = report_path.with_suffix(".json.pending")
        temporary_report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        os.chmod(temporary_report, 0o600)
        os.replace(temporary_report, report_path)
        return report
    finally:
        user_data = _user_data_dir(unique_user_dir)
        if user_data is not None and user_data.exists():
            shutil.rmtree(user_data)
        shutil.rmtree(run_dir, ignore_errors=True)


def _parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", choices=tuple(SUITES), default="core")
    parser.add_argument("--test", choices=tuple(CASES_BY_NAME), action="append", help="run one or more named core tests")
    parser.add_argument("--timeout", type=int, default=None, help="per-test timeout in seconds (1–180)")
    parser.add_argument("--list", action="store_true", help="print the explicit core suite and exit")
    args = parser.parse_args(argv)
    if args.timeout is not None and not 1 <= args.timeout <= 180:
        parser.error("--timeout must be between 1 and 180 seconds")
    return args


def main(argv: list[str] | None = None) -> int:
    args = _parse_args(argv)
    if args.list:
        print(json.dumps({name: [asdict(case) for case in cases] for name, cases in SUITES.items()}, indent=2))
        return 0
    try:
        godot = resolve_godot()
        selected = tuple(validate_case_name(name) for name in args.test) if args.test else SUITES[args.suite]
        report = run_cases(
            selected,
            godot=godot,
            timeout_s=args.timeout,
            suite="custom" if args.test else args.suite,
        )
    except RunStudioError as exc:
        print(json.dumps({"schema": "wc-studio-headless-qa/1", "status": "ERROR", "message": str(exc)}))
        return 2
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
