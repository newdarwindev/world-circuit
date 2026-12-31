'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const audit=require('./audit.cjs');
const WCPads=require('../../../src/core/input/pads.js');
const root=path.resolve(__dirname,'../../..');
const source=relative=>fs.readFileSync(path.join(root,relative),'utf8');

test('red and green minimum remap/seat fixtures match dev19 control routing',()=>{
  const fixtures=require('./fixtures.json').cases;
  for(const row of fixtures){
    if(row.kind==='pad'||row.kind==='touch')continue;
    const actual=audit.input(row.layout,row.mode,row.activity,row.physical);
    assert.equal(actual.code,row.expectedCode,row.id+' mapped code');
    assert.equal(actual.seat,row.expectedSeat,row.id+' attributed seat');
    if(row.class==='green')assert.equal(actual.legal,true,row.id+' game recognizes its action code');
    if(row.class==='red'&&row.expectedCode!==row.physical)assert.notEqual(actual.code,row.physical,row.id+' demonstrates transformed action');
  }
});

test('right-hand Windowball gamepad, Perspective Break controller and touch seat bindings are green',()=>{
  assert.deepEqual(audit.padSignal('windowball',1,[...Array(14).fill(false),true]),[{seat:1,code:'Comma',down:true}]);
  assert.deepEqual(audit.padSignal('windowball',1,[...Array(15).fill(false),true]),[{seat:1,code:'Period',down:true}]);
  assert.deepEqual(audit.padSignal('windowball',1,[true]),[{seat:1,code:'ArrowLeft',down:true}]);
  assert.deepEqual(audit.padSignal('perspective-break',1,[true]),[{seat:1,code:'ArrowUp',down:true}]);
  const c=source('dist/dev19/source/src/core/input/controls.js');
  assert.match(c,/el\.dataset\.seat==='1'&&el\.tagName==='BUTTON'/);
  assert.match(c,/second\.push\(\(\)=>\{/);
  const pb=source('dist/dev19/source/src/games/perspective-break/index.html');
  assert.match(pb,/\['p0primary',0\],\['p1primary',1\]/);
  assert.match(pb,/\['p0secondary',0\],\['p1secondary',1\]/);
});

test('Camera Tag Owl focus and Director two-seat records expose the identified attribution gaps',()=>{
  const pads=source('dist/dev19/source/src/core/input/pads.js');
  assert.match(pads,/'camera-tag':\[\['KeyA','KeyD','KeyW','KeyS','Space'\],\['KeyJ','KeyL',null,null,'KeyK'\]\]/);
  assert.equal(pads.includes("['KeyJ','KeyL',null,null,'KeyF']"),false,'Seat 1 has no held-focus pad mapping');
  const camera=source('dist/dev19/source/src/games/camera-tag/index.html');
  assert.match(camera,/focusHeld:pointerFocus\|\|held\('KeyF'\)/);
  assert.match(camera,/<button id="focus" data-pad hidden/);
  assert.equal((camera.match(/<button id="focus"[^>]*>/)?.[0]||'').includes('data-seat='),false);
  const controls=source('dist/dev19/source/src/core/input/controls.js');
  assert.match(controls,/cfg\.modeId==='camera-tag'\)return \/Key\[JKL\]\//);
  const director=source('dist/dev19/source/src/games/director-cut/index.html');
  assert.match(director,/duo=!isLongCut\(\)&&!beatTakeSelected\(\)&&\$\('count'\)\.value==='2'/);
  assert.match(director,/if\(\/\^\[1-6\]\$\/\.test\(e\.key\)\)\{e\.preventDefault\(\);action\(\+e\.key-1\)\}/);
  assert.match(pads,/'director-cut':\[\['Digit5','Digit6',null,null,'Digit1','Digit2','Digit3','Digit4'\]\]/);
  assert.doesNotMatch(pads,/'director-cut':\[[^\n]*,\[/,'no seat-1 pad map');
});

test('focus and seat-one touch buttons miss the parent data-seat attribution hook',()=>{
  const controls=source('dist/dev19/source/src/core/input/controls.js');
  assert.match(controls,/Number\(el\.dataset\.seat\)===1\?1:0/);
  const camera=source('dist/dev19/source/src/games/camera-tag/index.html');
  const focus=camera.match(/<button id="focus"[^>]*>/)?.[0]||'';
  assert.ok(focus.includes('data-pad'));assert.equal(focus.includes('data-seat'),false);
  const perspective=source('dist/dev19/source/src/games/perspective-break/index.html');
  for(const id of ['left','right','p1primary','p1secondary']){
    const button=perspective.match(new RegExp(`<button id="${id}"[^>]*>`))?.[0]||'';
    assert.ok(button,`${id} exists`);assert.equal(button.includes('data-seat'),false,`${id} lacks seat metadata`);
  }
  const windowball=source('dist/dev19/source/src/games/windowball/index.html');
  assert.match(windowball,/<button data-key="arrowleft" aria-label="Owl power/);
  assert.equal((windowball.match(/<button data-key="arrowleft"[^>]*>/)?.[0]||'').includes('data-seat='),false);
  const zoo=source('dist/dev19/source/src/games/zoo-shift/index.html');
  assert.ok(zoo.includes(`data-seat="'+seat+'"`));
});

test('Zookeeper role-dependent controls, native text/shortcut protection and shell reset are explicit',()=>{
  const controls=source('dist/dev19/source/src/core/input/controls.js');
  assert.match(controls,/case 'raid':return \/\^Key\[UIJKL\]\$/);
  assert.match(controls,/case 'duel':return \/\^Key\[QWASLO\]\$/);
  assert.ok(controls.includes("const textTarget=el=>el?.matches?.('input"));
  assert.match(controls,/e\.metaKey\|\|e\.ctrlKey\|\|e\.altKey/);
  const prefs=source('dist/dev19/source/src/hub/preferences.js');
  assert.match(prefs,/native:\{\}/);assert.match(prefs,/left:\{KeyI:'ArrowUp'/);assert.match(prefs,/alternate:\{KeyE:'KeyW'/);
  const nav=source('dist/dev19/source/src/hub/navigation.js');
  assert.match(nav,/const prior=clipIndex\(\),ok=ledger\.reset\(\)/);
  assert.match(nav,/Your settings and visit stamps were kept/);
  assert.match(nav,/Both players are paused/);
});

test('controller-disconnect and reconnect-neutral interlock behaves as described in static shell',()=>{
  const poll=WCPads.session([]),pad=(button0=false)=>({connected:true,buttons:Array.from({length:10},(_,i)=>({pressed:i===0&&button0})),axes:[0,0]});
  let state=poll('windowball',[pad(true)],true,false);
  assert.deepEqual(state.joined,[0]);
  state=poll('windowball',[],true,false);
  assert.deepEqual(state.missing,[0]);
  state=poll('windowball',[pad(true)],true,true);
  assert.deepEqual(state.missing,[]);
  assert.equal(state.wait,true,'held input keeps the reconnect lock');
  state=poll('windowball',[pad(false)],true,true);
  assert.equal(state.wait,false,'neutral input clears the reconnect lock');
});

test('dev18 and dev19 archived game and shared-input files match byte-for-byte',()=>{
  const report=audit.writeAudit();
  assert.equal(report.sourceSet.commonInputUnchanged,true);
  for(const row of Object.values(report.sourceSet.games)){
    const old=source(row.dev18.file);
    const current=source(row.dev19.file);
    assert.equal(old,current,row.dev19.file+' snapshot differs');
    assert.equal(row.byteIdentical,true);
  }
});
