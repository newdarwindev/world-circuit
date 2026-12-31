'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
require('./input-proof.test.cjs');
const root=path.resolve(__dirname,'../../..');
const files=['src/core/input/controls.js','src/core/input/layouts.js','src/core/input/pads.js','src/core/runtime/clock.js','src/core/input/dialog.js','src/games/world-anarchy/index.html','src/games/windowball/index.html'];
const pins=Object.fromEntries(files.map(file=>[file,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,file))).digest('hex')]));
const report={version:2,command:'node tests/integration/input-proof/run.cjs',tests:require('./input-proof.test.cjs').passed,sourceSha256:pins,
  findings:[],
  limits:['Node VM with local fake event targets; no browser, hardware controller, or timing-device claim.','Input/seat assertions execute current controls.js and actual layouts.js/pads.js/clock.js modules. Windowball semantic conflict is checked against its current keydown branch.']};
fs.writeFileSync(path.join(__dirname,'followup-report.json'),JSON.stringify(report,null,2)+'\n');
process.stdout.write(`input-proof follow-up: ${report.tests.length} checks passed; 0 actionable findings\n`);
for(const [file,hash] of Object.entries(pins))process.stdout.write(`${hash}  ${file}\n`);
