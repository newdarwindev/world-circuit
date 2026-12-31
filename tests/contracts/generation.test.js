'use strict';
const assert=require('node:assert/strict');
const test=require('node:test');
const fs=require('node:fs');
const vm=require('node:vm');
const src=fs.readFileSync('src/core/persistence/ledger.js','utf8');
const make=vm.runInNewContext(src+'\ncreateCircuitLedger;');
const prefix='ndwc.c1.patch.v2.';
const fence='ndwc.c1.reset.v2';
class Storage {
  data=new Map();
  get length(){return this.data.size}
  key(n){return [...this.data.keys()][n]??null}
  getItem(k){return this.data.get(k)??null}
  setItem(k,v){this.beforeWrite?.(k,v);this.data.set(k,v)}
  removeItem(k){this.beforeDelete?.(k);this.data.delete(k)}
  rows(){return [...this.data.keys()].filter(k=>k.startsWith(prefix))}
}
const play=(ledger,route='standalone')=>{
  const r=ledger.begin(route);
  return {type:'ndwc:finish',mode_id:r.modeId,modeVersion:'v1',entryId:r.entryId,
    runId:r.runId,resultId:'result-'+r.runId,score:[10,0],outcome:'win',assisted:false};
};
test('the route of an old result is independent of a new route',()=>{
  for(const route of ['standalone','portal-guest','practice']){
    const store=new Storage(),ledger=make(store);
    const first=play(ledger,route);
    assert.equal(ledger.finish(first,null,3600),'accepted');
    const later=play(ledger,route==='standalone'?'practice':'standalone');
    assert.equal(ledger.finish(first,null,3600),'duplicate');
    assert.equal(ledger.finish(first,null,3601),'conflict');
    assert.equal(ledger.snapshot().activeRunId,later.runId);
    assert.equal(ledger.finish(later,null,3610),'accepted');
    assert.equal(ledger.snapshot().resultCount,2);
  }
});
test('committed resets reclaim only verified old rows and preserve unrelated and legacy values',()=>{
  const legacy='ndwc.c1.cosmetics.v1',store=new Storage();
  const original=JSON.stringify({v:1,revision:0,badges:[],cosmetics:[],commits:[],history:[]});
  store.setItem(legacy,original);
  store.setItem('unrelated','unrelated bytes');
  store.setItem(prefix+'foreign','unrecognized');
  const ledger=make(store);
  for(let n=0;n<4;n++){
    const r=play(ledger);
    assert.equal(ledger.finish(r),'accepted');
    assert.equal(store.rows().length,2);
    assert.equal(ledger.reset(),true);
    assert.deepEqual(store.rows(),[prefix+'foreign']);
    assert.equal(make(store).snapshot().profileRevision,0);
    assert.equal(store.getItem(legacy),original);
    assert.equal(store.getItem('unrelated'),'unrelated bytes');
  }
});
test('a failed marker write cannot delete previously durable results',()=>{
  const store=new Storage(),ledger=make(store);
  ledger.finish(play(ledger));
  const before=[...store.data];
  store.beforeWrite=k=>{if(k===fence)throw Error('quota')};
  assert.equal(ledger.reset(),false);
  assert.deepEqual([...store.data],before);
  assert.equal(make(store).snapshot().profileRevision,1);
});
test('a reset racing with append never shows a transient win or leaves a retired row',()=>{
  const store=new Storage(),a=make(store),b=make(store);
  const r=play(a);
  store.beforeWrite=k=>{
    if(!k.startsWith(prefix))return;
    store.beforeWrite=null;
    assert.equal(b.reset(),true);
  };
  assert.equal(a.finish(r),'stale');
  assert.equal(a.snapshot().resultCount,0);
  assert.equal(a.snapshot().profileRevision,0);
  assert.deepEqual(store.rows(),[]);
  assert.equal(make(store).snapshot().journal.length,0);
});
test('cleanup tolerates an interruption and a later reset can recover the space',()=>{
  const store=new Storage(),a=make(store);
  for(let i=0;i<3;i++)a.finish(play(a));
  store.beforeDelete=()=>{store.beforeDelete=null;throw Error('busy')};
  assert.equal(a.reset(),true);
  assert.equal(make(store).snapshot().profileRevision,0);
  assert.equal(store.rows().length,1);
  assert.equal(a.reset(),true);
  assert.deepEqual(store.rows(),[]);
});
test('another tab may accept new progress while old rows are being reclaimed',()=>{
  const store=new Storage(),a=make(store);
  a.finish(play(a));
  store.beforeDelete=()=>{
    store.beforeDelete=null;
    const b=make(store);
    assert.equal(b.finish(play(b)),'accepted');
  };
  assert.equal(a.reset(),true);
  assert.equal(make(store).snapshot().profileRevision,1);
  assert.equal(a.refresh().journal.length,1);
  assert.equal(store.rows().length,1);
});
