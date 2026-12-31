from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import pack  # noqa: E402
import run  # noqa: E402


class DispatchFixtureTests(unittest.TestCase):
    def test_eight_mode_guides_and_three_synthetic_task_threads(self) -> None:
        fixture = pack.build_fixture()
        ids = [thread["id"] for thread in fixture["threads"]]
        self.assertEqual(ids[:8], [row["id"] for row in pack.GUIDES])
        self.assertEqual(ids[8:], [row["id"] for row in pack.TASKS])
        self.assertEqual(sum(len(thread["messages"]) for thread in fixture["threads"]), 22)
        self.assertTrue(all(message["address"].endswith("@example.invalid") for thread in fixture["threads"] for message in thread["messages"]))
        self.assertIn("physical input", fixture["threads"][-1]["messages"][0]["body"])
        self.assertIn("R18 Amber", fixture["threads"][-2]["messages"][0]["body"])
        self.assertIn("#04 Amber", fixture["threads"][-3]["messages"][0]["body"])

    def test_release_pin_matches_existing_capsule(self) -> None:
        run.verify_vendor()
        self.assertEqual(run.VERSION, "0.7.0-preview.2")
        self.assertEqual(run.REVISION, "e30c1036aaa9271bea6f721703dae860c5f4111a")

    def test_project_dispatch_api_is_present(self) -> None:
        source = run.ROOT / "project" / "partners" / "dispatch.gd"
        pack_file = run.ROOT / "project" / "partners" / "dispatch-pack.json"
        self.assertTrue(source.is_file())
        if pack_file.is_file():
            payload = json.loads(pack_file.read_text(encoding="utf-8"))
            self.assertEqual(payload["schema"], "world-circuit.gnus.dispatch.v1")
            self.assertEqual(payload["ui"]["selectable_ids"], [row["id"] for row in pack.GUIDES])
            self.assertEqual(payload["task_threads"], [row["id"] for row in pack.TASKS])
            self.assertEqual(len(payload["sections"]), 26)
            unread = next(row for row in payload["states"] if row["id"] == "unread")
            self.assertTrue(unread["thread_ids"])
            self.assertEqual(payload["unread_threads"], unread["thread_ids"])
            self.assertEqual(payload["synthetic_messages"], 22)


if __name__ == "__main__":
    unittest.main()
