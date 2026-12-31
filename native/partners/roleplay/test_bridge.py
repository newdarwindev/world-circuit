from __future__ import annotations

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
BRIDGE = HERE / "bridge.py"
RESOURCES = Path(Path.home() / "Applications/Roleplay Desk.app/Contents/Resources")
PROOF = HERE.parents[1] / "evidence" / "roleplay-proof"


class IntegrationTests(unittest.TestCase):
    def test_installed_api_emits_isolated_bundle(self):
        PROOF.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="roleplay-", dir=PROOF) as temp:
            out = Path(temp)
            result = subprocess.run(
                [sys.executable, "-B", str(BRIDGE), "--resources", str(RESOURCES), "--out", str(out / "fresh")],
                check=False,
                capture_output=True,
                text=True,
                env={**os.environ, "PYTHONDONTWRITEBYTECODE":"1"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            manifest = json.loads((out / "fresh/manifest.json").read_text())
            html = (out / "fresh/index.html").read_text()
            self.assertEqual(manifest["schema"], "wc-roleplay-coach/1")
            self.assertEqual(manifest["scenario"], {"id":"ai-system-design","revision":1})
            self.assertEqual(manifest["prompt_count"], 12)
            self.assertIn("window.WCRoleplay", html)
            self.assertIn("Continuity Booth", html)
            self.assertIn("A support assistant must cite the current manual", html)
            self.assertIn("no Roleplay Desk source bundled", manifest["source"]["distribution"])
            self.assertFalse((out / "fresh/scenarios.sqlite3").exists())
            for forbidden in ("fetch(", "XMLHttpRequest", "WebSocket", "localStorage", "navigator.mediaDevices"):
                self.assertNotIn(forbidden, html)
            self.assert_web_api(out / "fresh/index.html")

    def assert_web_api(self, html_path: Path):
        node = shutil.which("node")
        if not node:
            self.skipTest("Node.js is unavailable; bridge API behavior not executed")
        harness = r'''const fs=require('fs'),vm=require('vm'),assert=require('assert');
const html=fs.readFileSync(process.argv[1],'utf8');
const data=html.match(/<script id="scenario-data" type="application\/json">([\s\S]*?)<\/script>/)[1];
const scripts=[...html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/g)];
const code=scripts[scripts.length-1][1];
class E { constructor(){this.textContent='';this.hidden=false;this.disabled=false;this.children=[];this.onclick=null;this.className='';this.dataset={};this.classList={toggle:()=>{}};} append(x){this.children.push(x)} replaceChildren(...xs){this.children=xs} }
const ids={}; for(const id of ['scenario-data','steps','position','topic','prompt','notes','checklist','back','next','reveal','reset','status']) ids[id]=new E();
ids['scenario-data'].textContent=data;
let events=0; const window={dispatchEvent:()=>{events++}};
const document={getElementById:id=>ids[id],createElement:()=>new E()};
class CustomEvent {constructor(type,options){this.type=type;this.detail=options.detail}}
vm.runInNewContext(code,{window,document,CustomEvent});
let s=window.WCRoleplay.getState(); assert.equal(s.schema,'wc-roleplay-coach/1'); assert.equal(s.total,12); assert.equal(s.index,0); assert.equal(s.answerVisible,false);
s=window.WCRoleplay.command('next'); assert.equal(s.index,1); assert.equal(s.answerVisible,false);
s=window.WCRoleplay.command('reveal'); assert.equal(s.answerVisible,true); assert.ok(s.answer.length>10);
s=window.WCRoleplay.command('previous'); assert.equal(s.index,0); assert.equal(s.answerVisible,false);
s=window.WCRoleplay.command('reset'); assert.equal(s.index,0); assert.equal(s.complete,false);
assert.equal(window.WCRoleplay.command('inject arbitrary data'),null); assert.ok(events>=5);
console.log('wc-roleplay-coach/1 API passed: 12 prompts, navigation, reveal, reset, state events');'''
        result = subprocess.run(
            [node, "-e", harness, str(html_path)],
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("API passed", result.stdout)

    def test_pin_rejects_changed_dependency(self):
        PROOF.mkdir(mode=0o700, parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="roleplay-bad-", dir=PROOF) as temp:
            root = Path(temp) / "Resources"
            (root / "src").mkdir(parents=True)
            (root / "mock/practice").mkdir(parents=True)
            (root / "VERSION").write_text("1.2.0\n")
            (root / "REVISION").write_text("3a103b38ba852b1b9ed9b86434d7bf3fb85b02b2\n")
            (root / "src/practice_library.py").write_text("# changed dependency\n")
            (root / "mock/practice/ai-system-design.json").write_text("{}\n")
            result = subprocess.run(
                [sys.executable, "-B", str(BRIDGE), "--resources", str(root), "--out", str(Path(temp)/"out")],
                check=False,
                capture_output=True,
                text=True,
                env={**os.environ, "PYTHONDONTWRITEBYTECODE":"1"},
            )
            self.assertEqual(result.returncode, 2)
            self.assertIn("content pins", result.stderr)
            self.assertFalse((Path(temp)/"out/index.html").exists())


if __name__ == "__main__":
    unittest.main()
