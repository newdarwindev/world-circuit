#!/usr/bin/env python3
"""Run the pinned offline Gnus capsule and export a small fixed JSON API."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


VERSION = "0.7.0-preview.2"
REVISION = "e30c1036aaa9271bea6f721703dae860c5f4111a"
VERIFICATION_REVISION = "411a9267"
ARCHIVE_SHA256 = "c82c25de3e3955114ac83492bb616decd9cc55cace665cc1858a628a17aa4e78"
MANIFEST_SHA256 = "eeaca2c6aa604ca6ffce8e8701846a61ea80584cac9a55fb5a18a521f3b44731"

ROOT = Path(__file__).resolve().parents[2]
VENDOR = Path(__file__).resolve().parent / "vendor" / VERSION
CAPSULE_EL = Path(__file__).resolve().parent / "capsule.el"
PROOF_ROOT = ROOT / "out" / "gnus" / "capsules"
PROOF_ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)


def message(mid: str, author: str, local: str, clock: str, subject: str, body: str, reply: bool = False) -> dict:
    row = {
        "id": mid,
        "version": 1,
        "author": author,
        "address": f"{local}@example.invalid",
        "time": clock,
        "subject": subject,
        "body": body,
        "excerpt": body.splitlines()[0],
        "read": True,
        "hints": [],
    }
    return row


FIXTURE = {
    "threads": [
        {
            "id": "wc-controls",
            "group": "Emacs",
            "root": "m-018",
            "refs": [],
            "phase": "Guide",
            "observed": "10:10",
            "messages": [
                message(
                    "m-018", "Mira", "mira", "10:10", "World Circuit: Quick controls",
                    "Move with the arrow keys. Tap Space to jump. In Tag, use the marked gate to change lanes; keep the runner inside the visible court.",
                ),
                message(
                    "m-018-2", "Sol", "sol", "10:12", "Re: World Circuit: Quick controls",
                    "The score changes only when the gate clears. If a round ends, choose Replay from the in-game prompt to start the same circuit again.",
                    reply=True,
                ),
            ],
        },
        {
            "id": "camera-tag",
            "group": "Emacs",
            "root": "m-041",
            "refs": [],
            "phase": "Guide",
            "observed": "10:18",
            "messages": [
                message(
                    "m-041", "Iris", "iris", "10:18", "Camera Tag: Read the sightline",
                    "Watch the pursuer's cone. Cross behind a screen or leave its outline before the tag window closes. Bright floor markers show the clear route.",
                ),
                message(
                    "m-041-2", "Dana", "dana", "10:20", "Re: Camera Tag: Read the sightline",
                    "After a tag, pause briefly and check the direction cue. A clean escape awards a gate point; an exposed crossing can end the round.",
                    reply=True,
                ),
            ],
        },
        {
            "id": "director-cut",
            "group": "Emacs",
            "root": "m-042",
            "refs": [],
            "phase": "Guide",
            "observed": "10:24",
            "messages": [
                message(
                    "m-042", "Ari", "ari", "10:24", "Director Cut: Review a take",
                    "Use the transport controls to pause or replay a scene. The shot list selects a take; the live play controls remain available in the game view.",
                ),
                message(
                    "m-042-2", "Lee", "lee", "10:26", "Re: Director Cut: Review a take",
                    "A fresh take is independent of the previous score. Select Replay after the result card if you want another run.",
                    reply=True,
                ),
            ],
        },
    ]
}


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_vendor() -> None:
    manifest_path = VENDOR / "native-manifest.json"
    if not manifest_path.is_file() or manifest_path.is_symlink():
        raise RuntimeError("Pinned native manifest is missing or linked")
    if sha256(manifest_path) != MANIFEST_SHA256:
        raise RuntimeError("Pinned native manifest hash mismatch")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("version") != VERSION or manifest.get("commit") != REVISION:
        raise RuntimeError("Vendor version or source revision does not match the pin")
    entries = manifest.get("files")
    if not isinstance(entries, dict) or len(entries) != 52:
        raise RuntimeError("Unexpected native package manifest")
    for relative, expected in entries.items():
        path = VENDOR / relative
        if path.is_symlink() or not path.is_file() or sha256(path) != expected:
            raise RuntimeError(f"Pinned package file failed verification: {relative}")


def safe_output_path(raw: str) -> Path:
    candidate = Path(raw).expanduser()
    if candidate.exists() and candidate.is_symlink():
        raise RuntimeError("Output directory must not be a symbolic link")
    candidate.mkdir(parents=True, exist_ok=True, mode=0o700)
    candidate = candidate.resolve(strict=True)
    root = PROOF_ROOT.resolve(strict=True)
    try:
        candidate.relative_to(root)
    except ValueError as exc:
        raise RuntimeError(f"Output must stay under {root}") from exc
    if not candidate.is_dir():
        raise RuntimeError("Output path is not a directory")
    os.chmod(candidate, 0o700)
    return candidate


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, help="private output directory under native/out/gnus/capsules")
    args = parser.parse_args()
    os.umask(0o077)
    verify_vendor()
    out = safe_output_path(args.out)
    for stale_name in ("failure.log", "render-preview.json"):
        stale = out / stale_name
        if stale.exists() and not stale.is_symlink() and stale.is_file():
            stale.unlink()
    emacs = Path("/opt/homebrew/bin/emacs")
    if not emacs.is_file():
        found = shutil.which("emacs")
        if not found:
            raise RuntimeError("GNU Emacs with bundled Gnus is required")
        emacs = Path(found)

    fixture_path = out / ".world-circuit-fixture.json"
    raw_path = out / ".gnus-render.json"
    fixture_path.write_text(json.dumps(FIXTURE, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.chmod(fixture_path, 0o600)

    home = Path(tempfile.mkdtemp(prefix=".gnus-home-", dir=out))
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
    load_path = str(VENDOR / "native")
    try:
        proc = subprocess.run(
            [str(emacs), "-Q", "--batch", "-L", load_path, "-l", str(CAPSULE_EL)],
            cwd=home,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=45,
            check=False,
        )
        if proc.returncode != 0 or not raw_path.is_file():
            (out / "failure.log").write_text(proc.stdout + "\n" + proc.stderr, encoding="utf-8")
            os.chmod(out / "failure.log", 0o600)
            raise RuntimeError(
                "Isolated Emacs batch run failed\n"
                + "\n".join((proc.stdout + "\n" + proc.stderr).splitlines()[-10:])
            )
        payload = json.loads(raw_path.read_text(encoding="utf-8"))
        if payload.get("schema") != "world-circuit.gnus.v1":
            raise RuntimeError("Unexpected Gnus capsule API schema")
        sections = payload.get("sections")
        expected_ids = {
            "summary",
            "wc-controls", "wc-controls-reply-1",
            "camera-tag", "camera-tag-reply-1",
            "director-cut", "director-cut-reply-1",
        }
        if not isinstance(sections, list) or {section.get("id") for section in sections} != expected_ids:
            raise RuntimeError("Native Gnus render did not provide all fixed sections")
        empty = [section.get("id") for section in sections
                 if not isinstance(section.get("text"), str) or not section["text"]]
        if empty:
            (out / "render-preview.json").write_text(
                json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
            )
            os.chmod(out / "render-preview.json", 0o600)
            raise RuntimeError(f"A native Gnus section rendered empty text: {empty}")
        result = {
            **payload,
            "package": {
                "version": VERSION,
                "source_revision": REVISION,
                "verification_revision": VERIFICATION_REVISION,
                "archive_sha256": ARCHIVE_SHA256,
                "native_manifest_sha256": MANIFEST_SHA256,
                "license_status": "No license field or license file is present in the supplied package. Private local integration only; no license is inferred or assigned.",
            },
            "ui": {
                "selectable_ids": [
                    "wc-controls", "wc-controls-reply-1",
                    "camera-tag", "camera-tag-reply-1",
                    "director-cut", "director-cut-reply-1",
                ],
                "default_section": "summary",
                "text_encoding": "UTF-8",
                "text_origin": "real Gnus summary/article buffers with Gnus Fleet Workbench annotations",
            },
        }
        dest = out / "gnus.json"
        dest.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        os.chmod(dest, 0o600)
        print(f"Wrote {dest} ({len(sections)} rendered sections; six local synthetic messages).")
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
        print(f"gnus capsule: {exc}", file=sys.stderr)
        raise SystemExit(1)
