"""Synthetic bundle tests for the macOS owner kit wrapper."""
from __future__ import annotations

from pathlib import Path
import os
import plistlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import mac_kit


TEST_ROOT = Path(__file__).resolve().parents[2] / "out" / "kit-test"


def fake_app(root: Path, version: str = "4.5.1") -> Path:
    app = root / "Godot.app"
    contents = app / "Contents"
    (contents / "MacOS").mkdir(parents=True)
    info = {
        "CFBundleShortVersionString": version,
        "CFBundleIdentifier": "org.godotengine.godot",
        "CFBundleExecutable": "Godot",
    }
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    executable = contents / "MacOS" / "Godot"
    executable.write_text("#!/bin/sh\nprintf '4.5.1.stable.official.test\\n'\n", encoding="utf-8")
    executable.chmod(0o755)
    (contents / "Resources").mkdir()
    (contents / "Resources" / "fixture.bin").write_bytes(b"synthetic app resource")
    return app


class MacKitTests(unittest.TestCase):
    def setUp(self) -> None:
        TEST_ROOT.mkdir(parents=True, exist_ok=True)

    def test_app_metadata_requires_official_bundle_identity_and_version(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            app = fake_app(Path(temp))
            info, executable, version = mac_kit.app_metadata(app)
            self.assertEqual(version, "4.5.1")
            self.assertEqual(info["CFBundleIdentifier"], "org.godotengine.godot")
            self.assertTrue(executable.stat().st_mode & 0o111)
            wrong = fake_app(Path(temp) / "wrong", "4.5.2")
            with self.assertRaises(ValueError):
                mac_kit.app_metadata(wrong)

    def test_official_signature_and_version_are_checked_without_launching_ui(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            app = fake_app(Path(temp))
            completed = [
                subprocess.CompletedProcess([], 0, stdout=b"", stderr=b""),
                subprocess.CompletedProcess([], 0, stdout=b"", stderr=b"Identifier=org.godotengine.godot\nTeamIdentifier=6K46PWY5DM\n"),
                subprocess.CompletedProcess([], 0, stdout="4.5.1.stable.official.test\n", stderr=""),
            ]
            with patch.object(mac_kit.shutil, "which", return_value="/usr/bin/codesign"), patch.object(mac_kit.subprocess, "run", side_effect=completed) as run:
                _info, executable, _bundle_version, runtime = mac_kit.verify_official_app(app)
            self.assertTrue(runtime.startswith("4.5.1.stable.official."))
            self.assertEqual(run.call_count, 3)
            self.assertEqual(run.call_args_list[-1].args[0], [str(executable), "--headless", "--audio-driver", "Dummy", "--version"])

    def test_inventory_is_sorted_hashes_files_and_rejects_symlinks(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            app = fake_app(Path(temp))
            first = mac_kit.app_inventory(app)
            second = mac_kit.app_inventory(app)
            self.assertEqual(first, second)
            self.assertEqual(first, sorted(first, key=lambda row: row["path"]))
            self.assertTrue(any(row["path"].endswith("Contents/MacOS/Godot") for row in first))
            (app / "Contents" / "Resources" / "outside-link").symlink_to(Path(temp) / "outside", target_is_directory=True)
            with self.assertRaises(ValueError):
                mac_kit.app_inventory(app)

    def test_top_level_launcher_forwards_to_original_entrypoint(self) -> None:
        script = mac_kit.top_launcher().decode("utf-8")
        self.assertIn('export GODOT_BIN="$root/native/Engine/Godot.app/Contents/MacOS/Godot"', script)
        self.assertIn('exec "$root/native/launch/Play.command" "$@"', script)


if __name__ == "__main__":
    unittest.main()
