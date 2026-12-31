'use strict';
const assert=require('node:assert/strict');
const {MemoryStore,makeLedger,win,makeFilmEnvironment}=require('./harness.cjs');
const schema=require('../../../dist/dev22/source/src/core/runtime/schema.js');
const passed=[],findings=[];function test(name,fn){fn();passed.push(name)}

test('two stale concurrent ledgers persist both independent rewards after refresh',()=>{
  const store=new MemoryStore(),a=makeLedger(store,'11'.repeat(16)),b=makeLedger(store,'22'.repeat(16));
  const ar=win(a),br=win(b);
  assert.equal(ar.snapshot.history.length,1);assert.equal(br.snapshot.history.length,1);
  a.refresh(null);b.refresh(null);
  assert.equal(a.snapshot().profileRevision,2);assert.equal(b.snapshot().profileRevision,2);
  const reloaded=makeLedger(store,'33'.repeat(16)).snapshot();
  assert.equal(reloaded.profileRevision,2);assert.equal(reloaded.history.length,2);
  assert.equal(reloaded.badges.filter(x=>x==='camera-tag').length,1);
});

test('corrupt patch JSON and inherited-key row cannot inject a reward or poison valid rows',()=>{
  const store=new MemoryStore(),good=makeLedger(store,'44'.repeat(16));
  win(good);
  const prefix='ndwc.c1.patch.v2.';
  store.setItem(prefix+'damaged-json','{not json');
  store.setItem(prefix+'inherited','{"__proto__":{"v":2,"patch":{"result":{"modeId":"director-cut"}}}}');
  const reloaded=makeLedger(store,'55'.repeat(16)).snapshot();
  assert.equal(reloaded.persistence,'local');assert.equal(reloaded.persistenceError,false);
  assert.equal(reloaded.profileRevision,1);assert.equal(reloaded.history.length,1);
  assert.equal(Object.prototype.modeId,undefined);
});

test('reset interleaved between patch write and readback leaves the writer stale even after reset event',()=>{
  const store=new MemoryStore(),writer=makeLedger(store,'aa'.repeat(16)),resetter=makeLedger(store,'bb'.repeat(16));
  const launch=writer.begin('standalone',null,'camera-tag');let fired=false;
  store.onSet=key=>{
    if(!fired&&key.startsWith('ndwc.c1.patch.v2.')){fired=true;assert.equal(resetter.reset(),true)}
  };
  const d={type:'ndwc:finish',mode_id:'camera-tag',modeVersion:'v1',entryId:launch.entryId,
    runId:launch.runId,resultId:'result-'+launch.runId,score:[1,0],outcome:'win',assisted:false};
  assert.equal(writer.finish(d,null,120),'accepted');
  const resetKey='ndwc.c1.reset.v2';assert.ok(store.getItem(resetKey));
  assert.equal([...store.data.keys()].some(k=>k.startsWith('ndwc.c1.patch.v2.')),false);
  writer.refresh(resetKey); // mirrors the storage event received by the writer tab
  const stale=writer.snapshot();
  assert.equal(stale.persistence,'session-only');assert.deepEqual(stale.badges,['camera-tag']);
  findings.push({id:'HI-02',severity:'high',trace:'The patch setItem hook synchronously interleaves a second ledger reset before the writer reads the patch back. Reset durably writes a new marker and retires the just-written old-generation row. Writer sees readback null, flips storageOk=false, then its reset-key refresh refuses to load the durable marker because refresh only loads generations while storageOk is true. The writer continues to show its old session-only badge after the reset notification.',impact:'A durable cross-tab reset does not clear a tab that was concurrently writing a result; the page keeps stale progress and its old identity epoch.',recommendation:'Allow refresh of a reset marker to recover/reconcile generation even after a failed patch readback, or distinguish transient missing-row/reset races from a storage capability failure and always re-read/clear on reset events.'});
});

test('schema rejects inherited or unexpected replay setup keys while accepting a plain local object',()=>{
  const setup={ordinal:1,terminals:[{tick:1,outcome:'win',score:[1,0],assisted:false}],reduced:false,challenge:false,venue:'canopy'};
  const valid={v:1,pins:{v:1,build:'fixture-build',rulesDigest:'a'.repeat(64),modeId:'camera-tag',modeVersion:'v1',hz:60,rng:'lcg32-v1'},
    attempt:{v:1,modeId:'camera-tag',modeVersion:'v1',entryId:'e-'+'66'.repeat(16)+'-1',runId:'r-'+'66'.repeat(16)+'-2',resultId:'result-r-'+'66'.repeat(16)+'-2',route:'standalone',seed:1,attempt:1,frame:1,tick:0},
    setup,inputs:[],events:[],results:[],checkpoints:[{tick:0,frame:1,state:{},eventOffset:0,stateChecksum:schema.checksum({}),eventChecksum:schema.checksum([])}],endTick:1};
  valid.checksum=schema.checksum(valid);
  assert.equal(schema.validateReplayRecord(valid).ok,true);
  const inherited=JSON.parse(JSON.stringify(valid));
  Object.defineProperty(inherited.setup,'__proto__',{value:{trap:true},enumerable:true});
  assert.equal(schema.validateReplayRecord(inherited).ok,false);
  assert.equal(Object.prototype.trap,undefined);
});

test('replay result and terminal must identify the same run and actual ending tick',()=>{
  const rec={v:1,pins:{v:1,build:'fixture-build',rulesDigest:'a'.repeat(64),modeId:'camera-tag',modeVersion:'v1',hz:60,rng:'lcg32-v1'},
    attempt:{v:1,modeId:'camera-tag',modeVersion:'v1',entryId:'e-'+'77'.repeat(16)+'-1',runId:'r-'+'77'.repeat(16)+'-2',resultId:'result-r-'+'77'.repeat(16)+'-2',route:'standalone',seed:9,attempt:1,frame:1,tick:0},
    setup:{ordinal:1,terminals:[{tick:5,outcome:'win',score:[1,0],assisted:false}],reduced:false,challenge:false,venue:'canopy'},inputs:[],
    events:[{tick:5,order:1,frame:1,body:{type:'finished',resultId:'result-r-'+'77'.repeat(16)+'-2',outcome:'win'}}],
    results:[{v:1,modeId:'camera-tag',modeVersion:'v1',entryId:'e-'+'77'.repeat(16)+'-1',runId:'r-'+'77'.repeat(16)+'-2',resultId:'result-r-'+'77'.repeat(16)+'-2',outcome:'win',reason:'round-complete',score:[1,0],assist:'standard',qualifying:true,tick:5}],
    checkpoints:[{tick:0,frame:1,state:{},eventOffset:0,stateChecksum:schema.checksum({}),eventChecksum:schema.checksum([])},{tick:5,frame:1,state:{},eventOffset:1,stateChecksum:schema.checksum({}),eventChecksum:schema.checksum([{tick:5,order:1,frame:1,body:{type:'finished',resultId:'result-r-'+'77'.repeat(16)+'-2',outcome:'win'}}])}],endTick:5};
  rec.checksum=schema.checksum(rec);
  assert.equal(schema.validateReplayRecord(rec).ok,true);
  rec.events[0].body.resultId='result-r-'+'77'.repeat(16)+'-3';
  delete rec.checksum;rec.checksum=schema.checksum(rec);
  assert.equal(schema.validateReplayRecord(rec).ok,false);
});

test('concurrent result film save currently deletes a fresh film outside the stale tab history',()=>{
  const store=new MemoryStore(),a=makeLedger(store,'88'.repeat(16)),b=makeLedger(store,'99'.repeat(16));
  const first=win(a);const filmA=makeFilmEnvironment(store,a,'a').film;filmA.keepClip(
    {v:1,modeId:'camera-tag',modeVersion:'v1',entryId:first.launch.entryId,runId:first.launch.runId,resultId:'result-'+first.launch.runId,route:'standalone',seed:1,attempt:1,frame:1,tick:120},
    {v:1,modeId:'camera-tag',modeVersion:'v1',entryId:first.launch.entryId,runId:first.launch.runId,resultId:'result-'+first.launch.runId,outcome:'win',reason:'round-complete',score:[1,0],assist:'standard',qualifying:true,tick:120},
    {tick:120,inputs:[],events:[],terminals:[{tick:120,score:[1,0],outcome:'win',assisted:false}],checkpoints:[{tick:0,frame:1,state:{},eventOffset:0},{tick:120,frame:1,state:{},eventOffset:0}]},{mode_id:'camera-tag',rulesDigest:'a'.repeat(64)});
  const clipA='ndwc.film.v1.'+a.snapshot().epoch+'.result-'+first.launch.runId;
  assert.ok(store.getItem(clipA));
  const second=win(b); // b's snapshot predates first's accepted result
  const filmB=makeFilmEnvironment(store,b,'b');filmB.save(second);
  const clipB='ndwc.film.v1.'+b.snapshot().epoch+'.result-'+second.launch.runId;
  assert.ok(store.getItem(clipB));
  assert.equal(store.getItem(clipA),null,'B removed A\'s valid film because A was absent from B\'s stale history window');
  findings.push({id:'HI-01',severity:'high',trace:'Tab B was initialized before Tab A accepted its result. A commits result A and saves film A. B then commits result B using its still-stale profile snapshot; `keepClip` enumerates A and B films but computes retention from B history only, so A is deleted.',impact:'A concurrent successful result keeps its score but loses its replay before its own history is evicted.',recommendation:'Before pruning, read/validate current same-epoch result rows or make film pruning epoch/generation-safe with an append-only mark/sweep that preserves clips whose result fact exists in the shared journal.'});
});

module.exports={passed,findings};
