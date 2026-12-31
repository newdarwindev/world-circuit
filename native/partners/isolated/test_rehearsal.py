from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("rehearsal.py")
SPEC = importlib.util.spec_from_file_location("isolated_rehearsal", SCRIPT)
assert SPEC and SPEC.loader
rehearsal = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rehearsal)


class RehearsalTests(unittest.TestCase):
    def test_pins_five_public_packet_hashes_and_metrics(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            bundle = Path(temp) / "bundle"
            engine = Path(temp) / "godot"
            engine.write_bytes(b"test engine")
            engine.chmod(0o755)
            hashes = rehearsal.bundle_inputs(engine, bundle)
            self.assertEqual(len(hashes), 16)
            self.assertEqual(
                [hashes[f"evidence/take-{i:02d}.json"] for i in range(1, 6)],
                [
                    "f2df2f0054efeff1e1386ca411a6cd2fe78df954881f6bf8b63ee224a9c05ec2",
                    "4fa63a281e7a9255275f53d420a9021b2ddb94124689a47e37dfc723b399fbb6",
                    "4301f6dad71bad5fb4e118276e143f24564e3ad63f6a9c7792cd472b7582fcca",
                    "bc4695d05b0e85012e54261c697f6edd9a9dee961a1914b75a6bc892e1abc1f3",
                    "e1d57d4f548c4ff713db167694439b0dca7b0ca6e941893a24d52709f5c40863",
                ],
            )
            self.assertEqual(len(list((bundle / "project" / "floor").iterdir())), 5)
            self.assertFalse((bundle / "project" / "floor" / "room.gd").exists())

    def test_refuses_symlink_engine(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            actual = root / "actual"
            actual.write_text("engine", encoding="utf-8")
            actual.chmod(0o755)
            link = root / "engine"
            link.symlink_to(actual)
            with self.assertRaisesRegex(rehearsal.RehearsalError, "engine-not-executable"):
                rehearsal.bundle_inputs(link, root / "bundle")

    def test_metrics_parser_requires_marked_valid_json(self) -> None:
        self.assertIsNone(rehearsal.result_from_output("ISOLATED_RESULT nope"))
        self.assertIsNone(rehearsal.result_from_output('{"status":"PASS"}'))
        self.assertEqual(
            rehearsal.result_from_output('ISOLATED_RESULT {"status":"PASS","duelChecks":29}'),
            {"status": "PASS", "duelChecks": 29},
        )

    def test_proof_has_metrics_and_hashes_but_no_paths(self) -> None:
        report = rehearsal.proof(
            "PASS", {"project/project.godot": "a" * 64}, 0,
            {"status": "PASS", "duelChecks": 29}, [], [],
        )
        serialized = rehearsal.json.dumps(report, sort_keys=True)
        self.assertNotIn("/Users/", serialized)
        self.assertNotIn("/home/", serialized)
        self.assertNotIn("username", serialized)
        self.assertFalse(report["networkUsed"])
        self.assertEqual(report["engineExit"], 0)

    def test_detects_requested_ubuntu_fontconfig_warning(self) -> None:
        self.assertRegex("error while loading shared libraries: libfontconfig.so.1", rehearsal.LIBFONTCONFIG)


if __name__ == "__main__":
    unittest.main()
