#!/usr/bin/env python3
"""Offline bridge from the pinned Stean fixture catalog to World Circuit.

The catalog path is metadata only. Launching is an explicit local action and
uses one checked-in launcher with a fixed argument vocabulary.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
from typing import Callable, Sequence

ROOT = Path(__file__).resolve().parents[3]
WORKSHOP = Path.home() / "work/stean-workstation-demo-06-offline-20261227/platform/fixture_workshop.py"
WORKSHOP_SHA256 = "9297ef4e185848c43a633ba845f3369c714ad340c08c25c1a8b4a880ab9a33f6"
EXPECTED_CATALOG_SHA256 = "89167cc34b0052e56d23cc4960bd1555bdd3afe076de541ab1b386bf7c001dd6"
PLAY = ROOT / "native/launch/Play.command"
ENTRIES = ("catalog", "workspace", "task")
FIXTURES = {
    "shift": "world-circuit/play-shift",
    "studio": "world-circuit/free-studio",
}


def _load_workshop():
    if not WORKSHOP.is_file() or WORKSHOP.is_symlink():
        raise ValueError("Pinned local fixture workshop is unavailable")
    digest = hashlib.sha256(WORKSHOP.read_bytes()).hexdigest()
    if digest != WORKSHOP_SHA256:
        raise ValueError("Pinned fixture workshop source hash mismatch")
    spec = importlib.util.spec_from_file_location("wc_pinned_fixture_workshop", WORKSHOP)
    if spec is None or spec.loader is None:
        raise ValueError("Could not load pinned fixture workshop")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    catalog = module.build_catalog("strix")
    if catalog.digest != EXPECTED_CATALOG_SHA256:
        raise ValueError("Pinned fixture workshop catalog digest mismatch")
    return catalog


def build_catalog() -> dict:
    source = _load_workshop()
    rows = []
    for name, fixture_id in FIXTURES.items():
        rows.append({
            "id": fixture_id,
            "title": "World Circuit · Play Shift" if name == "shift" else "World Circuit · Free Studio",
            "kind": "local-godot-fixture",
            "launchable": True,
            "command_id": "play-shift" if name == "shift" else "free-studio",
            "entry_points": list(ENTRIES),
            "launch_contract": {
                "launcher": "native/launch/Play.command",
                "arguments": ["--stean", "--stean-entry", "<catalog|workspace|task>", "--stean-fixture", f"<{name}>"] ,
            },
        })
    examples = []
    for fixture_id in ("game/2048", "game/gltron"):
        row = source.rows[fixture_id]
        examples.append({
            **row,
            "launchable": False,
            "notice": "Source catalog example only; this adapter never runs workshop commands.",
        })
    return {
        "schema": "wc-workshop/1",
        "source": {
            "kind": "Stean fixture_workshop source catalog",
            "source_sha256": WORKSHOP_SHA256,
            "catalog_sha256": source.digest,
            "target": source.target,
            "catalog_entries": source.fixture_count,
            "runtime_checked": False,
        },
        "fixtures": rows,
        "workshop_examples": examples,
        "handback": {
            "event": "fixture.exit",
            "behavior": "World Circuit returns to the originating Stean workspace and preserves its selected entry.",
            "implemented_in": "native/project/floor/workstation.gd",
        },
    }


def launch_argv(entry: str, fixture: str) -> list[str]:
    if entry not in ENTRIES:
        raise ValueError("entry must be catalog, workspace, or task")
    if fixture not in FIXTURES:
        raise ValueError("fixture must be shift or studio")
    if not PLAY.is_file() or PLAY.is_symlink():
        raise ValueError("Checked-in World Circuit launcher is missing or unsafe")
    return [str(PLAY), "--stean", "--stean-entry", entry, "--stean-fixture", fixture]


def launch(entry: str, fixture: str, *, dry_run: bool = True,
           spawn: Callable[..., int] | None = None) -> dict:
    argv = launch_argv(entry, fixture)
    record = {
        "schema": "wc-workshop.launch/1",
        "entry": entry,
        "fixture": fixture,
        "fixture_id": FIXTURES[fixture],
        "argv": argv,
        "dry_run": dry_run,
        "network": "not used",
        "handback": "fixture.exit returns to Stean; the game must acknowledge parsed startup selection before claiming selection launched",
    }
    if dry_run:
        record["result"] = "DRY_RUN"
        return record
    if spawn is None:
        spawn = _spawn
    record["exit_status"] = spawn(argv, cwd=ROOT, env=dict(os.environ))
    record["result"] = "PROCESS_EXITED" if record["exit_status"] == 0 else "PROCESS_FAILED"
    return record


def _spawn(argv: Sequence[str], *, cwd: Path, env: dict[str, str]) -> int:
    return subprocess.call(list(argv), cwd=str(cwd), env=env, shell=False)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="command", required=True)
    subs.add_parser("catalog")
    run = subs.add_parser("launch")
    run.add_argument("--stean-entry", choices=ENTRIES, required=True)
    run.add_argument("--stean-fixture", choices=tuple(FIXTURES), required=True)
    run.add_argument("--execute", action="store_true", help="explicitly start the local World Circuit launcher")
    args = parser.parse_args(argv)
    try:
        if args.command == "catalog":
            result = build_catalog()
        else:
            result = launch(args.stean_entry, args.stean_fixture, dry_run=not args.execute)
        print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, KeyError) as exc:
        print(json.dumps({"result": "REJECTED", "reason": str(exc)}))
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
