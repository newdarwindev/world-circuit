#!/usr/bin/env python3
"""Validate pinned offline Meeting Lab sources and export game stage directions."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys


HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
FILMSTAGE = REPO / "native" / "evidence"
DEFAULT_OUT = FILMSTAGE / "meetings-proof"


def digest(path):
    hasher = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            hasher.update(block)
    return hasher.hexdigest()


def canonical_json(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")


def load_and_validate():
    pins_path = HERE / "pins.json"
    stage_path = HERE / "stage-source.json"
    pins = json.loads(pins_path.read_text(encoding="utf-8"))
    stage = json.loads(stage_path.read_text(encoding="utf-8"))
    if pins.get("schema") != "meetings-lab-pins/1":
        raise ValueError("unsupported pins schema")
    if stage.get("schema") != "meeting-lab-stage-source/1":
        raise ValueError("unsupported stage source schema")
    resolved = []
    for item in pins["files"]:
        root = pins["roots"][item["root"]]["worktree"]
        source = REPO.parent / root / item["path"]
        actual = digest(source)
        if actual != item["sha256"]:
            raise ValueError("pinned source hash mismatch: " + item["id"])
        resolved.append({
            "id": item["id"],
            "sha256": actual,
            "use": item["use"],
        })
    return pins, stage, resolved, digest(pins_path), digest(stage_path)


def notes(stage, pins):
    fixture = stage["source_facts"]["reciprocal_fixture"]
    return """# Meeting Lab stage direction notes

Status: fictional offline storyboard proposal. The output is for staging only.

## Boundaries

- The Call my Dot R2 source is a static design hold. It does not establish a real meeting, consent, attendance, sent content, audio/video, a live service, or product approval.
- The 04 and 04Q beats are separate takes. 04Q uses role labels and captions only; do not add imagined speech or an A/V device.
- Frame 06 covers both views, removes the caption, and ends the turn without restart.
- The T2 board beat has no independent action count. Preserve it as unknown; do not infer an outcome or replay.
- The Two-screen Studio source is a synthetic pre-canned fixture. Its reciprocal view timing is staging data, not evidence from a running service.
- All game controls, timing, scoring, actors, and task rules remain those of World Circuit. These directions add scenery and story beats only.

## Supported cast and interaction

- Hot Potato Pipeline: one selected courier and the existing non-character midway helper. Do not add a second animal courier.
- Desk Raid: Owl and Bear, on their source-defined separate desks and shared Part B shelf.
- Signal Jam: Fox as transmitter/map reader and Owl as receiver/runner, with the existing pass-and-play turn.
- Deadline Duel: Fox and Bear, preserving the original desk, queue, and timing-gate task.
- Director’s Cut: Fox and Cat in the existing three-shot, 60-second cut with nine checks. Keep all scoring and controls intact.

## Reciprocal view cue

Before frame {transition}: show A and B as distinct, active scenic views. At frame {transition}, cover A only and preserve B's current task state. Continue B's game-driven motion for {samples} samples, then hold the view for {hold} seconds for inspection. Do not label this as a provider verdict or live-feed proof.

## Reproduction

Run `python3 -B native/partners/meetings/export.py` from the repository root. The exporter validates every SHA-256 pin before writing this proof bundle.
""".format(
        transition=fixture["transition_frame"],
        samples=fixture["post_cut_samples"],
        hold=fixture["verdict_hold_seconds"],
    )


def build_files():
    pins, stage, resolved, pins_hash, stage_hash = load_and_validate()
    directions = {
        "schema": "meeting-lab-export/1",
        "status": stage["status"],
        "title": stage["title"],
        "source_facts": stage["source_facts"],
        "mode_directions": stage["mode_directions"],
        "visual_layouts": stage["visual_layouts"],
        "reciprocal_view_plan": stage["reciprocal_view_plan"],
        "provenance": {
            "pins_sha256": pins_hash,
            "stage_source_sha256": stage_hash,
            "inputs": resolved,
            "excluded_sources": pins["excluded_sources"],
        },
    }
    return {
        "stage-directions.json": canonical_json(directions),
        "DESIGN-NOTES.md": notes(stage, pins).encode("utf-8"),
    }, resolved, pins_hash, stage_hash


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="proof output directory")
    parser.add_argument("--check", action="store_true", help="verify existing generated files")
    args = parser.parse_args()
    os.umask(0o077)
    try:
        files, resolved, pins_hash, stage_hash = build_files()
        out = args.out.resolve()
        if args.check:
            for name, content in files.items():
                path = out / name
                if not path.is_file() or path.read_bytes() != content:
                    raise ValueError("generated file differs or is missing: " + name)
            manifest_path = out / "manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            expected = {name: hashlib.sha256(content).hexdigest() for name, content in files.items()}
            if manifest.get("outputs") != expected:
                raise ValueError("manifest output hashes do not match")
            print("checked", len(files), "generated files and source pins")
            return 0
        out.mkdir(parents=True, exist_ok=True, mode=0o700)
        os.chmod(out, 0o700)
        output_hashes = {}
        for name, content in files.items():
            path = out / name
            path.write_bytes(content)
            os.chmod(path, 0o600)
            output_hashes[name] = hashlib.sha256(content).hexdigest()
        manifest = {
            "schema": "meeting-lab-proof-manifest/1",
            "status": "fictional offline storyboard proposal",
            "pins_sha256": pins_hash,
            "stage_source_sha256": stage_hash,
            "inputs": resolved,
            "outputs": output_hashes,
        }
        manifest_bytes = canonical_json(manifest)
        (out / "manifest.json").write_bytes(manifest_bytes)
        os.chmod(out / "manifest.json", 0o600)
        print("exported", len(files), "files plus manifest; validated", len(resolved), "source pins")
        print("output:", out)
        return 0
    except (OSError, ValueError, KeyError, json.JSONDecodeError) as error:
        print("export failed:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
