'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {frame,session}=require('../../src/core/input/pads');
const pad=(x=0,y=0,button=-1)=>({connected:true,axes:[x,y],buttons:Array.from({length:16},(_,i)=>({pressed:button===i}))});
const mode='windowball';
test('an unused controller is optional, a disconnected player keeps their seat',()=>{
  const read=session();
  assert.deepEqual(read(mode,[pad(),pad()],true,false).joined,[]);
  assert.deepEqual(read(mode,[null,pad()],true,false).missing,[]);
  assert.deepEqual(read(mode,[pad(0,-1),pad(0,1)],true,false).joined,[0,1]);
  assert.deepEqual(read(mode,[null,pad()],true,false).missing,[0]);
  assert.deepEqual(read(mode,[null,null],true,true).missing,[0,1]);
  assert.deepEqual(read(mode,[pad(),null],true,true).missing,[1]);
  assert.deepEqual(read(mode,[pad(),pad(0,1)],true,true),{missing:[],joined:[0,1],wait:true,toggle:false});
  assert.deepEqual(read(mode,[pad(),pad()],true,true),{missing:[],joined:[0,1],wait:false,toggle:false});
});
test('Menu sends only a rising edge, with no background activation or automatic resume',()=>{
  const start=pad(0,0,9),read=session();
  assert.equal(read(mode,[start],false,false).toggle,false);
  assert.equal(read(mode,[start],true,false).toggle,false);
  assert.equal(read(mode,[pad()],true,false).toggle,false);
  assert.equal(read(mode,[start],true,false).toggle,true);
  assert.equal(read(mode,[start],true,true).toggle,false);
  assert.deepEqual(read(mode,[],true,true).missing,[0]);
  assert.equal(read(mode,[pad()],true,true).toggle,false);
  assert.equal(read(mode,[start],true,true).toggle,true);
});
test('two pads hold different axes and venue keys with no repeat or stuck edge',()=>{
  const both=[pad(-1,-1),pad(1,1)];
  const first=frame(mode,both);
  assert.deepEqual(first.signals.map(s=>[s.seat,s.code,s.down]),
    [[0,'KeyQ',true],[0,'KeyW',true],[1,'Period',true],[1,'ArrowDown',true]]);
  assert.deepEqual(frame(mode,both,first.held).signals,[]);
  const released=frame(mode,[both[0],null],first.held);
  assert.deepEqual(released.signals.map(s=>[s.seat,s.code,s.down]),[[1,'Period',false],[1,'ArrowDown',false]]);
  assert.deepEqual(frame(mode,[pad(),pad()],released.held).signals.map(s=>s.seat),[0,0]);
});
