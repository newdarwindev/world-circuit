#!/usr/bin/env python3
"""Stage and verify the public game handoff in a bounded offline runner."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

def locate_root(start: Path) -> Path:
    for candidate in (start, *start.parents):
        if (candidate / "native" / "project" / "floor" / "session.gd").is_file():
            return candidate
    return Path(__file__).resolve().parents[3]


ROOT = locate_root(Path(__file__).resolve().parent)
SOURCE_FILES = (
    "session.gd", "shift.gd", "signal_trace.gd", "shift_board.gd", "public_relay.gd",
)
QA_FILES = ("duel_comparison.gd", "shift_case.gd", "isolated_replay.gd")
PACKET_FILES = tuple(f"take-{i:02d}.json" for i in range(1, 6))
MINIMAL_PROJECT = '''config_version=5

[application]
config/name="World Circuit Isolated Public Rehearsal"

[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"

[audio]
driver/enable_input=false
'''
ENTRY_ARGS = (
    "--headless", "--audio-driver", "Dummy", "--single-threaded-scene",
)
EXPECTED = (
    {"serial": 1, "events": 1, "end_tick": 133, "scene": "reveal", "owner": 0, "points": 0, "transfers": 0},
    {"serial": 2, "events": 2, "end_tick": 242, "scene": "conceal", "owner": 0, "points": 0, "transfers": 0},
    {"serial": 3, "events": 3, "end_tick": 328, "scene": "answer", "owner": 1, "points": 0, "transfers": 1},
    {"serial": 4, "events": 6, "end_tick": 456, "scene": "answer", "owner": 1, "points": 125, "transfers": 1},
    {"serial": 5, "events": 6, "end_tick": 639, "scene": "reveal", "owner": 0, "points": 125, "transfers": 1},
)
LIBFONTCONFIG = re.compile(r"libfontconfig\.so\.1(?:[^\n]{0,180})?", re.IGNORECASE)


class RehearsalError(Exception):
    def __init__(self, code: str):
        super().__init__(code)
        self.code = code


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def copy_regular(source: Path, target: Path) -> None:
    if source.is_symlink() or not source.is_file():
        raise RehearsalError("required-input-missing-or-unsafe")
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)
    target.chmod(source.stat().st_mode & 0o777)


def bundle_inputs(engine: Path, bundle: Path, source_root: Path = ROOT) -> dict[str, str]:
    if engine.is_symlink() or not engine.is_file() or not os.access(engine, os.X_OK):
        raise RehearsalError("engine-not-executable")
    bundle.mkdir(parents=True, exist_ok=True)
    project = bundle / "project"
    native = source_root / "native"
    floor = native / "project" / "floor"
    qa = native / "project" / "qa"
    packets = native / "partners" / "observer" / "evidence" / "observer"
    stage_source = native / "partners" / "meetings" / "stage-source.json"
    if not (floor / "session.gd").is_file() or not (stage_source).is_file():
        raise RehearsalError("source-root-not-found")
    (project / "floor").mkdir(parents=True, exist_ok=True)
    (project / "qa").mkdir(parents=True, exist_ok=True)
    (bundle / "partners" / "meetings").mkdir(parents=True, exist_ok=True)
    (bundle / "evidence").mkdir(parents=True, exist_ok=True)
    (project / "project.godot").write_text(MINIMAL_PROJECT, encoding="utf-8")
    copy_regular(engine, bundle / "godot")
    for name in SOURCE_FILES:
        copy_regular(floor / name, project / "floor" / name)
    copy_regular(stage_source, bundle / "partners" / "meetings" / "stage-source.json")
    for name in QA_FILES:
        copy_regular(qa / name, project / "qa" / name)
    for name in PACKET_FILES:
        copy_regular(packets / name, bundle / "evidence" / name)
    paths = [
        bundle / "godot", project / "project.godot",
        *(project / "floor" / name for name in SOURCE_FILES),
        bundle / "partners" / "meetings" / "stage-source.json",
        *(project / "qa" / name for name in QA_FILES),
        *(bundle / "evidence" / name for name in PACKET_FILES),
    ]
    return {path.relative_to(bundle).as_posix(): sha256(path) for path in sorted(paths)}


def result_from_output(output: str) -> dict[str, Any] | None:
    if sum(line.startswith("ISOLATED_RESULT ") for line in output.splitlines()) != 1:
        return None
    for line in output.splitlines():
        if line.startswith("ISOLATED_RESULT "):
            try:
                value = json.loads(line.removeprefix("ISOLATED_RESULT "))
            except json.JSONDecodeError:
                return None
            return value if isinstance(value, dict) else None
    return None


def run_engine(engine: Path, project: Path) -> tuple[int, str]:
    command = [str(engine), *ENTRY_ARGS, "--path", str(project), "-s", "res://qa/isolated_replay.gd"]
    try:
        completed = subprocess.run(command, capture_output=True, text=True, timeout=300, check=False)
    except subprocess.TimeoutExpired as exc:
        combined = "\n".join(x for x in (exc.stdout, exc.stderr) if isinstance(x, str))
        if LIBFONTCONFIG.search(combined):
            raise RehearsalError("ubuntu-missing-libfontconfig") from None
        raise RehearsalError("godot-timeout") from None
    combined = completed.stdout + "\n" + completed.stderr
    return completed.returncode, combined


def run_container(engine: Path, bundle: Path, runner: Path) -> tuple[int, str]:
    if runner.is_symlink() or not runner.is_file() or not os.access(runner, os.X_OK):
        raise RehearsalError("runner-not-executable")
    output = bundle.parent / "out"
    command = [
        str(runner), "--bundle", str(bundle), "--entry", "godot", "--image", "ubuntu:24.04",
        "--display", "headless", "--output", str(output), "--", *ENTRY_ARGS,
        "--path", "/game/project", "-s", "res://qa/isolated_replay.gd",
    ]
    try:
        completed = subprocess.run(command, capture_output=True, text=True, timeout=330, check=False)
    except subprocess.TimeoutExpired as exc:
        combined = "\n".join(x for x in (exc.stdout, exc.stderr) if isinstance(x, str))
        if LIBFONTCONFIG.search(combined):
            raise RehearsalError("ubuntu-missing-libfontconfig") from None
        raise RehearsalError("container-timeout") from None
    combined = completed.stdout + "\n" + completed.stderr
    return completed.returncode, combined


def proof(status: str, hashes: dict[str, str], engine_exit: int | None,
          metrics: dict[str, Any] | None, warnings: list[str], errors: list[str]) -> dict[str, Any]:
    return {
        "schema": 1,
        "integration": "lion-strix-public-game-handoff-rehearsal",
        "status": status,
        "engineExit": engine_exit,
        "metrics": metrics or {"duelChecks": 0, "shiftChecks": 0, "packetsAccepted": 0, "packetsMatched": 0},
        "inputSHA256": hashes,
        "warnings": warnings,
        "errors": errors,
        "networkUsed": False,
        "desktopCapture": False,
        "audioDriver": "Dummy",
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="supplied executable; host Godot for prepare-only or Linux Godot for container run")
    parser.add_argument("--source-root", type=Path, default=ROOT, help="checkout containing native/project and public evidence inputs")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--prepare-only", action="store_true", help="run all QA with the supplied host engine, without OCI")
    mode.add_argument("--run-container", action="store_true", help="run the supplied Linux engine through the isolated headless OCI runner")
    parser.add_argument("--runner", type=Path, help="run-linux-game.sh; required with --run-container")
    parser.add_argument("--proof-out", type=Path, help="optional metrics-only JSON output")
    args = parser.parse_args(argv)
    if args.run_container and args.runner is None:
        parser.error("--runner is required with --run-container")

    warnings: list[str] = []
    errors: list[str] = []
    hashes: dict[str, str] = {}
    exit_code: int | None = None
    metrics: dict[str, Any] | None = None
    status = "FAIL"
    try:
        with tempfile.TemporaryDirectory(prefix="wc-isolated-rehearsal-") as temporary:
            temp = Path(temporary)
            bundle = temp / "bundle"
            hashes = bundle_inputs(args.godot, bundle, args.source_root.resolve())
            if args.prepare_only:
                exit_code, output = run_engine(args.godot, bundle / "project")
            else:
                exit_code, output = run_container(args.godot, bundle, args.runner)
            metrics = result_from_output(output)
            if LIBFONTCONFIG.search(output):
                warnings.append("ubuntu-24.04-missing-libfontconfig.so.1")
            if re.search(r"^(?:SCRIPT |USER )?ERROR:", output, re.M):
                errors.append("godot-error-output")
            elif exit_code != 0:
                errors.append("engine-nonzero-exit")
            elif metrics is None:
                errors.append("isolated-result-missing")
            elif metrics != {"status": "PASS", "duelChecks": 29, "shiftChecks": 32, "packetsAccepted": 5, "packetsMatched": 5}:
                errors.append("isolated-metrics-mismatch")
            else:
                status = "PASS"
    except RehearsalError as exc:
        if exc.code == "ubuntu-missing-libfontconfig":
            warnings.append("ubuntu-24.04-missing-libfontconfig.so.1")
        errors.append(exc.code)
    except OSError:
        errors.append("local-execution-error")

    report = proof(status, hashes, exit_code, metrics, warnings, errors)
    report["runner"] = "ubuntu:24.04 (headless OCI)" if args.run_container else "local-engine"
    serialized = json.dumps(report, sort_keys=True, separators=(",", ":"))
    if args.proof_out is not None:
        try:
            args.proof_out.parent.mkdir(parents=True, exist_ok=True)
            args.proof_out.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        except OSError:
            print(json.dumps(proof("FAIL", hashes, exit_code, metrics, warnings, ["proof-write-failed"]), sort_keys=True, separators=(",", ":")))
            return 2
    print(serialized)
    return 0 if status == "PASS" else 2


if __name__ == "__main__":
    raise SystemExit(main())
