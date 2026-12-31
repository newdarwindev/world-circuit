'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const F=require('../../src/core/runtime/schema.js');
const source=fs.readFileSync('src/core/persistence/ledger.js','utf8');
const make=vm.runInNewContext(source+'\ncreateCircuitLedger;');
class Storage{
  data=new Map();
  get length(){return this.data.size}
  key(i){return [...this.data.keys()][i]??null}
  getItem(k){return this.data.get(k)??null}
  setItem(k,v){this.data.set(k,v)}
  removeItem(k){this.data.delete(k)}
}
const modes=['portal-arcade','windowball','camera-tag'];
const wire=(r,score,outcome)=>({type:'ndwc:finish',mode_id:r.modeId,modeVersion:'v1',entryId:r.entryId,runId:r.runId,resultId:'result-'+r.runId,score,outcome,assisted:false});
const courtFacts={rally:7,bankShot:true};
test('only Windowball can open a Circuit attempt. Classic wire stays valid',()=>{
  const r={type:'ndwc:attempt',mode_id:'windowball',visit:1,attempt:1,action:'begin',modeVersion:'v1'};
  assert.ok(F.normalizeLegacyBridge(r));
  assert.equal(F.normalizeLegacyBridge({...r,variant:'circuit'})?.variant,'circuit');
  for(const row of [{variant:'random'},{variant:'circuit',mode_id:'zoo-shift'},{variant:'circuit',action:'abandon'}])
    assert.equal(F.normalizeLegacyBridge({...r,...row}),null);
});
test('a tied Circuit match must reach the overtime deadline. No tie unlocks',()=>{
  const st=new Storage(),l=make(st,modes);
  const first=l.begin('standalone',null,'windowball','circuit',1550);
  const draw=wire(first,[2,2],'draw');
  assert.equal(l.finish(draw,courtFacts,9000),'invalid');
  assert.equal(l.finish(draw,courtFacts,10549),'invalid');
  assert.equal(l.finish(wire(first,[3,3],'draw'),courtFacts,10550),'invalid');
  assert.equal(l.finish(draw,courtFacts,10550),'accepted');
  assert.equal(l.finish(draw,courtFacts,10550),'duplicate');
  const fresh=make(st,modes);
  const s=fresh.snapshot();
  assert.equal(s.history[0].outcome,'draw');
  assert.equal(s.history[0].qualifying,false);
  assert.equal(s.court.count,1);
  assert.equal(s.court.rally,7);
  assert.equal(s.badges.length,0);
  assert.equal(fresh.finish(draw,courtFacts,10550),'duplicate');
  const classic=fresh.begin('standalone',null,'windowball');
  assert.equal(fresh.finish(wire(classic,[1,1],'draw'),courtFacts,10550),'invalid');
  assert.equal(fresh.finish(wire(classic,[5,4],'win'),courtFacts,19521),'accepted');
  assert.equal(fresh.snapshot().badges.length,1);
});
test('a 30 second side rally and Circuit scores retain strict bounds',()=>{
  const st=new Storage(),l=make(st,modes);
  const visit=l.begin('side-rally',null,'windowball','circuit',100);
  assert.equal(l.finish(wire(visit,[0,0],'draw'),courtFacts,1899),'invalid');
  assert.equal(l.finish(wire(visit,[2,0],'win'),courtFacts,1900),'invalid');
  assert.equal(l.finish(wire(visit,[0,0],'draw'),courtFacts,1900),'accepted');
  assert.equal(l.snapshot().profileRevision,0);
  const full=l.begin('standalone',null,'windowball','circuit',100);
  assert.equal(l.finish(wire(full,[4,2],'win'),courtFacts,7800),'invalid');
  assert.equal(l.finish(wire(full,[2,1],'win'),courtFacts,6500),'invalid');
  assert.equal(l.finish(wire(full,[2,1],'win'),courtFacts,7300),'accepted');
  assert.equal(l.snapshot().profileRevision,1);
  assert.equal(l.snapshot().badges.length,1);
});
test('Portal recipes carry one bounded layout and no free text',()=>{
  const valid=body=>F.validateGameEvent({tick:480,order:1,frame:1,body}).ok;
  const recipe={type:'recipe',toy:0,block:'spring',cells:[1,4,7]};
  for(const [toy,block] of ['spring','blink','turn','sponge'].entries()){
    assert.equal(valid({...recipe,toy,block}),true);
  }
  for(const delta of [{cells:[]},{cells:[1,1]},{cells:[5,3]},{cells:[-1]},{cells:[36]},{cells:[1,2,3,4,5]},
      {toy:8},{block:'blink'},{caption:'text should not be kept'}]){
    assert.equal(valid({...recipe,...delta}),false);
  }
});

test('Only a completed standard cabinet may supply the court. Reload and duplicate are idempotent',()=>{
  const store=new Storage(),first=make(store,modes);
  const recipe={type:'recipe',toy:0,block:'spring',cells:[1,2,3,6]};
  const a=first.begin('standalone',null,'portal-arcade'),win=wire(a,[1,0],'win');
  assert.equal(first.snapshot().block,null);
  for(const invalid of [{cells:[3,1]},{cells:[36]},{toy:1},{block:'wrong'},{type:'tape'},{text:'other'}]){
    assert.equal(first.finish(win,null,305,{...recipe,...invalid}),'invalid');
  }
  assert.equal(first.finish(wire(a,[0,0],'loss'),null,305,recipe),'invalid');
  assert.equal(first.finish({...win,assisted:true},null,305,recipe),'invalid');
  assert.equal(first.finish(win,null,305,recipe),'accepted');
  assert.equal(first.finish(win,null,305,recipe),'duplicate');
  assert.equal(first.finish(win,null,305,{...recipe,cells:[1]}),'conflict');
  assert.equal(first.snapshot().block,'spring');
  recipe.cells.pop();
  const replay=make(store,modes);
  assert.equal(replay.snapshot().block,'spring');
  assert.equal(replay.finish(win,null,305,recipe),'conflict');
  const practice=replay.begin('practice',null,'portal-arcade');
  assert.equal(replay.finish(wire(practice,[1,0],'win'),null,308,recipe),'invalid');
  assert.equal(replay.finish(wire(practice,[1,0],'win'),null,308),'accepted');
  assert.equal(replay.snapshot().profileRevision,1);
  replay.reset();
  assert.equal(make(store,modes).snapshot().block,null);
});
test('A changed recipe never substitutes a different court effect for the signed layout',()=>{
  const s=new Storage(),l=make(s,modes);
  const r=l.begin('standalone',null,'portal-arcade');
  assert.equal(l.finish(wire(r,[1,0],'win'),null,500,{type:'recipe',toy:2,block:'turn',cells:[9]}),'accepted');
  assert.equal(l.snapshot().block,'turn');
  const key=[...s.data.keys()].find(k=>k.startsWith('ndwc.c1.patch.v2.'));
  const row=JSON.parse(s.getItem(key));
  row.recipe={...row.recipe,block:'sponge',toy:3};
  s.setItem(key,JSON.stringify(row));
  assert.equal(make(s,modes).snapshot().block,null);
});

test('a nested guest cannot consume the active run or reset its ordinal',()=>{
  const l=make(new Storage(),modes);
  const first=l.begin('standalone',null,'portal-arcade');
  const retry=l.begin('standalone',first);
  assert.equal(retry.ordinal,2);
  const resume=l.suspend();
  const kid=l.begin('side-rally',null,'windowball','circuit');
  assert.equal(l.finish(wire(retry,[1,0],'win'),null,202),'stale');
  assert.equal(resume(),false);
  assert.equal(l.finish(wire(kid,[1,0],'win'),courtFacts,311),'accepted');
  assert.equal(l.snapshot().history.length,0);
  assert.equal(resume(),true);
  assert.equal(l.snapshot().activeRunId,retry.runId);
  assert.equal(l.finish(wire(retry,[1,0],'win'),null,202),'accepted');
  assert.equal(resume(),false);
  assert.equal(l.snapshot().profileRevision,1);
  assert.equal(l.begin('standalone',retry).ordinal,3);
});
test('a suspended parent is invalid after reset even when the child already ended',()=>{
  const store=new Storage(),l=make(store,modes),sibling=make(store,modes);
  const first=l.begin('standalone',null,'camera-tag'),resume=l.suspend();
  const child=l.begin('side-rally',null,'windowball','circuit');
  assert.equal(l.finish(wire(child,[0,1],'loss'),courtFacts,401),'accepted');
  assert.equal(sibling.reset(),true);
  assert.equal(resume(),false);
  assert.equal(l.finish(wire(first,[10,0],'win'),null,602),'stale');
  assert.equal(l.snapshot().profileRevision,0);
});
test('a local Mutation fact is bounded, unambiguous and seat specific',()=>{
  const valid=(seat,choice)=>F.validateGameEvent({tick:1,frame:1,order:1,body:{type:'decision',seat,choice}}).ok;
  for(const c of ['vote-open','solo-a','table-cancel','table-confirm','table-vote-0-p01'])
    assert.ok(valid(0,c));
  assert.ok(valid(1,'table-vote-1-l04'));
  assert.ok(!valid(0,'table-pass-1'));
  assert.ok(!valid(1,'table-vote-0-l04'));
  assert.ok(!valid(0,'free input'));
});
