'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {modes,bindings,tip}=require('../../src/core/input/layouts');
const {frame}=require('../../src/core/input/pads');
const legal={
  'portal-arcade':['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Space','KeyU','KeyX','KeyZ','KeyA','KeyB'],
  'zoo-shift':['KeyW','KeyA','KeyS','KeyQ','KeyJ','KeyK','KeyU','KeyI','KeyL','KeyO','KeyF','Space','ShiftLeft'],
  'camera-tag':['KeyW','KeyS','KeyA','KeyD','Space','KeyJ','KeyL','KeyF','KeyK'],
  'game-mutation':['ArrowRight','ArrowLeft','KeyA','KeyB','KeyP','KeyR','Space'],
  'world-anarchy':['KeyW','KeyA','KeyD','KeyS','KeyE','KeyX','Space','Digit1','Digit2'],
  windowball:['KeyW','KeyS','KeyD','KeyQ','KeyE','KeyP','KeyR','ArrowUp','ArrowDown','ArrowLeft','Comma','Period'],
  'perspective-break':['KeyW','KeyS','KeyA','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight'],
  'director-cut':['Digit1','Digit2','Digit3','Digit4','Digit5','Digit6']
};
for(const mode of modes)test(mode+' retains access to each action in every layout',()=>{
  for(const layout of ['native','alternate','left']){
    const map=bindings(layout,mode);
    const physical=new Set([...legal[mode],...Object.keys(map)]);
    const reachable=new Set([...physical].map(k=>map[k]||k));
    for(const key of legal[mode])assert.ok(reachable.has(key),[layout,mode,key].join(' '));
    for(const key of ['Tab','Escape','Enter','Backspace'])assert.ok(!(key in map));
    if(layout==='native')assert.deepEqual(map,{});
    else assert.ok(tip(layout,mode).length>10);
  }
});
test('a partner keeps separate aim, focus and touch movement under alternate layouts',()=>{
  const apply=(l,id,k)=>bindings(l,id)[k]||k;
  for(const l of ['left','alternate']){
    for(const key of ['KeyJ','KeyL','KeyK'])assert.equal(apply(l,'camera-tag',key),key);
    for(const key of ['KeyQ','KeyS','KeyK','KeyJ','KeyU','KeyI'])assert.equal(apply(l,'zoo-shift',key),key);
  }
  assert.equal(apply('alternate','windowball','KeyE'),'KeyW');
  assert.equal(apply('alternate','windowball','KeyQ'),'KeyQ');
  assert.equal(apply('alternate','windowball','Space'),'KeyQ');
  assert.equal(apply('alternate','windowball','KeyP'),'KeyP');
  assert.equal(apply('alternate','world-anarchy','KeyW'),'KeyE');
  assert.equal(apply('left','portal-arcade','Space'),'KeyU');
  assert.equal(apply('alternate','camera-tag','KeyA'),'KeyF');
});
test('Owl can hold Focus on gamepad two while Lion dashes on gamepad one',()=>{
  const pad=i=>({axes:[0,0],connected:true,buttons:[{pressed:i===0},{pressed:i===1}]});
  assert.deepEqual(frame('camera-tag',[pad(0),pad(1)]).signals,
    [{seat:0,code:'Space',down:true},{seat:1,code:'KeyF',down:true}]);
});
