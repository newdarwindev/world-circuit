const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync('src/core/persistence/ledger.js', 'utf8');
function factory() {
  const box = {};
  box.Date = Date;
  vm.runInNewContext(source + '\nthis.createCircuitLedger=createCircuitLedger;', box);
  return box.createCircuitLedger;
}
class MemoryStorage {
  constructor(entries = []) { this.data = new Map(entries); this.failGet = false; this.failSet = false; this.failKey = false; this.noopKey = null; this.noopPrefix = null; this.reads = 0; this.keyReads = 0; }
  get length() { return this.data.size; }
  key(i) { this.keyReads++; if (this.failKey) throw Error('blocked'); return [...this.data.keys()][i] ?? null; }
  getItem(key) { this.reads++; if (this.failGet) throw Error('denied'); return this.data.has(key) ? this.data.get(key) : null; }
  setItem(key, value) { if (this.failSet) throw Error('quota'); if (this.noopKey === key || this.noopPrefix && String(key).startsWith(this.noopPrefix)) return; this.data.set(String(key), String(value)); }
  removeItem(key) { this.data.delete(key); }
}
function terminal(launch, outcome = 'win', score = [1, 0]) {
  return { type: 'ndwc:finish', mode_id: launch.modeId, modeVersion: launch.modeVersion,
    entryId: launch.entryId, runId: launch.runId, resultId: `result-${launch.runId}`,
    outcome, score, assisted: false };
}
const modeSet = ['portal-arcade', 'zoo-shift', 'game-mutation', 'camera-tag', 'world-anarchy', 'windowball', 'perspective-break', 'director-cut'];

test('IDs are fresh page nonce plus counter and survive reload without recycling', () => {
  const create = factory(), store = new MemoryStorage();
  const first = create(store, modeSet), other = create(store, modeSet);
  const a = first.begin('standalone', null, 'camera-tag');
  const b = other.begin('standalone', null, 'camera-tag');
  assert.match(a.entryId, /^e-[0-9a-f]{32}-1$/);
  assert.match(a.runId, /^r-[0-9a-f]{32}-2$/);
  assert.notEqual(a.runId, b.runId);
  first.cancel();
  const c = first.begin('standalone', a, 'camera-tag');
  assert.equal(c.entryId, a.entryId);
  assert.notEqual(c.runId, a.runId);
  const reloaded = create(store, modeSet).begin('standalone', null, 'camera-tag');
  assert.notEqual(reloaded.runId, a.runId);
  assert.notEqual(reloaded.runId, c.runId);
});

test('append-only SavePatches converge across pages, preserve unrelated keys, and reload progression', () => {
  const create = factory(), store = new MemoryStorage([['unrelated.keep', 'yes'], ['aniagents.circuit.visits.8', '["camera-tag"]']]);
  const left = create(store, modeSet), right = create(store, modeSet);
  const a = left.begin('standalone', null, 'camera-tag');
  const b = right.begin('standalone', null, 'zoo-shift');
  assert.equal(left.finish(terminal(a)), 'accepted');
  assert.equal(right.finish(terminal(b)), 'accepted');
  left.refresh();
  assert.deepEqual([...left.snapshot().badges], ['camera-tag', 'zoo-shift']);
  assert.equal(left.snapshot().journal.length, 2);
  assert.equal(left.snapshot().resultCount, 1);
  assert.equal(right.snapshot().resultCount, 1);
  assert.deepEqual(Object.keys(left.snapshot().earned).sort(), ['camera-tag', 'zoo-shift']);
  assert.equal(left.snapshot().persistence, 'local');
  const reload = create(store, modeSet).snapshot();
  assert.deepEqual([...reload.badges], ['camera-tag', 'zoo-shift']);
  assert.equal(reload.profileRevision, 2);
  assert.equal(reload.resultCount, 0);
  assert.equal(reload.durableWrites, 0);
  assert.equal(store.getItem('unrelated.keep'), 'yes');
  assert.equal(store.getItem('aniagents.circuit.visits.8'), '["camera-tag"]');
  assert.equal(store.getItem('ndwc.c1.cosmetics.v1'), null);
});

test('same accepted result is idempotent and changed facts conflict', () => {
  const create = factory(), ledger = create(new MemoryStorage(), modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  const result = terminal(launch);
  assert.equal(ledger.finish(result), 'accepted');
  assert.equal(ledger.finish(result), 'duplicate');
  assert.equal(ledger.finish({...result, score: [2, 0]}), 'conflict');
  assert.equal(ledger.finish(result, null, 1), 'conflict');
  assert.equal(ledger.snapshot().profileRevision, 1);
  assert.equal(ledger.snapshot().badges.length, 1);
});

test('a second page classifies exact persisted delivery as duplicate and changed facts as conflict', () => {
  const create = factory(), store = new MemoryStorage(), first = create(store, modeSet);
  const launch = first.begin('standalone', null, 'camera-tag');
  const result = terminal(launch);
  assert.equal(first.finish(result), 'accepted');
  const otherPage = create(store, modeSet);
  assert.equal(otherPage.finish(result), 'duplicate');
  assert.equal(otherPage.finish({...result, score:[2,0]}), 'conflict');
  assert.equal(otherPage.snapshot().resultCount, 0);
  assert.equal(otherPage.snapshot().profileRevision, 1);
});

test('bad result identity never counts as a duplicate; host tick is retained in SavePatch', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  const result = terminal(launch);
  assert.equal(ledger.finish({...result, resultId: 'result-r-not-this-run'}, null, 12), 'invalid');
  assert.equal(ledger.snapshot().resultCount, 0);
  assert.equal(ledger.finish(result, null, 12), 'accepted');
  assert.equal(ledger.snapshot().results[0].tick, 12);
  const row = [...store.data.entries()].find(([key]) => key.startsWith('ndwc.c1.patch.v2.'));
  assert.equal(JSON.parse(row[1]).patch.result.reason, 'round-complete');
  assert.equal(JSON.parse(row[1]).patch.result.tick, 12);
});

test('cancelled, reset-fenced and malformed results are rejected without save changes', () => {
  const create = factory(), store = new MemoryStorage(), left = create(store, modeSet), right = create(store, modeSet);
  const cancelled = left.begin('standalone', null, 'camera-tag');
  left.cancel();
  assert.equal(left.finish(terminal(cancelled)), 'stale');
  const old = left.begin('standalone', null, 'camera-tag');
  assert.equal(right.reset(), true);
  assert.equal(left.finish(terminal(old)), 'stale');
  const fresh = left.begin('standalone', null, 'camera-tag');
  assert.equal(left.finish({...terminal(fresh), extra: true}), 'invalid');
  assert.equal(left.finish(terminal(fresh)), 'accepted');
  assert.equal(left.snapshot().profileRevision, 1);
});

test('reset fences active runs in another ledger and leaves RC1/unrelated storage intact', () => {
  const create = factory(), store = new MemoryStorage([
    ['aniagents.circuit.visits.8', '["camera-tag"]'],
    ['aniagents.worldcircuit.windowball.r1', '{"count":4}'],
    ['unrelated.keep', 'v']
  ]);
  const a = create(store, modeSet, {count: 4, bank: false, rally: 0, last: '2–0'});
  const b = create(store, modeSet);
  const launch = a.begin('standalone', null, 'camera-tag');
  assert.equal(b.reset(), true);
  a.refresh();
  assert.equal(a.snapshot().activeRunId, null);
  assert.equal(a.finish(terminal(launch)), 'stale');
  assert.deepEqual([...a.snapshot().badges], []);
  assert.equal(a.snapshot().court.count, 0);
  assert.equal(store.getItem('aniagents.circuit.visits.8'), '["camera-tag"]');
  assert.equal(store.getItem('aniagents.worldcircuit.windowball.r1'), '{"count":4}');
  assert.equal(store.getItem('unrelated.keep'), 'v');
});

test('local reset clears page diagnostics and progression without recycling page IDs', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const first = ledger.begin('standalone', null, 'camera-tag');
  assert.equal(ledger.finish(terminal(first)), 'accepted');
  assert.equal(ledger.snapshot().resultCount, 1);
  assert.equal(ledger.reset(), true);
  const cleared = ledger.snapshot();
  assert.equal(cleared.resultCount, 0);
  assert.deepEqual([...cleared.results], []);
  assert.equal(cleared.profileWrites, 0);
  assert.equal(cleared.durableWrites, 0);
  assert.deepEqual([...cleared.badges], []);
  const next = ledger.begin('standalone', null, 'camera-tag');
  assert.notEqual(next.runId, first.runId);
  assert.equal(ledger.finish(terminal(first)), 'stale');
  assert.equal(ledger.snapshot().resultCount, 0);
});

test('an observed reset clears this page diagnostics and keeps its ID counter moving', () => {
  const create = factory(), store = new MemoryStorage(), left = create(store, modeSet), right = create(store, modeSet);
  const accepted = left.begin('standalone', null, 'camera-tag');
  assert.equal(left.finish(terminal(accepted)), 'accepted');
  assert.equal(left.snapshot().resultCount, 1);
  assert.equal(right.reset(), true);
  assert.equal(left.refresh().resultCount, 0);
  assert.equal(left.snapshot().durableWrites, 0);
  assert.deepEqual([...left.snapshot().results], []);
  const next = left.begin('standalone', null, 'camera-tag');
  assert.notEqual(next.runId, accepted.runId);
  assert.equal(left.finish(terminal(accepted)), 'stale');
});

test('v1 journal is read as migration baseline and left byte-for-byte untouched', () => {
  const create = factory();
  const v1 = {v: 1, revision: 7, badges: ['camera-tag'], cosmetics: ['old-frame'], commits: ['result-r3'],
    history: [{modeId: 'camera-tag', modeVersion: 'v1', entryId: 'e2', runId: 'r3', resultId: 'result-r3', route: 'standalone', score: [1, 0], outcome: 'win', assisted: false}]};
  const text = JSON.stringify(v1), store = new MemoryStorage([['ndwc.c1.cosmetics.v1', text]]);
  const ledger = create(store, modeSet);
  assert.deepEqual([...ledger.snapshot().badges], ['camera-tag']);
  assert.equal(ledger.snapshot().profileRevision, 7);
  const launch = ledger.begin('standalone', null, 'zoo-shift');
  ledger.finish(terminal(launch));
  assert.equal(store.getItem('ndwc.c1.cosmetics.v1'), text);
  assert.equal(create(store, modeSet).snapshot().profileRevision, 8);
});

test('v1 history rows without timestamps retain their original order on migration', () => {
  const create = factory(), history = [9, 2, 5].map((n, i) => ({modeId: ['camera-tag','zoo-shift','game-mutation'][i], modeVersion:'v1', entryId:`e${n}`, runId:`r${n}`, resultId:`result-r${n}`, route:'standalone', score:[i,0], outcome:'loss', assisted:false}));
  const store = new MemoryStorage([['ndwc.c1.cosmetics.v1', JSON.stringify({v:1,revision:3,badges:[],cosmetics:[],commits:history.map(x=>x.resultId),history})]]);
  const ledger = create(store, modeSet);
  assert.deepEqual([...ledger.snapshot().history.map(x => x.runId)], ['r9','r2','r5']);
});

test('history cap is deterministic and Windowball summary is folded once', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  for (let i = 0; i < 14; i++) {
    const launch = ledger.begin('standalone', null, i % 2 ? 'zoo-shift' : 'camera-tag');
    ledger.finish(terminal(launch));
  }
  assert.equal(ledger.snapshot().history.length, 12);
  const court = ledger.begin('standalone', null, 'windowball');
  assert.equal(ledger.finish(terminal(court, 'win', [5, 3]), {rally: 17, bankShot: true}), 'accepted');
  assert.equal(ledger.finish(terminal(court, 'win', [5, 3]), {rally: 17, bankShot: true}), 'duplicate');
  assert.equal(ledger.snapshot().court.count, 1);
  assert.equal(ledger.snapshot().court.rally, 17);
  assert.equal(ledger.snapshot().court.bank, true);
});

test('guest result is session-only and earns no root badge or journal write', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('portal-guest', null, 'camera-tag');
  assert.equal(ledger.finish(terminal(launch)), 'accepted');
  assert.equal(ledger.snapshot().resultCount, 1);
  assert.equal(ledger.snapshot().profileRevision, 0);
  assert.equal(ledger.snapshot().badges.length, 0);
  assert.equal(ledger.snapshot().journal.length, 0);
  assert.equal(create(store, modeSet).snapshot().resultCount, 0);
});

test('practice and side-rally outcomes stay page-local and non-awarding', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  for (const [route, mode] of [['practice', 'camera-tag'], ['side-rally', 'windowball']]) {
    const launch = ledger.begin(route, null, mode);
    assert.equal(ledger.finish(terminal(launch, 'win', mode === 'windowball' ? [5, 3] : [1, 0])), 'accepted');
  }
  assert.equal(ledger.snapshot().resultCount, 2);
  assert.equal(ledger.snapshot().profileRevision, 0);
  assert.equal(ledger.snapshot().badges.length, 0);
  assert.equal(ledger.snapshot().journal.length, 0);
  assert.equal(create(store, modeSet).snapshot().resultCount, 0);
});

test('persisted history sorts by completion time rather than random page IDs', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const originalNow = Date.now;
  try {
    Date.now = () => 300;
    let launch = ledger.begin('standalone', null, 'camera-tag');
    ledger.finish(terminal(launch, 'loss', [0, 1]));
    Date.now = () => 100;
    launch = ledger.begin('standalone', null, 'zoo-shift');
    ledger.finish(terminal(launch, 'loss', [0, 1]));
  } finally { Date.now = originalNow; }
  assert.deepEqual([...ledger.snapshot().history.map(x => x.modeId)], ['zoo-shift', 'camera-tag']);
});

test('storage denial and quota degrade to recoverable session-only play', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  store.failSet = true;
  assert.equal(ledger.finish(terminal(launch)), 'accepted');
  assert.equal(ledger.snapshot().persistence, 'session-only');
  assert.equal(ledger.snapshot().badges[0], 'camera-tag');
  assert.equal(ledger.snapshot().profileRevision, 1);
  assert.equal(create(store, modeSet).snapshot().badges.length, 0);
  store.failSet = false;
  ledger.refresh();
  assert.equal(ledger.snapshot().persistence, 'session-only');
});

test('read denial retains known profile in memory and reports session-only', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  ledger.finish(terminal(launch));
  store.failGet = true;
  ledger.refresh();
  assert.equal(ledger.snapshot().persistence, 'session-only');
  assert.deepEqual([...ledger.snapshot().badges], ['camera-tag']);
  assert.equal(ledger.snapshot().profileRevision, 1);
});

test('unsupported v1 journal stays untouched and falls back to session-only', () => {
  const create = factory(), text = '{"v":1,"unsupported":true}', store = new MemoryStorage([['ndwc.c1.cosmetics.v1', text]]);
  const ledger = create(store, modeSet);
  assert.equal(ledger.snapshot().persistence, 'session-only');
  assert.equal(store.getItem('ndwc.c1.cosmetics.v1'), text);
});

test('unreadable key enumeration stays session-only rather than overwriting data', () => {
  const create = factory(), store = new MemoryStorage([['unrelated.keep', 'v']]);
  store.failKey = true;
  const ledger = create(store, modeSet);
  assert.equal(ledger.snapshot().persistence, 'session-only');
  assert.equal(store.getItem('unrelated.keep'), 'v');
});

test('failed reset fences this page locally and reports lack of durable fence', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const stale = ledger.begin('standalone', null, 'camera-tag');
  store.failSet = true;
  assert.equal(ledger.reset(), false);
  assert.equal(ledger.finish(terminal(stale)), 'stale');
  assert.equal(ledger.snapshot().persistence, 'session-only');
  assert.equal(ledger.snapshot().badges.length, 0);
});

test('silent reset-marker no-op keeps the page reset visible and cannot reload legacy progress', () => {
  const create = factory(), store = new MemoryStorage([['ndwc.c1.cosmetics.v1', JSON.stringify({v:1,revision:1,badges:['camera-tag'],cosmetics:[],commits:[],history:[]})]]);
  const ledger = create(store, modeSet);
  store.noopKey = 'ndwc.c1.reset.v2';
  assert.equal(ledger.reset(), false);
  const after = ledger.refresh();
  assert.equal(after.persistence, 'session-only');
  assert.equal(after.persistenceError, true);
  assert.deepEqual([...after.badges], []);
});

test('silent patch no-op remains accepted in memory but warns and never claims durable write', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  store.noopPrefix = 'ndwc.c1.patch.v2.';
  assert.equal(ledger.finish(terminal(launch)), 'accepted');
  const after = ledger.snapshot();
  assert.equal(after.persistence, 'session-only');
  assert.equal(after.persistenceError, true);
  assert.equal(after.durableWrites, 0);
  assert.deepEqual([...after.badges], ['camera-tag']);
  assert.deepEqual([...create(store, modeSet).snapshot().badges], []);
});

test('malformed stored cosmetic IDs and non-Windowball summaries are rejected', () => {
  const mutateRows = [
    row => { row.patch.addCosmetics = ['invalid id!']; },
    row => { row.patch.result.summary = {rally: 1, bankShot: false}; row.summary = {rally: 1, bankShot: false}; }
  ];
  for (const mutate of mutateRows) {
    const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
    const launch = ledger.begin('standalone', null, 'camera-tag');
    ledger.finish(terminal(launch));
    const [key, raw] = [...store.data.entries()].find(([k]) => k.startsWith('ndwc.c1.patch.v2.'));
    const row = JSON.parse(raw); mutate(row); store.data.set(key, JSON.stringify(row));
    const reload = create(store, modeSet).snapshot();
    assert.deepEqual([...reload.badges], []);
    assert.equal(reload.profileRevision, 0);
  }
});

test('subscribers are notified when an explicit refresh observes another ledger commit', () => {
  const create = factory(), store = new MemoryStorage(), a = create(store, modeSet), b = create(store, modeSet);
  const seen = [];
  const unsubscribe = a.subscribe(s => seen.push(s.profileRevision));
  const launch = b.begin('standalone', null, 'camera-tag');
  b.finish(terminal(launch));
  a.refresh();
  unsubscribe();
  assert.deepEqual([...seen], [1]);
});

test('patch storage event refresh is incremental and merges without enumerating keys', () => {
  const create = factory(), store = new MemoryStorage(), a = create(store, modeSet), b = create(store, modeSet);
  const launch = b.begin('standalone', null, 'camera-tag');
  b.finish(terminal(launch));
  const patchKey = [...store.data.keys()].find(key => key.startsWith('ndwc.c1.patch.v2.'));
  const enumerations = store.keyReads;
  assert.equal(a.refresh({key: patchKey}).profileRevision, 1);
  assert.equal(store.keyReads, enumerations);
  assert.deepEqual([...a.snapshot().badges], ['camera-tag']);
});

test('snapshot uses the last refreshed cache and performs no storage reads', () => {
  const create = factory(), store = new MemoryStorage(), ledger = create(store, modeSet);
  const launch = ledger.begin('standalone', null, 'camera-tag');
  ledger.finish(terminal(launch));
  const reads = store.reads;
  ledger.snapshot();
  assert.equal(store.reads, reads);
});
