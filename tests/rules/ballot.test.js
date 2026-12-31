'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const B = require('../../src/core/rules/ballot.js');

test('open freezes the electorate, cards and rotated visible order',()=>{
  assert.equal(globalThis.WCBallot,B);
  const options=['north','south','east'],seats=[2,0];
  const poll=B.open({id:'poll-a',options,seats,tick:10,rotation:1,fallback:null});
  assert.deepEqual(poll.order,['south','east','north']);
  assert.deepEqual(poll.seats,[0,2]);
  assert.equal(poll.closesAt,490);
  assert.equal(Object.isFrozen(poll),true);
  assert.equal(Object.isFrozen(poll.options),true);
  options[0]='changed';seats[0]=9;
  assert.deepEqual(poll.options,['north','south','east']);
  assert.deepEqual(poll.seats,[0,2]);
});

test('ballot includes the opening tick, excludes close tick and replaces a seat vote',()=>{
  const poll=B.open({id:'poll-b',options:['a','b'],seats:[0,1],tick:100,rotation:0,fallback:null});
  assert.equal(B.cast(poll,0,'a',99),poll);
  const first=B.cast(poll,0,'a',100);
  assert.notEqual(first,poll);
  const replaced=B.cast(first,0,'b',579);
  const final=B.cast(replaced,1,'a',579);
  assert.equal(B.cast(final,1,'b',580),final);
  assert.equal(B.close(final,579),null);
  assert.deepEqual(B.close(final,580),{winner:'a',counts:{a:1,b:1},total:2,order:['a','b'],closedAt:580});
  assert.equal(first.votes.length,1);
  assert.deepEqual(final.votes,[{seat:0,option:'b',tick:579},{seat:1,option:'a',tick:579}]);
});

test('plurality ties follow rotated card order and zero votes use fallback',()=>{
  const poll=B.open({id:'poll-c',options:['a','b','c'],seats:[0,1,2],tick:0,rotation:2,fallback:'keep-current'});
  let p=B.cast(poll,0,'a',10);p=B.cast(p,1,'b',10);p=B.cast(p,2,'c',10);
  assert.deepEqual(B.close(p,480),{winner:'c',counts:{a:1,b:1,c:1},total:3,order:['c','a','b'],closedAt:480});
  const empty=B.open({id:'poll-d',options:['a','b'],seats:[],tick:0,rotation:0,fallback:'current-rule'});
  assert.deepEqual(B.close(empty,480),{winner:'current-rule',counts:{a:0,b:0},total:0,order:['a','b'],closedAt:480});
});

test('invalid inputs preserve poll identity and unsafe open data throws',()=>{
  const poll=B.open({id:'poll-e',options:['a','b'],seats:[0],tick:0,rotation:0,fallback:null});
  for(const args of [[1,'a',1],[0,'missing',1],[0,'a',-1],[0,'a',480]])
    assert.equal(B.cast(poll,...args),poll);
  assert.throws(()=>B.open({id:'poll-x',options:['a','a'],seats:[0],tick:0,rotation:0,fallback:null}),TypeError);
  assert.throws(()=>B.open({id:'poll-x',options:['a','b'],seats:[16],tick:0,rotation:0,fallback:null}),TypeError);
  assert.throws(()=>B.open({id:'poll-x',options:['a','b'],seats:[0],tick:0xffffffff-479,rotation:0,fallback:null}),TypeError);
});
