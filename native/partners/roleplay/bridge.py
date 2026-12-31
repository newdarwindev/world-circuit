#!/usr/bin/env python3
"""Emit a pinned, project-owned offline practice view from Roleplay Desk.

The installed Roleplay Desk package is an input-only runtime dependency. This
module imports its local practice_library API and never copies its code.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import sys
from typing import Any


DEFAULT_RESOURCES = Path(
    Path.home() / "Applications/Roleplay Desk.app/Contents/Resources"
)
PIN = {
    "version": "1.2.0",
    "revision": "3a103b38ba852b1b9ed9b86434d7bf3fb85b02b2",
    "files": {
        "src/practice_library.py": "cb556cb12f6ed6c1193f10f9021618cf65abc2099cf0bd510af00c10e0f9c3f5",
        "mock/practice/ai-system-design.json": "660f5bb1021be3c1a6342436cbbf635bbf89a87936e38faaf8ef810cf707578e",
    },
}
SCHEMA = "wc-roleplay-coach/1"
TEMPLATE = Path(__file__).with_name("practice.html.in")


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def read_source(resources: Path) -> tuple[dict[str, Any], dict[str, str]]:
    resources = resources.resolve(strict=True)
    version = (resources / "VERSION").read_text(encoding="utf-8").strip()
    revision = (resources / "REVISION").read_text(encoding="utf-8").strip()
    if version != PIN["version"] or revision != PIN["revision"]:
        raise ValueError("Installed Roleplay Desk version/revision does not match the local pin.")
    actual_hashes = {name: digest(resources / name) for name in PIN["files"]}
    if actual_hashes != PIN["files"]:
        raise ValueError("Installed Roleplay Desk files do not match the local content pins.")

    library_path = resources / "src/practice_library.py"
    spec = importlib.util.spec_from_file_location("roleplay_desk_practice_library", library_path)
    if spec is None or spec.loader is None:
        raise ValueError("Could not load the installed practice library module.")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    entries = module.starter_sets()
    if len(entries) != 1:
        raise ValueError("Unexpected installed starter scenario count.")
    entry = entries[0]
    if entry.get("id") != "ai-system-design" or entry.get("revision") != 1:
        raise ValueError("Unexpected installed starter scenario identity.")
    if len(entry.get("questions", ())) != 4:
        raise ValueError("Unexpected installed starter question count.")

    # Pass through only the offline fictional starter fields used by this view.
    scenario = {
        "id": entry["id"],
        "revision": entry["revision"],
        "title": entry["title"],
        "summary": entry["summary"],
        "questions": [
            {
                "topic": q["topic"],
                "prompt": q["prompt"],
                "answer": q["answer"],
                "followUps": q["followUps"],
                "rubric": q["rubric"],
                "sketch": q["sketch"],
            }
            for q in entry["questions"]
        ],
    }
    return scenario, actual_hashes


def write_bundle(resources: Path, out: Path) -> dict[str, Any]:
    scenario, hashes = read_source(resources)
    template = TEMPLATE.read_text(encoding="utf-8")
    encoded = json.dumps(scenario, ensure_ascii=False, separators=(",", ":"))
    encoded = encoded.replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026")
    if template.count("@@SCENARIO_JSON@@") != 1:
        raise ValueError("HTML template does not have exactly one scenario slot.")

    out = out.resolve()
    out.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(out, 0o700)
    payload = {
        "schema": SCHEMA,
        "source": {
            "product": "Roleplay Desk",
            "version": PIN["version"],
            "revision": PIN["revision"],
            "api": "src/practice_library.py:starter_sets()",
            "resource_path": str(resources.resolve(strict=True)),
            "hashes": hashes,
            "distribution": "installed dependency; no Roleplay Desk source bundled",
            "license_status": "No source license found in the installed Resources bundle; dependency stays installed.",
        },
        "scenario": {"id": scenario["id"], "revision": scenario["revision"]},
        "prompt_count": sum(1 + len(q["followUps"]) for q in scenario["questions"]),
    }
    files = {
        "index.html": template.replace("@@SCENARIO_JSON@@", encoded),
        "manifest.json": json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
    }
    for name, text in files.items():
        path = out / name
        path.write_text(text, encoding="utf-8")
        os.chmod(path, 0o600)
    return payload


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--resources", type=Path, default=DEFAULT_RESOURCES)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        payload = write_bundle(args.resources, args.out)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"roleplay bridge: {exc}", file=sys.stderr)
        return 2
    print(json.dumps({"out": str(args.out.resolve()), **payload}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
