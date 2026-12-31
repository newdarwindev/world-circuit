/* One local simulation driver in each game document. Native animation timing is presentation-only. */
(() => {
  'use strict';
  const cfg=WCConfig, playback=cfg.playback, isReplay=!!playback, frame=cfg.frame||1;
  // Expose only the approved game-side option used by the Canopy socket.
  Object.defineProperty(window,'WCConfig',{value:Object.freeze({block:cfg.block??null})});
  const quantum=1000/60, cursors=new Map(), limit=90000;
  let tick=0, seed=cfg.seed>>>0, next=1, epoch=null, due=0, paused=false, ended=false;
  let didStart=false, inputPort=null, choicePort=null, observer=null, cursor=0, stepCount=0, reason='';
  let sceneTerminal=null;
  const queue=new Map(), actions=[], events=[], checkpoints=[], counted=[];
  const now=()=>1000+tick*quantum;
  const real=window.requestAnimationFrame.bind(window);
  const random32=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
  const publish=body=>{
    if(parent!==window)parent.postMessage({type:'wc:frame',serial:cfg.serial,modeId:cfg.modeId,...body},'*');
  };
  const bad=message=>{if(!reason)reason=String(message).slice(0,140)};
  function event(body){
    if(cfg.modeId==='perspective-break'&&body.type==='score')body={...body,type:'contribution'};
    if(events.length>=2048){bad('Event limit exceeded');return}
    const previous=events.at(-1);
    events.push({tick,order:previous?.tick===tick?previous.order+1:1,frame,body});
  }
  function record(action,target,seat=0){
    if(isReplay||paused||ended||reason)return;
    if(actions.length>=10000){bad('Action limit exceeded');return}
    actions.push({tick,seq:actions.length+1,frame,seat,...(target?{target}:{}),action});
  }

  function sample(){
    if(reason)return;
    const state={seed,actionCount:isReplay?cursor:actions.length,phase:stepCount,game:null};
    if(observer){
      try{state.game=JSON.parse(JSON.stringify(observer(),(k,v)=>{
        if(typeof v==='number')return Number.isFinite(v)?Number.isSafeInteger(v)?v:Math.round(v*1000):null;
        if(typeof v==='string'&&!/^[a-zA-Z0-9][a-zA-Z0-9._:-]{0,127}$/.test(v))return null;
        if(v instanceof Node)return null;
        return v;
      }))}catch{bad('Checkpoint could not be recorded');return}
    }
    const item={tick,frame,state,eventOffset:events.length};
    if(checkpoints.at(-1)?.tick===tick)checkpoints.pop();
    if(checkpoints.length<400)checkpoints.push(item);
    else bad('Checkpoint limit exceeded');
  }
  function send(message){
    if(parent===window)return;
    const d=message, attempt=d.type==='ndwc:attempt';
    const terminal=d.type==='ndwc:finish'||(attempt&&d.action==='finish');
    if(d.type==='ndwc:again'||attempt&&d.action==='begin')sceneTerminal=null;
    if(terminal){
      const r=attempt?d.result:d;
      counted.push({tick,score:r.score.slice(),outcome:r.outcome,assisted:!!r.assisted});
      sceneTerminal=counted.at(-1);
      sample();
      if(isReplay && counted.length!==playback.ordinal)return;
      const tape={tick,inputs:isReplay?[]:actions,events,checkpoints,terminals:counted,reason};
      if(isReplay){
        ended=true;
        publish({replay:true,tape,observed:counted.at(-1)});
      }else publish({data:d,tick,tape});
      return;
    }
    if(!isReplay)publish({data:d,tick});
  }
  function relay(){
    if(!isReplay)return;
    while(cursor<playback.inputs.length && playback.inputs[cursor].tick===tick){
      const row=playback.inputs[cursor++];
      try{
        if(row.action.type==='choose')choicePort(row.action.choice);
        else inputPort.play(row);
      }catch{bad('Missing replay control at tick '+tick)}
    }
    if(tick>=playback.endTick+2&&!ended){
      ended=true;
      publish({replay:true,reason:reason||'The round did not finish at the recorded tick'});
    }
  }

  const driver=Object.freeze({
    game:cfg.modeId, version:'v1',
    init(){
      if(didStart)return;
      didStart=true;
      event({type:'opened',caller:0,game:cfg.game});
      sample(); relay(); publish({ready:true});
      real(run);
    },
    step(){
      if(paused||ended)return;
      if(!isReplay)inputPort.flush();
      tick++;
      if(tick>limit)bad('This visit exceeded 25 minutes');
      const tasks=Array.from(queue);
      queue.clear();
      stepCount++;
      for(const [,fn] of tasks)fn(now());
      if(tick%300===0&&!ended)sample();
      relay();
    },
    view(){return {tick,frame,game:cfg.modeId,seed:cfg.seed,phase:paused?'paused':ended?'complete':'live',
      replay:isReplay,changes:isReplay?cursor:actions.length,limit:reason||null}},
  });
  function run(t){
    if(ended)return;
    if(paused||document.hidden){epoch=null;real(run);return}
    if(epoch===null)epoch=t;
    const elapsed=Math.max(0,t-epoch);
    epoch=t;
    // Back-pressure bounds catch-up cost. Do not advance past an unstepped simulation tick.
    due+=elapsed*(isReplay?Math.min(4,Math.max(.5,cfg.speed||1)):1);
    let left=8;
    while(due+.00001>=quantum&&left-->0&&!ended){
      due-=quantum;
      driver.step();
    }
    if(!ended)real(run);
  }
  function suspend(flag){
    if(paused===flag)return;
    if(flag)inputPort?.release();
    paused=flag;epoch=null;
    publish({paused,tick});
  }
  addEventListener('message',e=>{
    const m=e.data;
    if(e.source!==parent || !m || m.serial!==cfg.serial)return;
    if(m.type==='wc:freeze')suspend(!!m.value);
    if(m.type==='wc:pad'&&!isReplay&&!paused)inputPort?.pad(m);
    if(m.type==='wc:stop')ended=true;
  });
  document.addEventListener('visibilitychange',()=>{epoch=null});
  const api=Object.freeze({
    get tick(){return tick},
    get seed(){return cfg.seed},
    get route(){return cfg.route},
    get venue(){return cfg.venue||'canopy'},
    get challenge(){return cfg.challenge===true},
    get actingSeat(){
      if(cfg.game!=='G08')return 0;
      const shot=observer?.();
      return shot?.duo&&shot.turn===2?1:0;
    },
    get replay(){return isReplay},
    get paused(){return paused},
    now,send,record,event,view:driver.view,
    focus(el,...args){
      // A timer or replay owns no user activation in an opaque child.
      if(!isReplay&&(parent===window||navigator.userActivation?.isActive!==false))el?.focus(...args);
    },
    onVisibility(fn){
      if(parent===window)document.addEventListener('visibilitychange',fn);
    },
    onBlur(fn){
      if(parent===window)addEventListener('blur',fn);
    },
    raf(fn){const id=next++;queue.set(id,fn);return id},
    random:()=>random32()/4294967296,
    fill(words){for(let i=0;i<words.length;i++)words[i]=random32();return words},
    capture(el,id){if(!isReplay)el.setPointerCapture(id);else cursors.set(id,el)},
    hasCapture(el,id){return isReplay?cursors.get(id)===el:el.hasPointerCapture(id)},
    observe(fn){if(typeof fn==='function')observer=fn},
    choices(port){choicePort=port},
    // The optional caster gets bounded scene data. It cannot issue an action.
    scene(view){
      if(!window.WCScene)return null;
      const last=isReplay?(cursor?playback.inputs[cursor-1]:null):actions.at(-1);
      const action=last?{type:last.action.type,code:last.action.code,seat:last.seat,tick:last.tick}:null;
      let state=null;
      try{state=observer?.()}catch{}
      return window.WCScene.make({game:cfg.game,seed:cfg.seed,frame,tick,view,state,action,terminal:sceneTerminal});
    },
    input(port){if(inputPort)throw Error('One input port per game');inputPort=port},
    invalidate:bad
  });
  Object.defineProperty(window,'WCGame',{value:api});
  document.addEventListener('DOMContentLoaded',driver.init,{once:true});
})();
