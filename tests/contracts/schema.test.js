'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const F = require('../../src/core/runtime/schema.js');

const entryId = 'e-'+'0123456789abcdef0123456789abcdef'+'-1';
const runId = 'r-'+'fedcba9876543210fedcba9876543210'+'-2';
const result = {v:1,modeId:'camera-tag',modeVersion:'v1',entryId,runId,resultId:'result-'+runId,
  outcome:'win',reason:'gate',score:[10,0],assist:'standard',qualifying:true,tick:90};
const attempt = {v:1,modeId:'camera-tag',modeVersion:'v1',entryId,runId,resultId:'result-'+runId,
  route:'standalone',seed:7,attempt:1,frame:1,tick:0};

test('canonical JSON is stable and SHA-256 is dependency-free',()=>{
  assert.equal(globalThis.WCFormat,F);
  assert.equal(F.canonicalJSON({z:[2,1],a:1}),'{"a":1,"z":[2,1]}');
  assert.equal(F.checksum({a:1,b:2}),'43258cff783fe7036d8a43033f830adfc60ec037382473548ac742b888292777');
});

test('strictly validates new attempt, result and SavePatch records',()=>{
  assert.equal(F.validateAttempt(attempt).ok,true);
  assert.equal(F.validateResult(result).ok,true);
  const patch={v:1,profileId:'local-profile',baseRevision:7,revision:8,result,
    addBadges:['camera-tag'],addCosmetics:[],tourSlot:null};
  assert.equal(F.validateSavePatch(patch).ok,true);
  assert.equal(F.validateSavePatch({...patch,addBadges:['windowball','camera-tag']}).ok,false);
  assert.equal(F.validateSavePatch({...patch,revision:9}).ok,false);
  assert.equal(F.validateSavePatch({...patch,result:{...result,qualifying:false}}).ok,false);
  assert.equal(F.validateAttempt({...attempt,route:'portal-guest',modeId:'windowball'}).ok,false);
  assert.throws(()=>F.assertSavePatch({...patch,revision:9}),TypeError);
  assert.equal(F.validateResult({...result,html:'<script>'}).ok,false);
  assert.equal(F.validateAttempt({...attempt,entryId:'e1'}).ok,false);
});

test('validates normalized keyboard, pointer and menu actions without HTML text',()=>{
  assert.equal(F.validateInputAction({tick:1,seq:1,frame:1,seat:0,
    action:{type:'keydown',code:'ArrowLeft',key:'ArrowLeft'}}).ok,true);
  assert.equal(F.validateInputAction({tick:1,seq:1,frame:1,seat:0,
    target:{kind:'selector',selector:'[data-wc="continue"]'},
    action:{type:'click'}}).ok,true);
  assert.equal(F.validateInputAction({tick:2,seq:2,frame:1,seat:0,
    target:{kind:'path',path:[0,3,1]},action:{type:'move',pointerId:0,button:0,buttons:0,x:65535,y:0}}).ok,true);
  assert.equal(F.validateInputAction({tick:2,seq:3,frame:1,seat:1,
    action:{type:'axis',control:'move',x:-127,y:127}}).ok,true);
  assert.equal(F.validateInputAction({tick:2,seq:4,frame:1,seat:1,
    action:{type:'restart'}}).ok,false);
  assert.equal(F.validateInputAction({tick:3,seq:3,frame:1,seat:0,target:{kind:'selector',selector:'#menu'},
    action:{type:'menu',value:'begin'}}).ok,true);
  assert.equal(F.validateInputAction({tick:3,seq:3,frame:1,seat:0,target:{kind:'selector',selector:'#menu'},
    action:{type:'menu',value:'<img src=x>'}}).ok,false);
});

test('validates event order and deterministic replay checksums',()=>{
  const events=[{tick:90,order:1,frame:1,body:{type:'finished',resultId:'result-'+runId,outcome:'win'}}];
  const state={seed:7,score:[10,0]};
  const cp={tick:0,frame:1,state,eventOffset:0,stateChecksum:F.checksum(state),eventChecksum:F.checksum([])};
  const replay={v:1,pins:{v:1,build:'wc-build',rulesDigest:'a'.repeat(64),modeId:'camera-tag',modeVersion:'v1',hz:60,rng:'lcg32-v1'},
    attempt,setup:{preset:'short'},inputs:[
      {tick:0,seq:1,frame:1,seat:0,target:{kind:'selector',selector:'#start'},action:{type:'click'}},
      {tick:0,seq:2,frame:1,seat:0,action:{type:'keydown',code:'Space',key:' '}}
    ],events,
    results:[result],checkpoints:[cp],endTick:90};
  replay.checksum=F.checksum(replay);
  assert.equal(F.validateReplayRecord(replay).ok,true);
  const bad={...replay,inputs:[...replay.inputs,{...replay.inputs[0],seq:4,tick:2}]};
  bad.checksum=F.checksum(Object.fromEntries(Object.entries(bad).filter(([k])=>k!=='checksum')));
  assert.equal(F.validateReplayRecord(bad).ok,false);
  const mixed={...replay,inputs:[
    {tick:1,seq:1,frame:1,seat:0,action:{type:'restart'}},
    {tick:1,seq:2,frame:1,seat:0,action:{type:'press',control:'primary'}}
  ]};
  mixed.checksum=F.checksum(Object.fromEntries(Object.entries(mixed).filter(([k])=>k!=='checksum')));
  assert.equal(F.validateReplayRecord(mixed).ok,false);
  assert.equal(F.validateGameEvent({...events[0],order:0}).ok,false);
});

test('adapts the unchanged RC1 result wire to the new record identity scheme',()=>{
  const adapted=F.normalizeLegacyResult({type:'ndwc:finish',mode_id:'camera-tag',modeVersion:'v1',entryId:'e1',runId:'r1',
    resultId:'result-r1',score:[10,0],outcome:'win',assisted:false},{route:'standalone',tick:90});
  assert.equal(F.validateResult(adapted).ok,true);
  assert.equal(adapted.reason,'round-complete');
  assert.equal(adapted.qualifying,true);
  assert.equal(adapted.tick,90);
  assert.match(adapted.entryId,/^e-[0-9a-f]{32}-1$/);
  assert.equal(adapted.resultId,'result-'+adapted.runId);
  const begin=F.normalizeLegacyBridge({type:'ndwc:attempt',mode_id:'portal-arcade',modeVersion:'v1',visit:2,attempt:1,action:'begin'});
  assert.deepEqual(begin,{kind:'attempt',modeId:'portal-arcade',modeVersion:'v1',visit:2,attempt:1,action:'begin'});
  assert.equal(F.validateLegacyBridge({type:'ndwc:attempt',mode_id:'windowball',modeVersion:'v1',visit:1,attempt:1,
    action:'finish',result:{outcome:'win',score:[5,4],assisted:false},summary:{rally:3,bankShot:true}}).ok,true);
  assert.equal(F.validateLegacyBridge({type:'ndwc:attempt',mode_id:'portal-arcade',modeVersion:'v1',visit:1,attempt:1,
    action:'begin',extra:'no'}).ok,false);
});
