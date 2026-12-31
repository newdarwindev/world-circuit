from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import service  # noqa: E402


class NativeGnusServiceTests(unittest.TestCase):
    def setUp(self) -> None:
        service.OUT_ROOT.mkdir(parents=True, exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(prefix="test-", dir=service.OUT_ROOT)
        self.session = Path(self.temp.name)
        self.excerpts = self.session / "reviewed-excerpts.json"
        self.long_body = "Long reviewed paragraph with every synthetic word preserved. " * 120
        self.excerpts.write_text(json.dumps({
            "schema": service.SCHEMA,
            "threads": [{
                "id": "mail-thread-1", "subject": "Reviewed local excerpt",
                "messages": [
                    {"id": "mail-root-1", "from": "Eagle", "body": "A short reviewed fixture passage.", "read": False},
                    {"id": "mail-reply-1", "from": "Lion", "body": "A fictional reply for testing Gnus actions.", "read": True},
                    {"id": "mail-reply-2", "from": "Eagle", "body": self.long_body, "read": False},
                ],
            }],
        }, ensure_ascii=False), encoding="utf-8")

    def tearDown(self) -> None:
        self.temp.cleanup()

    def command(self, kind: str, message_id: str = "") -> dict:
        request = self.session / "request.json"
        response = self.session / "response.json"
        request.write_text(json.dumps({"kind": kind, "id": message_id}), encoding="utf-8")
        proc = subprocess.run(
            [sys.executable, str(HERE / "service.py"), "--session", str(self.session),
             "--request", str(request), "--response", str(response), "--excerpts", str(self.excerpts)],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            timeout=60, check=False,
        )
        payload = json.loads(response.read_text(encoding="utf-8"))
        self.assertEqual(proc.returncode, 0, payload.get("status"))
        self.assertTrue(payload["ready_for_use"], payload.get("status"))
        return payload

    def test_real_gnus_summary_focus_read_unread_triage_submit_receipts(self) -> None:
        summary = self.command("begin")
        self.assertIn("Reviewed local excerpt", summary["sections"][0]["text"])
        selected = self.command("select", "mail-thread-1")
        self.assertTrue(selected["sections"][1]["item"]["selected"])
        focused = self.command("focus", "mail-thread-1")
        self.assertTrue(focused["sections"][1]["item"]["focused"])
        read = self.command("read", "mail-root-1")
        self.assertIn("A short reviewed fixture passage.", read["sections"][1]["item"]["text"])
        self.assertNotIn("mail-root-1", read["unread_message_ids"])
        reply = self.command("read", "mail-reply-1")
        self.assertIn("A fictional reply for testing Gnus actions.", reply["sections"][1]["item"]["text"])
        long_reply = self.command("read", "mail-reply-2")
        self.assertTrue(long_reply["sections"][1]["item"]["text"].endswith(self.long_body.strip()))
        unread = self.command("unread", "mail-root-1")
        self.assertIn("Reviewed local excerpt", unread["sections"][0]["text"])
        self.assertIn("mail-root-1", unread["unread_message_ids"])
        triage = self.command("triage")
        self.assertIn("Reviewed local excerpt", triage["sections"][1]["text"])
        submitted = self.command("submit", "mail-thread-1")
        self.assertFalse(submitted["sending"])
        self.assertFalse(submitted["network"])
        receipts = self.command("receipts")
        self.assertIn("Local simulated submission", str(receipts["sections"]))
        returned = self.command("return")
        self.assertEqual(returned["action"], "return")

    def test_invalid_ids_and_schema_fail_closed(self) -> None:
        bad_request = self.session / "request.json"
        response = self.session / "response.json"
        bad_request.write_text(json.dumps({"kind": "read", "id": "not-present"}), encoding="utf-8")
        proc = subprocess.run(
            [sys.executable, str(HERE / "service.py"), "--session", str(self.session),
             "--request", str(bad_request), "--response", str(response), "--excerpts", str(self.excerpts)],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30, check=False,
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertFalse(json.loads(response.read_text(encoding="utf-8"))["ready_for_use"])
        self.excerpts.write_text(json.dumps({"schema": "wrong", "threads": []}), encoding="utf-8")
        proc = subprocess.run(
            [sys.executable, str(HERE / "service.py"), "--session", str(self.session),
             "--request", str(bad_request), "--response", str(response), "--excerpts", str(self.excerpts)],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30, check=False,
        )
        self.assertNotEqual(proc.returncode, 0)
        self.assertFalse(json.loads(response.read_text(encoding="utf-8"))["ready_for_use"])


if __name__ == "__main__":
    unittest.main()
