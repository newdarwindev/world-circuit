'use strict';
// This test deliberately uses the unmodified release ledger. A synthetic
// short key cannot reproduce the actual encoded SavePatch data loss.
const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const api = require('../../bridge/bridge.cjs');
const ledgerSource = fs.readFileSync(path.resolve(__dirname, '../../../src/core/persistence/ledger.js'), 'utf8');
const create = vm.runInNewContext(ledgerSource + '\ncreateCircuitLedger;', {Date, JSON, Math, Uint8Array, Map, Set, encodeURIComponent});
const modes = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];

function store(values = {}) {
  const entries = new Map(Object.entries(values));
  return {
    get length() { return entries.size; },
    key(i) { return [...entries.keys()][i] ?? null; },
    getItem(key) { return entries.get(key) ?? null; },
    setItem(key, value) { entries.set(key, String(value)); },
    removeItem(key) { entries.delete(key); },
    snapshot() { return Object.fromEntries(entries); },
  };
}
function complete(game, mode) {
  const a = game.begin('standalone', null, mode);
  const court = mode === 'windowball';
  const end = {type:'ndwc:finish', mode_id:a.modeId, modeVersion:a.modeVersion,
    entryId:a.entryId, runId:a.runId, resultId:'result-'+a.runId,
    outcome:'win', score:court ? [5,3] : [1,0], assisted:false};
  const summary = court ? {rally:17,bankShot:true} : undefined;
  assert.equal(game.finish(end,summary), 'accepted');
  assert.equal(game.finish(end,summary), 'duplicate');
}
function roundTrip(storage) {
  const parsed = api.parseSave(JSON.stringify({version:1,storage}));
  assert.equal(parsed.ok,true);
  assert.equal(parsed.code,null);
  return create(store(parsed.storage),modes).snapshot();
}
test('all eight RC6 journal rows survive the real key filter, duplicate finish and a restart', () => {
  const s = store(), game = create(s,modes);
  for (const id of modes) complete(game,id);
  const rows = s.snapshot();
  assert.equal(Object.keys(rows).length,8);
  for (const key of Object.keys(rows)) {
    assert.ok(key.length > 96 && key.includes('%5B') && api.allowedStorageKey(key));
    assert.equal(api.allowedStorageKey(key.replace('%5B','%xx')),false);
  }
  const loaded = roundTrip(api.mergeStorage({},rows));
  assert.deepEqual([...loaded.badges],modes.slice().sort());
  assert.equal(loaded.history.length,8);
  assert.equal(loaded.journal.length,8);
  assert.equal(loaded.court.rally,17);
  assert.equal(loaded.court.count,1);
  assert.equal(loaded.court.bank,true);
});
test('two clean writers produce two receipts but unlock a single badge in either order', () => {
  const left=store(),right=store();
  for (const s of [left,right]) complete(create(s,modes),'camera-tag');
  for(const [a,b] of [[left,right],[right,left]]) {
    const result=roundTrip(api.mergeStorage(a.snapshot(),b.snapshot()));
    assert.equal(result.history.length,2);
    assert.deepEqual([...result.badges],['camera-tag']);
  }
});
test('reset fences racing old browser writes, including checkpoints after reset',() => {
  const s=store(), game=create(s,modes);
  complete(game,'portal-arcade');
  const before=s.snapshot(), a=store(before), newer=create(a,modes);
  assert.equal(newer.reset(),true);
  complete(newer,'zoo-shift');
  const disk=api.mergeStorage(before,a.snapshot(),true,before);
  complete(game,'windowball');
  const once=api.mergeStorage(disk,s.snapshot(),false,before);
  const twice=api.mergeStorage(once,s.snapshot(),false,s.snapshot());
  assert.deepEqual([...roundTrip(twice).badges],['zoo-shift']);
  assert.equal(Object.keys(twice).filter(k=>k.startsWith('ndwc.c1.patch.')).length,1);
});
test('first committed reset fences a second pending reset instead of reviving its generation',() => {
  const seed=store(), original=create(seed,modes);
  complete(original,'portal-arcade');
  const previous=seed.snapshot();
  const firstStore=store(previous),secondStore=store(previous);
  const first=create(firstStore,modes),second=create(secondStore,modes);
  assert.equal(first.reset(),true);complete(first,'zoo-shift');
  assert.equal(second.reset(),true);complete(second,'windowball');
  const disk=api.mergeStorage(previous,firstStore.snapshot(),true,previous);
  assert.equal(api.resetConflict(disk['ndwc.c1.reset.v2'],previous['ndwc.c1.reset.v2']),true);
  // A conflict is rejected before mergeStorage; the committed reset and its
  // receipt remain intact, and a stale reset never gets to prune/revive rows.
  assert.equal(api.resetConflict(disk['ndwc.c1.reset.v2'],previous['ndwc.c1.reset.v2']),true);
  const loaded=roundTrip(disk);
  assert.deepEqual([...loaded.badges],['zoo-shift']);
  assert.equal(Object.keys(disk).filter(key=>key.startsWith('ndwc.c1.patch.')).length,1);
});
test('malformed lock recovery waits for an active creator and removes only aged stale data',() => {
  assert.equal(api.staleLockDecision('{',14_999,false),'wait');
  assert.equal(api.staleLockDecision('{',15_000,false),'remove');
  assert.equal(api.staleLockDecision('{"pid":77,"at":1}',15_000,true),'wait');
  assert.equal(api.staleLockDecision('{"pid":77,"at":1}',15_000,false),'remove');
  assert.equal(api.staleLockDecision('{"pid":77,"at":1}',119_999,true),'wait');
  assert.equal(api.staleLockDecision('{"pid":77,"at":1}',120_000,true),'remove');
  assert.equal(api.staleLockDecision('{"pid":"bad","at":1}',15_000,false),'remove');
});
test('restart validates encoded signature and keeps unrelated state out of the game', () => {
  const s=store(); complete(create(s,modes),'camera-tag');
  const [[key,value]]=Object.entries(s.snapshot());
  const modified=JSON.parse(value); modified.signature+='-invalid';
  const bad=api.parseSave(JSON.stringify({version:1,storage:{[key]:JSON.stringify(modified),'other-app.value':'{}'}}));
  assert.equal(bad.code,'partial-save-recovered');
  assert.deepEqual(bad.storage,{});
  assert.equal(api.allowedStorageKey('ndwc.c1.patch.v2.'+'a'.repeat(8000)),false);
});
test('tour receipts survive and trimmed optional films cannot be revived by a stale closer',()=>{
  const k='ndwc.c1.tour.v1.legacy-v1.tour-1';
  const movie='ndwc.film.v1.legacy-v1.result-r1';
  const before={[k]:JSON.stringify({v:1,epoch:'legacy-v1',id:'tour-1'}),[movie]:'{"movie":1}'};
  const after=api.mergeStorage(before,{[k]:before[k]},false,before);
  assert.deepEqual(after,{[k]:before[k]});
  assert.deepEqual(api.mergeStorage(after,before,false,before),after);
  const withAnother={...before,'ndwc.film.v1.legacy-v1.result-r2':'{}'};
  assert.equal(api.mergeStorage(withAnother,{},false,before)['ndwc.film.v1.legacy-v1.result-r2'],'{}');
});
