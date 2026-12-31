'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {MODES,THREE_STOP,hashSeed,wilson,runCircuit,normalizeActionMask}=require('./harness');
const {WindowballEpisode}=require('../g06-windowball/port');

test('full route and held-out three-stop slot manifests are explicit and stable',()=>{
 assert.equal(MODES.length,8);assert.deepEqual(THREE_STOP,['g04-camera-tag','g06-windowball','g07-perspective-break']);
 assert.equal(new Set(MODES).size,8);assert.notEqual(hashSeed(77,MODES[0]),hashSeed(77,MODES[1]));
});
test('Wilson intervals are bounded and deterministic, including zero/all successes',()=>{
 const zero=wilson(0,20),all=wilson(20,20);
 assert.equal(zero[0],0);assert.ok(zero[1]>.16&&zero[1]<.17);
 assert.ok(all[0]>.83&&all[0]<.84);assert.equal(all[1],1);
 assert.equal(wilson(5,20)[0],wilson(5,20)[0]);
});
test('G06 normalized controls are exactly the public reducer mask',()=>{
 const e=new WindowballEpisode({seed:111,route:'side-rally',cpu:true});
 assert.deepEqual(normalizeActionMask(e.observe()),['start']);e.step('start');
 const controls=normalizeActionMask(e.observe());assert.equal(controls.length,12);
 for(const action of controls){const x=new WindowballEpisode({seed:111,route:'side-rally',cpu:true});x.step('start');assert.equal(x.step(action).accepted,true)}
});
test('scripted public policies complete every stop through the common harness',()=>{
 const result=runCircuit(0x51f15e,'scripted');
 assert.equal(result.stages.length,8);assert.equal(result.stages.every(s=>s.terminal),true);
 assert.equal(result.successfulStops,result.stages.filter(s=>s.success).length);
 assert.equal(result.normalizedReward,result.successfulStops/8);
});
test('held-out three-stop harness runs the frozen G04/G06/G07 task variants',()=>{
 const result=runCircuit(0x3c1c,'scripted',{threeStop:true});
 assert.deepEqual(result.stages.map(x=>x.slot),THREE_STOP);assert.ok(result.stages.every(s=>s.terminal));
});
