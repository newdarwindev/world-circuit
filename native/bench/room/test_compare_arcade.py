import contextlib
import csv
import io
import json
import tempfile
import unittest
from pathlib import Path

import compare_arcade as arcade


class ArcadeEvidenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.name = "arc-time-04"
        cls.profile = arcade.PROFILES[cls.name]
        cls.inputs = arcade.read_inputs(arcade.ARCHIVE / cls.name)

    def test_strict_integer_thresholds_and_rank(self):
        values = [33335, 16667, 16668, 33334]
        self.assertEqual(arcade.stats(values), {
            "samples": 4, "p50_ms": 16.668, "p95_ms": 33.335, "p99_ms": 33.335,
            "over_16_667_ms": 3, "over_33_334_ms": 1,
        })
        self.assertEqual(arcade.stats(values, legacy=True)["p50_ms"], 33.334)
        self.assertIsNone(arcade.stats([])["p50_ms"])
        self.assertEqual(arcade.stats([1000])["p99_ms"], 1)

    def test_archived_evidence_matches_byte_for_byte(self):
        stdout, stderr = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            arcade.main(["--check"])
        self.assertIn("12 windows", stdout.getvalue())
        self.assertIn("opened=false", stderr.getvalue())

    def test_archived_counter_boundaries_and_corrected_percentile(self):
        result = arcade.analyze(self.inputs, self.profile, legacy=True)
        room, browser, board = result["cases"]
        self.assertEqual(room["observations"], 901)
        self.assertEqual(room["post_draw_interval_ms"]["samples"], 900)
        self.assertEqual(browser["post_draw_interval_ms"]["p95_ms"], 19.955)
        self.assertEqual(browser["post_draw_interval_ms"]["over_16_667_ms"], 436)
        self.assertEqual(browser["receipt_observations"], 863)
        self.assertEqual(browser["receipts_after_last_process_sample"], 1)
        self.assertEqual(browser["browser_receiver_observed_interval_ms"]["samples"], 862)
        self.assertEqual(board["views_after_last_process_sample"], 1)
        self.assertEqual(board["observed_jpeg_bytes"], 92787675)
        self.assertEqual(board["discarded_pictures"], 14)

    def test_new_capture_requires_quality_and_corrected_ranks(self):
        data = json.loads(self.inputs["arcade-cadence.json"])
        qa = json.loads(self.inputs["results.json"])
        desk = next(c for c in qa["checks"] if c["case"] == "projection source desk opened")
        desk["observed"] = {"panel": "screen-room", "source_active": False}
        inputs = {**self.inputs, "results.json": json.dumps(qa)}
        corrected = arcade.analyze(self.inputs, self.profile, legacy=True)
        data.update(percentile_method="nearest-rank", lite=False)
        inputs["arcade-cadence.json"] = json.dumps(data)
        with self.assertRaisesRegex(ValueError, "post_draw_interval_ms"):
            arcade.analyze(inputs, self.profile, legacy=False)
        for case, report in zip(data["projection_cases"], corrected["cases"]):
            for key in case:
                if key.endswith("_ms"):
                    case[key] = report[key]
        inputs["arcade-cadence.json"] = json.dumps(data)
        fresh = arcade.analyze(inputs, self.profile, legacy=False)
        self.assertEqual(fresh["cases"], corrected["cases"])
        data["lite"] = True
        inputs["arcade-cadence.json"] = json.dumps(data)
        with self.assertRaisesRegex(ValueError, "quality"):
            arcade.analyze(inputs, self.profile, legacy=False)

    def test_reject_inconsistent_json(self):
        for key, value in (
            ("samples", 2), ("discarded_pictures", -1), ("displayed_jpeg_bytes", 111),
            ("duration_s", 5), ("decode_worker", False), ("browser_frames_received", 990),
            ("timing_threshold_failures", {}), ("publish_ms", {}), ("textures", {}),
        ):
            with self.subTest(field=key):
                data = json.loads(self.inputs["arcade-cadence.json"])
                data["projection_cases"][1][key] = value
                with self.assertRaises(ValueError):
                    arcade.analyze({**self.inputs, "arcade-cadence.json": json.dumps(data)},
                                   self.profile, legacy=True)
        with self.assertRaisesRegex(ValueError, "QA checks"):
            qa = json.loads(self.inputs["results.json"])
            qa["checks"][0]["passed"] = False
            arcade.analyze({**self.inputs, "results.json": json.dumps(qa)}, self.profile, legacy=True)
        with self.assertRaisesRegex(ValueError, "metadata"):
            arcade.analyze(self.inputs, arcade.PROFILES["arc-time-06"], legacy=True)

    def test_reject_bad_rows_even_if_summary_would_be_unchanged(self):
        lines = self.inputs["arcade-cadence.csv"].decode().splitlines()
        index = next(i for i, line in enumerate(lines) if line.startswith(arcade.BROWSER + ","))
        for key, value in (
            ("wall_is_browser", "false"), ("device_is_native_board", "true"),
            ("projection_path_ok", "false"), ("sample", "2"), ("game_tick", "-1"),
            ("game_phase", "watch"), ("post_draw_interval_us", "16667"),
            ("browser_received_delta", "1"), ("decode_us", "0"), ("post_draw_usec", "1"),
        ):
            with self.subTest(field=key):
                row = next(csv.reader([lines[index]]))
                row[arcade.FIELDS.index(key)] = value
                changed = lines.copy()
                changed[index] = ",".join(row)
                with self.assertRaises(ValueError):
                    arcade.analyze({**self.inputs, "arcade-cadence.csv": "\n".join(changed).encode()},
                                   self.profile, legacy=True)

    def test_unrecognized_legacy_copy_fails_without_partial_output(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp) / self.name
            folder.mkdir()
            for key, value in self.inputs.items():
                (folder / key).write_bytes(value)
            self.assertEqual(arcade.read_inputs(folder), self.inputs)
            (folder / "results.json").write_bytes(self.inputs["results.json"] + b"\n")
            stdout, stderr = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
                with self.assertRaises(SystemExit) as failure:
                    arcade.main([temp])
            self.assertEqual(failure.exception.code, 1)
            self.assertEqual(stdout.getvalue(), "")
            self.assertIn("unrecognized legacy", stderr.getvalue())

    def test_reject_ambiguous_json(self):
        for raw in ('{"a":1,"a":2}', '{"n":NaN}'):
            with self.assertRaises(ValueError):
                arcade.read_json(raw)


if __name__ == "__main__":
    unittest.main()
