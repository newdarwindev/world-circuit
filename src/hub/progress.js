function resultCaption(item){
  const [first,second]=item.score;
  const points=first+' '+(first===1?'point':'points');
  switch(item.modeId){
    case 'portal-arcade': return first===1?'1 cabinet stamp':'0 cabinet stamps';
    case 'zoo-shift': return first===second && first>0?'Team · '+points:points;
    case 'game-mutation': return first+' modified '+(first===1?'round':'rounds')+' cleared';
    case 'camera-tag': return 'Lion '+first+' · Owl '+second;
    case 'world-anarchy': case 'perspective-break': return points;
    case 'windowball': return first+' – '+second;
    case 'director-cut':
      if(second===9)return first+' of 9 checks';
      return second===0?points:'P1 '+first+' · P2 '+second;
    default: return item.score.join(' / ');
  }
}
function updateProgress(){
  const snap=ledger.snapshot();
  if($('badge-line')&&typeof syncBadges==='function')syncBadges(snap);
  const local=snap.persistence==='local';
  const star=snap.badges.length?' · ★ '+snap.badges.length:'';
  const latest=snap.results.at(-1);
  const verdict=latest && latest.runId===effectiveLaunch?.runId && current?.mode_id===latest.modeId && !snap.activeRunId
    ? ' · '+({win:'Win',loss:'Loss',draw:'Draw'})[latest.outcome]:'';
  statusNode.textContent=(local?'Circuit':'Session only')+' · '+snap.resultCount+
    (snap.resultCount===1?' result':' results')+star+verdict;
  if(channel?.clip)statusNode.textContent=replayOutcome?.status==='matched'?'Replay matched':replayOutcome?.status==='diverged'?'Replay diverged':'Watching replay';
  $('clip-note').textContent=lastClipIssue;
  statusNode.title='Accepted results this session and saved game badges';
  $('profile-warning').hidden=local;
  $('profile-warning').textContent=local?'':'Session only. Results are held in this tab. Keep it open to retain progress.';
  $('achievement-count').textContent=snap.badges.filter(id=>modules[id]).length+' / 8 badges';
  const complete=snap.cosmetics.includes('circuit-frame');
  $('circuit-record').classList.toggle('complete',complete);
  $('circuit-unlock').hidden=!complete;
  const rows=$('result-list');
  rows.replaceChildren();
  for(const item of snap.history.slice().reverse()){
    const label=catalog.find(m=>m.mode_id===item.modeId)?.title;
    if(!label)continue;
    const el=document.createElement('li');
    const game=document.createElement('span'),score=document.createElement('span');
    game.textContent=label;
    score.textContent=({win:'Won',loss:'Lost',draw:'Draw'})[item.outcome]+' · '+
      resultCaption(item)+(item.assisted?' · Assisted':'');
    el.append(game,score);
    const clip=readClip(item,snap);
    if(clip){
      const watchBtn=document.createElement('button');
      watchBtn.className='watch';
      watchBtn.textContent='Replay';
      watchBtn.dataset.run=item.runId;
      watchBtn.setAttribute('aria-label','Watch '+label+' replay');
      watchBtn.onclick=()=>watch(clip,watchBtn);
      el.append(watchBtn);
    }
    rows.append(el);
  }
  $('record-empty').hidden=!!rows.childElementCount;
  for(const card of document.querySelectorAll('#venues article')){
    const earned=snap.badges.includes(card.id);
    card.classList.toggle('earned',earned);
    if(earned)card.querySelector('.visited').textContent='★ Won';
  }
}
