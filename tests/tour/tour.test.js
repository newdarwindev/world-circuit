'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const Tour = require('../../src/core/rules/tour.js');

const MODES = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','director-cut'];
const id = n => `${n.toString(16).padStart(32,'0')}`;
function config(overrides={}) {
  return {id:'tour-demo',seats:[0,1],modes:MODES.slice(),tick:0,fallback:MODES[0],rotation:0,...overrides};
}
function selected(s, tick=s.poll.closesAt) {
  const closed=Tour.close(s,tick);
  assert.notEqual(closed,s,'ballot should close at its exact boundary');
  return closed;
}
function attempt(s, serial, n=1, mode=s.selectedMode, seed=71) {
  return {v:1,modeId:mode,modeVersion:'v1',entryId:`e-${id(serial)}-${serial}`,runId:`r-${id(serial+100)}-${serial}`,
    resultId:`result-r-${id(serial+100)}-${serial}`,route:'standalone',seed,attempt:n,frame:1,tick:0};
}
function result(a,{outcome='win',assist='standard',score=[3,1],tick=480}={}) {
  return {v:1,modeId:a.modeId,modeVersion:a.modeVersion,entryId:a.entryId,runId:a.runId,resultId:a.resultId,
    outcome,reason:'round-complete',score,assist,qualifying:outcome==='win'&&assist==='standard',tick};
}
function completeStamp(s,serial,mode=s.selectedMode) {
  const a=attempt(s,serial,1,mode);
  s=Tour.launch(s,a);
  assert.notEqual(s.activeAttempt,null);
  return Tour.terminal(s,result(a));
}

test('solo freezes seat 0 and excludes the two-seat Perspective Break door',()=>{
  const s=Tour.start(config({seats:[0]}));
  assert.deepEqual(s.seats,[0]);
  assert.ok(!s.poll.options.includes('perspective-break'));
  assert.equal(Tour.vote(s,1,s.poll.options[0],0),s);
  assert.equal(Tour.close(s,479),s);
  assert.equal(Tour.close(s,481),s);
  assert.equal(Tour.close(s,480).phase,'ready');
});

test('votes freeze eligible seats, use latest vote, rotate tie order and marked fallback',()=>{
  let s=Tour.start(config({seats:[0,1],fallback:MODES[2]}));
  s=Tour.vote(s,0,MODES[0],0);
  s=Tour.vote(s,0,MODES[1],479);
  s=Tour.vote(s,1,MODES[0],479);
  s=selected(s);
  assert.equal(s.selectedMode,MODES[0]);
  assert.equal(s.rotation,1);
  assert.equal(s.pollHistory[0].result.closedAt,480);
  s=Tour.revote(s,{tick:480,fallback:MODES[2]});
  assert.equal(s.poll.order[0],MODES[1]);
  assert.equal(selected(s).selectedMode,MODES[2]);
});

test('only the selected launched run can finish; retry retains seed and entry identity',()=>{
  let s=selected(Tour.start(config()));
  const a=attempt(s,1);
  assert.equal(Tour.launch(s,{...a,modeId:'windowball'}),s);
  s=Tour.launch(s,a);
  assert.equal(Tour.terminal(s,result({...a,runId:`r-${id(999)}-9`})),s);
  s=Tour.terminal(s,result(a,{outcome:'loss',score:[0,2]}));
  assert.equal(s.phase,'choice');
  assert.equal(s.history[0].tourPoints,0);
  const retryAttempt=attempt(s,2,2,s.selectedMode,a.seed);
  // Retry must reuse the original entry ID, while it receives a new run ID.
  const retry={...retryAttempt,entryId:a.entryId};
  s=Tour.retry(s,retry);
  assert.equal(s.activeAttempt.runId,retry.runId);
  assert.equal(s.activeAttempt.seed,a.seed);
  assert.equal(s.activeAttempt.entryId,a.entryId);
});

test('three unique qualifying modes complete the tour; failed and repeated doors score zero',()=>{
  let s=selected(Tour.start(config()));
  const first=s.selectedMode;
  s=completeStamp(s,1,first);
  assert.equal(s.points,1);
  assert.equal(s.phase,'between');
  s=Tour.revote(s,{tick:480,fallback:MODES.find(m=>m!==first)});
  s=selected(s,960);
  const second=s.selectedMode;
  const a=attempt(s,2,1,second);
  s=Tour.launch(s,a);
  s=Tour.terminal(s,result(a,{outcome:'draw',assist:'assisted',score:[4,4],tick:900}));
  assert.equal(s.history.at(-1).tourPoints,0);
  assert.deepEqual(s.history.at(-1).score,[4,4]);
  s=Tour.revote(s,{tick:960,fallback:MODES.find(m=>m!==first&&m!==second)});
  s=selected(s,1440);
  s=completeStamp(s,3,s.selectedMode);
  s=Tour.revote(s,{tick:1440,fallback:MODES.find(m=>!s.stamps.some(x=>x.modeId===m))});
  s=selected(s,1920);
  s=completeStamp(s,4,s.selectedMode);
  assert.equal(s.phase,'complete');
  assert.equal(s.points,3);
  assert.equal(s.trailAwarded,true);
  assert.equal(new Set(s.stamps.map(x=>x.modeId)).size,3);
});

test('abandon returns to retry choice, while pre-trial revote abandons a selected door',()=>{
  let s=selected(Tour.start(config()));
  const a=attempt(s,11);
  s=Tour.launch(s,a);
  s=Tour.abandon(s,a.runId,20);
  assert.equal(s.phase,'choice');
  s=Tour.retry(s,{...attempt(s,12,2,s.selectedMode,a.seed),entryId:a.entryId});
  s=Tour.abandon(s,s.activeAttempt.runId,22);
  s=Tour.revote(s,{tick:480,fallback:MODES[1]});
  assert.equal(s.phase,'voting');
  assert.equal(s.selectedMode,null);
});

test('restore reconciles stamps against current journal and cannot resurrect missing stamps',()=>{
  let s=selected(Tour.start(config()));
  s=completeStamp(s,21);
  const a=s.attempts[0].attempt;
  const row={resultId:a.resultId,modeId:a.modeId,route:'standalone',outcome:'win',assisted:false,score:[3,1],completedAt:10};
  const restored=Tour.restore(Tour.save(s),[row]);
  assert.equal(restored.stamps.length,1);
  const gone=Tour.restore(Tour.save(restored),[]);
  assert.equal(gone.stamps.length,0);
  assert.equal(gone.trailAwarded,false);
  assert.equal(gone.points,0);
  assert.equal(Tour.restore(Tour.save(s),[{resultId:a.resultId}]).stamps.length,0);
});

test('restore accepts bounded journals larger than the tour attempt history',()=>{
  const s=Tour.start(config());
  const unrelated=Array.from({length:600},(_,i)=>({resultId:`result-r-${id(i+1)}-${i+1}`}));
  const restored=Tour.restore(Tour.save(s),unrelated);
  assert.ok(restored);
  assert.equal(restored.stamps.length,0);
  assert.equal(Tour.verify(restored).ok,true);
});

test('versioned snapshots replay deterministically and reject tampered reducer state',()=>{
  let s=selected(Tour.start(config()));
  s=completeStamp(s,31);
  assert.equal(Tour.verify(s).ok,true);
  assert.equal(Tour.replay(Tour.save(s)).ok,true);
  assert.equal(Tour.verify({...s,points:77}).ok,false);
  assert.equal(Tour.verify({...s,ops:s.ops.slice(0,-1)}).ok,false);
});

test('browser global and CommonJS expose the same dependency-free reducer API',()=>{
  const context=vm.createContext({});
  for(const file of ['src/core/rules/ballot.js','src/core/rules/tour.js'])
    vm.runInContext(fs.readFileSync(require('node:path').join(__dirname,'../..',file),'utf8'),context,{filename:file});
  assert.equal(typeof context.WCTour.start,'function');
  assert.equal(typeof context.WCBallot.open,'function');
  assert.equal(typeof Tour.start,'function');
});
