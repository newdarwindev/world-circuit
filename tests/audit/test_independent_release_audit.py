"""Small stdlib negative probes for independent_release_audit.py."""
import tempfile
import unittest
from pathlib import Path

from independent_release_audit import Audit, checksum


def replay_fixture():
    terminal = {"modeId": "portal-arcade", "modeVersion": "v1", "entryId": "e-a-1",
                "runId": "r-a-2", "resultId": "result-r-a-2", "route": "standalone",
                "outcome": "win", "score": [1, 0], "assist": "standard", "qualifying": True, "assisted": False, "tick": 3}
    pins = {"v": 1, "build": "fixture", "rulesDigest": "0" * 64,
            "modeId": terminal["modeId"], "modeVersion": "v1", "hz": 60, "rng": "lcg32-v1"}
    attempt = {k: terminal[k] for k in ("modeId", "modeVersion", "entryId", "runId", "resultId", "route")}
    event = {"tick": 3, "order": 1, "body": {"type": "finished", "resultId": terminal["resultId"], "outcome": "win"}}
    state0, state1 = {"score": 0}, {"score": 1}
    result = {k: terminal[k] for k in ("modeId", "modeVersion", "entryId", "runId", "resultId", "outcome", "score", "assist", "qualifying", "tick")}
    setup = {"terminals": [{"tick": 3, "score": [1, 0], "outcome": "win", "assisted": False}]}
    events = [event]
    checkpoints = [
        {"tick": 0, "frame": 1, "state": state0, "eventOffset": 0,
         "stateChecksum": checksum(state0), "eventChecksum": checksum([])},
        {"tick": 3, "frame": 4, "state": state1, "eventOffset": 1,
         "stateChecksum": checksum(state1), "eventChecksum": checksum(events)},
    ]
    record = {"v": 1, "pins": pins, "attempt": attempt, "setup": setup, "inputs": [],
              "events": events, "results": [result], "checkpoints": checkpoints, "endTick": 3}
    record["checksum"] = checksum(record)
    track = {"pins": pins, "attempt": attempt, "setup": setup, "actions": [], "events": events,
             "checkpoints": [{k: cp[k] for k in ("tick", "stateChecksum", "eventChecksum")} for cp in checkpoints],
             "digest": record["checksum"]}
    return terminal, record, track


class AuditProbes(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.audit = Audit(self.root, False)

    def tearDown(self):
        self.temp.cleanup()

    def test_valid_complete_record_passes(self):
        terminal, record, track = replay_fixture()
        path = self.root / "portal-arcade-record.json"
        path.touch()
        self.audit.inspect_record(path, record, track, terminal)
        self.assertFalse([x for x in self.audit.findings if x["severity"] == "FAIL"])

    def test_assist_mismatch_fails_even_with_valid_digest(self):
        for assist in ("assisted", "scripted", None):
            with self.subTest(assist=assist):
                terminal, record, track = replay_fixture()
                record["results"][0]["assist"] = assist
                del record["checksum"]
                track["digest"] = record["checksum"] = checksum(record)
                audit = Audit(self.root, False)
                audit.inspect_record(self.root / "case.json", record, track, terminal)
                self.assertTrue(any("assist" in x["message"] for x in audit.findings))
                self.assertFalse(any("checksum" in x["message"] for x in audit.findings))

    def test_tampered_record_body_fails_full_digest(self):
        terminal, record, track = replay_fixture()
        record["inputs"].append({"tick": 1, "seat": 0, "action": {"type": "left"}})
        path = self.root / "portal-arcade-record.json"
        path.touch()
        self.audit.inspect_record(path, record, track, terminal)
        self.assertTrue(any("whole-record checksum mismatch" in x["message"] for x in self.audit.findings))

    def test_tampered_state_fails_checkpoint_hash(self):
        terminal, record, track = replay_fixture()
        record["checkpoints"][1]["state"]["score"] = 2
        path = self.root / "portal-arcade-record.json"
        path.touch()
        self.audit.inspect_record(path, record, track, terminal)
        self.assertTrue(any("state checksum mismatch" in x["message"] for x in self.audit.findings))

    def test_watch_progression_mutation_fails(self):
        terminal, _, _ = replay_fixture()
        before = {"history": [terminal], "profileRevision": 1, "badges": ["portal-arcade"],
                  "cosmetics": [], "resultCount": 0, "durableWrites": 0}
        after = dict(before, profileRevision=2)
        self.audit.stage = "B"
        report = {"status": "INCOMPLETE", "app_sha256": "unused", "modes": [],
                  "playback": [{"mode": "portal-arcade", "observed": {"status": "matched", "checks": 2},
                                "before_watch": before, "after_watch": after}]}
        path = self.root / "journey.json"
        self.audit.inspect_journey(path, report, "unused")
        self.assertTrue(any("watch changed saved progression" in x["message"] for x in self.audit.findings))

    def test_unchanged_watch_snapshot_has_no_award_finding(self):
        terminal, _, _ = replay_fixture()
        proof = {"history": [terminal], "profileRevision": 1, "badges": ["portal-arcade"],
                 "cosmetics": [], "resultCount": 0, "durableWrites": 0}
        self.audit.stage = "B"
        report = {"status": "INCOMPLETE", "app_sha256": "unused", "modes": [],
                  "playback": [{"mode": "portal-arcade", "observed": {"status": "matched", "checks": 2},
                                "before_watch": proof, "after_watch": dict(proof)}]}
        self.audit.inspect_journey(self.root / "journey.json", report, "unused")
        self.assertFalse(any("watch changed saved progression" in x["message"] for x in self.audit.findings))


if __name__ == "__main__":
    unittest.main()
