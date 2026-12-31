'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const ROOT=path.resolve(__dirname,'../../..');
const modesDir='src/games';
const bindings={native:{},left:{KeyI:'ArrowUp',KeyJ:'ArrowLeft',KeyK:'ArrowDown',KeyL:'ArrowRight',KeyU:'Space'},
  alternate:{KeyE:'KeyW',KeyS:'KeyA',KeyD:'KeyS',KeyF:'KeyD',KeyQ:'Space'}};
const gameModes={
  G01:{id:'portal-arcade',legal:['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Space','KeyZ','KeyU','KeyX','Digit1','Digit2','Digit3','Digit4','KeyA','KeyB'],
    note:'Per activity: Quiet Circuit uses U for undo; Twin Comets uses X; Last Light uses 1–3.'},
  G02:{id:'zoo-shift',legal:['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','KeyA','KeyD','KeyW','KeyS','Space','KeyF','KeyJ','KeyK','KeyU','KeyI','KeyL','KeyQ','KeyO','ShiftLeft','Digit1','Digit2','Digit3','Digit4'],
    note:'Seat/key vocabulary changes per activity; Desk Raid has P1 A/S/Q/W/F and P2 U/I/J/K/L.'},
  G03:{id:'game-mutation',legal:['ArrowLeft','ArrowRight','Space','KeyP','KeyR','KeyA','KeyB'],note:'One local player; arrow movement/action, P pause, R retry.'},
  G04:{id:'camera-tag',legal:['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowLeft','ArrowDown','ArrowRight','KeyJ','KeyL','KeyK','KeyF','Space','KeyP','Escape'],
    note:'Seat 1 Owl uses J/L pan, K anchor, F hold-focus; runner is Seat 0.'},
  G05:{id:'world-anarchy',legal:['ArrowLeft','ArrowRight','KeyA','KeyD','Space','KeyW','ArrowUp','KeyX','ShiftLeft','KeyE','Digit1','Digit2','KeyP','Escape'],note:'E is bridge, W/Up/Space jump.'},
  G06:{id:'windowball',legal:['KeyQ','KeyE','KeyW','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','Comma','Period','KeyP','KeyR','Space'],
    note:'Seat 1 uses Comma, Period, ArrowUp, ArrowDown, ArrowLeft.'},
  G07:{id:'perspective-break',legal:['KeyA','KeyD','KeyW','KeyS','ArrowLeft','ArrowRight','ArrowUp','ArrowDown','KeyP','Escape','KeyH','KeyV','KeyR'],
    note:'Seat 0 A/D/W/S; Seat 1 arrows; shared P/Escape/H/V/R.'},
  G08:{id:'director-cut',legal:['Digit1','Digit2','Digit3','Digit4','Digit5','Digit6','KeyP','Escape'],note:'Two-player rounds alternate turns; action pads 1–6 are shared.'}
};
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
function sourceFile(relative){const file=path.join(ROOT,relative),data=fs.readFileSync(file);return {file:relative,bytes:data.length,sha256:sha(data)};}
function remap(layout,physical){return bindings[layout]?.[physical]||physical;}
function activitySeat(mode,activity,code){
  if(mode==='camera-tag')return /^Key[JKL]$/.test(code)?1:0;
  if(mode==='zoo-shift'){
    if(activity==='raid')return /^Key[UIJKL]$/.test(code)?1:0;
    if(activity==='duel')return /^Key[QWASLO]$/.test(code)?1:0;
    if(activity==='signal'&&code==='Space')return 1;
    return 0;
  }
  if(mode==='windowball'&&['Comma','Period'].includes(code))return 1;
  return /^(Arrow|Digit[789])/.test(code)&&['windowball','perspective-break'].includes(mode)?1:0;
}
function input(layout,mode,activity,physical){const code=remap(layout,physical);return {physical,code,seat:activitySeat(mode,activity,code),legal:gameModes[Object.keys(gameModes).find(g=>gameModes[g].id===mode)]?.legal.includes(code)||false};}
const pads=require('../../../dist/dev19/source/src/core/input/pads.js');
function padSignal(mode,seat,buttons,axes=[0,0]){
  const list=[];list[seat]={connected:true,buttons:buttons.map(pressed=>({pressed})),axes};
  const result=pads.frame(mode,list);return result.signals.map(x=>({seat:x.seat,code:x.code,down:x.down}));
}
function writeAudit(){
  const files={controls:sourceFile('dist/dev19/source/src/core/input/controls.js'),prefs:sourceFile('dist/dev19/source/src/hub/preferences.js'),pads:sourceFile('dist/dev19/source/src/core/input/pads.js'),nav:sourceFile('dist/dev19/source/src/hub/navigation.js'),shell:sourceFile('dist/dev19/source/src/hub/index.html')};
  const prev={controls:sourceFile('dist/dev18/source/src/core/input/controls.js'),prefs:sourceFile('dist/dev18/source/src/hub/preferences.js'),pads:sourceFile('dist/dev18/source/src/core/input/pads.js'),nav:sourceFile('dist/dev18/source/src/hub/navigation.js'),shell:sourceFile('dist/dev18/source/src/hub/index.html')};
  const modeFiles={};for(const [g,row] of Object.entries(gameModes)){
    const old=sourceFile(`dist/dev18/source/${modesDir}/${row.id}/index.html`);
    const current=sourceFile(`dist/dev19/source/${modesDir}/${row.id}/index.html`);
    modeFiles[g]={dev18:old,dev19:current,byteIdentical:old.sha256===current.sha256};
  }
  const fixture=require('./fixtures.json');
  return {v:1,scope:'static-plus-local-control-model; no browser or live game run',
    sourceSet:{dev18:prev,dev19:files,commonInputUnchanged:Object.keys(files).every(k=>files[k].sha256===prev[k].sha256),games:modeFiles},
    layouts:bindings,modeMatrix:gameModes,
    fixtureResults:fixture.cases.map(test=>({...test,observed:test.kind==='touch'?{seat:0,reason:'no data-seat attribute'}:
      test.kind==='pad'?{signals:padSignal(test.mode,test.seat,Array.from({length:test.button+1},(_,i)=>i===test.button))}:
      input(test.layout,test.mode,test.activity,test.physical)})),
    padFixtures:{windowballSeat1dpadLeft:padSignal('windowball',1,Array.from({length:15},(_,i)=>i===14)),
      windowballSeat1dpadRight:padSignal('windowball',1,Array.from({length:16},(_,i)=>i===15)),
      windowballSeat1primary:padSignal('windowball',1,[true]),
      cameraTagSeat1:padSignal('camera-tag',1,[true,false,false,false,false]),
      perspectiveSeat1:padSignal('perspective-break',1,[true,false,false,false,false]),
      directorSeat1:padSignal('director-cut',1,[true,false,false,false,false])},
    callouts:{sourceLines:{seatClassifier:36,alternateBindings:5,playerLayoutAdvice:169},generatedBy:'tests/integration/input-audit/run.cjs'}};
}
module.exports={bindings,gameModes,remap,activitySeat,input,padSignal,writeAudit};
