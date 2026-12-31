'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const HERE = __dirname;
const ROOT = path.resolve(HERE, '../../..');
const sha = p => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
const report = JSON.parse(fs.readFileSync(path.join(HERE, 'report.json'), 'utf8'));
function rows(name) {
  return fs.readFileSync(path.join(HERE, name), 'utf8').trimEnd().split('\n').slice(1).map(line => line.split(','));
}

test('pinned source and prior parity remain the study inputs', () => {
  assert.equal(sha(path.join(ROOT, 'src/games/director-cut/index.html')), report.inputs.sourceSha256);
  assert.equal(sha(path.join(ROOT, 'research/bots/g08-mimic/port.js')), report.inputs.adapterSha256);
  assert.equal(sha(path.join(ROOT, 'research/bots/g08-mimic/policies.js')), report.inputs.policiesSha256);
  assert.equal(sha(path.join(ROOT, 'tests/integration/mimic-parity/report-v2.json')), report.inputs.priorParitySha256);
  assert.equal(sha(path.join(ROOT, 'research/bots/g08-mimic/fresh-parity-fixtures.json')), report.inputs.fixtureSha256);
  assert.equal(report.parity.verifiedEpisodes, 20);
  assert.equal(report.parity.fixtureSteps, 820);
});

test('held-out episodes are paired, distinct per seed, and legal', () => {
  const data = rows('evaluation.csv');
  assert.equal(data.length, 3000);
  for (let run = 0; run < 5; run++) {
    const group = data.filter(r => Number(r[0]) === run);
    const byPolicy = Object.fromEntries(['memory_script', 'uniform_legal', 'tabular_q'].map(p => [p, group.filter(r => r[1] === p)]));
    for (const p of Object.keys(byPolicy)) {
      assert.equal(byPolicy[p].length, 200);
      assert.equal(new Set(byPolicy[p].map(r => r[2])).size, 200);
      assert.ok(byPolicy[p].every(r => Number(r[11]) === 0));
      const familyCounts = new Map();
      for (const r of byPolicy[p]) familyCounts.set(r[3], (familyCounts.get(r[3]) || 0) + 1);
      assert.equal(familyCounts.size, 24);
      assert.ok([...familyCounts.values()].every(n => n === 8 || n === 9));
    }
    assert.deepEqual(byPolicy.memory_script.map(r => r[2]).sort(), byPolicy.uniform_legal.map(r => r[2]).sort());
    assert.deepEqual(byPolicy.memory_script.map(r => r[2]).sort(), byPolicy.tabular_q.map(r => r[2]).sort());
  }
  assert.equal(report.resources.deterministicHeldOutReplayChecks, 3000);
  assert.equal(report.resources.deterministicHeldOutReplayChecksPassed, true);
  assert.equal(report.learningBudget.qUpdatesDuringHeldOut, 0);
});

test('bootstrap and artifact bounds are recorded', () => {
  assert.equal(report.results.pairedHierarchicalBootstrap.uniform_legal.clearRateDifferenceVsMemory.bootstrapReplicates, 10000);
  assert.equal(report.results.pairedHierarchicalBootstrap.tabular_q.returnDifferenceVsMemory.bootstrapReplicates, 10000);
  assert.equal(report.results.summary.memory_script.clearRate, 1);
  assert.equal(report.results.summary.tabular_q.clearRate, 1);
  assert.equal(report.results.summary.uniform_legal.illegalActions, 0);
  const artifactBytes = Object.values(report.artifacts).reduce((a, x) => a + x.bytes, 0);
  assert.ok(artifactBytes < 8 * 1024 * 1024, `artifact size ${artifactBytes}`);
});
