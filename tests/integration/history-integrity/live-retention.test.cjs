'use strict';
const assert=require('node:assert/strict');
const path=require('node:path');
const {MemoryStore,makeFilmEnvironment,root}=require('./harness.cjs');
const passed=[];function test(name,fn){fn();passed.push(name)}
const liveRecordings=path.join(root,'src/hub/recordings.js');
const epoch='a1'.repeat(16),id=n=>'result-r-'+String(n).padStart(32,'0')+'-'+n;
function clipRow(store,n,size=100000){store.setItem('ndwc.film.v1.'+epoch+'.'+id(n),'x'.repeat(size))}
function stateFor(count,historyFrom=1){
  const journal=Array.from({length:count},(_,i)=>({resultId:id(i+1)}));
  const history=Array.from({length:Math.min(12,count-historyFrom+1)},(_,i)=>({resultId:id(historyFrom+i)}));
  return {epoch,persistence:'local',journal,history};
}
function save(film,n){film.save({launch:{entryId:'e-'+String(n).padStart(32,'0')+'-'+n,runId:'r-'+String(n).padStart(32,'0')+'-'+n}})}

test('13-result retention keeps recent records within the 820000 string budget',()=>{
  const store=new MemoryStore();for(let n=1;n<=12;n++)clipRow(store,n,100000);
  const ledger={snapshot:()=>stateFor(13,2)};
  const film=makeFilmEnvironment(store,ledger,'c1',liveRecordings);
  save(film,13);
  const prefix='ndwc.film.v1.'+epoch+'.',keys=[...store.data.keys()].filter(k=>k.startsWith(prefix));
  assert.ok(store.getItem(prefix+id(13)),'new film written');
  assert.equal(store.getItem(prefix+id(1)),null,'outside twelve item history evicted');
  assert.ok(store.getItem(prefix+id(12)));assert.ok(store.getItem(prefix+id(5)));
  assert.equal(store.getItem(prefix+id(4)),null,'oldest retained candidate trimmed by byte budget');
  assert.ok(keys.length<=12);
  assert.ok(keys.reduce((sum,key)=>sum+(store.getItem(key)?.length||0),0)<=820000);
});

test('failed current film write leaves already retained history films in place',()=>{
  const store=new MemoryStore();for(let n=2;n<=12;n++)clipRow(store,n,50000);
  const prefix='ndwc.film.v1.'+epoch+'.';
  const keep=[...Array(11)].map((_,i)=>prefix+id(i+2));
  const ledger={snapshot:()=>stateFor(13,2)};
  const original=store.setItem.bind(store);store.setItem=(key,value)=>{if(key===prefix+id(13))throw Error('synthetic quota failure');return original(key,value)};
  const film=makeFilmEnvironment(store,ledger,'c2',liveRecordings);save(film,13);
  assert.equal(store.getItem(prefix+id(13)),null);
  assert.ok(keep.every(key=>store.getItem(key)!==null),'all in-history files survive failed current write');
});

test('same-epoch late film absent from stale journal is left untouched',()=>{
  const store=new MemoryStore(),late=prefixFor(id(1));store.setItem(late,'late-arriving-valid-film');
  const ledger={snapshot:()=>({epoch,persistence:'local',journal:[{resultId:id(13)}],history:[{resultId:id(13)}]})};
  const film=makeFilmEnvironment(store,ledger,'c3',liveRecordings);save(film,13);
  assert.equal(store.getItem(late),'late-arriving-valid-film');
  assert.ok(store.getItem(prefixFor(id(13))));
});
function prefixFor(resultId){return 'ndwc.film.v1.'+epoch+'.'+resultId}
module.exports={passed};
