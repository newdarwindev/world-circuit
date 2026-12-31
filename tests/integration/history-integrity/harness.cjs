'use strict';
const vm=require('node:vm');
const fs=require('node:fs');
const path=require('node:path');
const root=path.resolve(__dirname,'../../..');
const frozen=path.join(root,'dist/dev22/source');

class MemoryStore {
  constructor(){this.data=new Map();this.onSet=null}
  get length(){return this.data.size}
  key(i){return [...this.data.keys()][i]??null}
  getItem(k){return this.data.has(String(k))?this.data.get(String(k)):null}
  setItem(k,v){this.data.set(String(k),String(v));this.onSet?.(String(k),String(v))}
  removeItem(k){this.data.delete(String(k))}
  clear(){this.data.clear()}
  get(k){return this.getItem(k)}
  set(k,v){this.setItem(k,JSON.stringify(v))}
}
function makeLedger(store,nonce){
  const source=fs.readFileSync(path.join(frozen,'src/core/persistence/ledger.js'),'utf8');
  const bytes=Buffer.from(nonce,'hex');let at=0;
  const ctx=vm.createContext({Map,Set,Array,Object,Number,String,Math,JSON,Date,Uint8Array,
    crypto:{getRandomValues(out){for(let i=0;i<out.length;i++)out[i]=bytes[at++%bytes.length];return out}},
    WCTour:{verify:()=>({ok:false}),restore:()=>null}});
  vm.runInContext(source+'\n;globalThis.__createCircuitLedger=createCircuitLedger;',ctx,{filename:'dev22-ledger.js'});
  return ctx.__createCircuitLedger(store,['camera-tag']);
}
function win(ledger,score=[1,0]){
  const launch=ledger.begin('standalone',null,'camera-tag');
  const d={type:'ndwc:finish',mode_id:'camera-tag',modeVersion:'v1',entryId:launch.entryId,
    runId:launch.runId,resultId:'result-'+launch.runId,score,outcome:'win',assisted:false};
  const status=ledger.finish(d,null,120);
  if(status!=='accepted')throw new Error('setup result not accepted: '+status);
  return {launch,d,snapshot:ledger.snapshot()};
}
function makeFilmEnvironment(store,ledger,nonce,sourcePath=path.join(frozen,'src/hub/recordings.js')){
  const localStorage=new Proxy(store,{ownKeys(target){return [...new Set([...Reflect.ownKeys(target),...target.data.keys()])]},
    getOwnPropertyDescriptor(target,key){if(target.data.has(String(key)))return {enumerable:true,configurable:true,value:target.data.get(String(key)),writable:true};return Reflect.getOwnPropertyDescriptor(target,key)}});
  const ctx=vm.createContext({Map,Set,Array,Object,Number,String,Math,JSON,Date,URL,console,
    localStorage,ledger,WCRevision:'fixture-build',catalog:[{mode_id:'camera-tag',rulesDigest:'a'.repeat(64)}],
    channel:{visit:{reduced:false,challenge:false,venue:'canopy'}},
    WCFormat:{assertAttempt(){},assertResult(){},checksum:x=>JSON.stringify(x),validateReplayRecord:()=>({ok:true})}});
  const source=fs.readFileSync(sourcePath,'utf8');
  vm.runInContext(source+'\n;globalThis.__film={keepClip,readClip,clipIndex,clipCache};',ctx,{filename:'dev22-recordings.js'});
  const film=ctx.__film;
  function save(result){
    const a={v:1,modeId:'camera-tag',modeVersion:'v1',entryId:result.launch.entryId,runId:result.launch.runId,
      resultId:'result-'+result.launch.runId,route:'standalone',seed:17,attempt:1,frame:1,tick:120};
    const r={v:1,modeId:'camera-tag',modeVersion:'v1',entryId:a.entryId,runId:a.runId,resultId:a.resultId,
      outcome:'win',reason:'round-complete',score:[1,0],assist:'standard',qualifying:true,tick:120};
    const tape={tick:120,inputs:[],events:[],terminals:[{tick:120,score:[1,0],outcome:'win',assisted:false}],
      checkpoints:[{tick:0,frame:1,state:{},eventOffset:0},{tick:120,frame:1,state:{},eventOffset:0}]};
    film.keepClip(a,r,tape,{mode_id:'camera-tag',rulesDigest:'a'.repeat(64)});
  }
  return {film,save};
}
module.exports={MemoryStore,makeLedger,win,makeFilmEnvironment,frozen,root};
