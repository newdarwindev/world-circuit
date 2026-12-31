(() => {
  'use strict';

  const SIZE = 9, BEACON = [20, 58, 24], EXIT = 40, START = 36;
  const optionDefs = {
    landscape: ['quarry', 'orchard'],
    monster: ['snail', 'yak'],
    object: ['reed', 'shell'],
    hazard: ['pair-a', 'pair-b']
  };
  const clone = x => JSON.parse(JSON.stringify(x));
  const randFor = seed => {
    let n = seed >>> 0;
    return () => ((n = (Math.imul(1664525, n) + 1013904223) >>> 0) / 4294967296);
  };
  const id = (x, y) => y * SIZE + x;
  const xy = n => [n % SIZE, Math.floor(n / SIZE)];
  const neighbors = n => {
    const [x,y] = xy(n), out=[];
    if (x) out.push(n-1); if (x<SIZE-1) out.push(n+1);
    if (y) out.push(n-SIZE); if (y<SIZE-1) out.push(n+SIZE);
    return out;
  };
  const equal = (a,b) => JSON.stringify(a) === JSON.stringify(b);

  function fallbackBallot() {
    return {
      open({id:pollId,options,seats,tick,rotation=0,fallback=null}) {
        const order=options.map((_,i)=>options[(i+rotation)%options.length]);
        return {id:pollId,options:[...options],seats:[...seats],tick,rotation,fallback,order,closesAt:tick+480,votes:[]};
      },
      cast(p,seat,option,tick) {
        if(tick<p.tick||tick>=p.closesAt||!p.seats.includes(seat)||!p.options.includes(option))return p;
        return {...p,votes:[...p.votes.filter(v=>v.seat!==seat),{seat,option}].sort((a,b)=>a.seat-b.seat)};
      },
      close(p,tick) {
        if(tick<p.closesAt)return null;
        const counts=Object.fromEntries(p.options.map(o=>[o,0]));
        for(const vote of p.votes)counts[vote.option]++;
        const total=p.votes.length;
        let winner=p.fallback;
        if(total){const max=Math.max(...Object.values(counts));winner=p.order.find(o=>counts[o]===max);}
        return {winner,counts,total,order:p.order,closedAt:p.closesAt};
      }
    };
  }
  const fallbackPoll = fallbackBallot();

  function carvedPath(seed,style='quarry') {
    const route=[START], points=[id(2,2),id(4,6),id(6,2),EXIT];
    let at=START;
    for(let k=0;k<points.length;k++) {
      const target=points[k], [tx,ty]=xy(target); let [x,y]=xy(at);
      while(x!==tx){x+=Math.sign(tx-x);at=id(x,y);route.push(at);}
      while(y!==ty){y+=Math.sign(ty-y);at=id(x,y);route.push(at);}
    }
    const rand=randFor((seed^0x5f3759df)>>>0), routeSet=new Set(route);
    const tiles=Array.from({length:81},(_,n)=>{
      const [x,y]=xy(n),wave=style==='orchard'?Math.sin((x+y)*.75):Math.sin(x*.68)*Math.cos(y*.63);
      const height=Math.max(0,Math.min(3,Math.round(1.1+wave*.9+rand()*.8)));
      return {id:n,height,safe:height>0||routeSet.has(n),route:false,lava:height===0,bridgeUntil:0,sunk:false};
    });
    for(const n of route){tiles[n].safe=true;tiles[n].lava=false;tiles[n].height=Math.max(1,tiles[n].height);tiles[n].route=true;}
    // A fixed, visible pad pattern makes the generated quarry readable and repeatable.
    const pads=[START,...BEACON,EXIT];
    const markedCandidates=tiles.filter(t=>!t.route&&t.safe).map(t=>t.id);
    for(let i=markedCandidates.length-1;i>0;i--){const j=Math.floor(rand()*(i+1));[markedCandidates[i],markedCandidates[j]]=[markedCandidates[j],markedCandidates[i]];}
    const marked=markedCandidates.slice(0,8);
    return {style,seed:seed>>>0,tiles,route:[...routeSet],pads,beaconOrder:[...BEACON],exit:EXIT,
      start:START,marked,beacons:BEACON.map((cell,index)=>({cell,index,lit:false})),
      pairs:[marked.slice(0,2),marked.slice(2,4)].filter(p=>p.length===2),
      generation:{attempts:1,fallback:false}};
  }
  function connected(board, from=board.start) {
    const walk=new Set(), q=[from];
    while(q.length){const n=q.shift();if(walk.has(n))continue;walk.add(n);
      for(const m of neighbors(n)) if(board.tiles[m].safe&&!board.tiles[m].sunk&&!walk.has(m))q.push(m);
    }
    return [from,...board.beaconOrder,board.exit].every(n=>walk.has(n));
  }
  function fixedQuarry(seed) {
    const b=carvedPath(seed,'quarry');
    for(const t of b.tiles){t.safe=true;t.lava=false;t.sunk=false;t.height=Math.max(1,t.height);}
    b.generation={attempts:4,fallback:true};return b;
  }
  function selectLayout(seed,style='quarry',generator=carvedPath) {
    let last=null;
    for(let attempt=0;attempt<4;attempt++){
      const candidate=generator(seed,style,attempt); last=candidate;
      if(candidate&&connected(candidate)){candidate.generation={attempts:attempt+1,fallback:false};return candidate;}
    }
    return last&&connected(last)?last:fixedQuarry(seed);
  }
  function applyHazardPair(board,pair) {
    if(!Array.isArray(pair)||pair.length!==2||pair.some(n=>!Number.isInteger(n)||n<0||n>=81))
      return {accepted:false,board,reason:'invalid-pair'};
    const next=clone(board);
    for(const n of pair){next.tiles[n].safe=false;next.tiles[n].lava=true;next.tiles[n].sunk=true;}
    if(!connected(next))return {accepted:false,board,reason:'protected-route'};
    return {accepted:true,board:next,reason:'applied'};
  }
  function newPoll(api,id,options,tick,rotation,fallback=null) {
    return api.open({id,options,seats:[0,1],tick,rotation,fallback});
  }
  function initial(seed,opts={}) {
    const api=opts.ballot||fallbackPoll, candidates={quarry:selectLayout(seed,'quarry',opts.boardGenerator||carvedPath),
      orchard:selectLayout(seed,'orchard',opts.boardGenerator||carvedPath)};
    const preview=(seed>>>0)&1?'orchard':'quarry';
    const s={seed:seed>>>0,phase:'worldVote',tick:0,runTick:0,score:0,nextMoveAt:0,
      hearts:3,bridges:2,player:START,facing:1,beacon:0,immunityUntil:0,bridgesOn:[],events:[],
      world:preview,board:candidates[preview],worldCandidates:candidates,
      poll:newPoll(api,'world',['quarry','orchard'],0,(seed>>>0)%2,'quarry'),
      monster:null,object:null,hazard:null,won:false,lost:false,assisted:false};
    return s;
  }
  function record(s,type,fields={}) {s.events.push({tick:s.phase==='playing'?s.runTick:s.tick,type,...fields});}
  function setBoard(s,layout) {s.world=layout.style;s.board=layout;s.player=layout.start;s.beacon=0;s.feedback=layout.generation.fallback?'Fixed quarry · safe route restored':`${layout.style==='orchard'?'Orchard':'Quarry'} · safe route ready`;}
  function drop(s,reason) {
    if(s.runTick<s.immunityUntil)return;
    s.hearts--;s.immunityUntil=s.runTick+120;
    s.feedback=reason==='bridge-expired'?'Bridge expired · heart lost':reason==='yak-charge'?'Yak charge · heart lost':reason==='snail'?'Snail hit · heart lost':'Lava fall · heart lost';
    s.player=s.beacon?BEACON[s.beacon-1]:s.board.start;
    s.bridgesOn=s.bridgesOn.filter(b=>b.cell!==s.player);
    record(s,'recovery',{reason,hearts:s.hearts,checkpoint:s.player,immuneUntil:s.immunityUntil});
    if(s.hearts<=0){s.phase='loss';s.lost=true;record(s,'terminal',{outcome:'loss',reason});}
  }
  function closePoll(s,api) {
    const result=api.close(s.poll,s.runTick);
    if(!result)return;
    const pollId=s.poll.id,kind=pollId.split('-')[0]; record(s,'ballot-locked',{kind,pollId,...result});
    s.poll=null;
    if(kind==='monster'){s.pendingMonster=result.winner;s.pendingRow=(s.seed&1)?8:0;s.effectAt=s.runTick+120;}
    else if(kind==='object'){s.pendingObject=result.winner;s.effectAt=s.runTick+120;}
    else if(kind==='hazard'){s.pendingHazard=result.winner;s.effectAt=s.runTick+120;}
  }
  function movement(s,direction) {
    if(s.jump)return;
    s.facing=direction;
    const next=s.player+direction;
    if(next<0||next>=81||(direction===1&&s.player%9===8)||(direction===-1&&s.player%9===0))return;
    if(s.board.tiles[next].safe&&!s.board.tiles[next].sunk){s.player=next;return;}
    if(s.object?.kind==='shell'&&s.object.cell===next&&s.object.until>s.runTick){s.player=next;return;}
    const bridge=s.bridgesOn.find(b=>b.cell===next&&b.until>s.runTick);
    if(bridge){s.player=next;return;}
    drop(s,'lava');
  }
  function applyMonster(s) {
    if(!s.pendingMonster)return;
    s.monster={kind:s.pendingMonster,appearsAt:s.runTick,chargeAt:s.runTick,row:s.pendingRow??((s.seed&1)?8:0)};
    record(s,'monster-appeared',{kind:s.pendingMonster,row:s.monster.row});s.feedback=s.pendingMonster==='yak'?`Yak charges row ${s.monster.row+1}`:'Bell snail patrol active';s.pendingMonster=null;s.pendingRow=null;
  }
  function applyObject(s) {
    if(!s.pendingObject)return;
    const b=s.board, candidate=b.marked.find(n=>!b.tiles[n].route)||b.tiles.find(t=>!t.route).id;
    if(s.pendingObject==='reed'){b.tiles[candidate].height=Math.min(3,b.tiles[candidate].height+1);b.tiles[candidate].safe=true;b.tiles[candidate].lava=false;s.object={kind:'reed',cell:candidate};}
    else {s.object={kind:'shell',cell:candidate,until:s.runTick+360};}
    s.feedback=s.pendingObject==='reed'?'Lift reed raised a tile':'Cooling shell protects a tile · 6s';
    record(s,'object-appeared',{...s.object});s.pendingObject=null;
  }
  function applyHazard(s) {
    if(!s.pendingHazard)return;
    const index=s.pendingHazard==='pair-a'?0:1, pair=s.board.pairs[index]||[];
    const changed=applyHazardPair(s.board,pair);
    if(changed.accepted){s.board=changed.board;s.hazard={choice:s.pendingHazard,pair:[...pair],appliedAt:s.runTick};s.feedback=`Hazard pair ${index?'B':'A'} sank`;}
    else s.feedback='Route protected · hazard pair rejected';
    record(s,'hazard-applied',{choice:s.pendingHazard,accepted:changed.accepted,reason:changed.reason,pair:[...pair]});
    s.pendingHazard=null;
  }
  function step(s,action={},api=fallbackPoll) {
    const n=clone(s); n.events=s.events.slice(); if(n.phase==='loss'||n.phase==='win')return n;
    if(action.type==='vote'&&n.poll)n.poll=api.cast(n.poll,action.seat,action.option,n.phase==='worldVote'?n.tick:n.runTick);
    if(n.phase==='worldVote'){
      if(action.type==='tick'){
        n.tick++;
        const result=api.close(n.poll,n.tick);
        if(result){record(n,'ballot-locked',{kind:'world',pollId:n.poll.id,...result});
          const winner=result.winner||((n.seed&1)?'orchard':'quarry');
          const candidate=n.worldCandidates[winner]||null, first=candidate&&connected(candidate)?candidate:fixedQuarry(n.seed);
          setBoard(n,first);n.worldCandidates=null;record(n,'layout-accepted',{style:n.world,generation:first.generation});
          n.phase='ready';n.tick=0;n.poll=null;
        }
      }
      return n;
    }
    if(n.phase==='ready'){
      if(action.type==='start'){n.phase='playing';n.runTick=0;record(n,'run-start',{world:n.world});}
      return n;
    }
    if(n.phase!=='playing')return n;
    if(action.type==='move'&&Number.isInteger(action.dir)&&[-9,-1,1,9].includes(action.dir)&&n.runTick>=n.nextMoveAt){
      n.nextMoveAt=n.runTick+15;movement(n,action.dir);
    }
    if(action.type==='jump'&&!n.jump){
      const next=n.player+n.facing, landing=next+n.facing;
      const nextValid=next>=0&&next<81&&!(n.facing===1&&n.player%9===8)&&!(n.facing===-1&&n.player%9===0);
      const leapValid=landing>=0&&landing<81&&!(n.facing===1&&next%9===8)&&!(n.facing===-1&&next%9===0);
      if(nextValid){
        const target=n.board.tiles[next].safe&&!n.board.tiles[next].sunk?next:
          leapValid&&n.board.tiles[landing].safe&&!n.board.tiles[landing].sunk?landing:next;
        n.jump={from:n.player,to:target,landsAt:n.runTick+30};record(n,'jump-start',{to:target});
      }
    }
    if(action.type==='bridge'){
      const cell=n.player+n.facing;
      if(n.bridges>0&&cell>=0&&cell<81&&!(n.facing===1&&n.player%9===8)&&!(n.facing===-1&&n.player%9===0)){
        n.bridges--;n.bridgesOn.push({from:n.player,cell,until:n.runTick+360});record(n,'bridge-placed',{from:n.player,cell,until:n.runTick+360});
      }
    }
    if(action.type==='tick'){
      n.runTick++;
      if(n.jump&&n.runTick>=n.jump.landsAt){
        const landing=n.jump.to;n.jump=null;
        if(n.board.tiles[landing]?.safe&&!n.board.tiles[landing].sunk){n.player=landing;n.score+=10;record(n,'jump-landed',{to:landing});}
        else drop(n,'jump-missed');
      }
      for(const b of [...n.bridgesOn]) if(n.runTick===b.until){n.bridgesOn=n.bridgesOn.filter(x=>x!==b);if(n.player===b.cell&&!n.board.tiles[b.cell].safe)drop(n,'bridge-expired');}
      if(n.poll&&n.runTick===n.poll.closesAt)closePoll(n,api);
      if(n.pendingMonster&&n.runTick===n.effectAt)applyMonster(n);
      if(n.pendingObject&&n.runTick===n.effectAt)applyObject(n);
      if(n.pendingHazard&&n.runTick===n.effectAt)applyHazard(n);
      if(n.phase==='playing'&&n.monster&&n.monster.kind==='yak'&&n.runTick===n.monster.chargeAt){
        if(Math.floor(n.player/9)===n.monster.row)drop(n,'yak-charge');
        n.monster.row=n.monster.row===0?8:0;n.monster.chargeAt+=120;
      }
      if(n.phase==='playing'&&n.monster&&n.monster.kind==='snail'&&n.runTick%90===0){
        const pad=(n.runTick/90)%4, cell=[id(3,3),id(5,3),id(5,5),id(3,5)][pad];
        if(cell===n.player)drop(n,'snail');
      }
      const b=n.board;
      for(const beacon of b.beacons)if(!beacon.lit&&beacon.index===n.beacon&&n.player===beacon.cell){beacon.lit=true;n.beacon++;n.score+=100;record(n,'beacon',{index:beacon.index+1,cell:beacon.cell});}
      if(n.beacon===3&&n.player===b.exit){n.phase='win';n.won=true;n.score+=500;record(n,'terminal',{outcome:'win',reason:'exit'});}
      if(n.runTick>=5400&&n.phase==='playing'){n.phase='loss';n.lost=true;record(n,'terminal',{outcome:'loss',reason:'time'});}
      if(n.phase==='playing'&&!n.poll&&!n.monster&&n.runTick===720){n.poll=newPoll(api,'monster-poll',optionDefs.monster,n.runTick,(n.seed>>>1)%2,null);record(n,'ballot-open',{kind:'monster',tick:n.runTick});}
      if(n.phase==='playing'&&!n.poll&&!n.object&&n.runTick===1920){n.poll=newPoll(api,'object-poll',optionDefs.object,n.runTick,(n.seed>>>2)%2,null);record(n,'ballot-open',{kind:'object',tick:n.runTick});}
      if(n.phase==='playing'&&!n.poll&&!n.hazard&&n.runTick===3120){n.poll=newPoll(api,'hazard-poll',optionDefs.hazard,n.runTick,(n.seed>>>3)%2,null);record(n,'ballot-open',{kind:'hazard',tick:n.runTick});}
    }
    return n;
  }
  function snapshot(s) {
    if(!s)return null;
    return {seed:s.seed,phase:s.phase,tick:['playing','win','loss'].includes(s.phase)?s.runTick:s.tick,world:s.world,
      player:s.player,beacon:s.beacon,hearts:s.hearts,bridges:s.bridges,score:s.score,
      monster:s.monster?.kind||null,object:s.object?.kind||null,hazard:s.hazard||null,
      vote:s.poll?{id:s.poll.id,closesAt:s.poll.closesAt,votes:s.poll.votes}:null,
      hostTick:typeof window!=='undefined'&&Number.isInteger(window.WCGame?.tick)?window.WCGame.tick:0,
      route:s.board?.route?.length||0,fallback:s.board?.generation?.fallback||false};
  }

  const Rules=Object.freeze({SIZE,START,EXIT,BEACON,optionDefs,randFor,id,xy,neighbors,connected,carvedPath,
    fixedQuarry,selectLayout,applyHazardPair,initial,step,snapshot,fallbackBallot:fallbackPoll});
  if(typeof module!=='undefined'&&module.exports)module.exports=Rules;
  if(typeof window==='undefined')return;
  window.WCQuarryRules=Rules;

  const wc=window.WCGame, ballot=window.WCBallot||fallbackPoll;
  const style=document.createElement('style');
  style.textContent=`#quarry-dialog{width:min(760px,96vw);max-height:96svh;background:#111b2d;color:#eff5ff;border:1px solid #54708d;border-radius:18px;padding:18px;box-shadow:0 22px 90px #000b;font:15px/1.35 system-ui,sans-serif}#quarry-dialog::backdrop{background:#06101bd9}#quarry-dialog h2{font-size:clamp(20px,4vw,30px);margin:0 0 5px;color:#f4d885}#quarry-dialog p{margin:4px 0 10px;color:#c4d4e6}#quarry-layout{display:grid;grid-template-columns:minmax(280px,432px) minmax(200px,1fr);gap:14px;align-items:start}#quarry-board{width:100%;aspect-ratio:1;background:#09121f;border:1px solid #5d7488;border-radius:10px;touch-action:none}#quarry-side{display:grid;gap:8px}#quarry-status{min-height:76px;background:#1b2b40;border:1px solid #354d68;border-radius:10px;padding:10px;white-space:pre-line}#quarry-votes{display:grid;grid-template-columns:1fr 1fr;gap:6px}#quarry-pad{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}#quarry-dialog button{background:#273d57;color:#f4f7fb;border:1px solid #7694ad;border-radius:8px;padding:9px 11px;font-weight:700;cursor:pointer}#quarry-dialog button:focus-visible{outline:3px solid #f4d885}#quarry-dialog button[aria-pressed=true]{background:#47684f;border-color:#c8e79a}#quarry-dialog button:disabled{opacity:.58}#quarry-actions{display:flex;gap:7px;flex-wrap:wrap}#quarry-controls{font-size:12px;color:#aac2d8}#quarry-seat{font-size:12px;color:#f4d885}@media(max-width:650px){#quarry-layout{grid-template-columns:1fr 1fr;gap:9px}#quarry-side{font-size:13px}#quarry-board{align-self:start}#quarry-dialog{padding:11px}#quarry-dialog button{padding:7px}}`;
  document.head.append(style);
  const dlg=document.createElement('dialog');dlg.id='quarry-dialog';dlg.setAttribute('aria-labelledby','quarry-title');
  dlg.innerHTML=`<h2 id="quarry-title">Quarry / Orchard challenge</h2><p>Keep to the raised route. Collect ▲ beacons in order, then reach the ◆ exit. You have three hearts and two bridges; each bridge lasts six seconds.</p><div id="quarry-layout"><canvas id="quarry-board" width="540" height="540" aria-label="Nine by nine quarry board. Arrow keys move, Space jumps, E places a bridge."></canvas><div id="quarry-side"><div id="quarry-status" role="status" aria-live="polite"></div><button id="quarry-seat" type="button" aria-label="Change local vote seat">Local vote seat: 1 · press V to change</button><div id="quarry-votes"></div><div id="quarry-controls">Move: arrows / WASD · Jump: Space · Bridge: E<br>Touch: tap a tile to move, buttons below</div><div id="quarry-pad"><button data-d="-9">↑</button><button data-d="-1">←</button><button data-d="9">↓</button><button data-d="1">→</button><button data-c="jump">Jump</button><button data-c="bridge">Bridge</button></div><div id="quarry-actions"><button id="quarry-start">Start</button><button id="quarry-retry" hidden>Retry</button><button id="quarry-close">Return</button></div></div></div>`;
  document.body.append(dlg);
  const canvas=dlg.querySelector('#quarry-board'),ctx=canvas.getContext('2d'),status=dlg.querySelector('#quarry-status'),votes=dlg.querySelector('#quarry-votes');
  const btnStart=dlg.querySelector('#quarry-start'),btnRetry=dlg.querySelector('#quarry-retry');
  let state=null,seat=0,opened=false,attemptOpen=false,loopQueued=false,lastNow=0,voteSignature='';
  const emit=(type,fields={})=>wc?.event?.({type,...fields});
  const seed=()=>Number.isInteger(wc?.seed)?wc.seed>>>0:107;
  function currentTick(){return Number.isInteger(wc?.tick)?wc.tick:state?.runTick||state?.tick||0;}
  function showVotes(){
    const signature=state?.poll?JSON.stringify([state.poll.id,state.poll.order,seat,state.poll.votes]):'';
    if(signature===voteSignature)return;voteSignature=signature;votes.replaceChildren();
    if(!state?.poll)return;
    state.poll.order.forEach((choice,index)=>{
      const count=state.poll.votes.filter(v=>v.option===choice).length;
      const b=document.createElement('button');b.textContent=`${index+1} · ${choice} · ${count}`;b.dataset.choice=choice;
      b.setAttribute('aria-pressed',String(state.poll.votes.some(v=>v.seat===seat&&v.option===choice)));
      b.onclick=()=>cast(choice);votes.append(b);
    });
  }
  function cast(choice){if(!state?.poll)return;state=Rules.step(state,{type:'vote',seat,option:choice},ballot);show();}
  function changeSeat(){seat=1-seat;dlg.querySelector('#quarry-seat').textContent=`Local vote seat: ${seat+1} · press V to change`;showVotes();}
  function begin(){if(!attemptOpen){wc?.focus?.(canvas);window.WCBridge?.begin();attemptOpen=true;}}
  function finish(outcome){if(!attemptOpen)return;attemptOpen=false;window.WCBridge?.finish({outcome,assisted:false,score:[state.score,0]});}
  function render(){
    const s=state;if(!s||!s.board)return;
    lastNow=Number(wc?.now?.()??performance.now());
    const unit=60;ctx.clearRect(0,0,540,540);ctx.fillStyle='#09121f';ctx.fillRect(0,0,540,540);
    for(const tile of s.board.tiles){
      const x=(tile.id%9)*unit,y=Math.floor(tile.id/9)*unit;
      const stone=['#35455e','#476177','#60806f','#87a37d'],orchard=['#29483f','#41684d','#62835b','#9ca66a'];
      ctx.fillStyle=tile.lava?'#192033':(s.world==='orchard'?orchard:stone)[tile.height];
      ctx.fillRect(x+2,y+2,unit-4,unit-4);
      if(s.world==='orchard'&&tile.height>1&&(tile.id*17+s.seed)%5===0){ctx.fillStyle='#d4e89a';ctx.beginPath();ctx.arc(x+unit-12,y+12,3,0,Math.PI*2);ctx.fill();}
      if(tile.route){ctx.strokeStyle='#d6e6ad';ctx.lineWidth=2;ctx.strokeRect(x+7,y+7,unit-14,unit-14);}
      if(tile.lava){ctx.strokeStyle=tile.sunk?'#fc6e52':'#754454';ctx.lineWidth=tile.sunk?3:2;for(let d=-36;d<60;d+=tile.sunk?12:20){ctx.beginPath();ctx.moveTo(x+d,y+60);ctx.lineTo(x+d+60,y);ctx.stroke();}}
      const chosenPair=s.pendingHazard==='pair-a'?0:s.pendingHazard==='pair-b'?1:-1;
      const markedPair=s.board.pairs.findIndex(pair=>pair.includes(tile.id));
      if(markedPair>=0&&!tile.route){
        const lit=chosenPair===markedPair;
        ctx.globalAlpha=lit&&Math.floor(lastNow/140)%2===0?.38:1;
        ctx.strokeStyle=lit?'#ff8e62':markedPair===0?'#86d8d4':'#ddc5ff';ctx.lineWidth=lit?5:2;
        ctx.setLineDash(lit?[]:[5,4]);ctx.strokeRect(x+5,y+5,unit-10,unit-10);ctx.setLineDash([]);ctx.globalAlpha=1;
        ctx.fillStyle=lit?'#ffb68b':'#e8f1ff';ctx.font='bold 11px monospace';ctx.textAlign='left';ctx.fillText(markedPair===0?'A':'B',x+7,y+15);
      }
      if(s.board.beacons.some(b=>b.cell===tile.id)){
        const b=s.board.beacons.find(b=>b.cell===tile.id);ctx.fillStyle=b.lit?'#d4e88a':'#f4d885';ctx.font='bold 20px system-ui';ctx.textAlign='center';ctx.fillText(b.lit?'✓':'▲'+(b.index+1),x+30,y+37);
      } else if(tile.id===s.board.exit){ctx.fillStyle='#e3f0ff';ctx.font='bold 22px system-ui';ctx.textAlign='center';ctx.fillText('◆',x+30,y+38);}
    if(s.bridgesOn.some(b=>b.cell===tile.id)){
        const br=s.bridgesOn.find(b=>b.cell===tile.id);ctx.fillStyle=(br.until-s.runTick<=60&&s.runTick%20<10)?'#fff2b5':'#ae8b68';ctx.fillRect(x+9,y+22,42,16);ctx.fillStyle='#241b19';ctx.font='bold 11px monospace';ctx.fillText(String(Math.max(0,Math.ceil((br.until-s.runTick)/60)))+'s',x+30,y+34);
      }
      const endpoint=s.bridgesOn.find(b=>b.from===tile.id||b.cell===tile.id);
      if(endpoint){ctx.fillStyle='#fff4c7';ctx.font='bold 10px monospace';ctx.textAlign='center';ctx.fillText(endpoint.from===tile.id?'A':'B',x+30,y+13);}
      if(s.object?.cell===tile.id&&(s.object.kind==='reed'||s.object.until>s.runTick)){ctx.fillStyle='#a7efff';ctx.font='bold 18px system-ui';ctx.fillText(s.object.kind==='reed'?'↟':'❄',x+30,y+19);}
      if(s.monster){const pad=s.monster.kind==='yak'?id((s.runTick/20|0)%9,s.monster.row):[30,32,50,48][Math.floor(s.runTick/90)%4];
        if(pad===tile.id){ctx.fillStyle='#ffc5aa';ctx.font='18px system-ui';ctx.fillText(s.monster.kind==='yak'?'Y':'◉',x+30,y+53);}}
      if(s.monster?.kind==='yak'&&s.runTick<s.monster.chargeAt&&Math.floor(y/unit)===s.monster.row){ctx.strokeStyle='#ff775e';ctx.setLineDash([7,5]);ctx.lineWidth=3;ctx.strokeRect(x+3,y+3,unit-6,unit-6);ctx.setLineDash([]);}
    }
    const [px,py]=xy(s.player);ctx.fillStyle='#e8f2ff';ctx.beginPath();ctx.arc(px*60+30,py*60+30,13,0,Math.PI*2);ctx.fill();ctx.strokeStyle='#172438';ctx.lineWidth=3;ctx.stroke();
    ctx.fillStyle='#14233a';ctx.font='bold 12px system-ui';ctx.textAlign='center';ctx.fillText('P',px*60+30,py*60+34);
  }
  function show(){
    if(!state)return;
    const vote=state.poll?`\n${state.poll.id.replace('-poll','').toUpperCase()} · closes in ${Math.max(0,Math.ceil((state.poll.closesAt-(state.phase==='worldVote'?state.tick:state.runTick))/60))}s`:'';
    const warning=state.pendingMonster?`\n${state.pendingMonster==='yak'?`YAK ROW ${state.pendingRow+1}`:state.pendingMonster.toUpperCase()} WARNING · ${Math.ceil((state.effectAt-state.runTick)/60)}s`:state.pendingObject?`\n${state.pendingObject.toUpperCase()} EFFECT IN ${Math.ceil((state.effectAt-state.runTick)/60)}s`:state.pendingHazard?`\nHAZARD WARNING · ${Math.ceil((state.effectAt-state.runTick)/60)}s`:state.monster?.kind==='yak'&&state.runTick<state.monster.chargeAt?`\nYAK ROW ${state.monster.row+1} WARNING · ${Math.ceil((state.monster.chargeAt-state.runTick)/60)}s`:'';
    const seconds=state.phase==='playing'?Math.ceil((5400-state.runTick)/60):null;
    const statusText=`SEED ${String(state.seed).padStart(4,'0')} · ${state.phase.toUpperCase()} · ${state.world||'world vote'}${seconds!==null?` · ${seconds}s left`:''}\n♥ ${state.hearts}   ▰ ${state.bridges}   Score ${state.score}\nBeacons ${state.beacon}/3${vote}${warning}${state.feedback?`\n${state.feedback}`:''}${state.won?'\nQUARRY CLEARED · WIN':state.lost?'\nRUN ENDED · LOSS':''}`;
    if(status.textContent!==statusText)status.textContent=statusText;
    btnStart.hidden=state.phase!=='ready';btnRetry.hidden=state.phase!=='win'&&state.phase!=='loss';
    if(state.phase==='win'||state.phase==='loss')btnRetry.textContent=state.phase==='win'?'Play again':'Retry run';
    showVotes();render();
  }
  function advance(){if(!opened||!state)return;
    const before=state.phase==='playing'?state.runTick:state.tick;
    const scoreBefore=state.score;
    state=Rules.step(state,{type:'tick'},ballot);
    const after=state.phase==='playing'?state.runTick:state.tick;
    const scoreDelta=state.score-scoreBefore;if(scoreDelta)emit('score',{seat:0,delta:scoreDelta});
    if(before!==after&&state.events.at(-1)?.type==='ballot-locked'){
      const row=state.events.at(-1);emit('pollClosed',{poll:row.pollId,winner:row.winner||null,applyTick:currentTick()+(row.kind==='world'?0:120)});
    }
    if(state.phase==='win')finish('win');else if(state.phase==='loss')finish('loss');
    show();loopQueued=false;schedule();
  }
  function schedule(){if(loopQueued||!opened||!state||!['worldVote','playing'].includes(state.phase))return;loopQueued=true;if(wc?.raf)wc.raf(advance);else requestAnimationFrame(()=>advance());}
  function launch(){if(state?.phase==='ready'){begin();state=Rules.step(state,{type:'start'},ballot);show();schedule();}}
  function newRound(){if(attemptOpen){window.WCBridge?.abandon();attemptOpen=false;}state=Rules.initial(seed(),{ballot});show();schedule();}
  function closeDialog(){if(attemptOpen){window.WCBridge?.abandon();attemptOpen=false;emit('abandoned',{reason:'quarry-close'});}opened=false;loopQueued=false;dlg.close();wc?.focus?.(document.querySelector('#help')||document.body);}
  function input(code){
    if(!opened||!state)return;
    if(code==='KeyV'){seat=1-seat;dlg.querySelector('#quarry-seat').textContent=`Local vote seat: ${seat+1} · press V to change`;showVotes();return;}
    if(state.poll&&['Digit1','Digit2'].includes(code)){cast(state.poll.order[Number(code.slice(-1))-1]);return;}
    if(state.phase==='ready'&&['Enter','Space'].includes(code)){launch();return;}
    if(state.phase!=='playing')return;
    const dirs={ArrowUp:-9,KeyW:-9,ArrowLeft:-1,KeyA:-1,ArrowDown:9,KeyS:9,ArrowRight:1,KeyD:1};
    if(dirs[code]){state=Rules.step(state,{type:'move',dir:dirs[code]},ballot);}
    else if(code==='Space'){state=Rules.step(state,{type:'jump'},ballot);}
    else if(code==='KeyE'){state=Rules.step(state,{type:'bridge'},ballot);}
    else return;
    show();
  }
  function open(){if(opened)return;opened=true;seat=0;dlg.querySelector('#quarry-seat').textContent='Local vote seat: 1 · press V to change';state=Rules.initial(seed(),{ballot});dlg.showModal();wc?.focus?.(canvas);show();schedule();}
  document.addEventListener('DOMContentLoaded',()=>{
    const guide=document.querySelector('#guide');if(!guide)return;
    const launchButton=document.createElement('button');launchButton.id='quarry-open';launchButton.type='button';launchButton.textContent='Open Quarry / Orchard challenge';
    guide.append(launchButton);launchButton.addEventListener('click',open);
    launchButton.addEventListener('keydown',e=>e.stopPropagation());
  },{once:true});
  dlg.addEventListener('close',()=>{opened=false;loopQueued=false;});
  dlg.addEventListener('cancel',e=>{e.preventDefault();closeDialog();});
  document.addEventListener('keydown',e=>{if(!dlg.open)return;e.stopPropagation();if(e.target instanceof HTMLButtonElement&&['Enter','Space'].includes(e.code))return;if(['ArrowUp','ArrowDown','ArrowLeft','ArrowRight','Space'].includes(e.code))e.preventDefault();input(e.code);});
  dlg.querySelector('#quarry-start').onclick=launch;
  dlg.querySelector('#quarry-seat').onclick=changeSeat;
  btnRetry.onclick=newRound;
  dlg.querySelector('#quarry-close').onclick=closeDialog;
  dlg.querySelectorAll('[data-d]').forEach(b=>b.onclick=()=>{if(state?.phase==='playing'){state=Rules.step(state,{type:'move',dir:Number(b.dataset.d)},ballot);show();}});
  dlg.querySelectorAll('[data-c]').forEach(b=>b.onclick=()=>input(b.dataset.c==='jump'?'Space':'KeyE'));
  canvas.addEventListener('pointerdown',e=>{
    if(state?.phase!=='playing')return;const r=canvas.getBoundingClientRect(),x=Math.floor((e.clientX-r.left)/r.width*9),y=Math.floor((e.clientY-r.top)/r.height*9),target=id(x,y),[px,py]=xy(state.player);
    const dx=x-px,dy=y-py;if(Math.abs(dx)>=Math.abs(dy)&&dx)state=Rules.step(state,{type:'move',dir:Math.sign(dx)},ballot);else if(dy)state=Rules.step(state,{type:'move',dir:Math.sign(dy)*9},ballot);show();
  });
  wc?.observe?.(()=>snapshot(state));
  window.WCQuarry=Object.freeze({observe:()=>snapshot(state),open,close:closeDialog,reduce:Rules.step});
})();
