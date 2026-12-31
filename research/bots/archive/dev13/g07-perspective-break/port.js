'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_PATH=path.resolve(__dirname, '../../../dist/dev13/source/src/games/perspective-break/index.html');
const SOURCE_SHA256='92e9050ab7e5b14c7dcfe35a689b8e2f55ffefd45c9b38ddc460d7e705777f69';
const RULES='perspective-break-source-sim-v1',HZ=60;
function loadNative(){
 const source=fs.readFileSync(SOURCE_PATH,'utf8'),digest=crypto.createHash('sha256').update(source).digest('hex');
 if(digest!==SOURCE_SHA256)throw new Error(`Perspective Break source pin changed: ${digest}`);
 const start=source.indexOf('const views=8,'),end=source.indexOf('// Original 2.5D canvas art',start),winStart=source.indexOf('function showWin(){',end),winEnd=source.indexOf('const controls=',winStart);
 if([start,end,winStart,winEnd].some(i=>i<0))throw new Error('could not locate pure Perspective Break source segment');
 const pure=source.slice(start,end),showWin=source.slice(winStart,winEnd);
 const create=new Function('context',`
  const window=context.window,matchMedia=()=>({matches:false});
  const noOp=()=>{};
  const elements=new Map();const document={getElementById(id){if(!elements.has(id))elements.set(id,{textContent:'',dataset:{},style:{},hidden:false,parentElement:{classList:{toggle:noOp}},classList:{toggle:noOp},querySelector(){return{ textContent:''}},querySelectorAll(){return[]},setAttribute:noOp,close:noOp,showModal:noOp,replaceChildren:noOp});return elements.get(id)}};
  const sync=noOp,popup=noOp,resume=noOp;
  ${pure}
  ${showWin}
  return {S,rooms,restart,act,tick,snapshot,correct,edgeDelta,role,target,showWin};
 `);
 return{source,digest,create};
}
const NATIVE=loadNative();
function clone(x){return JSON.parse(JSON.stringify(x))}
function freeze(x){if(x&&typeof x==='object'&&!Object.isFrozen(x)){Object.freeze(x);for(const v of Object.values(x))freeze(v)}return x}
class PerspectiveEpisode{
 constructor({seed=106,rules=RULES}={}){
  if(!Number.isInteger(seed)||seed<0||seed>0xffffffff)throw new Error('seed must be uint32');
  if(rules!==RULES)throw new Error(`unsupported rules ${rules}`);
  this.rules=rules;this.seed=seed;this.kernel=NATIVE.create({window:{WCGame:{seed,event:()=>{}}}});
  this.finishCount=0;this.events=[];this.phase='ready';this.kernel.restart(false,true);
 }
 observe(){
  const raw=this.kernel.snapshot(),terminal=this.phase==='end',state={...raw,phase:this.phase,roles:raw.roles.slice(),
   projectedEdges:raw.projectedEdges.slice(),targetView:raw.targetView,
   legalActions:terminal?[]:this.phase==='ready'?['start']:this.phase==='room_clear'?['next_room']:
   ['hold_lens','release','lens_left','lens_right','traveller_forward','traveller_back','wait']};
  return freeze({modeId:'G07',rulesVersion:this.rules,state,actionMask:state.legalActions,terminal,
   terminalResult:terminal?clone(this.result()):null});
 }
 result(){const S=this.kernel.S;return this.phase==='end'?{outcome:S.outcome||'win',score:[S.bank+S.points,0],roomsCleared:S.level+1,
  assisted:S.seriesAssisted,tick:S.simTick,timeouts:S.timeouts}:null}
 step(action){
  const before=this.observe();if(!before.actionMask.includes(action))return freeze({accepted:false,reason:'action_not_legal',observation:before,reward:0,terminal:before.terminal,events:[]});
  const S=this.kernel.S,scoreBefore=S.bank+S.points,levelBefore=S.level;
  if(action==='start'){this.phase='playing';}
  else if(action==='next_room'){
   if(S.level===this.kernel.rooms.length-1)this.phase='end';
   else{S.bank+=S.points;S.level++;this.kernel.restart(false);this.phase='playing';}
  }else if(this.phase==='playing'){
   const lensSeat=this.kernel.role(0)==='Lens'?0:1,travellerSeat=1-lensSeat;
   if(action==='lens_left')this.kernel.act(lensSeat,-1);
   else if(action==='lens_right')this.kernel.act(lensSeat,1);
   else if(action==='traveller_forward')this.kernel.act(travellerSeat,1);
   else if(action==='traveller_back')this.kernel.act(travellerSeat,-1);
   S.held[lensSeat]=action==='hold_lens';
   this.kernel.tick();
   if(S.won){if(S.outcome==='loss')this.phase='end';else if(S.level===this.kernel.rooms.length-1)this.phase='end';else this.phase='room_clear';}
  }
  const observation=this.observe(),events=[];
  if(S.level!==levelBefore)events.push({type:'room_started',level:S.level+1});
  if(observation.terminal&&!before.terminal){events.push({type:'finished',...this.result()});this.finishCount++}
  if(!observation.terminal&&S.won&&before.state.phase==='playing')events.push({type:'room_cleared',level:S.level+1});
  if(S.bank+S.points!==scoreBefore)events.push({type:'score',delta:S.bank+S.points-scoreBefore});
  this.events.push(...events.map(e=>({action,...e})));
  return freeze({accepted:true,observation,reward:S.bank+S.points-scoreBefore,
   rewardComponents:{scoreDelta:S.bank+S.points-scoreBefore},terminal:observation.terminal,events,replayDigest:this.replayDigest()});
 }
 replayDigest(){return crypto.createHash('sha256').update(JSON.stringify({rules:this.rules,seed:this.seed,events:this.events,terminal:this.result()})).digest('hex')}
}
module.exports={SOURCE_PATH,SOURCE_SHA256,RULES,HZ,NATIVE,PerspectiveEpisode};
