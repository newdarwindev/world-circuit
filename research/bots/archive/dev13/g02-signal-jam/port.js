'use strict';

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_PATH=path.resolve(__dirname, '../../../dist/dev13/source/src/games/zoo-shift/index.html');
const SOURCE_SHA256='f4bd8fbad341d4228a1ad583e0a378fb7d79fe2548a7ee68a0f42108f1fa70f6';
const RULES='zoo-shift-signal-jam-source-derived-v1',HZ=60,CONTENT_SEED=104;

function loadNative(){
  const source=fs.readFileSync(SOURCE_PATH,'utf8'),digest=crypto.createHash('sha256').update(source).digest('hex');
  if(digest!==SOURCE_SHA256)throw new Error(`Zoo Shift source pin changed: ${digest}`);
  const start=source.indexOf('const signal=(()=>{'),end=source.indexOf('// duel.js',start);
  if(start<0||end<0)throw new Error('could not locate native Signal Jam segment');
  let segment=source.slice(start,end);
  const marker='return {id:\'signal\',name:\'Signal Jam\',type:\'MEMORY\'';
  if(!segment.includes(marker))throw new Error('native Signal Jam return shape changed');
  segment=segment.replace(marker,'return { _snapshot:()=>({radio,code:radio?code.slice():null,layout:radio?null:layout.slice(),step}),id:\'signal\',name:\'Signal Jam\',type:\'MEMORY\'');
  const create=new Function('context',`
    const {state,randomContent,duo,say,finish,shapes,icons,rep,face,roomButtons,btn,mapKeys}=context;
    const $=context.$,hint=context.hint;
    // This study pins the standalone Signal Jam task, not the four-game Full Shift.
    const shiftActive=false;
    ${segment}
    return signal;
  `);
  return {digest,source,create};
}
const NATIVE=loadNative();
function deepFreeze(x){if(x&&typeof x==='object'&&!Object.isFrozen(x)){Object.freeze(x);for(const v of Object.values(x))deepFreeze(v)}return x}
function clone(x){return JSON.parse(JSON.stringify(x))}

class SignalJamEpisode{
  constructor({seed=CONTENT_SEED,rules=RULES}={}){
    if(seed!==CONTENT_SEED)throw new Error('this source mode pins content seed 104');
    if(rules!==RULES)throw new Error(`unsupported rules ${rules}`);
    this.rules=rules;this.seed=seed;this.phase='play';this.contentRng=seed;this.finishCount=0;this.terminalResult=null;
    this.state={limit:48,time:48,score:0,done:0,errors:0};this.events=[];this.feedback='';
    const noOp=()=>{};
    const context={state:this.state,duo:false,shapes:['Circle','Square','Triangle','Star'],icons:['○','□','△','★'],
      randomContent:()=>{this.contentRng=(Math.imul(1664525,this.contentRng)+1013904223)>>>0;return this.contentRng/4294967296},
      $:()=>({innerHTML:'',textContent:'',classList:{toggle:noOp},style:{}}),hint:noOp,
      say:(s)=>{this.feedback=s},finish:(win,reason)=>this.finish(win,reason),
      rep:noOp,face:noOp,roomButtons:()=>'',btn:()=>'',mapKeys:key=>/^[1-4]$/.test(key)?'r'+(+key-1):key};
    this.kernel=NATIVE.create(context);this.kernel.setup();
  }
  observe(){
    const p=this.kernel._snapshot();
    const state={phase:p.radio?'transmit':'receive',time:this.state.time,score:this.state.score,done:this.state.done,
      errors:this.state.errors,step:p.step,visibleCode:p.radio?p.code:null,visibleLayout:p.radio?null:p.layout,
      feedback:this.feedback,legalActions:this.phase==='play'?['wait','switch','room_0','room_1','room_2','room_3']:[]};
    return deepFreeze({modeId:'G02-Signal-Jam',rulesVersion:this.rules,state,actionMask:state.legalActions,
      terminal:this.phase==='end',terminalResult:this.phase==='end'?clone(this.terminalResult):null});
  }
  finish(win,reason){
    if(this.phase!=='play')return;
    this.phase='end';const bonus=win?Math.floor(Math.max(this.state.time,0))*5:0;this.state.score+=bonus;this.finishCount++;
    this.terminalResult={outcome:win?'win':'loss',score:[this.state.score,0],errors:this.state.errors,
      signals:this.state.done,bonus,reason,elapsedSeconds:48-this.state.time};
    this.events.push({type:'finished',...this.terminalResult});
  }
  step(action){
    const before=this.observe();
    if(!before.actionMask.includes(action))return deepFreeze({accepted:false,reason:'action_not_legal',observation:before,reward:0,terminal:before.terminal,events:[]});
    const scoreBefore=this.state.score,doneBefore=this.state.done,errorsBefore=this.state.errors;
    if(action==='switch')this.kernel.act(' ');
    else if(action.startsWith('room_'))this.kernel.act('r'+action.slice(5));
    this.state.time=Math.max(0,this.state.time-1/HZ);
    if(this.state.time===0&&this.phase==='play')this.finish(false,'Time ran out.');
    const observation=this.observe(),events=[];
    if(this.state.errors>errorsBefore)events.push({type:'signal_miss',errors:this.state.errors});
    if(this.state.done>doneBefore)events.push({type:'signal_decoded',signals:this.state.done});
    if(observation.terminal&&!before.terminal)events.push({type:'finished',...clone(this.terminalResult)});
    this.events.push(...events.map(e=>({action,...e})));
    return deepFreeze({accepted:true,observation,reward:this.state.score-scoreBefore,
      rewardComponents:{scoreDelta:this.state.score-scoreBefore,signalsDelta:this.state.done-doneBefore,
        errorsDelta:this.state.errors-errorsBefore},terminal:observation.terminal,events,replayDigest:this.replayDigest()});
  }
  replayDigest(){return crypto.createHash('sha256').update(JSON.stringify({rules:this.rules,seed:this.seed,events:this.events,terminal:this.terminalResult})).digest('hex')}
}
module.exports={SOURCE_PATH,SOURCE_SHA256,RULES,HZ,CONTENT_SEED,NATIVE,SignalJamEpisode};
