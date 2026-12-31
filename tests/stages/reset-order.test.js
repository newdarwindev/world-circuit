/* Reset racing a store verification. Same MemoryStorage as the save tests. */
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


const RESET='ndwc.c1.reset.v2';
function zero(w,target){
  const s=w.snapshot();
  assert.equal(s.epoch,target);
  for(const k of ['resultCount','profileRevision','profileWrites','durableWrites'])assert.equal(s[k],0,k);
  for(const k of ['history','badges','journal','results','cosmetics'])assert.equal(s[k].length,0,k);
}
for(const variant of ['retire-before-readback','retire-and-throw','preserve-confirmed-row']){
  test('concurrent reset always fences a terminal · '+variant,()=>{
    const ledger=factory(),store=new MemoryStorage(),a=ledger(store),b=ledger(store);
    const r=a.begin('standalone');
    const put=store.setItem.bind(store);
    store.setItem=(key,value)=>{
      put(key,value);
      if(!key.startsWith('ndwc.c1.patch.v2.'))return;
      assert.equal(b.reset(),true);
      if(variant==='retire-and-throw')throw Error('write interrupted');
      if(variant==='preserve-confirmed-row')put(key,value);
    };
    assert.equal(a.finish(terminal(r)),'stale');
    const epoch=b.snapshot().epoch;
    zero(a,epoch);
    a.refresh(RESET);
    zero(a,epoch);
    zero(ledger(store),epoch);
    store.setItem=put;
    assert.equal(a.finish(terminal(r)),'stale');
    const fresh=a.begin('standalone');
    assert.notEqual(fresh.runId,r.runId);
    assert.equal(a.finish(terminal(fresh)),'accepted');
    assert.equal(ledger(store).snapshot().profileRevision,1);
  });
}
test('a later real reset retires an undurable session result when storage events lag',()=>{
  const ledger=factory(),store=new MemoryStorage(),a=ledger(store),b=ledger(store);
  store.noopPrefix='ndwc.c1.patch.v2.';
  const r=a.begin('standalone');
  assert.equal(a.finish(terminal(r)),'accepted');
  assert.equal(a.snapshot().persistence,'session-only');
  assert.equal(a.snapshot().badges.length,1);
  a.refresh(RESET);
  assert.equal(a.snapshot().badges.length,1);
  store.noopPrefix=null;
  assert.equal(b.reset(),true);
  a.refresh(RESET);
  zero(a,b.snapshot().epoch);
  assert.equal(a.finish(terminal(r)),'stale');
});
