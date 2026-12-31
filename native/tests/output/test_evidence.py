"""Independent negative checks for high-level release claims."""
import csv
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/"tools"))
import check_evidence


class TimingEvidence(unittest.TestCase):
    def test_qualified_claim_must_follow_actual_intervals(self):
        source = ROOT/"handoff/Evidence/Timing"
        with (source/"frames.csv").open() as stream:
            reader = csv.DictReader(stream)
            records = list(reader)
            names = reader.fieldnames
        row = records[0]
        self.assertEqual(row["strict_outcome"],"FAIL")
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)/"Timing"
            one = Path(row["run"])/row["desktop"]
            (folder/one).mkdir(parents=True)
            for file in ("manifest.json",row["workload"]+".csv"):
                (folder/one/file).write_bytes((source/one/file).read_bytes())
            for field, replacement, expected in [
                ("strict_outcome","PASS","frame qualification"),
                ("p99_ms","16.667","p99"),
                ("over_16_667ms","0","over-budget count"),
                ("samples","0","sample count"),
            ]:
                with self.subTest(field=field):
                    with (folder/"frames.csv").open("w", newline="") as stream:
                        writer = csv.DictWriter(stream,fieldnames=names)
                        writer.writeheader()
                        writer.writerow({**row,field:replacement})
                    with self.assertRaisesRegex(ValueError, expected):
                        check_evidence.timing(Path(work))


if __name__ == "__main__":
    unittest.main()
