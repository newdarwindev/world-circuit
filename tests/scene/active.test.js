const test=require('node:test'),assert=require('node:assert/strict');
const Scene=require('../../src/core/scene/scene.js');
const shot=(game,state,action=null,split=false)=>Scene.make({
  game,state,seed:1,tick:42,frame:1,view:{width:107,height:129,split,reduced:false},action
});
test('both court variants use the one visible, thousandths-based ball observation',()=>{
  for(const rules of ['windowball-classic-r1','windowball-circuit-r1']){
    const s=shot('G06',{rules,ball:{xMilli:900000,yMilli:315000,lastTouch:1},score:[2,1],transferCount:3});
    assert.equal(s.actor,'striker2');
    assert.deepEqual(s.playPoint,[.75,.75]);
    assert.deepEqual(s.views[0].entities.find(a=>a.id==='ball-1').positionMm,[1000,450,0]);
    assert.equal(s.readout,'2 – 1 · Crossings 3');
    assert.deepEqual(Scene.presentation(s).playPoint,[.75,.75]);
  }
});
test('loss of point resets to the authored default and arbitrary roster text is ignored',()=>{
  const s=shot('G06',{ball:{xMilli:12,yMilli:NaN}});
  assert.equal(s.playPoint,null);
  const style=Scene.presentation({...s,actor:'extra',actors:['no'],playPoint:[2,65536]});
  assert.deepEqual(style.actors,['striker','striker2']);
  assert.equal(style.playPoint,null);
  assert.equal(style.actor,'striker');
  assert.equal(Scene.presentation({...s,pose:'other'}),null);
});
test('live shot priorities expire and do not hold a reaction indefinitely',()=>{
  const key={type:'keydown',code:'KeyJ',tick:34,seat:1};
  const active=shot('G04',{round:{runner:{x:480,y:276},tags:1,gates:0}},key);
  assert.deepEqual(active.playPoint,[.5,.5]);
  assert.equal(active.pose,'reach');
  assert.equal(active.actor,'owl');
  assert.equal(Scene.presentation(active).direction,'left');
  assert.equal(active.readout,'Gates 0 · Tags 1');
  const old=shot('G04',{round:{runner:{x:40,y:60}}},{...key,tick:1});
  assert.equal(old.action,null);
  assert.equal(old.pose,'think');
  assert.equal(old.actor,'lion');
  assert.equal(Scene.presentation(old).playPoint,null);
});
test('Lava jump, puzzle crossings and Mimic pick up actual observer fields',()=>{
  assert.equal(shot('G05',{ground:-1,hp:2,room:2}).readout,'Room 3 / 4 · Hearts 2');
  assert.equal(shot('G05',{ground:-1}).pose,'reach');
  assert.equal(shot('G07',{level:2,travellerStep:3,bridgeTicks:4}).readout,'Room 2 / 5 · Cross');
  assert.deepEqual(Scene.presentation(shot('G08',{monster:true},null,true)).actors,['beetle','cat']);
  assert.equal(shot('G08',{monster:true}).actor,'beetle');
});
