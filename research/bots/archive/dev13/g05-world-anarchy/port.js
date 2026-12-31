'use strict';

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_PATH=path.resolve(__dirname, '../../../dist/dev13/source/src/games/world-anarchy/index.html');
const SOURCE_SHA256='786b635fe208cbb9cbe0ff5b2a85aa8a7a53fdc2dd0dc4af49f795a334cc285c';
const RULES='world-anarchy-course-source-derived-v1',HZ=60;
function loadNative(){
 const source=fs.readFileSync(SOURCE_PATH,'utf8'),digest=crypto.createHash('sha256').update(source).digest('hex');
 if(digest!==SOURCE_SHA256)throw new Error(`World Anarchy source pin changed: ${digest}`);
 const start=source.indexOf('const rooms=['),end=source.indexOf('// All art is drawn',start);
 if(start<0||end<0)throw new Error('could not locate pure World Anarchy course rules');
 const create=new Function(`${source.slice(start,end)}\nreturn {rooms,laws,ballots,course,fresh,openRoom,vote,action,step};`);
 return {source,digest,...create()};
}
const NATIVE=loadNative();
function clone(x){return JSON.parse(JSON.stringify(x))}
function freeze(x){if(x&&typeof x==='object'&&!Object.isFrozen(x)){Object.freeze(x);for(const v of Object.values(x))freeze(v)}return x}
class WorldAnarchyEpisode{
 constructor({seed=412,rules=RULES,assist=false}={}){
  if(!Number.isInteger(seed)||seed<0||seed>9999)throw new Error('seed must be an integer from 0 to 9999');
  if(rules!==RULES)throw new Error(`unsupported rules ${rules}`);
  this.seed=seed;this.rules=rules;this.assist=Boolean(assist);this.state=NATIVE.fresh(seed,this.assist);
  this.finishCount=0;this.events=[];
 }
 observe(){
  const s=this.state,terminal=s.mode==='won'||s.mode==='lost';
  const terminalResult=terminal?{outcome:s.mode==='won'?'win':'loss',score:[s.score,0],assisted:s.assisted,
    room:s.index,roomsCleared:s.history.length,reason:s.reason||null}:null;
  let legalActions=[];
  if(s.mode==='ready')legalActions=['start'];
  else if(s.mode==='cleared')legalActions=['next_room'];
  else if(s.mode==='run'){
    legalActions=['tick','control'];if(s.t<480&&s.pick<0)legalActions.push('vote_0','vote_1');
  }
  const state={mode:s.mode,roomIndex:s.index,roomName:NATIVE.rooms[s.index][0],tick:s.t,
    roomTicksRemaining:Math.max(0,2160-s.t),elapsedTicks:s.elapsed,score:s.score,hp:s.hp,bridges:s.bridges,
    position:{x:s.x,y:s.y},velocity:{x:s.vx,y:s.vy},ground:s.ground,safeFlag:s.safe,direction:s.dir,
    jumpBuffer:s.buffer,dashTicks:s.dash,dashCooldown:s.cool,assist:s.assisted,
    voteType:s.voteType,visibleVoteOptions:s.choices.slice(),voteCounts:s.counts.slice(),ownVote:s.pick,
    appliedLaw:s.law||null,platforms:s.level.map(p=>({i:p.i,x:p.x,y:p.y,width:p.w,end:p.end,flag:p.flag,
      mark:p.mark,enemy:p.enemy,heart:p.heart,shard:p.shard,bridgeTicks:p.span,used:p.used,hit:p.hit})),
    legalActions,terminal,terminalResult};
  return freeze({modeId:'G05',rulesVersion:this.rules,state,actionMask:legalActions,terminal,terminalResult});
 }
 step(action){
  const before=this.observe();if(!before.actionMask.includes(action?.type||action))return freeze({accepted:false,reason:'action_not_legal',observation:before,reward:0,terminal:before.terminal,events:[]});
  const s=this.state,score=s.score,hp=s.hp,room=s.index;
  if(action==='start')s.mode='run';
  else if(action==='next_room'){NATIVE.openRoom(s,s.index+1);s.mode='run';}
  else if(typeof action==='object'&&action.type==='vote'){NATIVE.vote(s,action.option);NATIVE.step(s,{},this.assist)}
  else if(action==='vote_0'||action==='vote_1'){NATIVE.vote(s,Number(action.slice(-1)));NATIVE.step(s,{},this.assist)}
  else if(action==='tick')NATIVE.step(s,{},this.assist);
  else if(typeof action==='object'&&action.type==='tick')NATIVE.step(s,action.input||{},this.assist);
  else if(typeof action==='object'&&action.type==='control'){
    if(action.key)NATIVE.action(s,action.key);
    NATIVE.step(s,action.input||{},this.assist);
  }
  const after=this.observe(),events=[];
  if(s.hp<hp)events.push({type:'heart_lost',hp:s.hp,room:s.index,tick:s.t});
  if(s.score!==score)events.push({type:'score',delta:s.score-score,room:s.index,tick:s.t});
  if(room!==s.index)events.push({type:'room_started',room:s.index,tick:s.t});
  if(before.state.mode==='run'&&s.mode==='cleared')events.push({type:'room_cleared',room:s.index,tick:s.t});
  if(after.terminal&&!before.terminal){events.push({type:'finished',...clone(after.terminalResult)});this.finishCount++}
  this.events.push(...events.map(e=>({action:typeof action==='string'?action:clone(action),...e})));
  return freeze({accepted:true,observation:after,reward:s.score-score,
    rewardComponents:{scoreDelta:s.score-score,hpDelta:s.hp-hp},terminal:after.terminal,events,replayDigest:this.replayDigest()});
 }
 replayDigest(){return crypto.createHash('sha256').update(JSON.stringify({rules:this.rules,seed:this.seed,assist:this.assist,events:this.events,terminal:this.observe().terminalResult})).digest('hex')}
}
module.exports={SOURCE_PATH,SOURCE_SHA256,RULES,HZ,NATIVE,WorldAnarchyEpisode};
