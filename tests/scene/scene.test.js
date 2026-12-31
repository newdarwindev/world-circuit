'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const Scene=require('../../src/core/scene/scene.js');

const ACTORS={G01:['frog','cat'],G02:['courier'],G03:['orb'],G04:['owl','lion'],G05:['climber'],G06:['striker','striker2'],G07:['gecko','frog'],G08:['director','ollo']};
const PROPS={G01:'portal',G02:'parcel',G03:'crystal',G04:'tag',G05:'lava',G06:'ball',G07:'bridge',G08:'slate'};
const input=(game,patch={})=>({game,seed:7,frame:12,tick:24,state:null,terminal:null,view:{width:1280,height:720,split:false,reduced:false},action:null,...patch});

test('all eight games choose their authored studio actors and props',()=>{
  for(const game of Object.keys(ACTORS)){
    const out=Scene.make(input(game));
    assert.ok(out,game);
    assert.deepEqual(out.actors,ACTORS[game]);
    assert.equal(out.prop,PROPS[game]);
    assert.equal(out.views.length,1);
    assert.equal(out.views[0].entities[0].asset.id,ACTORS[game][0]);
    assert.equal(out.views[0].entities[1].asset.id,PROPS[game]);
    assert.equal(out.views[0].schema,'ndwc.scene-view-extension');
    assert.deepEqual(out.views[0].coordinateSpace,{handedness:'right',up:'+Y',unit:'metre',millimetresPerUnit:1000,actorForward:'+Z'});
    assert.equal(out.caption,'ready');
  }
});

test('null and non-record observer states use a safe idle fallback',()=>{
  for(const state of [null,undefined,17,'sensitive string']){
    const out=Scene.make(input('G01',{state}));
    assert.equal(out.pose,'idle');
    assert.deepEqual(out.positionMm,[0,0,0]);
  }
  const safe=Scene.make(input('G01',{state:{privateText:'do-not-copy'}}));
  assert.equal(JSON.stringify(safe).includes('do-not-copy'),false);
  assert.deepEqual(safe.positionMm,[0,0,0]);
});

test('live player and ball coordinates drive bounded entities when published',()=>{
  const player=Scene.make(input('G05',{state:{x:1.25,y:2.5,z:-.5,ground:false}}));
  assert.deepEqual(player.positionMm,[1250,2500,-500]);
  assert.equal(player.pose,'reach');
  const ball=Scene.make(input('G06',{state:{activity:{b:{x:2,y:1,z:-3},possessor:0}}}));
  assert.deepEqual(ball.views[0].entities.find(e=>e.id==='ball-1').positionMm,[2000,1000,-3000]);
  assert.equal(ball.pose,'present');
  for(const entity of [...player.views[0].entities,...ball.views[0].entities])
    assert.ok(entity.positionMm.every(n=>Number.isInteger(n)&&Math.abs(n)<=6000));
});

test('split view rectangles partition the canvas and produce two local cameras',()=>{
  const out=Scene.make(input('G04',{view:{width:1281,height:720,split:true,reduced:true}}));
  assert.equal(out.views.length,2);
  assert.deepEqual(out.views.map(v=>v.viewport.rectMillionths),[[0,0,500390,1000000],[500390,0,499610,1000000]]);
  assert.deepEqual(out.views.map(v=>v.entities[0].asset.id),['owl','lion']);
  assert.deepEqual(out.views.map(v=>v.camera.reducedMotion),[true,true]);
});

test('actions, terminal facts, captions and output remain bounded data',()=>{
  const out=Scene.make(input('G08',{action:{type:'keydown',code:'Space',seat:0,tick:24,privateText:'omit'},
    terminal:{outcome:'win',score:[3,1],assisted:false,tick:24,caption:'private'}}));
  assert.deepEqual(out.action,{type:'keydown',code:'Space',seat:0,tick:24});
  assert.equal(out.pose,'celebrate');
  assert.equal(out.emotion,'delighted');
  assert.equal(out.caption,'complete');
  assert.equal(JSON.stringify(out).includes('private'),false);
  assert.equal(Scene.make(input('G01',{action:{type:'keydown',code:'NotAKey',tick:0}})).action,null);
  assert.equal(Scene.make(input('G01',{terminal:{outcome:'win',score:[0,0],assisted:false,tick:1,caption:'no'}})).terminal.assisted,false);
});

test('invalid envelopes reject and inputs remain unchanged',()=>{
  const source=input('G02',{state:{activity:{done:1,loaded:true}},action:{type:'click',seat:1,tick:8}});
  const before=JSON.stringify(source),out=Scene.make(source);
  assert.equal(JSON.stringify(source),before);
  assert.equal(out.pose,'reach');
  assert.equal(Scene.make({...source,game:'G09'}),null);
  assert.equal(Scene.make({...source,view:{width:0,height:720,split:false,reduced:false}}),null);
  assert.equal(Scene.make({...source,seed:-1}),null);
});

test('browser global and CommonJS APIs load without external dependencies',()=>{
  const context=vm.createContext({});
  const source=fs.readFileSync(path.join(__dirname,'../../src/core/scene/scene.js'),'utf8');
  vm.runInContext(source,context,{filename:'scene.js'});
  assert.equal(typeof context.WCScene.make,'function');
  assert.equal(typeof Scene.make,'function');
});
