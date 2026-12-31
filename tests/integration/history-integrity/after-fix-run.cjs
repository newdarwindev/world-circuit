'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const tests=require('./live-retention.test.cjs');
const root=path.resolve(__dirname,'../../..');
const files=['src/hub/recordings.js','src/core/persistence/ledger.js','src/core/runtime/schema.js',
  'dist/dev22/source/src/hub/recordings.js','dist/dev22/source/src/core/persistence/ledger.js'];
const sourceSha256=Object.fromEntries(files.map(file=>[file,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,file))).digest('hex')]));
const report={version:1,command:'node tests/integration/history-integrity/after-fix-run.cjs',tests:tests.passed,
  findingStatus:{id:'HI-01',status:'resolved-in-current-recordings.js',evidence:'unknown same-epoch films are not deleted; only journal-backed rows are pruned, and current film is saved/read back before byte-budget trimming.'},
  sourceSha256,limits:['Offline Node with simulated localStorage and snapshots; no browser or cross-device claims.',
    'Runs current src/hub/recordings.js. Replay schema acceptance is stubbed to isolate retention ordering; the separate frozen dev22 schema checks remain in report.json.']};
fs.writeFileSync(path.join(__dirname,'after-fix-report.json'),JSON.stringify(report,null,2)+'\n');
process.stdout.write(`history-integrity after-fix: ${tests.passed.length} checks passed; HI-01 behavior corrected\n`);
for(const [file,hash] of Object.entries(sourceSha256))process.stdout.write(`${hash}  ${file}\n`);
