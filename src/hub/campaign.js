/* Three stops in one local profile. Keep active ballots per tab and earn
   cosmetics from independently validated, accepted journal rows only. */
(() => {
  'use strict';
  const shelf=WCTourShelf.open(safeStore());
  const draftKey='ndwc.tour.tab.v1', trailKey='ndwc.tour.show.v1';
  let epoch=ledger.snapshot().epoch, view=shelf.snapshot(), state=null;
  let elapsed=0, lastTime=null, animation=0, voteIndex=[0,0], lastPad=[{},{}];
  let wear=true, sessionOnly=false, queued=false, confirmPending=false, confirmReset=false;
  const name=id=>lookup(id)?.title||'';
  const text=(tag,message,style)=>{
    const node=document.createElement(tag);
    if(style)node.className=style;
    node.textContent=message;
    return node;
  };
  const button=(id,label,fn,style)=>{
    const b=text('button',label,style);
    b.type='button';b.id=id;b.onclick=fn;
    return b;
  };
  const opener=button('tour','Three-stop tour',openTour);
  $('featured').after(opener);
  const dlg=document.createElement('dialog');
  dlg.id='tour-board';dlg.setAttribute('aria-labelledby','tour-title');
  dlg.innerHTML='<div class="tour-top"><b class="mint" id="tour-kicker">World Circuit</b>'+
    '<button type="button" id="tour-close" aria-label="Close tour">Close</button></div>'+
    '<h2 id="tour-title" tabindex="-1">Three-stop tour</h2><div id="tour-stamps"></div>'+
    '<div id="tour-play"></div><div id="tour-shelf"></div><div id="tour-meta"></div>';
  document.body.append(dlg);
  const rally=button('pause-rally','Side rally',offer);
  $('pause-exit').after(rally);
  const rallyNote=text('p','','rally-hint');
  rallyNote.hidden=true;
  rally.after(rallyNote);
  $('tour-close').onclick=()=>dlg.close();
  dlg.addEventListener('close',()=>{
    stopCountdown();saveDraft();
    if(!current)opener.focus({preventScroll:true});
  });
  function tally(snap){
    if(!state)return [];
    const ids=new Set(state.attempts.map(a=>a.attempt.resultId));
    return snap.journal.filter(row=>ids.has(row.resultId));
  }
  function saveDraft(){
    try{
      if(!state)sessionStorage.removeItem(draftKey);
      else sessionStorage.setItem(draftKey,JSON.stringify({v:1,epoch,state,elapsed:Math.floor(elapsed)}));
      sessionOnly=false;
    }catch{sessionOnly=true}
  }
  function loadDraft(snap){
    try{
      const raw=sessionStorage.getItem(draftKey);
      if(!raw||raw.length>512000)return;
      const draft=JSON.parse(raw);
      if(draft.v!==1||draft.epoch!==epoch||!WCTour.verify(draft.state).ok)return;
      state=draft.state;
      state=WCTour.restore(state,tally(snap));
      if(!state)return;
      if(state.phase==='active')state=WCTour.abandon(state,state.activeAttempt.runId,state.activeAttempt.tick);
      if(state.phase==='complete'&&!view.receipts.some(r=>r.id===state.id))
        view=shelf.commit(epoch,snap.journal,state);
      if(state.phase==='voting'){
        const latest=Math.max(0,...state.poll.votes.map(v=>v.tick-state.poll.tick));
        elapsed=Math.min(7999,Math.max(latest*1000/60,Number(draft.elapsed)||0));
      }
      saveDraft();
    }catch{state=null;sessionOnly=true}
  }
  function refresh(snap){
    const earlier=epoch;
    epoch=snap.epoch;
    if(earlier!==epoch){
      stopCountdown();state=null;queued=confirmPending=false;saveDraft();
      if(dlg.open)dlg.close();
    }
    view=shelf.refresh(epoch,snap.journal);
    if(earlier!==epoch)shelf.retire(earlier);
    label();
    if(dlg.open)showShelf();
  }
  function label(){
    const active=state&&state.phase!=='complete';
    opener.textContent=active?'Tour · '+state.points+' / 3':view.earned?'★ Three-stop tour':'Three-stop tour';
    opener.classList.toggle('in-tour',!!active);
    opener.title=view.earned?'Tour trail earned. Play another tour or change the Windowball trail.':
      'Vote on three different games. Win each to earn the Windowball trail.';
  }
  function next(value){
    if(!value||value===state)return false;
    state=value;
    saveDraft();label();
    return true;
  }
  function showShelf(){
    const box=$('tour-shelf');
    box.replaceChildren();
    if(view.earned){
      const toggle=button('tour-wear',wear?'★ Trail on':'☆ Trail off',()=>{
        wear=!wear;
        try{localStorage.setItem(trailKey,wear?'on':'off')}catch{}
        showShelf();$('tour-wear').focus({preventScroll:true});
      });
      toggle.setAttribute('aria-pressed',String(wear));
      const line=text('div','','tour-row');
      line.append(text('strong','Windowball · Star trail'),toggle);
      box.append(line);
      const details=document.createElement('details');
      details.append(text('summary','Completed tours · '+view.receipts.length));
      for(const receipt of view.receipts){
        const row=receipt.state;
        const list=document.createElement('ol');
        for(const stamp of row.stamps){
          const li=text('li',name(stamp.modeId)+' · '+stamp.score.join(' / '));
          const item=ledger.snapshot().history.find(r=>r.resultId===stamp.resultId);
          const clip=item&&readClip(item,ledger.snapshot());
          if(clip)li.append(button('tour-film-'+receipt.id+'-'+stamp.modeId,'Replay',()=>{
            dlg.close();watch(clip,opener);
          }));
          list.append(li);
        }
        details.append(list);
      }
      box.append(details);
    }
    $('tour-meta').textContent=sessionOnly?'Keep this tab open. Reloading may lose your tour.':
      view.persistence==='session-only'||ledger.snapshot().persistence!=='local'?
      'Session only. Progress lasts while this tab is open.':'In progress in this tab · Completed tours saved here';
  }
  function openTour(){
    if(current||dlg.open)return;
    confirmReset=false;
    dlg.showModal();drawBoard();
  }
  function chooseSeats(count){
    const id='t-'+Array.from(crypto.getRandomValues(new Uint8Array(16)),x=>x.toString(16).padStart(2,'0')).join('');
    elapsed=0;confirmReset=false;
    next(WCTour.start({id,seats:count===1?[0]:[0,1],fallback:'portal-arcade',tick:0}));
    drawBoard();
  }
  function again(){
    const options=state.modes.filter(m=>!state.stamps.some(s=>s.modeId===m));
    const fallback=options[state.rotation%options.length];
    elapsed=0;
    if(next(WCTour.revote(state,{tick:state.pollHistory.at(-1).result.closedAt,fallback})))drawBoard();
    else showNotice('Start a new tour to open another ballot.');
  }
  function launch(){
    if(current||!state||!['choice','ready'].includes(state.phase))return;
    const m=lookup(state.selectedMode);
    if(!canPlay(m))return;
    const spec={tour:state.id};
    if(state.phase==='choice'){
      spec.prior=ledger.rejoin(state,epoch);
      if(!spec.prior){$('tour-meta').textContent='This attempt cannot be resumed. Vote for another stop.';return}
      spec.seed=state.attempts.at(-1).attempt.seed;
    }
    dlg.close();
    enter(m,opener,spec);
  }
  function stampLine(){
    const stamps=$('tour-stamps');
    stamps.replaceChildren();
    for(let i=0;i<3;i++){
      const spent=state?.stamps[i];
      const item=text('span','',spent?'bright':'');
      item.append(text('b',spent?'★':'0'+(i+1)));
      item.append(text('span',spent?name(spent.modeId):'Stop '+(i+1)));
      stamps.append(item);
    }
  }
  function drawBoard(){
    stopCountdown();
    if(!dlg.open)return;
    const body=$('tour-play'), header=$('tour-title'), phase=state?.phase;
    body.replaceChildren();stampLine();showShelf();
    $('tour-kicker').textContent='World Circuit'+(state?'    /    '+state.seats.length+' seat'+(state.seats.length===1?'':'s'):'');
    header.textContent='Three-stop tour';
    const actions=text('div','','tour-actions');
    if(confirmReset){
      header.textContent='Leave this tour?';
      body.append(text('p','This clears the route in this tab. You’ll keep your badges, scores and completed tours.'));
      actions.append(button('tour-keep','Keep playing',()=>{confirmReset=false;drawBoard()},'primary'),
        button('tour-drop','End this tour',()=>{state=null;saveDraft();label();confirmReset=false;drawBoard()}));
    }else if(!state||phase==='complete'){
      header.textContent=state?'Three wins, one tour!':'Three-stop tour';
      body.append(text('p',state?'Your three stamps unlock a star trail for the ball in Windowball. Take another route when you’re ready.':
        'Vote for the next game, then win without assists. Collect three different stamps to unlock a star trail in Windowball.'));
      actions.append(button('tour-solo','Solo tour',()=>chooseSeats(1),'primary'),button('tour-duo','Two seats',()=>chooseSeats(2)));
      body.append(text('small','Each vote lasts 8 seconds. Two seats add Perspective Break to the ballot. You can pause voting by closing this panel.'));
    }else if(phase==='voting'){
      header.textContent='Choose stop '+(state.points+1);
      makeBallot(body);
    }else{
      const retry=phase==='choice', between=phase==='between';
      const vote=state.pollHistory.at(-1).result;
      const last=state.history.at(-1);
      header.textContent=between?'Stamp earned!':name(state.selectedMode);
      let message=between?name(last.modeId)+' cleared. Vote for your next stop.':
        retry?(!last||last.selectionNo!==state.selectedModes.length?'Round interrupted.':last.assist==='assisted'?
          'Assisted win. Play without an assist to earn a stamp.':last.outcome==='draw'?'Draw.':'This round slipped away.')+' Retry the same course or vote again.':
        vote.total===0?'Everyone passed. The suggested stop was selected.':vote.total===2&&vote.counts[vote.winner]===1?
          'Split vote. The first tied game on this ballot wins.':'Your vote picked this game.';
      body.append(text('p',message));
      if(!between){
        body.append(text('p',venueCards[state.selectedMode][1],'tour-tip'));
        actions.append(button('tour-launch',retry?'Retry stop':'Play now →',launch,'primary'));
      }
      actions.append(button('tour-vote',between?'Vote for next stop':'Vote again',again,between?'primary':''));
    }
    if(actions.childElementCount)body.append(actions);
    if(!confirmReset&&state&&phase!=='complete')body.append(button('tour-end','End tour…',()=>{
      confirmReset=true;drawBoard();
    },'tour-end'));
    header.focus({preventScroll:true});dlg.scrollTop=0;
  }

  function stopCountdown(){
    cancelAnimationFrame(animation);animation=0;lastTime=null;
  }
  function tickVote(){
    if(!dlg.open||state?.phase!=='voting'||confirmReset)return;
    const now=performance.now();
    if(document.hidden){lastTime=null;return}
    if(lastTime!==null)elapsed+=Math.max(0,now-lastTime);
    lastTime=now;
    if(elapsed>=8000){
      next(WCTour.close(state,state.poll.closesAt));drawBoard();
      return;
    }
    $('tour-count').textContent=Math.ceil((8000-elapsed)/1000)+' s';
    $('tour-time').value=8000-elapsed;
    if(settings.pads&&document.hasFocus())pollPads();
    animation=requestAnimationFrame(tickVote);
  }
  addEventListener('pagehide',()=>{stopCountdown();saveDraft()});
  document.addEventListener('visibilitychange',()=>{
    stopCountdown();
    if(document.hidden)saveDraft();else tickVote();
  });
  function mark(){
    const poll=state.poll;
    for(const b of $('tour-ballot').querySelectorAll('button')){
      const seat=Number(b.dataset.seat), id=b.dataset.mode;
      const selected=poll.votes.some(v=>v.seat===seat&&v.option===id);
      b.setAttribute('aria-pressed',String(selected));
      b.textContent=(selected?'✓ ':'')+'P'+(seat+1);
      b.classList.toggle('cursor',poll.order[voteIndex[seat]]===id);
    }
  }
  function submit(seat,id){
    if(!dlg.open||state?.phase!=='voting'||confirmReset)return;
    const ms=elapsed+(lastTime===null?0:Math.max(0,performance.now()-lastTime));
    if(ms>=8000)return;
    voteIndex[seat]=state.poll.order.indexOf(id);
    if(next(WCTour.vote(state,seat,id,state.poll.tick+Math.floor(ms*60/1000))))mark();
  }
  function move(seat,dir){
    const options=state.poll.order;
    voteIndex[seat]=(voteIndex[seat]+dir+options.length)%options.length;
    mark();
    const node=$('vote-'+seat+'-'+options[voteIndex[seat]]);
    node.scrollIntoView({block:'nearest'});
  }
  dlg.addEventListener('keydown',e=>{
    if(state?.phase!=='voting'||confirmReset||e.altKey||e.metaKey||e.ctrlKey||e.repeat)return;
    const map={KeyW:[0,-1],KeyS:[0,1],KeyF:[0,0],ArrowUp:[1,-1],ArrowDown:[1,1],KeyJ:[1,0]};
    if(!Object.hasOwn(map,e.code))return;
    const [seat,dir]=map[e.code];
    if(!state.seats.includes(seat))return;
    e.preventDefault();
    if(dir)move(seat,dir);else submit(seat,state.poll.order[voteIndex[seat]]);
  });
  function pollPads(){
    let pads=[];
    try{pads=navigator.getGamepads?.()||[]}catch{return}
    for(const seat of state.seats){
      const pad=pads[seat];
      if(!pad?.connected){lastPad[seat]={};continue}
      const down=i=>!!pad.buttons[i]?.pressed;
      const now={y:down(12)||pad.axes[1]<-.55?-1:down(13)||pad.axes[1]>.55?1:0,ok:down(0)};
      const before=lastPad[seat];
      if(now.y&&now.y!==before.y)move(seat,now.y);
      if(now.ok&&!before.ok)submit(seat,state.poll.order[voteIndex[seat]]);
      lastPad[seat]=now;
    }
  }

  function makeBallot(body){
    const poll=state.poll;
    voteIndex=[0,0];lastPad=[{},{}];
    const time=text('div','','tour-row');
    time.innerHTML='<progress id="tour-time" max="8000" value="8000" aria-label="Time to vote"></progress><b id="tour-count">8 s</b>';
    const table=text('div','');table.id='tour-ballot';
    for(const id of poll.order){
      const row=text('div','','tour-row');
      const title=text('span',name(id));
      if(id===poll.fallback)title.append(text('small',' · Suggested'));
      row.append(title);
      for(const seat of state.seats){
        const b=button('vote-'+seat+'-'+id,'P'+(seat+1),()=>submit(seat,id));
        b.dataset.seat=seat;b.dataset.mode=id;
        b.setAttribute('aria-label','Player '+(seat+1)+' vote for '+name(id));
        row.append(b);
      }
      table.append(row);
    }
    body.append(time,text('p','Tap to vote or change your pick. P1 uses W/S and F.'+
       (poll.seats.length===2?' P2 uses ↑/↓ and J. The first tied game wins.':'')+
       ' No votes? Play the suggested game.','tour-keys'),table);
    mark();tickVote();
  }
  function offer(){
    if(!channel?.paused||lockedPads()||channel.clip)return;
    if(parentVisit){
      if(parentVisit.route==='portal-guest'){
        queued=!queued;paused(true);
      }
      return;
    }
    if(nested('side-rally'))confirmPending=queued=false;
  }
  function paused(frozen){
    const guest=parentVisit?.route==='portal-guest';
    const visible=frozen&&channel&&!channel.clip&&current?.mode_id!=='windowball'&&
       (guest||!parentVisit&&channel.visit.route==='standalone');
    rally.hidden=rallyNote.hidden=!visible;
    if(!visible)return;
    rally.disabled=lockedPads();
    const venue=courtStops[catalog.indexOf(guest?parentVisit.mode:current)]||'canopy';
    const where=venue[0].toUpperCase()+venue.slice(1);
    rally.textContent=guest?(queued?'Cancel request':'Queue side rally'):
      (confirmPending?'Confirm rally':'Side rally')+' · '+where;
    rallyNote.textContent=guest?(queued?'Return to Portal Arcade to confirm.':'Request a game of Windowball after Camera Tag.'):
      'Windowball · One goal in 30 seconds. Return here with your score and clock intact.';
  }
  function returned(rallyDone){
    if(rallyDone){confirmPending=false;queued=false}
    else if(queued){queued=false;confirmPending=true;setFrozen(true)}
    paused(!!channel?.paused);
  }
  function active(visit){
    return state&&visit?.tour===state.id&&visit.route==='standalone'&&state.selectedMode===visit.modeId;
  }
  function abandon(visit,tick){
    if(active(visit)&&state.phase==='active'){
      const attempt=state.activeAttempt;
      next(WCTour.abandon(state,attempt.runId,Number.isInteger(tick)?Math.max(0,Math.min(90000,tick)):attempt.tick));
    }
  }
  function begin(visit,attempt){
    if(!active(visit))return;
    if(state.phase==='active')abandon(visit,attempt.tick);
    if(state.phase==='ready')next(WCTour.launch(state,attempt));
    else if(state.phase==='choice')next(WCTour.retry(state,attempt));
  }

  function terminal(visit,result){
    if(!active(visit))return;
    if(next(WCTour.terminal(state,result))){
      if(state.phase==='complete'){
        const snap=ledger.snapshot();
        if(snap.epoch===epoch)view=shelf.commit(epoch,snap.journal,state);
      }
      label();
      $('room').textContent=name(visit.modeId)+' · '+(state.phase==='choice'?'Retry or return':
        state.phase==='complete'?'★ Tour complete':'★ '+state.points+' / 3');
    }
  }
  function leave(visit){
    confirmPending=queued=false;
    if(visit?.tour&&state&&visit.tour===state.id){
      const id=state.id;
      queueMicrotask(()=>{if(!current&&state?.id===id)openTour()});
    }
  }
  function prepare(visit,clip){
    if(visit.modeId==='windowball')visit.trail=clip?!!clip.setup.trail:view.earned&&wear;
  }
  function enterRoom(visit){
    paused(false);
    if(active(visit))$('room').textContent=name(visit.modeId)+' · Stop '+(state.points+1);
  }
  function info(){
    return {state,earned:view.earned,wear,persistence:view.persistence,
      receipts:view.receipts.map(row=>row.id),queued,confirmPending,sessionOnly};
  }
  try{wear=localStorage.getItem(trailKey)!=='off'}catch{}
  refresh(ledger.snapshot());loadDraft(ledger.snapshot());label();
  Object.defineProperty(window,'WCCampaign',{value:Object.freeze({prepare,begin,terminal,abandon,
    enter:enterRoom,leave,paused,returned,info,refresh,earned:()=>view.earned})});
})();
