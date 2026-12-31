'use strict';
const assert=require('node:assert/strict');
const {FakeEvent,FakeElement,makeInput}=require('./harness.cjs');
const layouts=require('../../../src/core/input/layouts.js');
const pads=require('../../../src/core/input/pads.js');
const {makeClock}=require('./clock-harness.cjs');

const passed=[];function test(name,fn){fn();passed.push(name)}
function key(input,type,code,target,extra){return input.key(type,code,target||input.body,extra)}

test('remap tables preserve native Zoo controls and published mode actions',()=>{
  assert.deepEqual(layouts.bindings('left','zoo-shift'),{});
  assert.deepEqual(layouts.bindings('alternate','zoo-shift'),{});
  assert.deepEqual(layouts.bindings('alternate','camera-tag'),{KeyE:'KeyW',KeyS:'KeyA',KeyD:'KeyS',KeyF:'KeyD',KeyQ:'Space',KeyA:'KeyF'});
  assert.equal(layouts.bindings('left','portal-arcade').Space,'KeyU');
  assert.equal(layouts.bindings('left','portal-arcade').KeyU,'Space');
  assert.equal(layouts.bindings('alternate','world-anarchy').KeyW,'KeyE');
  assert.equal(Object.hasOwn(layouts.bindings('alternate','windowball'),'KeyQ'),false);
  assert.equal(layouts.bindings('alternate','windowball').Space,'KeyQ');
  assert.deepEqual(layouts.bindings('left','director-cut'),{});
  assert.deepEqual(layouts.bindings('alternate','director-cut'),{});
});

test('Windowball alternate preserves native Q aim without mapping it to pause',()=>{
  const i=makeInput({game:'G06',modeId:'windowball',layout:'alternate'});
  key(i,'keydown','KeyQ');key(i,'keyup','KeyQ');
  assert.deepEqual(i.records.map(x=>x.action.code),['KeyQ','KeyQ']);
  const source=require('node:fs').readFileSync(require('node:path').resolve(__dirname,'../../../src/games/windowball/index.html'),'utf8');
  assert.match(source,/if\(keys\.has\('q'\)\|\|keys\.has\(','\)\)\{input\.focus=0/);
  assert.match(source,/if\(k==='p'\|\|k===' '\)toggle\(\)/);
});

test('World Anarchy alternate routes W to bridge E action',()=>{
  const i=makeInput({game:'G05',modeId:'world-anarchy',layout:'alternate'});
  key(i,'keydown','KeyW');
  assert.equal(i.records[0].action.code,'KeyE');
});

test('real controls route Camera Tag mapped F and native director keys by seat',()=>{
  const i=makeInput({game:'G04',modeId:'camera-tag',layout:'alternate'});
  key(i,'keydown','KeyA');key(i,'keydown','KeyF');i.context.WCGame.flush();
  assert.deepEqual(i.records.map(x=>[x.action.code,x.seat]),[['KeyD',0],['KeyF',1]]);
  const native=makeInput({game:'G04',modeId:'camera-tag'});
  key(native,'keydown','KeyF');key(native,'keydown','KeyJ');native.context.WCGame.flush();
  assert.deepEqual(native.records.map(x=>[x.action.code,x.seat]),[['KeyF',1],['KeyJ',1]]);
});

test('real controls retain Zoo Raid two-seat native keys and ignore remaps',()=>{
  const i=makeInput({game:'G02',modeId:'zoo-shift',activity:'raid',layout:'alternate'});
  key(i,'keydown','KeyF');key(i,'keydown','KeyJ');i.context.WCGame.flush();
  assert.deepEqual(i.records.map(x=>[x.action.code,x.seat]),[['KeyF',0],['KeyJ',1]]);
  assert.equal(i.records[1].action.type,'keydown');
});

test('real controls record typed check, select, range and ordinary click actions',()=>{
  const i=makeInput({game:'G05',modeId:'world-anarchy'});
  const check=i.element('INPUT','assist',{type:'checkbox'});check.checked=true;
  i.emit('change',{isTrusted:true,target:check});
  const select=i.element('SELECT','course');select.value='two';i.emit('change',{isTrusted:true,target:select});
  const range=i.element('INPUT','speed',{type:'range'});range.value='37.2';i.emit('change',{isTrusted:true,target:range});
  const button=i.element('BUTTON','launch');i.emit('click',{isTrusted:true,detail:0,target:button});
  assert.deepEqual(JSON.parse(JSON.stringify(i.records.map(x=>x.action))),[
    {type:'check',checked:true},{type:'select',value:'two'},
    {type:'range',value:37},{type:'click'}
  ]);
  assert.ok(i.records.every(x=>x.target.kind==='selector'));
});

test('real controls remap Quiet Circuit Space and U as advertised',()=>{
  const i=makeInput({game:'G01',modeId:'portal-arcade',layout:'left'});
  key(i,'keydown','Space');key(i,'keyup','Space');key(i,'keydown','KeyU');key(i,'keyup','KeyU');
  assert.deepEqual(i.records.map(x=>x.action.code),['KeyU','KeyU','Space','Space']);
});

test('real controls keep G08 cue ownership on the live acting seat',()=>{
  const i=makeInput({game:'G08',modeId:'director-cut'});
  key(i,'keydown','Digit1');i.context.WCGame.flush();
  i.setActingSeat(1);key(i,'keydown','Digit1');i.context.WCGame.flush();
  assert.deepEqual(i.records.map(x=>x.seat),[0,1]);
  assert.deepEqual(i.sends.map(x=>x.mode),['first','second']);
});

test('touch target seat remains bound across crossing drag and pause release',()=>{
  const i=makeInput({game:'G06',modeId:'windowball'});
  const mode=i.element('SELECT','mode');mode.value='two';
  const court=i.element('CANVAS','court',{rect:{x:100,y:0,left:100,top:0,width:200,height:100}});
  court.onpointerdown=()=>{};
  i.emit('pointerdown',{isTrusted:true,pointerId:9,button:0,buttons:1,clientX:260,clientY:50,target:court});
  i.emit('pointermove',{isTrusted:true,pointerId:9,button:0,buttons:1,clientX:120,clientY:50,target:court});
  i.win.inputPort.release();
  assert.deepEqual(i.records.map(x=>[x.action.type,x.seat]),[['down',1],['move',1],['up',1]]);
  assert.equal(i.records[0].action.x,Math.round(65535*.8));
});

test('Director Pad and G07 P1 pointer release preserve explicit seat tags',()=>{
  const g4=makeInput({game:'G04',modeId:'camera-tag'});
  const wrap=g4.element('DIV','directorPad'),btn=wrap.append(new FakeElement('BUTTON','dash',{attributes:['data-pad'],rect:{left:0,top:0,width:100,height:40}}));btn.onpointerdown=()=>{};
  g4.emit('pointerdown',{isTrusted:true,pointerId:1,button:0,buttons:1,clientX:25,clientY:10,target:btn});g4.win.inputPort.release();
  assert.deepEqual(g4.records.map(x=>x.seat),[1,1]);
  const g7=makeInput({game:'G07',modeId:'perspective-break'});
  const p1=g7.element('DIV','p1'), pad=p1.append(new FakeElement('BUTTON','p1left',{rect:{left:0,top:0,width:50,height:50}}));pad.onpointerdown=()=>{};
  g7.emit('pointerdown',{isTrusted:true,pointerId:4,button:0,buttons:1,clientX:10,clientY:10,target:pad});g7.emit('pointerup',{isTrusted:true,pointerId:4,button:0,buttons:0,clientX:10,clientY:10,target:pad});
  assert.deepEqual(g7.records.map(x=>x.seat),[1,1]);
});

test('synthetic pad mappings include Director partner and Windowball seat two',()=>{
  const pressed=Array.from({length:16},()=>({pressed:false}));pressed[14].pressed=true;
  const frame=pads.frame('windowball',[null,{connected:true,buttons:pressed,axes:[0,0]}]);
  assert.deepEqual(frame.signals,[{seat:1,code:'Comma',down:true}]);
  const cue=Array.from({length:16},()=>({pressed:false}));cue[0].pressed=true;
  assert.deepEqual(pads.frame('director-partner',[null,{connected:true,buttons:cue,axes:[0,0]}]).signals,
    [{seat:1,code:'Digit1',down:true}]);
  const session=pads.session();
  const joined=session('windowball',[null,{connected:true,buttons:cue,axes:[0,0]}],true,false);
  assert.deepEqual(joined.joined,[1]);
});

test('clock freeze releases input and holds virtual tick until resume',()=>{
  const c=makeClock();let releases=0,flushes=0;
  assert.equal(c.api.actingSeat,0);c.setObserved({duo:true,turn:2});assert.equal(c.api.actingSeat,1);
  c.api.input({flush(){flushes++},release(){releases++}});
  c.ready();c.frame(0);c.frame(17);assert.equal(c.api.tick,1);
  c.freeze(true);assert.equal(releases,1);c.frame(34);c.frame(51);assert.equal(c.api.tick,1);
  c.freeze(false);c.frame(68);c.frame(85);assert.equal(c.api.tick,2);assert.ok(flushes>=2);
});

module.exports={passed};
