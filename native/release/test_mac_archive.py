from __future__ import annotations

import hashlib
import json
from pathlib import Path
import stat
import tempfile
import unittest
from unittest.mock import patch

import mac_archive

TEST_TMP = Path(__file__).resolve().parents[2] / "out"


def write_stage(root: Path) -> None:
    files = {
        "Play.command": (b"#!/bin/sh\necho play\n", 0o755),
        "native/launch/Play.command": (b"#!/bin/sh\necho native\n", 0o755),
        "native/Engine/Godot.app/Contents/Info.plist": (b"plist fixture\n", 0o644),
        "native/Engine/Godot.app/Contents/MacOS/Godot": (b"signed app fixture\n", 0o755),
        "native/project/project.godot": (b"config fixture\n", 0o644),
    }
    rows = []
    for rel, (data, mode) in sorted(files.items()):
        target = root / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        target.chmod(mode)
        rows.append({"path": rel, "size": len(data), "mode": f"{mode:04o}", "sha256": hashlib.sha256(data).hexdigest()})
    manifest = {
        "schema": mac_archive.SCHEMA,
        "revision": "fixture-revision",
        "godot": {"version": "4.5.1", "runtime_version": "4.5.1.stable.official.fixture"},
        "files": rows,
    }
    manifest_bytes = (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()
    (root / mac_archive.MANIFEST_NAME).write_bytes(manifest_bytes)
    sums = [f"{hashlib.sha256((root / rel).read_bytes()).hexdigest()}  {rel}" for rel in sorted(files)]
    sums.append(f"{hashlib.sha256(manifest_bytes).hexdigest()}  {mac_archive.MANIFEST_NAME}")
    (root / mac_archive.SUMS_NAME).write_text("\n".join(sums) + "\n", encoding="utf-8")


class MacArchiveTests(unittest.TestCase):
    def test_deterministic_archive_round_trip_preserves_bytes_and_modes(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_TMP) as temporary:
            base = Path(temporary)
            stage = base / "stage"
            stage.mkdir()
            write_stage(stage)
            a, b, extracted = base / "a.zip", base / "b.zip", base / "extracted"
            with patch.object(mac_archive, "verify_godot_app"):
                mac_archive.write_deterministic_archive(stage, a)
                mac_archive.write_deterministic_archive(stage, b)
                self.assertEqual(a.read_bytes(), b.read_bytes())
                report = mac_archive.verify_archive(a, extracted)
                self.assertEqual(report["revision"], "fixture-revision")
                for rel in ("Play.command", "native/launch/Play.command", "native/project/project.godot"):
                    self.assertEqual((stage / rel).read_bytes(), (extracted / rel).read_bytes())
                    self.assertEqual(stat.S_IMODE((stage / rel).stat().st_mode), stat.S_IMODE((extracted / rel).stat().st_mode))

    def test_tampered_stage_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_TMP) as temporary:
            base = Path(temporary)
            stage = base / "stage"
            stage.mkdir()
            write_stage(stage)
            (stage / "native/project/project.godot").write_text("changed", encoding="utf-8")
            with patch.object(mac_archive, "verify_godot_app"), self.assertRaisesRegex(ValueError, "differs"):
                mac_archive.write_deterministic_archive(stage, base / "out.zip")

    def test_existing_outputs_are_refused(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_TMP) as temporary:
            base = Path(temporary)
            stage = base / "stage"
            stage.mkdir()
            write_stage(stage)
            archive, extraction = base / "out.zip", base / "out"
            with patch.object(mac_archive, "verify_godot_app"):
                mac_archive.write_deterministic_archive(stage, archive)
            extraction.mkdir()
            with self.assertRaisesRegex(ValueError, "existing archive output"):
                with patch.object(mac_archive, "verify_godot_app"):
                    mac_archive.write_deterministic_archive(stage, archive)
            with patch.object(mac_archive, "verify_godot_app"), self.assertRaisesRegex(ValueError, "existing extraction destination"):
                mac_archive.verify_archive(archive, extraction)

    def test_archive_rejects_unsafe_or_duplicate_members(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_TMP) as temporary:
            base = Path(temporary)
            archive = base / "bad.zip"
            import zipfile
            with zipfile.ZipFile(archive, "w") as output:
                output.writestr("../escape", b"x")
            with self.assertRaisesRegex(ValueError, "unsafe kit path"):
                mac_archive.verify_archive(archive, base / "extract")


if __name__ == "__main__":
    unittest.main()
