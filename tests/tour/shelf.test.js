'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const Tour = require('../../src/core/rules/tour.js');
const Shelf = require('../../src/core/rules/shelf.js');

const MODES = ['portal-arcade','zoo-shift','game-mutation','camera-tag'];
const hex = n => n.toString(16).padStart(32,'0');
const epoch = 'a'.repeat(32);
class Store {
  constructor(entries=[]) { this.data = new Map(entries); this.beforeSet = null; }
  get length() { return this.data.size; }
  key(i) { return [...this.data.keys()][i] ?? null; }
  getItem(k) { return this.data.has(k) ? this.data.get(k) : null; }
  setItem(k,v) { if (this.beforeSet) this.beforeSet(k,String(v)); this.data.set(k,String(v)); }
  removeItem(k) { this.data.delete(k); }
}
function completeTour(id, serialBase) {
  let state = Tour.start({id,seats:[0],modes:MODES.slice(),tick:0,fallback:MODES[0],rotation:0});
  const journals = [];
  for (let n=0; n<3; n++) {
    const closed = Tour.close(state,state.poll.closesAt);
    assert.notEqual(closed,state);
    state = closed;
    const serial = serialBase+n, modeId=state.selectedMode;
    const attempt = {v:1,modeId,modeVersion:'v1',entryId:`e-${hex(serial)}-${serial}`,
      runId:`r-${hex(serial+1000)}-${serial}`,resultId:`result-r-${hex(serial+1000)}-${serial}`,
      route:'standalone',seed:31,attempt:1,frame:1,tick:0};
    state = Tour.launch(state,attempt);
    const result={v:1,modeId,modeVersion:'v1',entryId:attempt.entryId,runId:attempt.runId,resultId:attempt.resultId,
      outcome:'win',reason:'round-complete',score:[3,1],assist:'standard',qualifying:true,tick:100+n};
    state=Tour.terminal(state,result);
    journals.push({resultId:result.resultId,modeId,route:'standalone',outcome:'win',assisted:false,score:[3,1],completedAt:200+n});
    if(n<2) state=Tour.revote(state,{tick:state.pollHistory.at(-1).result.closedAt,fallback:MODES.find(m=>!state.stamps.some(s=>s.modeId===m))});
  }
  assert.equal(state.phase,'complete');
  return {state,journal:journals};
}
const combinedJournal=(...rows)=>rows.flatMap(x=>x.journal);

test('a complete tour commits a durable receipt and reload validates it against the live journal',()=>{
  const store=new Store(),shelf=Shelf.open(store),one=completeTour('tour-one',1);
  assert.equal(shelf.refresh(epoch,one.journal).persistence,'none');
  const committed=shelf.commit(epoch,one.journal,one.state);
  assert.equal(committed.earned,true);
  assert.equal(committed.persistence,'local');
  assert.equal(committed.receipts.length,1);
  assert.equal(committed.receipts[0].id,'tour-one');
  assert.equal(store.getItem(`ndwc.c1.tour.v1.${epoch}.tour-one`)!==null,true);
  const reopened=Shelf.open(store).refresh(epoch,one.journal);
  assert.equal(reopened.persistence,'local');
  assert.equal(reopened.receipts[0].state.phase,'complete');
  assert.equal(reopened.earned,true);
});

test('three terminal facts must match distinct standalone standard journal results',()=>{
  const shelf=Shelf.open(new Store()),one=completeTour('tour-proof',20);
  const bad=one.journal.map((row,i)=>i===1?{...row,score:[2,1]}:row);
  assert.equal(shelf.commit(epoch,bad,one.state).earned,false);
  assert.equal(shelf.snapshot().receipts.length,0);
  const placeholder=one.journal.map((row,i)=>i===0?{resultId:row.resultId}:row);
  assert.equal(shelf.commit(epoch,placeholder,one.state).earned,false);
  const guest=one.journal.map((row,i)=>i===2?{...row,route:'portal-guest'}:row);
  assert.equal(shelf.commit(epoch,guest,one.state).earned,false);
  assert.equal(shelf.snapshot().receipts.length,0);
  assert.equal(shelf.commit(epoch,[...one.journal,{resultId:'result-r-'+hex(9001)+'-1'}],one.state).earned,true,
    'an unrelated RC1 result placeholder is filtered before WCTour.restore');
});

test('duplicate tour IDs are idempotent and conflicting snapshots cannot replace a receipt',()=>{
  const store=new Store(),shelf=Shelf.open(store),one=completeTour('tour-dup',30);
  assert.equal(shelf.commit(epoch,one.journal,one.state).receipts.length,1);
  assert.equal(shelf.commit(epoch,one.journal,one.state).receipts.length,1);
  const other=completeTour('tour-dup',40);
  assert.equal(shelf.commit(epoch,combinedJournal(one,other),other.state).receipts[0].state.attempts[0].attempt.runId,
    one.state.attempts[0].attempt.runId);
  assert.equal(store.data.size,1);
});

test('two reentrant tabs preserve independent durable completions and expose one shelf award',()=>{
  const store=new Store(),a=Shelf.open(store),b=Shelf.open(store);
  const one=completeTour('tour-alpha',50),two=completeTour('tour-beta',60),journal=combinedJournal(one,two);
  let nested=false;
  store.beforeSet=key=>{
    if(!nested&&key.endsWith('.tour-alpha')){
      nested=true;
      assert.equal(b.commit(epoch,journal,two.state).receipts.length,1);
    }
  };
  const result=a.commit(epoch,journal,one.state);
  store.beforeSet=null;
  const merged=Shelf.open(store).refresh(epoch,journal);
  assert.equal(merged.earned,true);
  assert.equal(merged.persistence,'local');
  assert.deepEqual(merged.receipts.map(row=>row.id).sort(),['tour-alpha','tour-beta']);
  assert.equal(Object.keys(result).sort().join('|'),'earned|persistence|receipts');
});

test('only the current epoch is visible; session-only receipts do not cross a reset',()=>{
  const store=new Store(),shelf=Shelf.open(store),one=completeTour('tour-epoch',70);
  const session='session-'+'b'.repeat(32);
  const inMemory=shelf.commit(session,one.journal,one.state);
  assert.equal(inMemory.persistence,'session-only');
  assert.equal(store.data.size,0);
  assert.equal(shelf.refresh('c'.repeat(32),one.journal).earned,false);
  assert.equal(shelf.snapshot().receipts.length,0);
  assert.equal(shelf.refresh(session,one.journal).earned,false);
});

test('receipts are capped at four and retire removes only the selected epoch namespace',()=>{
  const store=new Store([['unrelated.keep','yes'],[`ndwc.c1.tour.v1.${'d'.repeat(32)}.old-tour`,'old']]);
  const shelf=Shelf.open(store),states=Array.from({length:5},(_,i)=>completeTour(`tour-cap-${i}`,100+i*3));
  for(let i=0;i<states.length;i++) shelf.commit(epoch,combinedJournal(...states.slice(0,i+1)),states[i].state);
  assert.equal(shelf.snapshot().receipts.length,4);
  assert.equal([...store.data.keys()].filter(k=>k.startsWith(`ndwc.c1.tour.v1.${epoch}.`)).length,4);
  shelf.retire(epoch);
  assert.equal(shelf.snapshot().earned,false);
  assert.equal([...store.data.keys()].some(k=>k.startsWith(`ndwc.c1.tour.v1.${epoch}.`)),false);
  assert.equal(store.getItem('unrelated.keep'),'yes');
  assert.equal(store.getItem(`ndwc.c1.tour.v1.${'d'.repeat(32)}.old-tour`),'old');
});

test('invalid or corrupted receipts fail closed and unavailable storage degrades to this shelf instance',()=>{
  const one=completeTour('tour-denied',130),store=new Store(),shelf=Shelf.open(store);
  const badState={...one.state,points:99};
  assert.equal(shelf.commit(epoch,one.journal,badState).earned,false);
  store.setItem(`ndwc.c1.tour.v1.${epoch}.tour-bad`,JSON.stringify({v:1,epoch,id:'tour-bad',completedAt:1,state:badState}));
  assert.equal(Shelf.open(store).refresh(epoch,one.journal).earned,false);
  const denied={get length(){throw Error('denied')},key(){throw Error('denied')},getItem(){throw Error('denied')},setItem(){throw Error('denied')},removeItem(){throw Error('denied')}};
  const local=Shelf.open(denied).commit(epoch,one.journal,one.state);
  assert.equal(local.earned,true);
  assert.equal(local.persistence,'session-only');
  assert.equal(Shelf.open(denied).snapshot().earned,false);
});

test('browser global and CommonJS expose the same shelf factory without browser-only dependencies',()=>{
  const context=vm.createContext({});
  for(const file of ['ballot.js','tour.js','shelf.js'])
    vm.runInContext(fs.readFileSync(path.join(__dirname,'../../src/core/rules',file),'utf8'),context,{filename:file});
  assert.equal(typeof context.WCTourShelf.open,'function');
  assert.equal(typeof context.WCTourShelf.open(null).refresh,'function');
  assert.equal(typeof Shelf.open,'function');
  assert.equal(typeof Tour.save,'function');
});
