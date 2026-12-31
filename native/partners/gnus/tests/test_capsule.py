from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


HERE = Path(__file__).resolve().parent
RUNNER = HERE.parent / "run.py"
PROOF_ROOT = HERE.parents[2] / "out" / "gnus" / "capsules"
PROOF_ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)


class CapsuleTest(unittest.TestCase):
    def test_real_offline_gnus_contract(self) -> None:
        previous_umask = os.umask(0o077)
        try:
            with tempfile.TemporaryDirectory(prefix=".capsule-test-", dir=PROOF_ROOT) as temp:
                out = Path(temp) / "out"
                process = subprocess.run(
                    [sys.executable, "-B", str(RUNNER), "--out", str(out)],
                    cwd=HERE.parents[2],
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    encoding="utf-8",
                    timeout=45,
                    check=False,
                )
                self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
                payload = json.loads((out / "gnus.json").read_text(encoding="utf-8"))
                self.assertEqual(payload["schema"], "world-circuit.gnus.v1")
                self.assertEqual(payload["provider"], "Gnus Fleet Workbench")
                self.assertFalse(payload["network"])
                self.assertFalse(payload["sending"])
                self.assertEqual(
                    set(payload["ui"]["selectable_ids"]),
                    {
                        "wc-controls",
                        "wc-controls-reply-1",
                        "camera-tag",
                        "camera-tag-reply-1",
                        "director-cut",
                        "director-cut-reply-1",
                    },
                )
                sections = {section["id"]: section for section in payload["sections"]}
                self.assertEqual(len(sections), 7)
                self.assertIn("World Circuit: Quick controls", sections["summary"]["text"])
                self.assertIn("No active work", sections["wc-controls"]["workbench_header"])
                self.assertIn("Tap Space to jump", sections["wc-controls"]["text"])
                self.assertIn("pursuer's cone", sections["camera-tag"]["text"])
                self.assertIn("transport controls", sections["director-cut"]["text"])
                for section in sections.values():
                    self.assertTrue(section["text"])
                    self.assertNotRegex(section["text"], r"(?i)@[a-z0-9.-]+[.]local\b")
                self.assertEqual({path.name for path in out.iterdir()}, {"gnus.json"})
        finally:
            os.umask(previous_umask)


if __name__ == "__main__":
    unittest.main()
