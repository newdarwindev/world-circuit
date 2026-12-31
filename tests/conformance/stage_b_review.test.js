'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync('src/core/persistence/ledger.js', 'utf8');
const createLedger = vm.runInNewContext(source + '\ncreateCircuitLedger;', { Date, Uint8Array, JSON, Math, Map, Set, encodeURIComponent });
const modes = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];
class Store {
  constructor(entries = []) { this.data = new Map(entries); this.beforeSet = null; }
  get length() { return this.data.size; }
  key(i) { return [...this.data.keys()][i] ?? null; }
  getItem(key) { return this.data.has(key) ? this.data.get(key) : null; }
  setItem(key, value) { if (this.beforeSet) this.beforeSet(key, String(value)); this.data.set(key, String(value)); }
  removeItem(key) { this.data.delete(key); }
}
const finish = (run, score, outcome, assisted = false) => ({
  type:'ndwc:finish', mode_id:run.modeId, modeVersion:run.modeVersion,
  entryId:run.entryId, runId:run.runId, resultId:'result-'+run.runId,
  score, outcome, assisted
});
const patchKeys = store => [...store.data.keys()].filter(k => k.startsWith('ndwc.c1.patch.v2.'));

test('simultaneous distinct Circuit matches converge to both journal rows and one badge', () => {
  const store = new Store(), a = createLedger(store, modes), b = createLedger(store, modes);
  const ra = a.begin('standalone', null, 'windowball', 'circuit', 100);
  const rb = b.begin('standalone', null, 'windowball', 'circuit', 200);
  let nested = false;
  store.beforeSet = key => {
    if (!nested && key.startsWith('ndwc.c1.patch.v2.')) {
      nested = true;
      assert.equal(b.finish(finish(rb, [3,1], 'win'), {rally:8, bankShot:false}, 9000), 'accepted');
    }
  };
  assert.equal(a.finish(finish(ra, [2,1], 'win'), {rally:11, bankShot:true}, 7300), 'accepted');
  store.beforeSet = null;
  const merged = createLedger(store, modes).snapshot();
  assert.equal(merged.profileRevision, 2);
  assert.equal(merged.court.count, 2);
  assert.equal(merged.court.rally, 11);
  assert.equal(merged.court.bank, true);
  assert.deepEqual([...merged.badges], ['windowball']);
  assert.equal(merged.journal.length, 2);
  assert.equal(new Set(merged.journal.map(x => x.resultId)).size, 2);
});

test('identical persisted Circuit delivery is duplicate and changed result facts conflict', () => {
  const store = new Store(), first = createLedger(store, modes);
  const run = first.begin('standalone', null, 'windowball', 'circuit', 5);
  const wire = finish(run, [3,2], 'win');
  assert.equal(first.finish(wire, {rally:4, bankShot:true}, 7205), 'accepted');
  const second = createLedger(store, modes);
  assert.equal(second.finish(wire, {rally:4, bankShot:true}, 7205), 'duplicate');
  assert.equal(second.finish(wire, {rally:5, bankShot:true}, 7205), 'conflict');
  const saved = createLedger(store, modes).snapshot();
  assert.equal(saved.court.count, 1);
  assert.equal(saved.journal.length, 1);
});

test('malformed Circuit summaries are rejected without consuming the active result', () => {
  const store = new Store(), ledger = createLedger(store, modes);
  const run = ledger.begin('standalone', null, 'windowball', 'circuit', 100);
  const wire = finish(run, [3,1], 'win');
  assert.equal(ledger.finish(wire, {rally:1, bankShot:'yes'}, 7200), 'invalid');
  assert.equal(ledger.snapshot().resultCount, 0);
  assert.equal(ledger.finish(wire, {rally:1, bankShot:false, extra:true}, 7200), 'invalid');
  assert.equal(ledger.finish(wire, {rally:1, bankShot:false}, 7200), 'accepted');
  assert.equal(ledger.snapshot().court.count, 1);
});

test('durable reset fences an interleaved Circuit commit and removes its stale journal row', () => {
  const store = new Store(), writer = createLedger(store, modes), resetter = createLedger(store, modes);
  const run = writer.begin('standalone', null, 'windowball', 'circuit', 0);
  let reset = false;
  store.beforeSet = key => {
    if (!reset && key.startsWith('ndwc.c1.patch.v2.')) {
      reset = true;
      assert.equal(resetter.reset(), true);
    }
  };
  assert.equal(writer.finish(finish(run, [3,0], 'win'), {rally:2, bankShot:false}, 50), 'stale');
  store.beforeSet = null;
  assert.deepEqual(patchKeys(store), []);
  assert.equal(writer.refresh().profileRevision, 0);
  assert.equal(writer.snapshot().court.count, 0);
  assert.deepEqual([...writer.snapshot().journal], []);
});

test('reset retires validated old-generation patches while preserving RC1 and unrelated keys', () => {
  const store = new Store([['aniagents.worldcircuit.windowball.r1','legacy-bytes'], ['other.keep','yes']]);
  const ledger = createLedger(store, modes);
  const run = ledger.begin('standalone', null, 'windowball', 'circuit', 10);
  assert.equal(ledger.finish(finish(run, [2,1], 'win'), null, 7210), 'accepted');
  assert.equal(patchKeys(store).length, 1);
  assert.equal(ledger.reset(), true);
  assert.deepEqual(patchKeys(store), []);
  assert.equal(store.getItem('aniagents.worldcircuit.windowball.r1'), 'legacy-bytes');
  assert.equal(store.getItem('other.keep'), 'yes');
  assert.equal(ledger.snapshot().court.count, 0);
});

test('reload rejects a persisted Circuit row whose stored start tick makes the result impossible', () => {
  const store = new Store(), ledger = createLedger(store, modes);
  const run = ledger.begin('standalone', null, 'windowball', 'circuit', 100);
  assert.equal(ledger.finish(finish(run, [2,1], 'win'), null, 7300), 'accepted');
  const key = patchKeys(store)[0], row = JSON.parse(store.getItem(key));
  row.courtStart = 200;
  store.setItem(key, JSON.stringify(row));
  const reloaded = createLedger(store, modes).snapshot();
  assert.equal(reloaded.profileRevision, 0);
  assert.equal(reloaded.court.count, 0);
  assert.deepEqual([...reloaded.journal], []);
});
