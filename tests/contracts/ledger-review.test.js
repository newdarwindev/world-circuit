'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require.resolve('../../src/core/persistence/ledger.js'),'utf8');
const createLedger = vm.runInNewContext(source+'\ncreateCircuitLedger;', {console,Date,Math,Uint8Array,JSON,Map,Set,encodeURIComponent});

class MemoryStore {
  constructor(entries={}) { this.data=new Map(Object.entries(entries)); this.noopPrefix=null; this.noopKey=null; this.throwPrefix=null; }
  get length() { return this.data.size; }
  key(i) { return [...this.data.keys()][i] ?? null; }
  getItem(k) { return this.data.has(k)?this.data.get(k):null; }
  setItem(k,v) { if(this.throwPrefix && k.startsWith(this.throwPrefix))throw new Error('synthetic storage failure'); if(this.noopKey===k || this.noopPrefix && k.startsWith(this.noopPrefix))return; this.data.set(k,String(v)); }
  removeItem(k) { this.data.delete(k); }
}

const oldProfile={v:1,revision:4,badges:['camera-tag'],cosmetics:['circuit-frame'],commits:[],history:[]};
const finish=(launch)=>({type:'ndwc:finish',mode_id:launch.modeId,modeVersion:'v1',entryId:launch.entryId,
  runId:launch.runId,resultId:'result-'+launch.runId,score:[1,0],outcome:'win',assisted:false});

test('silent reset-marker write failure remains a visible page reset after refresh',()=>{
  const store=new MemoryStore({'ndwc.c1.cosmetics.v1':JSON.stringify(oldProfile)});
  const ledger=createLedger(store,['camera-tag']);
  assert.equal(ledger.snapshot().badges[0],'camera-tag');
  store.noopKey='ndwc.c1.reset.v2';
  assert.equal(ledger.reset(),false);
  const after=ledger.refresh();
  assert.deepEqual({badges:after.badges,persistence:after.persistence,error:after.persistenceError},
    {badges:[],persistence:'session-only',error:true});
});

test('silent patch-write failure is reported as session-only and does not claim durability',()=>{
  const store=new MemoryStore();
  const ledger=createLedger(store,['camera-tag']);
  const launch=ledger.begin('standalone',null,'camera-tag');
  store.noopPrefix='ndwc.c1.patch.v2.';
  assert.equal(ledger.finish(finish(launch)), 'accepted');
  const after=ledger.snapshot();
  assert.deepEqual({persistence:after.persistence,error:after.persistenceError,durable:after.durableWrites},
    {persistence:'session-only',error:true,durable:0});
  assert.deepEqual(after.badges,['camera-tag']);
  const reloaded=createLedger(store,['camera-tag']).snapshot();
  assert.deepEqual(reloaded.badges,[]);
});

test('throwing patch-write failure correctly switches to page-only persistence',()=>{
  const store=new MemoryStore();
  const ledger=createLedger(store,['camera-tag']);
  const launch=ledger.begin('standalone',null,'camera-tag');
  store.throwPrefix='ndwc.c1.patch.v2.';
  assert.equal(ledger.finish(finish(launch)),'accepted');
  const after=ledger.snapshot();
  assert.equal(after.persistence,'session-only');
  assert.equal(after.persistenceError,true);
  assert.equal(after.durableWrites,0);
});
