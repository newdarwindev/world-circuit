"""Self-tests for ratings.py (Python 3.9 standard library only)."""
import csv
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ratings


REVISION = "a" * 40
ARTISTS = ["owl", "eagle", "fox", "wolf", "bat", "cat", "lion", "tiger",
           "bear", "panda", "otter", "leopard", "frog", "beetle", "ganesha"]


def fixture_key():
    a = [{"code": "A-%02d" % i, "artist": artist,
          "sha256": ("%064x" % (i + 1))} for i, artist in enumerate(ARTISTS)]
    b = [{"code": "B-%02d" % i, "artist": artist,
          "sha256": ("%064x" % (ARTISTS.index(artist) + 1))}
         for i, artist in enumerate(reversed(ARTISTS))]
    return {"schema": ratings.KEY_SCHEMA, "revision": REVISION,
            "assignments": {"A": a, "B": b}}


def fixture_review(key, session, score=4):
    rows = []
    for assignment in key["assignments"][session]:
        rows.append({"code": assignment["code"], "likeness": score, "emotion": score,
                     "gesture": score, "room": score, "composition": score})
    return {"schema": ratings.SCORES_SCHEMA, "revision": REVISION,
            "session": session, "scores": rows}


class RatingValidationTests(unittest.TestCase):
    def setUp(self):
        self.key = fixture_key()
        self.info = ratings.validate_key(self.key)
        self.a = ratings.validate_review(fixture_review(self.key, "A"), self.info, "A input")
        self.b = ratings.validate_review(fixture_review(self.key, "B"), self.info, "B input")

    def test_valid_blind_pair_maps_scores_by_artist(self):
        report = ratings.build_report(self.info, self.a, self.b)
        self.assertEqual(report["outcome"], "threshold_met")
        self.assertEqual(len(report["scores"]), 15)
        self.assertEqual(report["human_identity"], "unknown")
        self.assertEqual(report["owner_signoff"], "unknown")
        self.assertEqual(report["other_approvals"], "unknown")
        self.assertFalse(report["owner_resolution_required"])
        self.assertEqual(report["scores"][0]["artist"], "bat")

    def test_score_difference_is_reported_without_resolving_it(self):
        review = fixture_review(self.key, "B")
        review["scores"][0]["composition"] = 5
        b = ratings.validate_review(review, self.info, "B input")
        report = ratings.build_report(self.info, self.a, b)
        self.assertTrue(report["owner_resolution_required"])
        self.assertEqual(len(report["disagreements"]), 1)
        self.assertEqual(report["owner_signoff"], "unknown")

    def test_below_threshold_is_not_qualified(self):
        review = fixture_review(self.key, "B")
        review["scores"][0]["gesture"] = 3
        b = ratings.validate_review(review, self.info, "B input")
        report = ratings.build_report(self.info, self.a, b)
        self.assertEqual(report["outcome"], "threshold_not_met")
        self.assertEqual(len(report["threshold_failures"]), 1)

    def test_same_session_rejected(self):
        with self.assertRaisesRegex(ratings.ValidationError, "different sessions"):
            ratings.build_report(self.info, self.a, self.a)

    def test_review_revision_must_match_key(self):
        review = fixture_review(self.key, "A")
        review["revision"] = "b" * 40
        with self.assertRaisesRegex(ratings.ValidationError, "does not match"):
            ratings.validate_review(review, self.info, "review")

    def test_boolean_and_non_integer_scores_rejected(self):
        for bad in (True, 4.0, "4", 0, 6):
            review = fixture_review(self.key, "A")
            review["scores"][0]["likeness"] = bad
            with self.subTest(value=bad):
                with self.assertRaisesRegex(ratings.ValidationError, "integer from 1 to 5"):
                    ratings.validate_review(review, self.info, "review")

    def test_missing_duplicate_and_wrong_codes_rejected(self):
        review = fixture_review(self.key, "A")
        review["scores"].pop()
        with self.assertRaisesRegex(ratings.ValidationError, "exactly 15"):
            ratings.validate_review(review, self.info, "review")
        review = fixture_review(self.key, "A")
        review["scores"][1]["code"] = review["scores"][0]["code"]
        with self.assertRaisesRegex(ratings.ValidationError, "duplicates clip code"):
            ratings.validate_review(review, self.info, "review")
        review = fixture_review(self.key, "A")
        review["scores"][0]["code"] = "B-00"
        with self.assertRaisesRegex(ratings.ValidationError, "not assigned"):
            ratings.validate_review(review, self.info, "review")

    def test_mismatched_pair_and_order_rejected(self):
        key = fixture_key()
        key["assignments"]["B"][0]["sha256"] = "f" * 64
        with self.assertRaisesRegex(ratings.ValidationError, "same video hash"):
            ratings.validate_key(key)
        key = fixture_key()
        key["assignments"]["B"] = list(reversed(key["assignments"]["A"]))
        with self.assertRaisesRegex(ratings.ValidationError, "codes must differ"):
            ratings.validate_key(key)

    def test_wrong_order_and_repeated_artist_rejected(self):
        key = fixture_key()
        key["assignments"]["B"] = [dict(row, code="B-%02d" % i)
                                    for i, row in enumerate(key["assignments"]["A"])]
        with self.assertRaisesRegex(ratings.ValidationError, "different clip order"):
            ratings.validate_key(key)
        key = fixture_key()
        key["assignments"]["B"][0]["artist"] = key["assignments"]["B"][1]["artist"]
        with self.assertRaisesRegex(ratings.ValidationError, "duplicate artist"):
            ratings.validate_key(key)

    def test_duplicate_json_keys_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "dup.json"
            path.write_text('{"schema":"one","schema":"two"}', encoding="utf-8")
            with self.assertRaisesRegex(ratings.ValidationError, "duplicate JSON object key"):
                ratings.read_json(path)

    def test_csv_quotes_and_guards_formula_cells(self):
        review = fixture_review(self.key, "A")
        review["scores"][0]["note"] = "  =HYPERLINK(\"https://example.invalid\")"
        a = ratings.validate_review(review, self.info, "A input")
        report = ratings.build_report(self.info, a, self.b)
        rendered = ratings.render_csv(report)
        rows = list(csv.DictReader(rendered.splitlines()))
        owl = next(row for row in rows if row["artist"] == "owl")
        self.assertTrue(owl["A_note"].startswith("'  =HYPERLINK"))
        self.assertIn('"A_note"', rendered)

    def test_output_files_and_no_overwrite(self):
        report = ratings.build_report(self.info, self.a, self.b)
        with tempfile.TemporaryDirectory() as temp:
            out = Path(temp) / "fresh"
            ratings.write_report(out, report)
            self.assertEqual(set(path.name for path in out.iterdir()),
                             {"report.json", "scores.csv", "report.md"})
            saved = json.loads((out / "report.json").read_text(encoding="utf-8"))
            self.assertEqual(saved["outcome"], "threshold_met")
            with self.assertRaisesRegex(ratings.ValidationError, "already exists"):
                ratings.write_report(out, report)

    def test_cli_end_to_end(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            key_path = root / "key.json"
            a_path = root / "a.json"
            b_path = root / "b.json"
            out = root / "report"
            key_path.write_text(json.dumps(self.key), encoding="utf-8")
            a_path.write_text(json.dumps(fixture_review(self.key, "A")), encoding="utf-8")
            b_path.write_text(json.dumps(fixture_review(self.key, "B")), encoding="utf-8")
            command = [sys.executable, "-B", str(Path(ratings.__file__)), str(key_path),
                       str(a_path), str(b_path), "--out", str(out)]
            result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                    universal_newlines=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("threshold_met", result.stdout)
            self.assertTrue((out / "report.json").is_file())


if __name__ == "__main__":
    unittest.main()
