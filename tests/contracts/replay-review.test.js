'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const F = require('../../src/core/runtime/schema.js');

const entryId='e-'+'0123456789abcdef0123456789abcdef'+'-1';
const runId='r-'+'fedcba9876543210fedcba9876543210'+'-1';
const otherRun='r-'+'11111111111111111111111111111111'+'-2';
function makeReplay(){
  const attempt={v:1,modeId:'camera-tag',modeVersion:'v1',entryId,runId,resultId:'result-'+runId,
    route:'standalone',seed:7,attempt:1,frame:1,tick:0};
  const result={v:1,modeId:'camera-tag',modeVersion:'v1',entryId,runId,resultId:'result-'+runId,
    outcome:'win',reason:'round-complete',score:[1,0],assist:'standard',qualifying:true,tick:1};
  const events=[
    {tick:0,order:1,frame:1,body:{type:'opened',caller:0,game:'G04'}},
    {tick:1,order:1,frame:1,body:{type:'finished',resultId:result.resultId,outcome:'win'}}
  ];
  const state={seed:7,phase:0};
  const checkpoints=[{tick:0,frame:1,state,eventOffset:1,stateChecksum:F.checksum(state),eventChecksum:F.checksum(events.slice(0,1))}];
  const replay={v:1,pins:{v:1,build:'wc-build',rulesDigest:'a'.repeat(64),modeId:'camera-tag',modeVersion:'v1',hz:60,rng:'lcg32-v1'},
    attempt,setup:{venue:'lantern'},inputs:[],events,results:[result],checkpoints,endTick:1};
  replay.checksum=F.checksum(replay);
  return replay;
}
function repin(record){const copy={...record};delete copy.checksum;record.checksum=F.checksum(copy);return record;}

test('baseline one-mode replay record validates',()=>{
  assert.equal(F.validateReplayRecord(makeReplay()).ok,true);
});

test('rejects unmatched terminal result identity',()=>{
  const record=makeReplay();
  record.events[1].body.resultId='result-'+otherRun;
  record.checkpoints[0].eventChecksum=F.checksum(record.events.slice(0,1));
  repin(record);
  assert.equal(F.validateReplayRecord(record).ok,false);
});

test('shows current clock arrival order can violate the contract seat-order check',()=>{
  const record=makeReplay();
  record.inputs=[
    {tick:0,seq:1,frame:1,seat:1,action:{type:'keydown',code:'KeyJ',key:'j'}},
    {tick:0,seq:2,frame:1,seat:0,action:{type:'keydown',code:'KeyA',key:'a'}}
  ];
  repin(record);
  assert.equal(F.validateInputAction(record.inputs[0]).ok,true);
  assert.equal(F.validateInputAction(record.inputs[1]).ok,true);
  // clock.record appends trusted arrivals and assigns seq immediately; it does not batch-sort seats.
  assert.equal(F.validateReplayRecord(record).ok,false);
});
