"""Synthetic, local-only checks for the SQLite reader."""

import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest

from private_library import list_completed, read_take, turn_checksum, write_selected


class PrivateLibraryTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.db_path = Path(self.temp.name) / "synthetic.sqlite3"
        with sqlite3.connect(self.db_path) as db:
            db.execute("CREATE TABLE interviews (ended TEXT, context_json TEXT, interview_json TEXT)")
            db.execute(
                "INSERT INTO interviews VALUES (?, ?, ?)",
                (
                    "2026-01-01T00:00:00Z",
                    json.dumps({"mode": "longer"}),
                    json.dumps({"turns": [
                        {"role": "INTERVIEWER", "text": "Exact question?", "at": 0.25},
                        {"role": "SAMPLE", "text": "Exclude this coaching text", "at": 1.0},
                        {"role": "YOU", "text": "Exact answer.", "at": 2.5},
                        {"role": "OMITTED", "text": "", "at": 2.8},
                        {"role": "ANSWER", "text": "Exclude this sample answer", "at": 3.0},
                    ]}),
                ),
            )
            db.execute(
                "INSERT INTO interviews VALUES (?, ?, ?)",
                (None, json.dumps({"mode": "longer"}), json.dumps({"turns": []})),
            )
            db.execute(
                "INSERT INTO interviews VALUES (?, ?, ?)",
                ("2026-01-01T00:00:01Z", json.dumps({"mode": "other"}), json.dumps({"turns": []})),
            )

    def tearDown(self):
        self.temp.cleanup()

    def test_list_exposes_only_selectable_metadata(self):
        items = list_completed(self.db_path)
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0]["mode"], "longer")
        self.assertNotIn("turn_count", items[0])
        self.assertNotIn("text", items[0])

    def test_selected_take_preserves_only_exact_dialogue_order(self):
        take = read_take(self.db_path, 1)
        self.assertEqual(take["schema"], "wc-private-take/1")
        expected = [
            {"role": "INTERVIEWER", "text": "Exact question?", "ms": 250},
            {"role": "YOU", "text": "Exact answer.", "ms": 2500},
            {"role": "OMITTED", "text": "", "ms": 2800},
        ]
        self.assertEqual(take["turns"], expected)
        self.assertEqual(take["turns_sha256"], turn_checksum(expected))

    def test_cross_language_checksum_fixture_is_stable(self):
        turns = [
            {"role": "INTERVIEWER", "text": "Synthetic exact question?", "ms": 250},
            {"role": "YOU", "text": "Synthetic exact reply.", "ms": 900},
            {"role": "OMITTED", "text": "", "ms": 2500},
        ]
        self.assertEqual(turn_checksum(turns), "f4798e2a781cd9d2c1120cf6df972fbd19fa1aebca011f24c45aef385e0c8eb1")

    def test_question_selection_contains_only_selected_interviewer_turns(self):
        take = read_take(self.db_path, 1, "question")
        self.assertEqual(take["kind"], "question")
        self.assertEqual(take["turns"], [
            {"role": "INTERVIEWER", "text": "Exact question?", "ms": 250},
            {"role": "OMITTED", "text": "", "ms": 2800},
        ])

    def test_export_is_owner_only_and_does_not_return_dialogue(self):
        output = Path(self.temp.name) / "take.json"
        summary = write_selected(self.db_path, 1, "take", output)
        self.assertEqual(set(summary), {"path", "kind", "turn_count", "turns_sha256"})
        self.assertEqual(os.stat(output).st_mode & 0o777, 0o600)
        self.assertEqual(json.loads(output.read_text())["turns_sha256"], summary["turns_sha256"])
        with self.assertRaises(FileExistsError):
            write_selected(self.db_path, 1, "take", output)

    def test_source_extension_uses_owner_selection_without_printing_text(self):
        output_path = Path(self.temp.name) / "selected-take.json"
        script = Path(__file__).with_name("source_extension.py")
        completed = subprocess.run(
            [sys.executable, "-B", str(script), "--db", str(self.db_path), "--kind", "take", "--out", str(output_path)],
            input="1\n", text=True, capture_output=True, check=True,
        )
        self.assertIn("rowid=1 mode=longer", completed.stdout)
        self.assertNotIn("Exact question?", completed.stdout)
        self.assertNotIn("Exact answer.", completed.stdout)
        self.assertEqual(json.loads(output_path.read_text())["turns"][0]["text"], "Exact question?")

    def test_completed_and_mode_filters_fail_closed(self):
        with self.assertRaises(ValueError):
            read_take(self.db_path, 2)
        with self.assertRaises(ValueError):
            read_take(self.db_path, 3)

    def test_database_is_read_only(self):
        with self.assertRaises(sqlite3.OperationalError):
            with sqlite3.connect(f"file:{self.db_path}?mode=ro", uri=True) as db:
                db.execute("DELETE FROM interviews")


if __name__ == "__main__":
    unittest.main()
