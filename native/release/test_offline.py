"""Synthetic-tree tests for the offline Studio packager."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import tempfile
import unittest
import zipfile
import io

from offline import (
    GitBlob,
    LOCAL_OVERLAY_PATHS,
    build_payload,
    deterministic_zip,
    included_path,
    validate_static_resources,
    write_stage,
)


def blob(path: str, data: bytes, mode: int = 0o100644) -> GitBlob:
    return GitBlob(path=path, mode=mode, object_id=hashlib.sha1(data).hexdigest(), data=data)


def synthetic_source() -> dict[str, GitBlob]:
    rows = {
        "native/project/project.godot": b"config_version=5\nrun/main_scene=\"res://app/entry.tscn\"\n",
        "native/project/app/entry.tscn": b'[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://app/entry.gd" id="1"]\n[node name="Entry" type="Node"]\nscript = ExtResource("1")\n',
        "native/project/app/entry.gd": b'extends Node\nfunc _ready() -> void:\n\tget_tree().change_scene_to_file("res://app/stage.tscn")\n',
        "native/project/app/stage.tscn": b"[gd_scene format=3]\n[node name=\"Stage\" type=\"Node3D\"]\n",
        "native/project/app/stage.gd": b"extends Node3D\n",
        "native/project/app/game_surface.gd": b'const Pictures = preload("res://app/picture_queue.gd")\n',
        "native/project/app/picture_queue.gd": b"extends RefCounted\n",
        "native/project/qa/pipe.gd": b'const Stream = preload("res://app/game_surface.gd")\n',
        "native/project/qa/map.gd": b'extends "res://qa/playback.gd"\n',
        "native/project/qa/playback.gd": b'const Stage = preload("res://app/stage.gd")\n',
        "native/project/qa/picture_queue.gd": b"test only\n",
        "native/project/qa/map.json": b"generated report\n",
        "native/project/floor/room.tscn": b"[gd_scene format=3]\n[node name=\"MeetingStudio\" type=\"Node3D\"]\n",
        "native/project/floor/room.gd": b'extends Node3D\nconst BUILT_IN = "res://cinema/signal-jam.json"\n',
        "native/project/floor/screen_room.gd": b'var screening = preload("res://floor/screen_take.gd").new()\n',
        "native/project/floor/screen_take.gd": b"extends RefCounted\n",
        "native/project/cinema/signal-jam.json": b'{"take":1}\n',
        "native/project/partners/dispatch.gd": b"extends RefCounted\n",
        "native/bridge/World-Circuit.html": b"<html></html>\n",
        "native/bridge/Studio.html": b"<html></html>\n",
        "native/bridge/bridge.cjs": b"module.exports = {};\n",
        "native/bridge/observer.cjs": b"module.exports = {};\n",
        "native/bridge/owned-browser.cjs": b"module.exports = {};\n",
        "native/docs/GODOT-NOTICES.txt": b"Notices\n",
        "native/launch/Play.command": blob(
            "native/launch/Play.command",
            b'#!/bin/sh\ncase "$1" in\n'
            b'  --check-arcade) exec "$engine" -s res://qa/pipe.gd ;;\n'
            b'  --check-map) exec "$engine" -s res://qa/map.gd -- --qa ;;\nesac\n',
            0o100755,
        ),
        "native/partners/gnus/service.py": b"def serve(): pass\n",
        "native/partners/stean/export_adapter.py": b"def export(): pass\n",
        "native/partners/roleplay/bridge.py": b"def connect(): pass\n",
        "native/partners/meetings/stage-source.json": b"{\"stage\":1}\n",
        "native/partners/roleplay/private_library.py": b"private contents\n",
        "native/partners/seat/seat.template.html": b"generated seat page\n",
        "native/project/fonts/OFL.txt": b"Font license\n",
        "native/project/assets/model.glb": b"synthetic model bytes",
        "native/project/app/unneeded.md": b"not runtime\n",
    }
    return {path: data if isinstance(data, GitBlob) else blob(path, data) for path, data in rows.items()}


class OfflinePackagerTests(unittest.TestCase):
    def test_allowlist_keeps_runtime_and_rejects_private_or_generated_inputs(self) -> None:
        accepted = (
            "native/project/project.godot",
            "native/project/app/stage.gd",
            "native/project/app/picture_queue.gd",
            "native/project/floor/screen_take.gd",
            "native/project/cinema/signal-jam.json",
            "native/project/qa/pipe.gd",
            "native/project/qa/map.gd",
            "native/project/qa/playback.gd",
            "native/project/assets/lion.glb",
            "native/project/fonts/OFL.txt",
            "native/bridge/bridge.cjs",
            "native/docs/GODOT-NOTICES.txt",
        )
        rejected = (
            "native/partners/gnus/vendor/manifest.json",
            "native/partners/gnus/vendor/subdir/workbench.el",
            "native/project/qa/floor_pose.gd",
            "native/project/qa/pipe.gd.uid",
            "native/project/qa/map.json",
            "native/project/qa/subdir/pipe.gd",
            "native/project/partners/dispatch-pack.json",
            *LOCAL_OVERLAY_PATHS,
            "native/project/plates/private.jpg",
            "native/project/screenings/round/frame.png",
            "native/project/.godot/imported/model.glb",
            "native/project/app/notes.md",
            "native/partners/roleplay/private_library.py",
            "native/partners/seat/seat.template.html",
            "native/partners/workshop/node_modules/dependency/index.js",
            "native/bridge/node_modules/pkg/index.js",
            "native/private/library/file.dat",
        )
        for path in accepted:
            with self.subTest(path=path):
                self.assertTrue(included_path(path))
        for path in rejected:
            with self.subTest(path=path):
                self.assertFalse(included_path(path))

    def test_payload_is_closed_hashed_and_preserves_meeting_entrypoint(self) -> None:
        payload, modes, manifest = build_payload(synthetic_source(), "a" * 40)
        self.assertIn("project/assets/model.glb", payload)
        self.assertEqual(payload["project/floor/room.tscn"], synthetic_source()["native/project/floor/room.tscn"].data)
        self.assertEqual(payload["launch/Play.command"], synthetic_source()["native/launch/Play.command"].data)
        self.assertEqual(
            {path for path in payload if path.startswith("project/qa/")},
            {"project/qa/pipe.gd", "project/qa/map.gd", "project/qa/playback.gd"},
        )
        self.assertIn("partners/gnus/service.py", payload)
        self.assertIn("partners/stean/export_adapter.py", payload)
        self.assertIn("partners/roleplay/bridge.py", payload)
        self.assertEqual(payload["project/partners/meetings/stage-source.json"], b"{\"stage\":1}\n")
        self.assertNotIn("project/app/unneeded.md", payload)
        self.assertNotIn("project/partners/partner.html", payload)
        self.assertEqual(modes["launch/Play.command"], 0o755)
        project_files = {"project/" + name[len("project/") :]: data for name, data in payload.items() if name.startswith("project/")}
        self.assertEqual(validate_static_resources(project_files), [])
        self.assertNotIn("partners/roleplay/private_library.py", payload)
        self.assertNotIn("partners/seat/seat.template.html", payload)
        self.assertEqual(manifest["revision"], "a" * 40)
        listed = {row["path"]: row for row in manifest["files"]}
        self.assertEqual(set(listed), set(payload) - {"MANIFEST.json"})
        for name, row in listed.items():
            self.assertEqual(row["sha256"], hashlib.sha256(payload[name]).hexdigest())
        self.assertEqual(listed["project/partners/meetings/stage-source.json"]["source_path"], "native/partners/meetings/stage-source.json")

    def test_missing_launcher_targets_and_dependencies_fail_the_build(self) -> None:
        for name in (
            "project/qa/pipe.gd", "project/qa/map.gd", "project/qa/playback.gd",
            "project/app/game_surface.gd", "project/app/picture_queue.gd", "bridge/observer.cjs", "bridge/owned-browser.cjs",
            "project/floor/screen_take.gd", "project/cinema/signal-jam.json",
        ):
            with self.subTest(name=name):
                files = synthetic_source()
                del files["native/" + name]
                with self.assertRaisesRegex(ValueError, name.removeprefix("project/")):
                    build_payload(files, "a" * 40)

    def test_launcher_cannot_silently_reference_an_excluded_script(self) -> None:
        files = synthetic_source()
        path = "native/launch/Play.command"
        files[path] = blob(path, b'#!/bin/sh\nexec "$engine" -s res://qa/picture_queue.gd\n')
        with self.assertRaisesRegex(ValueError, "launch/Play.command: res://qa/picture_queue.gd"):
            build_payload(files, "a" * 40)

    def test_deterministic_zip_and_stage_preserve_paths_and_mode(self) -> None:
        payload, modes, _manifest = build_payload(synthetic_source(), "b" * 40)
        first = deterministic_zip(payload, modes)
        self.assertEqual(first, deterministic_zip(payload, modes))
        with zipfile.ZipFile(io.BytesIO(first)) as archive:
            self.assertEqual(archive.namelist(), sorted(payload))
            self.assertEqual(archive.read("project/app/entry.tscn"), payload["project/app/entry.tscn"])
        with tempfile.TemporaryDirectory() as temp:
            target = Path(temp) / "stage"
            write_stage(target, payload, modes)
            self.assertEqual((target / "project" / "assets" / "model.glb").read_bytes(), payload["project/assets/model.glb"])
            self.assertEqual((target / "launch" / "Play.command").stat().st_mode & 0o777, 0o755)
            with self.assertRaises(ValueError):
                write_stage(target, payload, modes)

    def test_static_resource_check_reports_missing_direct_target(self) -> None:
        missing = validate_static_resources({"project/app/main.gd": b'load("res://app/missing.tscn")'})
        self.assertEqual(missing, ["project/app/main.gd: res://app/missing.tscn"])


if __name__ == "__main__":
    unittest.main()
