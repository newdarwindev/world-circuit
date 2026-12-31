'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {MODES,THREE_STOP,hashSeed,wilson,runCircuit,runStage,normalizeActionMask,aggregateTables,createEpisode,makePolicy}=require('./harness');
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
test('learned policy loader averages all seeded tables instead of silently choosing run zero',()=>{
 const table=aggregateTables([[[1,[4,0,0]],[2,[0,2]]],[[1,[0,4,0]],[2,[0,6]]]]);
 assert.deepEqual(table.get(1),[2,2,0]);assert.deepEqual(table.get(2),[0,4]);
 const q=makePolicy('g01-last-light','learned',91);assert.equal(q.table.size,3);
 const obs=createEpisode('g01-last-light',0x1234,'test').observe();assert.equal(q.act(obs),'2');
});
test('fresh circuit G01 task uses new prompts in the same declared held-out order family',()=>{
 const old=createEpisode('g01-last-light',0x1111,'test'),fresh=createEpisode('g01-last-light',0x1111,'test-fresh');
 assert.notEqual(fresh.replayDigest(),old.replayDigest());
 assert.equal(fresh.observe().state.visibleGoal,old.observe().state.visibleGoal);
});
test('G08 response deadline is advanced by the harness after the single legal move',()=>{
 const result=runStage('g08-mimic',91,'random');
 assert.equal(result.terminal,true);assert.equal(result.outcome,'loss');assert.ok(result.decisions>0&&result.decisions<12);
});

test('no circuit evaluation can mutate estimates or insert missing-state rows',()=>{
  for(const slot of MODES){
    const q=makePolicy(slot,'learned',28);
    const before=JSON.stringify([...q.table]);
    const zero=(q.row || q._row)('missing-state');
    assert.ok(zero.length&&zero.every(v=>v===0));
    assert.throws(()=>{zero[0]=1;},TypeError);
    assert.throws(()=>{q.table.values().next().value[0]=5;},TypeError);
    assert.throws(()=>q.table.set('x',[0]),/read-only/);
    assert.throws(()=>q.table.clear(),/read-only/);
    assert.equal(before,JSON.stringify([...q.table]));
  }
});
test('native score survives CSV encoding with quotes and commas',()=>{
  const {csv}=require('./study');
  const score={outcome:'win',score:[1,0],description:'round "A"'};
  const encoded=csv([{score}],['score']).split('\n')[1];
  assert.ok(encoded.startsWith('"')&&encoded.endsWith('"'));
  assert.deepEqual(JSON.parse(encoded.slice(1,-1).replaceAll('""','"')),score);
});
