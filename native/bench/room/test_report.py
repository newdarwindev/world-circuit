import csv
import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

import report


class ReportStatsTests(unittest.TestCase):
    def test_nearest_rank_thresholds_and_approximate_slots(self):
        value = report.stats([10.0, 16.667, 33.334, 50.0])
        self.assertEqual(value["samples"], 4)
        self.assertEqual(value["p50_ms"], 16.667)
        self.assertEqual(value["p95_ms"], 50.0)
        self.assertEqual(value["p99_ms"], 50.0)
        self.assertEqual(value["over_16_667_ms"], 2)
        self.assertEqual(value["over_33_334_ms"], 1)
        self.assertEqual(value["approx_missed_intervals"], 3)

    def test_empty_distribution_is_explicit(self):
        value = report.stats([])
        self.assertEqual(value["samples"], 0)
        self.assertIsNone(value["p50_ms"])
        self.assertEqual(value["approx_missed_intervals"], 0)

    def test_constant_column_has_no_pearson_correlation(self):
        self.assertIsNone(report.pearson([1.0, 2.0], [0.0, 0.0]))


class CliInputTests(unittest.TestCase):
    def make_run(self, root: Path, renderer: str, detail: int, viewport: list[int], intervals: list[int]):
        root.mkdir()
        timing = {
            "schema": "wc-room-timing/1", "target_ms": 16.667, "period": 2.0,
            "warmup": 0.2, "renderer": renderer, "window": [640, 480],
            "workloads": [{
                "workload": "film", "seconds": 2.0, "detail": detail, "low_rigs": detail > 0,
                "viewport": viewport, "post_draw_ms": {"n": len(intervals)},
                "actions": ["show-screen"], "skipped": [], "cue_requests": 0,
                "first_cue": -1, "last_cue": -1, "simultaneous_uploads": 0,
            }],
        }
        (root / "timing.json").write_text(json.dumps(timing), encoding="utf-8")
        (root / "results.json").write_text(json.dumps({"gpu": "Synthetic GPU"}), encoding="utf-8")
        fields = ["case", "post_draw_interval_us", "process_interval_us", *report.UPLOAD_FIELDS,
                  "draw_calls", "primitives"]
        with (root / "timing.csv").open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, fieldnames=fields)
            writer.writeheader()
            for index, interval in enumerate(intervals):
                row = {"case": "film", "post_draw_interval_us": interval,
                       "process_interval_us": interval - 1000, "film_frames": index % 2,
                       "draw_calls": 30 + index, "primitives": 200 + index}
                writer.writerow(row)

    def test_cli_loads_raw_csv_and_flags_unlike_runs(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_run(root / "left", "forward_plus", 0, [640, 360], [10000, 16667, 33334, 50000])
            self.make_run(root / "right", "mobile", 2, [512, 288], [10000, 16667, 33334, 50000])
            result = report.build_report(root / "left", root / "right")
        left = result["runs"]["left"]["workloads"][0]["post_draw_interval"]
        self.assertEqual(left["over_16_667_ms"], 2)
        self.assertEqual(left["over_33_334_ms"], 1)
        self.assertEqual(left["approx_missed_intervals"], 3)
        self.assertEqual(result["comparison"]["metadata_fields_different"], ["renderer"])
        pair = result["comparison"]["matched_workloads"][0]
        self.assertEqual(pair["descriptor_differences"], ["render_detail", "low_rigs", "viewport"])
        association = result["runs"]["left"]["workloads"][0]["same_sample_interval_upload_associations"]
        self.assertIn("film_frames", association)
        self.assertIn("no controlled upload-rate sweep", result["coverage_gaps"][3])

    def test_cli_json_mode_runs_on_synthetic_directories(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_run(root / "left", "forward_plus", 0, [640, 360], [10000, 20000])
            self.make_run(root / "right", "mobile", 2, [512, 288], [10000, 20000])
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                status = report.main([str(root / "left"), str(root / "right"), "--format", "json"])
        self.assertEqual(status, 0)
        parsed = json.loads(output.getvalue())
        self.assertEqual(parsed["schema"], "wc-room-timing-report/1")
        self.assertEqual(parsed["runs"]["left"]["workloads"][0]["post_draw_interval"]["samples"], 2)

    def test_invalid_schema_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "timing.json").write_text('{"schema":"wrong"}', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "expected schema"):
                report.load_run(root)


if __name__ == "__main__":
    unittest.main()
