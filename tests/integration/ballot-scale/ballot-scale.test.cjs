'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {spawnSync}=require('node:child_process');
const path=require('node:path');
const ballot=require('../../../src/core/rules/ballot.js');
const tour=require('../../../src/core/rules/tour.js');
const scale=require('./scale.cjs');

test('WCBallot v1 conforms at 2 and 8 synthetic seats; 32 is reference-only',()=>{
  const report=scale.makeReport();
  assert.deepEqual(report.gameplay.map(x=>x.seatCount),[2,8,32]);
  assert.ok(report.gameplay.slice(0,2).every(x=>x.engine==='WCBallot-v1'));
  assert.ok(report.gameplay[2].engine.includes('synthetic-only'));
  assert.ok(report.boundaries['32SeatWCBallotRejected']);
  assert.equal(report.gameplay.reduce((n,x)=>n+x.pollCount,0),36);
  assert.equal(report.qualification.reduce((n,x)=>n+x.pollCount,0),108);
});

test('replacement, open/close interval, visible tie order, abstention and invalid input hold',()=>{
  const b=scale.boundaries();
  assert.equal(b.openingTickAccepted,true);
  assert.equal(b.replacementCount,1);
  assert.equal(b.beforeCloseIsNull,true);
  assert.equal(b.closeTick,490);
  assert.equal(b.lateRejected,true);
  assert.equal(b.invalidOptionRejected,true);
  assert.equal(b.ineligibleSeatRejected,true);
  assert.equal(b.abstainFallback,'option-b');
  assert.equal(b.invalidOptionListRejected,true);
  const tie=ballot.open({id:'rotation-tie',options:['option-a','option-b'],seats:[0,1],tick:0,rotation:1,fallback:'option-a'});
  const tied=ballot.close(ballot.cast(ballot.cast(tie,0,'option-a',0),1,'option-b',479),480);
  assert.equal(tied.winner,'option-b');
});

test('qualification receipt model filters invalid receipts, dedupes identical votes, disqualifies conflicting slots',()=>{
  const receipts=[
    {round:'round-1',category:'world',seat:0,choice:'choice-a',tick:0},
    {round:'round-1',category:'world',seat:0,choice:'choice-a',tick:0},
    {round:'round-1',category:'world',seat:0,choice:'choice-b',tick:1},
    {round:'round-1',category:'world',seat:1,choice:'choice-a',tick:10},
    {round:'round-1',category:'world',seat:2,choice:'choice-b',tick:60},
    {round:'round-1',category:'wrong-category',seat:3,choice:'choice-b',tick:10}
  ];
  const result=scale.qualificationCount(4,receipts,'world','choice-c');
  assert.equal(result.validSlots,1);
  assert.equal(result.conflictedSlots,1);
  assert.equal(result.quorum,true);
  assert.equal(result.winner,'choice-a');
  const low=scale.qualificationCount(32,Array.from({length:3},(_,seat)=>({round:'round-1',category:'world',seat,choice:'choice-a',tick:2})));
  assert.equal(low.quorum,false);
  assert.equal(low.holdReason,'low-turnout');
});

test('tour local electorate remains capped at two seats',()=>{
  assert.throws(()=>tour.start({id:'scale-tour',seats:Array.from({length:32},(_,i)=>i),tick:0,fallback:'portal-arcade'}));
});

test('existing Game Mutation shared-ballot CPU conformance still passes',()=>{
  const file=path.join(__dirname,'../../game-mutation/ballot.test.cjs');
  const run=spawnSync(process.execPath,[file],{encoding:'utf8'});
  assert.equal(run.status,0,run.stderr||run.stdout);
  assert.match(run.stdout,/WCBallot CPU checks passed/);
});

test('same fixture repeated twice yields identical deterministic outcome checksum',()=>{
  const first=scale.makeReport(),second=scale.makeReport();
  assert.equal(first.fixtureDigest,second.fixtureDigest);
  assert.equal(first.deterministicOutcomeDigest,second.deterministicOutcomeDigest);
  assert.deepEqual(first.boundaries,second.boundaries);
});
