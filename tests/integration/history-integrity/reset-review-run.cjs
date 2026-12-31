'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const tests=require('./history-integrity.test.cjs'),root=path.resolve(__dirname,'../../..');
const files=['dist/dev22/source/src/core/persistence/ledger.js','dist/dev22/source/src/hub/recordings.js','dist/dev22/source/src/core/runtime/schema.js'];
const sourceSha256=Object.fromEntries(files.map(file=>[file,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,file))).digest('hex')]));
const report={version:1,command:'node tests/integration/history-integrity/reset-review-run.cjs',tests:tests.passed,findings:tests.findings,sourceSha256,
  limits:['Offline reentrant localStorage interleaving stands in for two tabs alternating synchronous storage operations; no browser timing claim.','Frozen dev22 archive is immutable and is the only source exercised by this report.']};
fs.writeFileSync(path.join(__dirname,'reset-review-report.json'),JSON.stringify(report,null,2)+'\n');
process.stdout.write(`dev22 reset review: ${tests.passed.length} checks passed; ${tests.findings.length} findings\n`);
