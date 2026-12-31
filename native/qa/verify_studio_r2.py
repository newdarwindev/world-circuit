#!/usr/bin/env python3
"""Recheck Studio R2 components offline.

Set WC_GODOT, WC_NODE and WC_CHROME to absolute executable paths. Full runs
replace out/local/components-r2.json. A selected --test only prints its report.
Exit 0 for a full pass, 1 on failure, or 2 for missing prerequisites.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

if __package__:
    from . import run_studio as qa
else:
    import run_studio as qa

REPORT = qa.REPO / "out/local/components-r2.json"
BROWSER = {"workstation_recovery", "arcade_decode", "pocket_circuit"}
GNUS = {"gnus_challenge", "fleet_stage"}
# Explicit synthetic checks only. Some other QA scripts require a display or live input.
MARKERS = {
    "arcade_acting": r'ARCADE_ACTING \{"checks":[1-9]\d*,"issues":\[\]\}',
    "solo_decisions": r"SOLO_DECISIONS checks=[1-9]\d* failures=\[\]",
    "partner_room": r"PARTNER_ROOM checks=[1-9]\d* failures=\[\]",
    "demo_takeover": r"DEMO TAKEOVER [1-9]\d* checks \[\]",
    "demo_takeover-cli": r"DEMO TAKEOVER [1-9]\d* checks \[\]",
    "workspace_lifecycle": r"Workspace synthetic lifecycle checks passed",
    "ledger_restore": r"LEDGER RESTORE [1-9]\d* checks \[\]",
    "shift_replay": r"SHIFT REPLAY [1-9]\d* checks \[\]",
    "ink_registration": r'INK_REGISTRATION \{"failures":\[\],"takes":\[\{.+\]\}',
    "bead_motion": r'BEAD MOTION \{.*"failures":\[\].*"low":false.*"samples":[1-9]\d*.*\}',
    "screen_take": r'\{.*"failures":\[\],"headless":true,"schema":"wc-screen-take-qa/1","status":"PASS"\}',
    "cue_guard": r'\{.*"failures":\[\],"in_memory_fixture":true,"microphone_used":false,"schema":"world-circuit-cue-guard/1"\}',
    "picture_queue": r"PICTURE_QUEUE_QA [1-9]\d* checks / 0 failures \[\]",
    "tiger_grip": r"TIGER GRIP low=false wrist samples=[1-9]\d* max mm=\S+ screen poses=[1-9]\d* errors=0 \[\]",
    "workstation_recovery": r'WORKSTATION RECOVERY \{"checks":[1-9]\d*,"failed":\[\],"fresh":\[0\],"ledger":\[0,115,150,285,315,440\]\}',
    "gnus_challenge": r"GNUS_CHALLENGE [1-9]\d* checks passed, 0 failed",
    "fleet_stage": r'FLEET_STAGE \{.*"completed":3,"failure":"","handovers":6,"local_receipts":3,"opened":5,"rendered":false,"schema":"wc-fleet-stage/1","status":"PASS"\}',
    "director_lens": r'DIRECTOR_LENS_QA \{"checks":\[\{.*"failures":\[\].*\}',
    "game_pads": r'\{"audio_driver":"Dummy",.*"failures":\[\],"microphone_used":false,"schema":"world-circuit-game-pads/1"\}',
    "scribe_qa": r"SCRIBE RESULT \[\]",
    "pocket_circuit": r"POCKET_CIRCUIT_QA [1-9]\d* checks; failures=\[\]",
    "arcade_decode": r"ARCADE_DECODE_QA [1-9]\d* checks / 0 failures \[\]",
}
for component in ("bead_motion", "tiger_grip"):
    MARKERS[component + "-low"] = MARKERS[component].replace("false", "true")


def prepare(root: Path, cases: list[str]) -> dict[str, str]:
    """Copy test inputs only. All report, fixture, profile and save writes stay temporary."""
    env = {"LANG": "en_US.UTF-8", "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin",
           "PYTHONDONTWRITEBYTECODE": "1", "PYTHONNOUSERSITE": "1"}
    for key in ("HOME", "TMPDIR", "WC_SAVE_DIR", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        directory = root / key.lower()
        directory.mkdir(mode=0o700)
        env[key] = str(directory)
    env["CFFIXED_USER_HOME"] = env["HOME"]
    env["WC_GNUS_EXCERPTS"] = str(root / "disabled")
    inputs = ["project", "partners/meetings", "partners/proposals"]
    if GNUS.intersection(cases):
        inputs.append("partners/gnus")
    if BROWSER.intersection(cases):
        inputs += ["partners/seat", "partners/stean", "bridge/node_modules/playwright-core",
                   "bridge/owned-browser.cjs", "bridge/bridge.cjs", "bridge/observer.cjs",
                   "bridge/workspace.cjs", "bridge/workspace-protocol.cjs",
                   "bridge/Studio.html", "bridge/World-Circuit.html"]
        for key in ("WC_NODE", "WC_CHROME"):
            env[key] = os.environ.get(key, "")
    exclude = shutil.ignore_patterns(".godot", "screenings", "plates", "out", "dispatch-pack.json",
                                     "__pycache__", "local-inputs", "override.cfg")
    def ignore(directory, names):
        links = {name for name in names if (Path(directory) / name).is_symlink()}
        return exclude(directory, names) | links

    for name in inputs:
        source, target = qa.NATIVE / name, root / "native" / name
        if source.is_symlink():
            continue
        if source.is_dir():
            shutil.copytree(source, target, ignore=ignore, symlinks=True)
        elif source.is_file():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
    return env


def missing(script: str, env: dict[str, str], native: Path) -> list[str]:
    reasons = []
    if script in BROWSER:
        for key in ("WC_NODE", "WC_CHROME"):
            path = Path(env[key])
            if not path.is_absolute() or not path.is_file() or not os.access(path, os.X_OK):
                reasons.append(key)
        required = ["bridge/node_modules/playwright-core/index.js"]
        if script == "workstation_recovery":
            required += ["partners/seat/seat.html", "partners/stean/working-copy.html",
                         "partners/stean/harbor-blue.svg", "partners/stean/harbor-amber.svg"]
        for name in required:
            if not (native / name).is_file():
                reasons.append(name)
    if script in GNUS:
        for key in ("python3", "emacs"):
            if not shutil.which(key, path=env["PATH"]):
                reasons.append(key)
        if not (native / "partners/gnus/service.py").is_file():
            reasons.append("gnus-service")
    return reasons


def check(case: str, root: Path, godot: Path | None, env: dict[str, str]) -> dict:
    script = case.removesuffix("-low").removesuffix("-cli")
    native = root / "native"
    reasons = ["godot"] if godot is None else missing(script, env, native)
    if reasons:
        return {"case": case, "status": "SKIP", "missing": reasons}
    timeout = 180 if script in GNUS else 90
    command = [str(godot), *qa.REQUIRED_FLAGS, "--log-file", str(root / "engine.log"),
               "--path", str(native / "project"), "--script", f"res://qa/{script}.gd", "--", "--qa"]
    if case.endswith("-low"):
        command.append("--low")
    if case == "demo_takeover-cli":
        command.extend(["--showcase", "--stean", "--observer"])
    started = time.monotonic()
    timed_out = False
    try:
        with subprocess.Popen(command, cwd=root, env=env, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                              errors="replace", start_new_session=True) as process:
            try:
                output, _ = process.communicate(timeout=timeout)
            except (subprocess.TimeoutExpired, KeyboardInterrupt) as error:
                if process.poll() is None:
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                if isinstance(error, KeyboardInterrupt):
                    raise
                timed_out = True
                output = ""  # A descendant might still have the output pipe open.
    except OSError:
        return {"case": case, "status": "FAIL", "errors": ["launch-error"]}
    errors = qa.classify_output(process.returncode, output, "(?m)^" + MARKERS[case] + "$", timed_out=timed_out)
    if re.search(r"(?m)^FAIL\b", output):
        errors.append("failed-assertion")
    return {"case": case, "status": "FAIL" if errors else "PASS", "errors": errors,
            "exit": process.returncode, "timeout_s": timeout, "elapsed_s": round(time.monotonic() - started, 2)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--test", action="append", choices=sorted(MARKERS), help="run a single case, repeatable")
    args = parser.parse_args()
    cases = args.test or list(MARKERS)
    try:
        godot = qa.resolve_godot()
    except qa.RunStudioError:
        godot = None
    rows = []
    with tempfile.TemporaryDirectory(prefix="wc-r2-", dir="/tmp") as directory:
        root = Path(directory).resolve()
        env = prepare(root, cases) if godot else {}
        for case in cases:
            row = check(case, root, godot, env)
            rows.append(row)
            print(case, row["status"], *row.get("missing", row.get("errors", [])), file=sys.stderr, flush=True)
    counts = {key: sum(row["status"] == key for row in rows) for key in ("PASS", "FAIL", "SKIP")}
    status = "FAIL" if counts["FAIL"] else "INCOMPLETE" if counts["SKIP"] else "PASS"
    report = {"schema": "wc-studio-components-r2/1", "status": status, "counts": counts,
              "flags": list(qa.REQUIRED_FLAGS), "cases": rows}
    data = json.dumps(report, indent=2) + "\n"
    if not args.test:
        REPORT.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile("w", dir=REPORT.parent, delete=False) as pending:
            pending.write(data)
        os.replace(pending.name, REPORT)
    print(data, end="")
    return {"PASS": 0, "FAIL": 1, "INCOMPLETE": 2}[status]


if __name__ == "__main__":
    sys.exit(main())
