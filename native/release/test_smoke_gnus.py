"""Synthetic tests. The real stage probe is an explicit, separate CLI invocation."""
from __future__ import annotations

import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import smoke_gnus as probe

REVISION = "a" * 40
LOCAL_DATA = {
    "schema": probe.local_kit.SCHEMA, "revision": REVISION,
    "gnus_workbench": {"present": True, "status": "verified", "local_only": True,
                       "version": probe.local_kit.GNUS_VERSION, "files": 53,
                       "manifest_sha256": probe.local_kit.digest(b"vendor")},
}
THREADS = [
    {"id": f"test-{i}", "subject": f"Thread {i}", "messages": [
        {"id": f"test-{i}-{j}", "from": "Bear", "body": f"Fixture body {i} line {j}."}
        for j in range(count)
    ]} for i, count in enumerate((1, 3, 1))
]
EXPECTED = {t["id"]: [m["id"] for m in t["messages"]] for t in THREADS}


def write_stage(stage: Path) -> dict:
    payload = dict.fromkeys(probe.PINS, b"synthetic code")
    payload[probe.FIXTURE] = json.dumps({"threads": THREADS}).encode()
    payload[probe.PUBLIC] = json.dumps({"revision": REVISION}).encode()
    rows = []
    for name, data in payload.items():
        path = stage / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        path.chmod(0o600)
        rows.append({"path": name, "size": len(data), "mode": "0600", "sha256": probe.local_kit.digest(data)})
    public = {"path": probe.PUBLIC, "sha256": probe.local_kit.digest(payload[probe.PUBLIC])}
    (stage / probe.LOCAL).write_text(json.dumps({**LOCAL_DATA, "files": rows, "public_manifest": public}))
    return {name: probe.local_kit.digest(payload[name]) for name in probe.PINS}


class GnusSmokeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.stage = Path(tmp.name) / "staged kit"
        self.pins = write_stage(self.stage)
        self.vendor = {probe.local_kit.GNUS_MANIFEST: (b"vendor", 0o600)}
        self.vendor.update({f"{probe.local_kit.GNUS_VENDOR}/native/part-{i}.el": (b"x", 0o600)
                            for i in range(52)})
        self.calls = []
        self.fault = None

    def test_inventory_rejects_tampering_links_and_extra_files(self):
        self.assertEqual(probe.inventory(self.stage)["revision"], REVISION)
        path = self.stage / probe.FIXTURE
        extra = self.stage / "log"
        extra.touch()
        with self.assertRaises(ValueError):
            probe.inventory(self.stage)
        extra.unlink()
        data = path.read_bytes()
        path.write_bytes(b"X" * len(data))
        with self.assertRaises(ValueError):
            probe.inventory(self.stage)
        path.unlink()
        extra.write_bytes(data)
        path.symlink_to(extra)
        with self.assertRaises(ValueError):
            probe.inventory(self.stage)

    def test_mac_inventory_and_local_manifest_must_match(self):
        (self.stage / probe.mac_archive.MANIFEST_NAME).touch()
        local = self.stage / probe.LOCAL
        outer = {"revision": REVISION, "local_stage_manifest": {"sha256": probe.local_kit.digest(local.read_bytes())}}
        files = [*self.pins, probe.PUBLIC, probe.LOCAL, "Play.command", "native/Engine/Godot.app/test"]
        with patch.object(probe.mac_archive, "load_inventory", return_value=(outer, files)) as verify:
            self.assertEqual(probe.inventory(self.stage)["revision"], REVISION)
            verify.assert_called_once_with(self.stage)
            outer["revision"] = "b" * 40
            with self.assertRaises(ValueError):
                probe.inventory(self.stage)

    def test_self_consistent_stage_cannot_replace_pinned_code_or_fixture(self):
        manifest = probe.inventory(self.stage)
        for name in self.pins:
            pins = {**self.pins, name: probe.PINS[name]}
            with self.subTest(name=name), patch.object(probe, "PINS", pins), \
                    patch.object(probe.local_kit, "gnus_files") as vendor:
                with self.assertRaisesRegex(ValueError, "unrecognized rehearsal source"):
                    probe.prepare(self.stage, self.stage.parent, manifest)
                vendor.assert_not_called()

    def test_missing_sandbox_or_vendor_never_runs_the_service(self):
        with patch.object(probe.subprocess, "run") as run, patch.object(probe.sys, "platform", "darwin"):
            with patch.object(probe.os, "access", return_value=False), self.assertRaises(ValueError):
                probe.smoke(self.stage)
            with patch.object(probe.os, "access", return_value=True), patch.object(probe, "PINS", self.pins):
                with self.assertRaisesRegex(ValueError, "unverified vendor"):
                    probe.smoke(self.stage)
            run.assert_not_called()

    def fake_service(self, cmd, **kwargs):
        self.assertEqual(cmd[:3], ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)"])
        session = kwargs["cwd"]
        self.assertEqual(kwargs["env"]["HOME"], str(session))
        self.assertNotIn("WC_GNUS_EXCERPTS", kwargs["env"])
        self.assertEqual(kwargs["stderr"], subprocess.DEVNULL)
        self.assertEqual(kwargs["stdout"], subprocess.DEVNULL)
        self.assertTrue(kwargs["check"])
        scratch = session.parents[3]
        self.assertNotEqual(scratch, self.stage)
        self.assertIn(str(scratch / probe.GNUS / "service.py"), cmd)
        self.assertEqual(cmd[-2:], ["--excerpts", str(scratch / probe.FIXTURE)])
        self.assertTrue((scratch / probe.local_kit.GNUS_MANIFEST).is_file())
        request = json.loads((session / "request.json").read_bytes())
        action, target = request["kind"], request["id"]
        self.calls.append((action, session))
        if action == "select":
            self.thread = next(t for t in THREADS if t["id"] == target)
        if action == "begin":
            self.unread = [m for ids in EXPECTED.values() for m in ids]
        sections = [{"kind": "summary", "text": "Synthetic overview"}]
        data = {
            "schema": "wc.gnus.service/1", "ready_for_use": True, "offline": True,
            "network": False, "sending": False, "action": action, "selected": target,
            "runtime": "GNU Emacs 31.1 · Gnus -Q", "sections": sections,
            "threads": [{"id": tid, "message_ids": list(ids)} for tid, ids in EXPECTED.items()],
            "unread_message_ids": self.unread,
        }
        if action != "begin":
            tid = self.thread["id"]
            receipt = {"id": "receipt-1", "thread_id": tid,
                       "from": "Lion", "workbench_header": "Header", "message_id": "local-receipt",
                       "subject": "Local simulated submission: " + self.thread["subject"],
                       "text": "No message was sent or delivered."}
        if action == "select":
            sections.append({"kind": "focus", "item": {"id": tid, "selected": True}})
        if action == "read":
            self.unread.remove(target)
            message = next(m for m in self.thread["messages"] if m["id"] == target)
            sections.append({"kind": "article", "item": {
                **message, "thread_id": tid, "message_id": "local-" + target,
                "workbench_header": "Header", "text": message["body"],
            }})
        if action == "submit":
            next(t for t in data["threads"] if t["id"] == tid)["message_ids"].append(receipt["id"])
        if action == "receipts":
            if self.fault == "stale":
                receipt["message_id"] = "local-" + EXPECTED[tid][0]
            sections.append({"kind": "receipts", "items": [receipt]})
        if action == "return":
            state = {"view": "summary", "selected": tid, "read": dict.fromkeys(EXPECTED[tid], True),
                     "receipts": [receipt]}
            if self.fault == "state":
                state["view"] = "receipts"
            (session / "state.json").write_text(json.dumps(state))
        if self.fault == action:
            if action == "read":
                sections[-1]["item"]["text"] = "Incomplete article"
            elif action == "receipts":
                receipt["id"] = "receipt-99"
            elif action == "submit":
                data["threads"][0]["message_ids"] = list(EXPECTED["test-0"])
            elif action == "return":
                sections.clear()
            else:
                data["sending"] = True
        (session / "response.json").write_text(json.dumps(data))

    def smoke(self):
        with patch.object(probe.sys, "platform", "darwin"), patch.object(probe.os, "access", return_value=True), \
                patch.object(probe, "PINS", self.pins), patch.object(probe.local_kit, "gnus_files", return_value=self.vendor), \
                patch.object(probe.subprocess, "run", side_effect=self.fake_service):
            return probe.smoke(self.stage)

    def test_all_exercises_run_separately_and_leave_kit_unchanged(self):
        before = probe.inventory(self.stage)
        report = self.smoke()
        self.assertEqual(report["status"], "PASS")
        self.assertEqual((report["articles"], report["receipts"], report["returned"]), (5, 3, 3))
        self.assertNotIn("Fixture body", json.dumps(report))
        self.assertEqual(len(self.calls), 20)
        self.assertEqual(len({session for _, session in self.calls}), 3)
        self.assertTrue(all(not session.exists() for _, session in self.calls))
        self.assertEqual(probe.inventory(self.stage), before)

    def test_false_successes_are_rejected(self):
        for self.fault in ("begin", "read", "submit", "receipts", "stale", "return", "state"):
            with self.subTest(fault=self.fault), self.assertRaises(ValueError):
                self.smoke()

    def test_cli_suppresses_failure_details(self):
        with patch.object(probe, "smoke", side_effect=ValueError("sensitive details")), \
                patch("sys.stderr", new_callable=io.StringIO) as errors, \
                patch("sys.stdout", new_callable=io.StringIO) as output:
            self.assertEqual(probe.main(["--stage", str(self.stage)]), 2)
            self.assertNotIn("sensitive details", errors.getvalue())
            self.assertEqual(output.getvalue(), "")


if __name__ == "__main__":
    unittest.main()
