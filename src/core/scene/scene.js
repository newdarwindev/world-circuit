/* Pure WC scene adapter. It reads observer snapshots and emits bounded scene data. */
((root, factory) => {
  'use strict';
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) Object.defineProperty(root, 'WCScene', { value: Object.freeze(api), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this, () => {
  'use strict';
  const GAMES = Object.freeze({
    G01:{key:'portal-arcade',actors:['frog','cat'],prop:'portal'},
    G02:{key:'zoo-shift',actors:['courier'],prop:'parcel'},
    G03:{key:'game-mutation',actors:['orb'],prop:'crystal'},
    G04:{key:'camera-tag',actors:['owl','lion'],prop:'tag'},
    G05:{key:'world-anarchy',actors:['climber'],prop:'lava'},
    G06:{key:'windowball',actors:['striker','striker2'],prop:'ball'},
    G07:{key:'perspective-break',actors:['gecko','frog'],prop:'bridge'},
    G08:{key:'director-cut',actors:['director','ollo'],prop:'slate'}
  });
  const POSES=new Set(['idle','wave','reach','present','celebrate','think','mimic']);
  const EMOTIONS=new Set(['curious','focused','concerned','delighted','happy']);
  const ACTION_TYPES=new Set(['keydown','keyup','move','down','up','click','choose','vote','restart','return']);
  const CODES=new Set(['Space','Enter','Escape','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyW','KeyA','KeyS','KeyD',
    'KeyI','KeyJ','KeyK','KeyL','KeyQ','KeyE','KeyR','KeyF','KeyZ','KeyX','Digit1','Digit2','Digit3','Digit4']);
  const CAPTIONS=new Set(['ready','action','progress','success','miss','waiting','paused','complete']);
  const finite=n=>Number.isFinite(n);
  const uint=n=>Number.isSafeInteger(n)&&n>=0&&n<=0xffffffff;
  const clamp=(n,a,b)=>Math.max(a,Math.min(b,n));
  const record=x=>x&&typeof x==='object'&&!Array.isArray(x);
  const capId=x=>typeof x==='string'&&/^[a-z][a-z0-9-]{0,39}$/.test(x)?x:null;
  const round=n=>Math.round(n);

  function actionOf(input,tick){
    const a=input.action;
    if(!record(a)||!ACTION_TYPES.has(a.type)||!uint(a.tick??tick))return null;
    if((a.tick??tick)>tick||tick-(a.tick??tick)>18)return null;
    const out={type:a.type,tick:a.tick??tick};
    if(a.code!==undefined){if(!CODES.has(a.code))return null;out.code=a.code;}
    if(a.seat!==undefined){if(a.seat!==0&&a.seat!==1)return null;out.seat=a.seat;}
    return out;
  }
  // Live actors use the coordinates of the actual game surfaces.
  // A missing observation never invents a point.
  function livePoint(game,state){
    const pair=(x,y,w,h)=>finite(x)&&finite(y)?
      [round(clamp(x/w,0,1)*10000)/10000,round(clamp(y/h,0,1)*10000)/10000]:null;
    if(game==='G06')return pair(state?.ball?.xMilli,state?.ball?.yMilli,1200000,420000);
    if(game==='G04')return pair(state?.round?.runner?.x,state?.round?.runner?.y,960,552);
    return null;
  }
  function lead(game,state,action,actors){
    if(game==='G08'&&state?.monster)return 'beetle';
    if(actors.length===1)return actors[0];
    if(game==='G04'&&state?.round)return state?.role==='owl'||action?.seat===1?'owl':'lion';
    if(game==='G06'){
      const who=action?.seat??state?.ball?.lastTouch??state?.ball?.possessor??state?.possession;
      return actors[who===1?1:0];
    }
    return actors[action?.seat===1?1:0];
  }
  function readout(game,state){
    const valid=(n,m=99999)=>uint(n)&&n<=m;
    switch(game){
      case 'G01':
        if(state?.yard?.running)return 'Build in motion';
        if(state?.mode==='yard-build')return 'In the workshop';
        return state?.mode==='play'?'Inside the cabinet':null;
      case 'G02':return valid(state?.state?.done)?'Completed · '+state.state.done:null;
      case 'G03':return valid(state?.changedClears,5)?'Changed rounds · '+state.changedClears+' / 5':null;
      case 'G04':
        if(valid(state?.round?.gates)&&valid(state?.round?.tags))
          return 'Gates '+state.round.gates+' · Tags '+state.round.tags;
        return null;
      case 'G05':
        if(valid(state?.hp,3)&&valid(state?.room,3))return 'Room '+(1+state.room)+' / 4 · Hearts '+state.hp;
        return null;
      case 'G06':
        if(Array.isArray(state?.score)&&state.score.length===2&&state.score.every(n=>valid(n,100)))
          return state.score[0]+' – '+state.score[1]+(valid(state.transferCount)?' · Crossings '+state.transferCount:'');
        return null;
      case 'G07':
        if(valid(state?.level,5)&&state.level>0)
          return 'Room '+state.level+' / 5'+(state.graceTicks>0?' · Recover':state.bridgeTicks>0?' · Cross':' · Align');
        return null;
      case 'G08':return state?.monster===true?'Monster Mimic':null;
    }
    return null;
  }
  function direction(action){
    const key=action?.code;
    if(['ArrowLeft','KeyA','KeyJ'].includes(key))return 'left';
    if(['ArrowRight','KeyD','KeyL'].includes(key))return 'right';
    if(['ArrowDown','KeyS'].includes(key))return 'down';
    return 'up';
  }
  function presentation(shot){
    if(!shot||!Object.hasOwn(GAMES,shot.game)||!POSES.has(shot.pose)||!EMOTIONS.has(shot.emotion))return null;
    const art=GAMES[shot.game],roster=shot.game==='G08'&&shot.actor==='beetle'?['beetle','cat']:art.actors;
    const point=shot.playPoint;
    return {actors:roster.slice(),actor:roster.includes(shot.actor)?shot.actor:roster[0],
      pose:shot.pose,emotion:shot.emotion,direction:direction(shot.action),
      playPoint:shot.game==='G06'&&Array.isArray(point)&&point.length===2&&point.every(v=>finite(v)&&v>=0&&v<=1)
        ?point.slice():null};
  }
  function coordinates(value){
    if(!record(value))return null;
    const x=value.x,y=value.y,z=value.z;
    if(!finite(x)||!finite(y))return null;
    const scale=Math.max(Math.abs(x),Math.abs(y),finite(z)?Math.abs(z):0)>100?1:1000;
    return [round(clamp(x*scale,-6000,6000)),round(clamp(y*scale,-1000,6000)),round(clamp(finite(z)?z*scale:0,-6000,6000))];
  }
  function findPoint(value,depth=0){
    if(!record(value)||depth>5)return null;
    const direct=coordinates(value);if(direct)return direct;
    for(const key of ['runner','player','ball','b','actor','position','pos','state','activity','round']){
      const p=findPoint(value[key],depth+1);if(p)return p;
    }
    return null;
  }
  function phaseOf(state){
    if(!record(state))return 'ready';
    const nested=state.activity||state.round||state.state;
    return capId(state.phase)||capId(state.mode)||capId(record(nested)?nested.phase:null)||'ready';
  }
  function gameMood(game,state,terminal,action){
    if(terminal){
      if(terminal.outcome==='win')return ['celebrate','delighted','complete'];
      if(terminal.outcome==='loss')return ['think','concerned','complete'];
      return ['wave','curious','complete'];
    }
    if(!record(state))return ['idle','curious','ready'];
    const active=record(state)?state.activity||state.round||state.state||state:{};
    const phase=phaseOf(state);
    if(['paused','pause'].includes(phase))return ['think','curious','paused'];
    if(action){
      if(action.type==='keydown'||action.type==='click'||action.type==='down')return ['reach','focused','action'];
      if(action.type==='choose'||action.type==='vote')return ['present','focused','action'];
      if(action.type==='return'||action.type==='restart')return ['wave','curious','ready'];
    }
    switch(game){
      case 'G01': return phase==='play'?['reach','focused','progress']:['wave','curious','ready'];
      case 'G02': return active.loaded||active.p2Loaded?['present','focused','action']:Number(active.done||0)>0?['wave','delighted','success']:['idle','curious','ready'];
      case 'G03': return phase==='play'?['mimic','focused','progress']:['think','curious','ready'];
      case 'G04': return Number(active.tags||active.points||0)>0?['wave','delighted','success']:active.moving?['reach','focused','progress']:['think','curious','ready'];
      case 'G05': return (active.ground===false||active.ground===-1)?['reach','focused','action']:finite(active.hp)&&active.hp<3?['think','concerned','miss']:['mimic','focused','progress'];
      case 'G06': return active.possessor===0||active.possessor===1||active.ball?.goalArmed?['present','focused','action']:(active.b||active.ball)?['reach','focused','progress']:['idle','curious','ready'];
      case 'G07': return Number(active.travellerStep||active.step||active.steps||0)>0?['mimic','focused','progress']:['think','curious','ready'];
      case 'G08': return Number(active.index||active.step||0)>0?['mimic','focused','progress']:['present','curious','ready'];
      default:return ['idle','curious','ready'];
    }
  }
  function safeTerminal(value,game,tick){
    if(!record(value)||!['win','loss','draw'].includes(value.outcome)||!Array.isArray(value.score)||value.score.length!==2||
       !value.score.every(n=>Number.isSafeInteger(n)&&n>=-2147483648&&n<=2147483647)||typeof value.assisted!=='boolean'||!uint(value.tick??tick))return null;
    return {outcome:value.outcome,score:value.score.slice(),assisted:value.assisted,tick:value.tick??tick};
  }
  function splitRects(width,height,split){
    if(!split)return [{x:0,y:0,w:1000000,h:1000000}];
    // Logical pixel ownership follows the shared 641/640 halves-up rule.
    const vertical=width>=height,span=vertical?width:height,first=Math.ceil(span/2),edge=round(first*1000000/span);
    return vertical?[{x:0,y:0,w:edge,h:1000000},{x:edge,y:0,w:1000000-edge,h:1000000}]:
      [{x:0,y:0,w:1000000,h:edge},{x:0,y:edge,w:1000000,h:1000000-edge}];
  }
  function make(input){
    if(!record(input)||!Object.hasOwn(GAMES,input.game)||!uint(input.seed)||!uint(input.frame)||!uint(input.tick)||
       !record(input.view)||!uint(input.view.width)||!uint(input.view.height)||input.view.width<1||input.view.height<1||
       input.view.width>8192||input.view.height>8192||typeof input.view.split!=='boolean'||typeof input.view.reduced!=='boolean')return null;
    const art=GAMES[input.game],tick=input.tick,action=actionOf(input,tick),terminal=safeTerminal(input.terminal,input.game,tick);
    let [pose,emotion,caption]=gameMood(input.game,input.state,terminal,action);
    if(!POSES.has(pose))pose='idle';if(!EMOTIONS.has(emotion))emotion='curious';if(!CAPTIONS.has(caption))caption='ready';
    const playPoint=livePoint(input.game,input.state);
    const point=playPoint?[round((playPoint[0]-.5)*4000),round((1-playPoint[1])*1800),0]:
      findPoint(input.state)||[0,0,0];
    const count=input.view.split?2:1,rects=splitRects(input.view.width,input.view.height,input.view.split);
    const actors=input.game==='G08'&&input.state?.monster===true?['beetle','cat']:art.actors.slice();
    const focus=lead(input.game,input.state,action,actors);
    const views=rects.map((rect,index)=>{
      const actor=count===1?focus:actors[Math.min(index,actors.length-1)];
      const positionMm=[clamp(point[0]+(count===2?(index===0?-480:480):0),-6000,6000),clamp(point[1],-1000,6000),clamp(point[2],-6000,6000)];
      const entities=[{id:'actor-'+(index+1),asset:{id:actor,revision:1},positionMm,yawMilliDeg:0,clipId:pose,clipStartTick:tick,anchorId:index?'spawn-p2':'spawn-p1'},
        {id:'prop-1',asset:{id:art.prop,revision:1},positionMm:[0,250,-1800],yawMilliDeg:0,anchorId:'cue-focus'}];
      const ballState=input.state?.activity?.b??input.state?.b??input.state?.ball;
      if(input.game==='G06'&&record(ballState)){
        const ball=playPoint?point:findPoint(ballState);
        if(ball)entities.push({id:'ball-1',asset:{id:'ball',revision:1},positionMm:ball,yawMilliDeg:0,anchorId:'cue-focus'});
      }
      return {schema:'ndwc.scene-view-extension',version:'v1',game:input.game,modeVersion:'v1',frameId:input.frame,
        localTick:tick,observer:index,viewIndex:index,
        viewport:{canvasPx:[input.view.width,input.view.height],rectMillionths:[rect.x,rect.y,rect.w,rect.h]},
        coordinateSpace:{handedness:'right',up:'+Y',unit:'metre',millimetresPerUnit:1000,actorForward:'+Z'},
        camera:{id:index?'follow-p2':'follow-p1',targetId:'actor-'+(index+1),rangeMm:6500,fovDeg:50,pitchDeg:-12,
          safeAnchor:'cam-safe',reducedMotion:input.view.reduced},entities,itemBindings:[]};
    });
    return {v:1,game:input.game,tick,seed:input.seed,frame:input.frame,views,pose,emotion,action,
      caption,terminal,positionMm:point,stage:art.key,prop:art.prop,actor:focus,actors,playPoint,readout:readout(input.game,input.state)};
  }
  return {make,presentation};
});
