'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const result=require('./history-integrity.test.cjs');
const root=path.resolve(__dirname,'../../..');
const files=['dist/dev22/World-Circuit.html','dist/dev22/source/src/core/persistence/ledger.js',
  'dist/dev22/source/src/hub/recordings.js','dist/dev22/source/src/core/runtime/schema.js',
  'private/text/13-ND-WC01-Gameplay-Review.txt','docs/contracts/Integration.md'];
const sourceSha256=Object.fromEntries(files.map(file=>[file,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,file))).digest('hex')]));
const report={version:1,command:'node tests/integration/history-integrity/run.cjs',tests:result.passed,findings:result.findings,sourceSha256,
  limits:['Offline Node only; simulated localStorage and two independent ledger instances. No browser or real cross-device claims.',
    'Film harness executes frozen recordings.js and ledger.js; replay validation is stubbed only in the film retention race fixture so the test isolates keepClip storage ordering.',
    'Replay setup and terminal identity tests execute frozen dev22 schema.js directly.']};
fs.writeFileSync(path.join(__dirname,'report.json'),JSON.stringify(report,null,2)+'\n');
process.stdout.write(`history-integrity: ${result.passed.length} checks passed; ${result.findings.length} actionable finding\n`);
for(const [file,hash] of Object.entries(sourceSha256))process.stdout.write(`${hash}  ${file}\n`);
