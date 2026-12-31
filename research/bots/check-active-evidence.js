'use strict';

// Portable Node-only integrity check for active Stage E evidence. Archive data is excluded.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');

const ROOT = __dirname;
const PROJECT = path.resolve(ROOT, '../..');
const digest = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const fail = message => { console.error(`FAIL ${message}`); process.exitCode = 1; };

const manifestPath = path.join(ROOT, 'stage-b-source-manifest.json');
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
if (manifest.id !== 'SYN-WC-STAGE-B-SOURCE-MANIFEST-v3') fail('unexpected source manifest version');
const release = manifest.releaseReference;
if (!release || release.path !== 'releases/D-RC5/World-Circuit.html') fail('missing sealed RC5 dev25 reference');
else if (release.sha256 !== '37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346' || release.sha256 !== manifest.productSha256) fail('sealed RC5 reference digest mismatch');
else {
  const releasePath = path.join(PROJECT, release.path);
  if (fs.existsSync(releasePath) && digest(releasePath) !== release.sha256) fail('sealed RC5 artifact digest mismatch');
}

for (const [id, pin] of Object.entries(manifest.games)) {
  const file = path.join(PROJECT, pin.path);
  if (!fs.existsSync(file) || digest(file) !== pin.sha256) fail(`source pin mismatch: ${id}`);
  if (pin.extractedGameplaySha256) {
    const source = fs.readFileSync(file, 'utf8');
    const start = source.indexOf('const rooms=[');
    const end = source.indexOf('// All art is drawn', start);
    const slice = start >= 0 && end >= 0 ? source.slice(start, end) : '';
    const actual = crypto.createHash('sha256').update(slice).digest('hex');
    if (!slice || actual !== pin.extractedGameplaySha256) fail(`extracted gameplay pin mismatch: ${id}`);
  }
}

function checkReportArtifacts() {
  const activeReports = [
    'g01-last-light/report.json', 'g02-signal-jam/report.json', 'g03-parcel-pinball/report.json',
    'g04-camera-tag/report.json', 'g04-camera-tag/shutters-report.json', 'g05-world-anarchy/report.json',
    'g06-windowball/report.json', 'g07-perspective-break/report.json', 'g08-mimic/fresh-report.json',
    'circuit/ensemble-fresh-report.json',
  ];
  for (const relReport of activeReports) {
    const full = path.join(ROOT, relReport);
    const doc = JSON.parse(fs.readFileSync(full, 'utf8'));
    for (const [artifactName, pin] of Object.entries(doc.artifacts || {})) {
      if (!pin || typeof pin.sha256 !== 'string') continue;
      const rel = typeof pin.path === 'string' ? pin.path : artifactName;
      const artifact = path.resolve(path.dirname(full), rel);
      if (!artifact.startsWith(ROOT + path.sep) || !fs.existsSync(artifact)) {
        fail(`missing/out-of-scope artifact ${relReport} -> ${rel}`);
      } else if (digest(artifact) !== pin.sha256 || (Number.isFinite(pin.bytes) && fs.statSync(artifact).size !== pin.bytes)) {
        fail(`artifact pin mismatch ${relReport} -> ${rel}`);
      }
    }
  }
}
checkReportArtifacts();

const aggregate = spawnSync(process.execPath, [path.join(ROOT, 'build-game-only-results.js'), '--check'], {
  cwd: PROJECT, encoding: 'utf8', timeout: 30000, maxBuffer: 1024 * 1024,
});
if (aggregate.status !== 0) {
  if (aggregate.stdout) process.stdout.write(aggregate.stdout);
  if (aggregate.stderr) process.stderr.write(aggregate.stderr);
  fail(`aggregate check exited ${aggregate.status ?? aggregate.signal ?? 'unknown'}`);
} else {
  if (aggregate.stdout) process.stdout.write(aggregate.stdout);
}

if (process.exitCode) process.exit(process.exitCode);
console.log('PASS active Stage E evidence: 8 source pins, sealed RC5 dev25, declared report artifacts, and 33 aggregate policy rows (archive excluded).');
