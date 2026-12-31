'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const html = fs.readFileSync(path.resolve(__dirname, '../../src/games/director-cut/index.html'), 'utf8');
const script = html.split('<script>').at(-1).split('</script>')[0];
const ACTIONS = ['Bow','Hop','Wave','Gasp','Grin','Cut'];
function game(search='') {
  let now=0, raf=null;
  class Element {
    constructor(id='') { this.id=id;this.textContent='';this.innerHTML='';this.hidden=false;this.disabled=false;this.value=id==='speed'?'1600':id==='count'?'1':id==='scene'?'0':'';this.checked=false;this.style={};this.dataset={};this.attributes={};this.classList={add(){},remove(){},toggle(){}};this.children=new Map(); }
    setAttribute(k,v){this.attributes[k]=String(v)} getAttribute(k){return this.attributes[k]??null}
    focus(){} animate(){return {cancel(){}}}
    querySelector(selector){const key=selector.replace(/^#/, '');if(!this.children.has(key))this.children.set(key,new Element(key));return this.children.get(key)}
  }
  const map=new Map(), $=id=>{if(!map.has(id))map.set(id,new Element(id));return map.get(id)};
  const pads=Array.from({length:6},(_,i)=>new Element('pad'+i));
  const bridge={beginCount:0,finishes:[],abandons:0,begin(){this.beginCount++},finish(r){this.finishes.push(r)},abandon(){this.abandons++}};
  const document={hidden:false,body:{classList:{toggle(){}}},getElementById:$,querySelectorAll(){return pads},addEventListener(){}};
  const sandbox={URLSearchParams,Uint32Array,document,window:{WCBridge:bridge,location:{search}},performance:{now:()=>now},requestAnimationFrame(f){raf=f},matchMedia(){return {matches:false}},console};
  vm.runInNewContext(script,sandbox,{timeout:1000});
  return {$,pads,bridge,click(id){$(id).onclick()},tick(ms){now+=ms;assert.ok(raf,'game RAF was not scheduled');const f=raf;raf=null;f(now)},action(i){pads[i].onclick()},snapshot(){return {phase:$('phase').textContent,cue:$('cue').textContent,story:$('cueCard').querySelector('span').textContent,scene:$('shot').textContent,picture:$('picture').innerHTML,strip:$('beats').innerHTML}}};
}
function enterScene(g,scene=0){g.$('scene').value=String(scene);g.$('scene').onchange();g.click('go');g.tick(1550)}
function playScene(g,actions){
 for(const a of actions){g.tick(800);g.action(a);g.tick(800)}
}
function replay(g,count){g.click('again');const frames=[];for(let i=0;i<count;i++){frames.push(g.snapshot());g.tick(1000)}return frames}

// Ordinary quick scene: authored story text stays attached to poses and replay is stable.
const quick=game();enterScene(quick,0);
assert.match(quick.$('description').textContent,/Direct Pip/);
assert.match(quick.$('takeCard').querySelector('small').textContent,/A sound in the grass/);
playScene(quick,[3,2,5,0,1,4]);
assert.match(quick.$('cue').textContent,/Perfect take/);
assert.equal(quick.bridge.finishes.length,1);
assert.deepEqual(JSON.parse(JSON.stringify(quick.bridge.finishes[0])),{outcome:'win',score:[600,0],assisted:false});
const take1=replay(quick,6),take2=replay(quick,6);
assert.deepEqual(take1,take2);assert.equal(quick.bridge.finishes.length,1);

// Ordinary Mimic still builds three source-seeded rounds and submits only after the third.
function watchRegular(g,len){const t=[1600,1216,1920,1280,1600],out=[];for(let i=0;i<len;i++){out.push(ACTIONS.indexOf(g.$('cue').textContent.split(' · ')[1]));g.tick(t[i])}g.tick(1550);return out}
function answerRegular(g,pattern){const t=[1600,1216,1920,1280,1600];for(let i=0;i<pattern.length;i++){g.tick(t[i]/2);g.action(pattern[i]);g.tick(t[i]/2)}}
const regular=game('?seed=110');regular.click('mimic');regular.click('go');
for(let round=1;round<=3;round++){const p=watchRegular(regular,round+2);answerRegular(regular,p);if(round<3)regular.click('go')}
assert.match(regular.$('cue').textContent,/Three clear/);assert.deepEqual(JSON.parse(JSON.stringify(regular.bridge.finishes[0])),{outcome:'win',score:[1200,0],assisted:false});replay(regular,5);assert.equal(regular.bridge.finishes.length,1);

// Two local seats keep the quick scene score path and hand off at one prompt.
const couch=game();couch.$('count').value='2';couch.$('count').onchange();enterScene(couch,0);playScene(couch,[3,2,5,0,1,4]);assert.equal(couch.bridge.finishes.length,0);couch.click('go');couch.tick(1550);playScene(couch,[3,2,5,0,1,4]);assert.equal(couch.bridge.finishes.length,1);assert.deepEqual(JSON.parse(JSON.stringify(couch.bridge.finishes[0])),{outcome:'draw',score:[600,600],assisted:false});

// D01: exactly 3,600 ticks, six of nine checks, then two no-award replays.
const edit=game();enterScene(edit,3);
const checks=[5,2,0,5,2,1,5,2,4];
for(let i=0;i<checks.length;i++){
  edit.tick(3333);
  edit.action(i<6?checks[i]:(checks[i]+1)%5);
  edit.tick(3334);
}
assert.match(edit.$('cue').textContent,/Cut clear/);
assert.match(edit.$('score').textContent,/6 \/ 9/);
assert.equal(edit.bridge.finishes.length,1);
assert.deepEqual(JSON.parse(JSON.stringify(edit.bridge.finishes[0])),{outcome:'win',score:[6,9],assisted:false});
assert.equal((edit.$('beats').innerHTML.match(/class="beat/g)||[]).length,9);
replay(edit,9);replay(edit,9);assert.equal(edit.bridge.finishes.length,1);
assert.match(edit.$('shot').textContent,/Pip|Moss/);

// D02 beat edges, including first press only and the first rejected tick.
function beginBeat(){const g=game('?seed=110');g.click('mimic');g.$('beatTake').checked=true;g.$('beatTake').onchange();g.click('go');return g}
const edge15=beginBeat(),edgePattern=watch(edge15,3);edge15.tick(15*1000/60);edge15.action(edgePattern[0]);assert.match(edge15.$('score').textContent,/1 this phrase/);edge15.tick(16*1000/60);edge15.action(edgePattern[0]);assert.match(edge15.$('score').textContent,/1 this phrase/);assert.equal(edge15.bridge.finishes.length,0);
const edge45=beginBeat(),edge45Pattern=watch(edge45,3);edge45.tick(45*1000/60);edge45.action(edge45Pattern[0]);assert.match(edge45.$('score').textContent,/1 this phrase/);
const edge46=beginBeat(),edge46Pattern=watch(edge46,3);edge46.tick(46*1000/60);edge46.action(edge46Pattern[0]);assert.match(edge46.$('notes').textContent,/Too late · tick 46/);assert.match(edge46.$('score').textContent,/0 this phrase/);

// D03 phrase retention, two misses, assist, one finish.
const mimic=beginBeat();
function watch(g,len,beat=60){const out=[];for(let i=0;i<len;i++){out.push(ACTIONS.indexOf(g.$('cue').textContent.split(' · ')[1]));g.tick(beat*1000/60)}g.tick(1550);return out}
function respond(g,pattern,miss=-1,beat=60){for(let i=0;i<pattern.length;i++){g.tick(beat*1000/60/2);g.action(i===miss?(pattern[i]+1)%5:pattern[i]);g.tick(beat*1000/60/2)}}
const p1=watch(mimic,3);respond(mimic,p1);assert.match(mimic.$('score').textContent,/3 moves banked/);mimic.click('go');
const p2=watch(mimic,4);respond(mimic,p2,3);assert.match(mimic.$('description').textContent,/3 earlier moves stay banked/);mimic.click('go');
assert.deepEqual(watch(mimic,4),p2);respond(mimic,p2,3);assert.equal(mimic.$('assist').disabled,false);mimic.$('assist').checked=true;mimic.$('assist').onchange();assert.equal(mimic.$('assist').disabled,true);
mimic.click('go');assert.deepEqual(watch(mimic,4,75),p2);respond(mimic,p2,-1,75);mimic.click('go');const p3=watch(mimic,5,75);respond(mimic,p3,-1,75);
assert.match(mimic.$('cue').textContent,/Three clear/);assert.equal(mimic.bridge.finishes.length,1);assert.deepEqual(JSON.parse(JSON.stringify(mimic.bridge.finishes[0])),{outcome:'win',score:[12,0],assisted:true});
const film=replay(mimic,12);assert.deepEqual(film,replay(mimic,12));assert.equal(mimic.bridge.finishes.length,1);

// D04: cancel a Mimic phrase, restore the saved edit, and finish it normally.
const cancel=game();cancel.$('scene').value='2';cancel.$('scene').onchange();cancel.click('mimic');cancel.$('beatTake').checked=true;cancel.$('beatTake').onchange();cancel.click('go');const canceledPattern=watch(cancel,3);cancel.tick(500);cancel.action(canceledPattern[0]);cancel.click('exit');
assert.equal(cancel.$('scene').value,'2');assert.equal(cancel.$('title').textContent,'The last encore');assert.equal(cancel.bridge.abandons,1);assert.equal(cancel.bridge.finishes.length,0);
cancel.click('go');cancel.tick(1550);playScene(cancel,[2,0,5,4,2,0,5,3]);assert.equal(cancel.bridge.finishes.length,1);assert.deepEqual(JSON.parse(JSON.stringify(cancel.bridge.finishes[0])),{outcome:'win',score:[800,0],assisted:false});
// A completed 3+4+5 take can be armed for the three-shot edit, survives misses,
// attaches only on a successful Pose cue, and is absent on the next attempt.
const attach=game();attach.$('scene').value='3';attach.$('scene').onchange();attach.click('mimic');attach.$('beatTake').checked=true;attach.$('beatTake').onchange();attach.click('go');
for(let r=1;r<=3;r++){const phrase=watch(attach,r+2,60);respond(attach,phrase);if(r<3)attach.click('go')}
assert.match(attach.$('cue').textContent,/Three clear/);assert.equal(attach.bridge.finishes.length,1);
attach.click('main');assert.equal(attach.$('scene').value,'3');assert.equal(attach.$('attachLabel').hidden,false);
attach.$('attachTake').checked=true;attach.click('go');attach.tick(1550);
for(let i=0;i<9;i++){attach.tick(3333);attach.action([5,2,0,5,2,1,5,2,4][i]);if(i===2){assert.match(attach.$('notes').textContent,/Ollo take attached/);assert.equal(attach.$('attachLabel').hidden,true)}attach.tick(3334)}
assert.deepEqual(JSON.parse(JSON.stringify(attach.bridge.finishes[1])),{outcome:'win',score:[9,9],assisted:false});
attach.click('again');attach.tick(1000);attach.tick(1000);
assert.match(attach.$('cueCard').querySelector('strong').textContent,/OLLO TAKE/);
assert.match(attach.$('cueCard').querySelector('span').textContent,/12 recorded poses/);
assert.equal(attach.$('attachLabel').hidden,true);assert.equal(attach.bridge.finishes.length,2);
console.log('G08 synthetic: quick scene/replay; 3,600-tick 6/9 edit; Mimic timing/assist/cancel; one-use take attach/consume/replay passed.');
