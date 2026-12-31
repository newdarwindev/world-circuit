'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const crypto = require('node:crypto');
const vm = require('node:vm');

const root = require('node:path').resolve(__dirname, '../..');
const read = path => fs.readFileSync(require('node:path').join(root, path), 'utf8');
const pinned = p => crypto.createHash('sha256').update(read(p)).digest('hex');
const ledgerSource = read('dist/dev09/source/src/core/persistence/ledger.js');
const createLedger = vm.runInNewContext(ledgerSource + '\ncreateCircuitLedger;', {console, Date, Math, Uint8Array, JSON, Map, Set, encodeURIComponent});
const modes = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];
const finish = (launch, score=[1,0]) => ({type:'ndwc:finish',mode_id:launch.modeId,modeVersion:'v1',entryId:launch.entryId,
  runId:launch.runId,resultId:'result-'+launch.runId,outcome:'win',score,assisted:false});

class Store {
  constructor(){this.data=new Map();this.beforeGet=null;this.beforeSet=null;}
  get length(){return this.data.size;}
  key(i){return [...this.data.keys()][i]??null;}
  getItem(k){if(this.beforeGet)this.beforeGet(k);return this.data.has(k)?this.data.get(k):null;}
  setItem(k,v){if(this.beforeSet)this.beforeSet(k,String(v));this.data.set(k,String(v));}
  removeItem(k){this.data.delete(k);}
}

test('review is pinned to dev09 app and frozen ledger digests',()=>{
  assert.equal(pinned('dist/dev09/World-Circuit.html'),'f20b6de0af4e1fc51ddd78599d12b5ec4136d6c0e100a88c3430ad7e5d5ce563');
  assert.equal(pinned('dist/dev09/source/src/core/persistence/ledger.js'),'677292dc5cb1c509ec14f4a34bde2937a1b29e9922b72dfbf8c4261075e1b748');
});

test('same-mode simultaneous page wins converge to one badge and two immutable commits',()=>{
  const store=new Store(),a=createLedger(store,modes),b=createLedger(store,modes);
  const la=a.begin('standalone',null,'camera-tag'),lb=b.begin('standalone',null,'camera-tag');
  let nested=false;
  store.beforeGet=key=>{
    if(!nested&&key.startsWith('ndwc.c1.patch.v2.')&&key.includes(encodeURIComponent('result-'+la.runId))){
      nested=true;assert.equal(b.finish(finish(lb)),'accepted');
    }
  };
  assert.equal(a.finish(finish(la)),'accepted');
  store.beforeGet=null;
  const merged=createLedger(store,modes).snapshot();
  assert.equal(merged.profileRevision,2);
  assert.deepEqual([...merged.badges],['camera-tag']);
  assert.equal(merged.journal.length,2);
  assert.equal(new Set(merged.journal.map(r=>r.resultId)).size,2);
});

test('a reset marker committed between finish check and append fences the old-generation row on refresh',()=>{
  const store=new Store(),a=createLedger(store,modes),resetter=createLedger(store,modes);
  const launch=a.begin('standalone',null,'camera-tag');
  let didReset=false;
  store.beforeSet=key=>{
    if(!didReset&&key.startsWith('ndwc.c1.patch.v2.')){didReset=true;assert.equal(resetter.reset(),true)}
  };
  assert.equal(a.finish(finish(launch)),'accepted');
  store.beforeSet=null;
  assert.equal(a.refresh().profileRevision,0);
  assert.deepEqual([...a.snapshot().badges],[]);
  assert.deepEqual([...createLedger(store,modes).snapshot().journal],[]);
});

test('queued previous-generation patch event cannot revive a reset profile or page count',()=>{
  const store=new Store(),old=createLedger(store,modes),other=createLedger(store,modes);
  const launch=old.begin('standalone',null,'camera-tag');
  old.finish(finish(launch));
  const oldKey=[...store.data.keys()].find(k=>k.startsWith('ndwc.c1.patch.v2.'));
  assert.equal(old.snapshot().resultCount,1);
  other.reset();
  const observed=old.refresh({key:oldKey});
  assert.equal(observed.profileRevision,0);
  assert.equal(observed.resultCount,0);
  assert.deepEqual([...observed.journal],[]);
});

test('accepted attempt switch keeps old run stale and only commits current retry',()=>{
  const store=new Store(),ledger=createLedger(store,modes);
  const first=ledger.begin('standalone',null,'camera-tag');
  ledger.cancel();
  const retry=ledger.begin('standalone',first,'camera-tag');
  assert.equal(ledger.finish(finish(first)),'stale');
  assert.equal(ledger.finish(finish(retry)),'accepted');
  assert.equal(ledger.snapshot().profileRevision,1);
  assert.deepEqual([...ledger.snapshot().journal.map(r=>r.resultId)],['result-'+retry.runId]);
});

test('exact retransmission remains duplicate after another route becomes active',()=>{
  const store=new Store(),ledger=createLedger(store,modes);
  const launch=ledger.begin('standalone',null,'camera-tag');
  const wire=finish(launch);
  assert.equal(ledger.finish(wire),'accepted');
  ledger.begin('practice',null,'camera-tag');
  assert.equal(ledger.finish(wire),'duplicate',
    'route of a newer active run must not change the identity of an already accepted result');
});

test('durable reset leaves validated prior-epoch patch rows stored but excludes them from profile',()=>{
  const store=new Store(),ledger=createLedger(store,modes);
  const launch=ledger.begin('standalone',null,'camera-tag');
  assert.equal(ledger.finish(finish(launch)),'accepted');
  const oldRows=[...store.data.keys()].filter(k=>k.startsWith('ndwc.c1.patch.v2.'));
  assert.equal(oldRows.length,1);
  assert.equal(ledger.reset(),true);
  assert.ok(oldRows.every(k=>store.data.has(k)), 'reset marker does not remove old-generation patch rows');
  assert.deepEqual([...ledger.snapshot().journal],[]);
  assert.deepEqual([...createLedger(store,modes).snapshot().journal],[]);
});
