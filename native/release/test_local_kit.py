"""Synthetic-tree tests for the private local overlay builder."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import local_kit
import offline


SYNTHETIC_HOME = Path("/Users") / "test"
TEST_ROOT = Path(__file__).resolve().parents[2] / "out" / "kit-test"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def synthetic_gnus(root: Path) -> bytes:
    files = {f"native/part-{n}.el": f";; example {n}".encode() for n in range(51)}
    files["workbench/data/sample.json"] = b"{}"
    for name, data in files.items():
        path = root / local_kit.GNUS_VENDOR / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    revision = "a" * 40
    manifest = json.dumps({
        "version": local_kit.GNUS_VERSION, "commit": revision,
        "files": {name: sha(data) for name, data in files.items()},
    }).encode()
    (root / local_kit.GNUS_MANIFEST).write_bytes(manifest)
    return (
        f'VERSION = "{local_kit.GNUS_VERSION}"\nREVISION = "{revision}"\n'
        f'MANIFEST_SHA256 = "{sha(manifest)}"\nraise RuntimeError("do not import")\n'
    ).encode()


class GnusVendorTests(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.launcher = synthetic_gnus(self.root)
        self.vendor = self.root / local_kit.GNUS_VENDOR
        self.manifest = self.root / local_kit.GNUS_MANIFEST
        self.sample = self.vendor / "workbench/data/sample.json"

    def test_modified_or_missing_package_files_fail(self) -> None:
        self.sample.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "Gnus file differs"):
            local_kit.gnus_files(self.root, self.launcher)
        self.sample.unlink()
        with self.assertRaises(FileNotFoundError):
            local_kit.gnus_files(self.root, self.launcher)

    def test_rejects_changed_manifest_and_invalid_launcher_pins(self) -> None:
        for launcher in (b"", self.launcher * 2, self.launcher.replace(b"a" * 40, b"b" * 40)):
            with self.subTest(launcher=launcher), self.assertRaises(ValueError):
                local_kit.gnus_files(self.root, launcher)
        self.manifest.write_bytes(self.manifest.read_bytes() + b" ")
        with self.assertRaisesRegex(ValueError, "manifest differs"):
            local_kit.gnus_files(self.root, self.launcher)

    def test_rejects_extra_files_and_empty_directories(self) -> None:
        extra = self.sample.with_name("unexpected.json")
        extra.touch()
        with self.assertRaisesRegex(ValueError, "unexpected content"):
            local_kit.gnus_files(self.root, self.launcher)
        extra.unlink()
        (self.vendor / "outputs").mkdir()
        with self.assertRaisesRegex(ValueError, "unexpected content"):
            local_kit.gnus_files(self.root, self.launcher)

    def test_rejects_links_at_every_level(self) -> None:
        for target in (self.manifest, self.sample, self.sample.parent, self.vendor, self.vendor.parent):
            real = self.root / "original"
            target.rename(real)
            target.symlink_to(real, target_is_directory=real.is_dir())
            with self.subTest(name=target.name), self.assertRaisesRegex(ValueError, "symlink"):
                local_kit.gnus_files(self.root, self.launcher)
            target.unlink()
            real.rename(target)
        os.link(self.sample, self.root / "alias")
        with self.assertRaisesRegex(ValueError, "hard link"):
            local_kit.gnus_files(self.root, self.launcher)

    def test_unsafe_manifest_path_rejected_before_loading_entries(self) -> None:
        old = self.manifest.read_bytes()
        changed = old.replace(b"workbench/data/sample.json", b"native/../../outside")
        self.manifest.write_bytes(changed)
        launcher = self.launcher.replace(sha(old).encode(), sha(changed).encode())
        with self.assertRaisesRegex(ValueError, "unsafe Gnus manifest path"):
            local_kit.gnus_files(self.root, launcher)


def stage_project_data() -> dict[str, bytes]:
    nodes = [{"time": index * 5, "id": f"pb01-{index:03d}"} for index in range(96)]
    graph = {"schema": "stean.paper-bay-cue-viewer/1", "source_kind": "synthetic / offline", "fixture_id": "PB-01", "nodes": nodes}
    selector = {"schema": "wc-seat.fixture-selector/1", "fixtures": [
        {"id": "paper-bay/PB-01"}, {"id": "world-circuit/play-shift"}, {"id": "world-circuit/free-studio"},
    ], "source": {"path": str(SYNTHETIC_HOME / "workshop/catalog.py")}}
    svg_blue = b'<svg xmlns="http://www.w3.org/2000/svg" width="960" height="480"><symbol id="harbor"/><use href="#harbor" fill="#347daf"/></svg>'
    svg_amber = svg_blue.replace(b"#347daf", b"#d99535")
    return {
        "native/project/partners/paper-bay.json": json.dumps({**graph, "rights_and_scope": {"source": str(SYNTHETIC_HOME / "source")}}).encode(),
        "native/partners/stean/working-copy.html": b'<!doctype html><html><body><script src="./stean-bridge.js"></script></body></html>',
        "native/partners/stean/harbor-blue.svg": svg_blue,
        "native/partners/stean/harbor-amber.svg": svg_amber,
        "native/partners/stean/cue_graph.json": json.dumps({**graph, "rights_and_scope": {"source": str(SYNTHETIC_HOME / "source")}}).encode(),
        "native/partners/seat/seat.html": b"<script>window.WCSeat={fixture:'paper-bay/PB-01',source:'%s/path'};</script>" % str(SYNTHETIC_HOME).encode(),
        "native/partners/seat/fixture-selector.json": json.dumps(selector).encode(),
    }


class LocalKitTests(unittest.TestCase):
    def setUp(self) -> None:
        TEST_ROOT.mkdir(parents=True, exist_ok=True)

    def test_only_generated_derivatives_get_absolute_path_redaction(self) -> None:
        source = json.dumps({"source": str(SYNTHETIC_HOME / "private/catalog.json")}).encode()
        redacted, count = local_kit.generated_clean(source, "native/partners/seat/fixture-selector.json")
        self.assertEqual(count, 1)
        self.assertNotIn(b"/Users/", redacted)
        untouched, unchanged = local_kit.generated_clean(source, "native/partners/conduit/source-pins.json")
        self.assertEqual((untouched, unchanged), (source, 0))

    def test_path_safety_and_symlink_rejection(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            root = Path(temp)
            with self.assertRaises(ValueError):
                local_kit.safe_path(root, "../outside")
            (root / "real").mkdir()
            (root / "real" / "data").write_text("safe", encoding="utf-8")
            (root / "link").symlink_to(root / "real", target_is_directory=True)
            with self.assertRaises(ValueError):
                local_kit.safe_path(root, "link/data")

    def test_generated_asset_validation_checks_local_offline_structure(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            root = Path(temp)
            source = stage_project_data()
            clean = {name: local_kit.generated_clean(data, name)[0] for name, data in source.items()}
            local_kit.validate_generated(clean)

    def test_complete_synthetic_stage_keeps_public_manifest_and_records_overlay_hashes(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            root = Path(temp)
            for directory, names in {
                "native/partners/stean": {"README.md", "export_adapter.py", "stean-bridge.js", "working-copy.html", "harbor-amber.svg", "harbor-blue.svg", "cue_graph.json"},
                "native/partners/seat": {"build_fixture_selector.py", "seat.template.html", "fixture-selector.json", "seat.html"},
                "native/partners/conduit": {"Chromium-NX-LICENSE", "GPL-2.0", "LKL-COPYING", "README.md", "meeting-inspector.mjs", "perspective-break.scene.json", "run.mjs", "source-pins.json", "lkl-nx.wasm"},
                "native/bench/stream": {"README.md", "server.cjs", "test_server.cjs", "fixtures"},
                "native/bench/stream/fixtures": {"game-loop.mjpg", "motion.mp4"},
                "native/project/partners": {"conduit_desk.gd", "dispatch.gd", "dispatch.gd.uid", "inbound.gd", "mail_io.gd", "proposal_desk.gd", "take_reader.gd", "paper-bay.json", "gnus-rehearsal.json"},
                "native/bridge/node_modules/playwright-core": {"package.json", "index.js"},
            }.items():
                path = root / directory
                path.mkdir(parents=True, exist_ok=True)
                for name in names:
                    if name == "fixtures":
                        (path / name).mkdir(exist_ok=True)
                    else:
                        (path / name).write_text("fixture input", encoding="utf-8")
            local_inputs = stage_project_data()
            for name, data in local_inputs.items():
                (root / name).write_bytes(data)
            wasm = b"synthetic pinned wasm"
            (root / "native/partners/conduit/lkl-nx.wasm").write_bytes(wasm)
            pins_blob = offline.GitBlob("src/games/perspective-break/index.html", 0o100644, "a" * 40, b"<html>pinned</html>")
            board_blob = offline.GitBlob("native/models/boards/perspective-break.js", 0o100644, "b" * 40, b"export default {};\n")
            server_blobs = [offline.GitBlob(name, 0o100644, "c" * 40, f"data:{name}".encode()) for name in local_kit.GIT_OVERLAY_PATHS[2:]]
            fake_blobs = [pins_blob, board_blob, *server_blobs]
            pins = {"reviewPackage": {"componentSHA256": sha(wasm)}, "worldCircuitInputs": [
                {"path": pins_blob.path, "sha256": sha(pins_blob.data)},
                {"path": board_blob.path, "sha256": sha(board_blob.data)},
            ]}
            base = {
                "MANIFEST.json": b'{"schema":"base"}\n',
                "project/floor/room.tscn": b"room",
                "project/floor/http_film.gd": b"http film",
                "project/qa/pipe.gd": b"arcade probe",
                "project/qa/map.gd": b"map tour",
                "project/qa/playback.gd": b"map base script",
                "project/partners/conduit/source-pins.json": json.dumps(pins).encode(),
                "partners/conduit/source-pins.json": json.dumps(pins).encode(),
                "launch/Play.command": b"#!/bin/sh\n",
                "bridge/workspace.cjs": b"bridge",
                "bridge/workspace-protocol.cjs": b"protocol",
                "partners/stean/stean-bridge.js": b"bridge",
                "bridge/package.json": json.dumps({"dependencies": {"playwright-core": "1.66.1"}}).encode(),
                "bridge/package-lock.json": json.dumps({"packages": {"node_modules/playwright-core": {"version": "1.66.1"}}}).encode(),
            }
            (root / "native/bridge/node_modules/playwright-core/package.json").write_text(json.dumps({"name": "playwright-core", "version": "1.66.1"}), encoding="utf-8")
            (root / "native/bridge/node_modules/playwright-core/index.js").write_text("module.exports = {};", encoding="utf-8")
            def build():
                with patch.object(offline, "read_tracked_tree", return_value={}), \
                     patch.object(offline, "build_payload", return_value=(base, {name: 0o644 for name in base}, {})), \
                     patch.object(local_kit, "git_blob", side_effect=fake_blobs):
                    return local_kit.build_local_payload(root, "a" * 40)

            payload, modes, manifest = build()
            self.assertEqual(manifest["gnus_workbench"]["status"], "unavailable")
            self.assertNotIn(local_kit.GNUS_MANIFEST, payload)
            self.assertNotIn("native/project/partners/gnus-rehearsal.json", payload)
            base["partners/gnus/run.py"] = synthetic_gnus(root)
            payload, modes, manifest = build()
            self.assertEqual(manifest["gnus_workbench"]["status"], "verified")
            self.assertEqual(manifest["gnus_workbench"]["manifest_sha256"], sha(payload[local_kit.GNUS_MANIFEST]))
            vendor = [row for row in manifest["files"] if row.get("dependency") == "gnus-workbench"]
            self.assertEqual(len(vendor), 53)
            for row in vendor:
                self.assertEqual(row["sha256"], sha((root / row["path"]).read_bytes()))
                self.assertEqual(payload[row["path"]], (root / row["path"]).read_bytes())
                self.assertNotIn("public_stage", row)
            base[local_kit.GNUS_MANIFEST.removeprefix("native/")] = b"collision"
            with self.assertRaisesRegex(ValueError, "local-only"):
                build()
            self.assertEqual(payload["native/MANIFEST.json"], base["MANIFEST.json"])
            self.assertIn("src/games/perspective-break/index.html", payload)
            self.assertIn("native/models/boards/perspective-break.js", payload)
            self.assertIn("native/bench/stream/fixtures/game-loop.mjpg", payload)
            self.assertIn("native/bridge/node_modules/playwright-core/index.js", payload)
            self.assertNotIn(b"/Users/", payload["native/partners/seat/fixture-selector.json"])
            self.assertEqual(manifest["public_manifest"]["sha256"], sha(base["MANIFEST.json"]))
            rows = {row["path"]: row for row in manifest["files"]}
            for script in ("pipe.gd", "map.gd", "playback.gd"):
                path = "project/qa/" + script
                self.assertEqual(payload["native/" + path], base[path])
                self.assertTrue(rows["native/" + path]["public_stage"])
                self.assertEqual(rows["native/" + path]["sha256"], sha(base[path]))
            self.assertEqual(rows["native/partners/seat/fixture-selector.json"]["redacted_machine_paths"], 1)
            self.assertEqual(rows["native/bridge/node_modules/playwright-core/index.js"]["version"], "1.66.1")

    def test_missing_launcher_checks_block_the_kit_before_reading_local_inputs(self) -> None:
        with patch.object(offline, "read_tracked_tree", return_value={}), \
             patch.object(offline, "build_payload", return_value=({"MANIFEST.json": b"{}"}, {}, {})), \
             patch.object(local_kit, "scan_directory") as scan:
            with self.assertRaisesRegex(ValueError, "native/project/qa/pipe.gd"):
                local_kit.build_local_payload(TEST_ROOT, "a" * 40)
            scan.assert_not_called()

    def test_write_stage_preserves_executable_bit_and_refuses_existing_path(self) -> None:
        with tempfile.TemporaryDirectory(dir=TEST_ROOT) as temp:
            root = Path(temp) / "stage"
            payload = {"native/launch/Play.command": b"#!/bin/sh\nexit 0\n"}
            local_kit.write_stage(root, payload, {"native/launch/Play.command": 0o755})
            self.assertEqual((root / "native/launch/Play.command").stat().st_mode & 0o777, 0o755)
            with self.assertRaises(ValueError):
                local_kit.write_stage(root, payload, {"native/launch/Play.command": 0o755})


if __name__ == "__main__":
    unittest.main()
