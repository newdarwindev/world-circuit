'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),crypto=require('node:crypto'),fs=require('node:fs');
const {SOURCE_PATH,SOURCE_SHA256,NATIVE,WorldAnarchyEpisode}=require('./port');

function inputAt(seed,tick){let x=(seed+Math.imul(tick+1,0x9e3779b1))>>>0;x^=x>>>16;x=Math.imul(x,0x7feb352d)>>>0;x^=x>>>15;return{right:x%3!==0,left:x%3===0,jump:x%11===0,dash:x%73===0,bridge:false}}
function hash(x){return crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex')}

test('source SHA pins native course generator and step functions',()=>{
 const source=fs.readFileSync(SOURCE_PATH,'utf8');assert.equal(crypto.createHash('sha256').update(source).digest('hex'),SOURCE_SHA256);
 assert.equal(NATIVE.rooms.length,4);assert.equal(NATIVE.fresh(12).level.length,24);
});
test('20 scripted 300-tick traces match direct source transitions at every tick',()=>{
 for(let run=0;run<20;run++){
  const seed=12+run,env=new WorldAnarchyEpisode({seed});env.step('start');const expected=NATIVE.fresh(seed);expected.mode='run';
  for(let t=0;t<300;t++){
   const input=inputAt(seed,t),key=input.dash?'dash':input.jump?'jump':undefined;
   const result=env.step({type:'control',key,input});if(key)NATIVE.action(expected,key);NATIVE.step(expected,input,false);
   assert.deepEqual(result.observation.state.position,{x:expected.x,y:expected.y});
   assert.equal(result.observation.state.tick,expected.t);
   assert.equal(result.observation.state.score,expected.score);
   assert.equal(result.observation.state.hp,expected.hp);
  }
 }
});
test('invalid actions do not advance state and explicit start enters native run phase',()=>{
 const e=new WorldAnarchyEpisode({seed:104}),before=e.observe();assert.equal(e.step('tick').accepted,false);
 assert.deepEqual(e.observe(),before);e.step('start');assert.equal(e.observe().state.mode,'run');
});
test('same seed and control trace reproduces a stable terminal loss and digest',()=>{
 const run=seed=>{const e=new WorldAnarchyEpisode({seed});e.step('start');for(let t=0;t<2200&&!e.observe().terminal;t++)e.step({type:'control',key:t%83===0?'jump':undefined,input:{right:true,jump:t%83===0}});return e};
 const a=run(12),b=run(12);assert.deepEqual(a.observe().terminalResult,b.observe().terminalResult);assert.equal(a.replayDigest(),b.replayDigest());
});
test('exported state fixtures retain their deterministic source-derived digests',()=>{
 const file=JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'parity-fixtures.json'),'utf8'));
 assert.equal(file.sourceSha256,SOURCE_SHA256);assert.equal(file.traces.length,20);
 for(const trace of file.traces){const e=new WorldAnarchyEpisode({seed:trace.seed});e.step('start');const hashes=[hash(e.observe().state)];
  for(const action of trace.actions){const result=e.step(action);hashes.push(hash(result.observation.state))}
  assert.deepEqual(hashes,trace.stateSha256ByTick,trace.traceId);assert.equal(e.replayDigest(),trace.replaySha256,trace.traceId);
 }
});
