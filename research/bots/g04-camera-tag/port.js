'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_PATH=path.resolve(__dirname, '../../../src/games/camera-tag/index.html');
const SOURCE_SHA256='0bdf9ac7abb4eb219b8c60ba90fcfdbbed35c56afe34794382a548923446dfdd';
const RULES='camera-tag-source-sim-v1',HZ=60;
function loadNative(){
 const source=fs.readFileSync(SOURCE_PATH,'utf8'),digest=crypto.createHash('sha256').update(source).digest('hex');
 if(digest!==SOURCE_SHA256)throw new Error(`Camera Tag source pin changed: ${digest}`);
 const compositionStart=source.indexOf('<script id="wc-composition">');
 const compositionBodyStart=source.indexOf('>',compositionStart)+1;
 const compositionEnd=source.indexOf('</script>',compositionBodyStart);
 if(compositionStart<0||compositionBodyStart<=0||compositionEnd<0)throw new Error('could not locate native Shutters composition reducer');
 const compositionModule={exports:{}};
 new Function('module',source.slice(compositionBodyStart,compositionEnd))(compositionModule);
 const start=source.indexOf('const W=960,H=552'),end=source.indexOf('// Original vector sprites',start);
 if(start<0||end<0)throw new Error('could not locate pure Camera Tag rules');
 const create=new Function('NDWC_CameraTagComposition',`${source.slice(start,end)}\nreturn {rooms,anchors,route,createRound,frame,tick,dash,moveAnchor,rating,roundOutcome,minimumGates};`)(compositionModule.exports);
 return{source,digest,...create,composition:compositionModule.exports};
}
const NATIVE=loadNative();
function clone(x){return JSON.parse(JSON.stringify(x))}
function freeze(x){if(x&&typeof x==='object'&&!Object.isFrozen(x)){Object.freeze(x);for(const v of Object.values(x))freeze(v)}return x}
function quantize(n){return Math.round(n*1e8)/1e8}
class CameraTagEpisode{
 constructor({roomIndex=0,level='standard',compositionMode='classic',rules=RULES}={}){
  if(![0,1].includes(roomIndex))throw new Error('roomIndex must be 0 or 1');
  if(!['approachable','standard','challenge'].includes(level))throw new Error('unsupported CPU level');
  if(!['classic','shutters'].includes(compositionMode))throw new Error('unsupported composition mode');
  if(rules!==RULES)throw new Error(`unsupported rules ${rules}`);
  this.rules=rules;this.roomIndex=roomIndex;this.level=level;this.compositionMode=compositionMode;
  this.state=NATIVE.createRound('runner',false,roomIndex,level,compositionMode);
  this.phase='ready';this.countdown=180;this.finishCount=0;this.terminalResult=null;this.events=[];
 }
 observe(){
  const s=this.state,terminal=this.phase==='end';
  const state={phase:this.phase,role:s.role,roomIndex:this.roomIndex,roomName:s.room.name,level:this.level,
   compositionMode:this.compositionMode,
   time:quantize(s.time),elapsed:quantize(s.elapsed),runner:{x:quantize(s.runner.x),y:quantize(s.runner.y)},
   goals:s.goals.map(p=>({x:p.x,y:p.y})),goalIndex:s.index,gates:s.gates,laps:s.laps,tags:s.tags,breaks:s.breaks,
   points:s.points,angle:quantize(s.angle),anchor:s.anchor,anchorPosition:clone(NATIVE.anchors[s.anchor]),
   lock:quantize(s.lock),immune:quantize(s.immune),recover:quantize(s.recover),dash:quantize(s.dash),boost:quantize(s.boost),
   props:clone(s.room.props),path:s.path.map(p=>({x:quantize(p.x),y:quantize(p.y)})),moving:s.moving,
   actionMask:terminal?[]:this.phase==='ready'?['start']:this.phase==='countdown'?['wait']:
    ['wait','move_left','move_right','move_up','move_down','move_up_left','move_up_right','move_down_left','move_down_right','dash','dash_right',...(s.compositionState?['snap_shutter']:[])],
   terminal,terminalResult:terminal?clone(this.terminalResult):null};
  if(s.compositionState)state.composition=NATIVE.composition.snapshot(s.compositionState);
  return freeze({modeId:'G04',rulesVersion:this.rules,state,actionMask:state.actionMask,terminal,terminalResult:state.terminalResult});
 }
 finish(){
  if(this.phase==='end')return;this.phase='end';this.finishCount++;
  const rating=NATIVE.rating(this.state),winner=NATIVE.roundOutcome(this.state,rating);
  this.terminalResult={outcome:winner==='runner'?'win':winner==='draw'?'draw':'loss',winner,
   score:[this.state.points,this.state.tags*10],rating,qualified:this.state.gates>=this.state.cpu.minimumGates,
   gates:this.state.gates,laps:this.state.laps,tags:this.state.tags,breaks:this.state.breaks,elapsed:this.state.elapsed,
   assisted:false};
  this.events.push({type:'finished',...clone(this.terminalResult)});
 }
 step(action){
  const before=this.observe();if(!before.actionMask.includes(action))return freeze({accepted:false,reason:'action_not_legal',observation:before,reward:0,terminal:before.terminal,events:[]});
  const s=this.state,score=s.points,tags=s.tags,gates=s.gates;
  if(action==='start')this.phase='countdown';
  else if(this.phase==='countdown'&&action==='wait'){if(--this.countdown<=0)this.phase='live';}
  else if(this.phase==='live'){
  const move={wait:[0,0],snap_shutter:[0,0],move_left:[-1,0],move_right:[1,0],move_up:[0,-1],move_down:[0,1],
   move_up_left:[-1,-1],move_up_right:[1,-1],move_down_left:[-1,1],move_down_right:[1,1],dash:[0,0],dash_right:[1,0]}[action];
  if(action==='dash')NATIVE.dash(s);
  else if(action==='dash_right'){NATIVE.dash(s);move[0]=1;}
  NATIVE.tick(s,{x:move[0],y:move[1],pan:0,snapPressed:action==='snap_shutter'},1/HZ);
  if(s.time===0||s.terminalOutcome)this.finish();
  }
  const observation=this.observe(),events=[];
  if(s.gates>gates)events.push({type:'gate',delta:s.gates-gates,gate:s.index});
  if(s.tags>tags)events.push({type:'tag',count:s.tags});
  if(s.points!==score)events.push({type:'score',delta:s.points-score});
  this.events.push(...events.map(e=>({action,...e})));
  return freeze({accepted:true,observation,reward:s.points-score, rewardComponents:{scoreDelta:s.points-score,
   tagsDelta:s.tags-tags,gatesDelta:s.gates-gates},terminal:observation.terminal,events,replayDigest:this.replayDigest()});
 }
 replayDigest(){return crypto.createHash('sha256').update(JSON.stringify({rules:this.rules,room:this.roomIndex,level:this.level,events:this.events,terminal:this.observe().terminalResult})).digest('hex')}
}
module.exports={SOURCE_PATH,SOURCE_SHA256,RULES,HZ,NATIVE,CameraTagEpisode};
