from __future__ import annotations

import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from native.partners.observer.verify import verify


def _write_json(path: Path, value: object) -> bytes:
    raw = (json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n").encode()
    path.write_bytes(raw)
    return raw


def make_fixture(root: Path) -> tuple[Path, Path]:
    source_dir = root / "source"
    observer_dir = root / "observer"
    source_dir.mkdir()
    observer_dir.mkdir()
    scenes = ["reveal", "conceal", "answer", "answer", "reveal"]
    counts = [1, 2, 3, 6, 6]
    end_ticks = [133, 242, 328, 456, 639]
    owners = [0, 0, 1, 1, 0]
    points = [0, 0, 0, 125, 125]
    transfers = [0, 0, 1, 1, 1]
    source_rows = []
    observer_rows = []
    for serial in range(1, 6):
        events = [
            {"seq": seq, "tick": (seq - 1) * 30, "scene": "shift", "cue": "signal", "after": "reveal"}
            for seq in range(1, counts[serial - 1] + 1)
        ]
        packet = {
            "schema": "wc-public-relay/1", "version": 1, "serial": serial,
            "mode": "zoo-shift", "seed": 314159, "end_tick": end_ticks[serial - 1],
            "count": counts[serial - 1], "events": events,
        }
        raw = _write_json(source_dir / f"take-{serial:02d}.json", packet)
        (observer_dir / f"take-{serial:02d}.json").write_bytes(raw)
        summary = {
            "serial": serial, "events": counts[serial - 1], "end_tick": end_ticks[serial - 1],
            "scene": scenes[serial - 1], "owner": owners[serial - 1], "points": points[serial - 1],
            "transfers": transfers[serial - 1], "sha256": hashlib.sha256(raw).hexdigest(),
        }
        source_rows.append({**summary, "bytes": len(raw), "at_ms": 2000 + serial * 1000})
        observer_rows.append({**summary, "arrived_ms": 500 + serial * 1000, "shown_ms": 700 + serial * 1000})

    source_names = [f"source case {i}" for i in range(1, 24)]
    source_names[:4] = ["start two seats", "select Signal Jam", "one result in the rehearsal, no durable score", "sent five updates"]
    source = {
        "schema": "wc-public-rehearsal-source/1", "errors": [],
        "checks": [{"case": name, "passed": True} for name in source_names],
        "packets": source_rows,
    }
    global_checks = [
        "room rendered", "read-only room", "live inputs refused", "no parent tick", "duplicate held", "gap held",
        "mid-pass", "recipient view", "read-only round", "transport restart and pause", "independent lens",
        "controlled return to original room",
    ]
    packet_suffixes = [
        "arrived", "bounded event file", "staged", "accepted in order", "exact end tick", "reconstructed scene",
        "reconstructed prop", "reconstructed act", "reconstructed owner", "reconstructed handover_count",
        "reconstructed score", "source cannot write to observer",
    ]
    result_checks = [{"case": name, "passed": True, "observed": {}} for name in global_checks]
    for serial in range(1, 6):
        result_checks.extend({"case": f"{suffix} {serial}", "passed": True, "observed": {}} for suffix in packet_suffixes)
    observer = {
        "schema": "wc-relay-audit/1", "host_before": {"actor": 0, "passes": 0, "scene": "studio", "score": 0, "time": 0.3},
        "host_after": 0, "packets": observer_rows,
    }
    results = {"schema": "wc-studio-checks/1", "errors": [], "checks": result_checks,
               "elapsed_ms": 16000, "renderer": "test", "gpu": "synthetic"}
    _write_json(source_dir / "source.json", source)
    _write_json(observer_dir / "observer.json", observer)
    _write_json(observer_dir / "results.json", results)
    return source_dir, observer_dir


class RelayEvidenceVerifierTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source_dir, self.observer_dir = make_fixture(self.root)

    def tearDown(self):
        self.temp.cleanup()

    def _mutate_json(self, path: Path, fn):
        value = json.loads(path.read_text())
        fn(value)
        path.write_text(json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n")

    def test_complete_synthetic_pair_passes_with_score_only_after(self):
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "PASS", result["errors"])
        self.assertEqual(result["checks"]["packet_count"], 5)
        self.assertEqual(result["checks"]["host_state"]["status"], "score unchanged")

    def test_optional_host_state_fields_and_dictionary_after_are_supported(self):
        path = self.observer_dir / "observer.json"
        self._mutate_json(path, lambda d: d.pop("host_before"))
        self._mutate_json(path, lambda d: d.update({"host_after": {"actor": 0, "passes": 0, "scene": "studio", "score": 0, "time": 9.0}}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "PASS", result["errors"])
        self.assertEqual(result["checks"]["host_state"]["status"], "after only; comparison unavailable")

    def test_missing_packet_fails_closed(self):
        (self.source_dir / "take-03.json").unlink()
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("missing" in error for error in result["errors"]))

    def test_changed_packet_fails_exact_hash_and_pair_comparison(self):
        path = self.observer_dir / "take-02.json"
        path.write_bytes(path.read_bytes() + b" ")
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("bytes differ" in error or "hash mismatch" in error for error in result["errors"]))

    def test_mismatched_summary_state_fails(self):
        self._mutate_json(self.observer_dir / "observer.json", lambda d: d["packets"][2].update({"owner": 0}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("owner mismatch" in error for error in result["errors"]))

    def test_host_score_change_fails(self):
        self._mutate_json(self.observer_dir / "observer.json", lambda d: d.update({"host_after": 1}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertIn("observer: host score changed", result["errors"])

    def test_dictionary_host_state_change_fails(self):
        self._mutate_json(self.observer_dir / "observer.json", lambda d: d.update({
            "host_after": {"actor": 0, "passes": 1, "scene": "studio", "score": 0}
        }))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("host state changed" in error for error in result["errors"]))

    def test_failed_check_or_error_fails(self):
        self._mutate_json(self.observer_dir / "results.json", lambda d: d["checks"][0].update({"passed": False}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("failed" in error for error in result["errors"]))
        self._mutate_json(self.observer_dir / "results.json", lambda d: d.update({"errors": ["synthetic failure"]}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("reported errors" in error for error in result["errors"]))

    def test_serial_order_mismatch_fails(self):
        self._mutate_json(self.source_dir / "source.json", lambda d: d["packets"][0].update({"serial": 2}))
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("serial order mismatch" in error for error in result["errors"]))

    def test_scene_event_count_points_and_transfer_mismatches_fail(self):
        cases = (("scene", "ask"), ("events", 4), ("points", 250), ("transfers", 0))
        for field, value in cases:
            with self.subTest(field=field):
                with tempfile.TemporaryDirectory() as temp:
                    source_dir, observer_dir = make_fixture(Path(temp))
                    self._mutate_json(observer_dir / "observer.json",
                                      lambda d, f=field, v=value: d["packets"][2].update({f: v}))
                    result = verify(source_dir, observer_dir)
                    self.assertEqual(result["status"], "FAIL")
                    self.assertTrue(any(field + " mismatch" in error or "recorded run contract" in error
                                        for error in result["errors"]))

    def test_missing_manifest_fails_closed(self):
        (self.observer_dir / "results.json").unlink()
        result = verify(self.source_dir, self.observer_dir)
        self.assertEqual(result["status"], "FAIL")
        self.assertTrue(any("missing file: results.json" in error for error in result["errors"]))


if __name__ == "__main__":
    unittest.main()
