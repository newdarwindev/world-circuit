$('freeze').onclick=()=>setFrozen(!channel?.paused);
$('resume').onclick=()=>setFrozen(false);
$('pause-exit').onclick=exit;
function previewBindings(){
  const layout=$('layout').value;
  const preview=$('key-guide');
  preview.hidden=layout==='native';
  const list=preview.querySelector('dl');
  list.replaceChildren();
  for(const id of WCLayouts.modes){
    const dt=document.createElement('dt'),dd=document.createElement('dd');
    dt.textContent=lookup(id).title;dd.textContent=WCLayouts.tip(layout,id);
    list.append(dt,dd);
  }
}
$('layout').onchange=previewBindings;
$('controls').onclick=()=>{
  $('layout').value=settings.layout;
  $('speed').value=String(settings.speed);
  $('contrast').checked=settings.contrast;
  $('pads').checked=settings.pads;
  previewBindings();
  $('settings').showModal();
};
$('apply-settings').onclick=()=>{
  settings.layout=$('layout').value;
  settings.speed=Number($('speed').value);
  settings.contrast=$('contrast').checked;settings.pads=$('pads').checked;
  rememberSettings();
  $('settings').close();$('controls').focus();
};
$('motion').addEventListener('click',()=>{settings.motion=reduced;rememberSettings()});
$('reset-profile').onclick=()=>{$('reset-dialog').showModal();$('cancel-reset').focus()};
$('confirm-reset').onclick=()=>{
  const prior=clipIndex(),ok=ledger.reset();
  clipCache.clear();replayOutcome=null;
  if(ok)try{
    for(const k of Object.keys(localStorage))if(k.startsWith(prior))try{localStorage.removeItem(k)}catch{}
  }catch{}
  $('reset-dialog').close();refreshProfile();
  showNotice(ok?'Badges, scores, match records and replays reset. Your settings and visit stamps were kept.':
    'Storage unavailable. The reset applies only to this tab.');
};
addEventListener('storage',e=>{
  if(!e.key||e.key.startsWith('ndwc.c1.'))refreshProfile(e);
  else if(e.key.startsWith(clipIndex())){
    if(!e.newValue)clipCache.delete(e.key.slice(clipIndex().length));
    updateProgress();
  }
});
document.addEventListener('visibilitychange',()=>{
  if(document.hidden&&channel&&!channel.paused)setFrozen(true);
});
addEventListener('pageshow',refreshProfile);
document.documentElement.classList.toggle('wc-contrast',settings.contrast);
renderProfile();
function lockedPads(){
  return !!(channel?.missingPads?.length||channel?.neutralRequired);
}
function paintPause(){
  const seats=channel?.missingPads||[];
  window.WCCampaign?.paused(!!channel?.paused);
  const lock=lockedPads();
  $('resume').disabled=lock;
  $('freeze').disabled=lock;
  $('restart').disabled=lock;
  $('pause-exit').textContent=parentVisit?'Return to game':'Back to hub';
  $('pause-title').textContent=seats.length?'Controller disconnected':'Game paused';
  const tip=channel&&!channel.clip?WCLayouts.tip(settings.layout,channel.visit.modeId):'';
  $('pause-keys').hidden=!tip;
  $('pause-keys').textContent=tip;
  const message=seats.length?'Reconnect player '+seats.map(i=>i+1).join(' and ')+
    ' to continue. Both players are paused.':channel?.neutralRequired?
    'Release the buttons and center both sticks before resuming.':
    channel?.padRecovered?'Controller ready. Resume when both players are ready.':
    'Your spot is safe. Resume when you’re ready.';
  if($('pause-copy').textContent!==message)$('pause-copy').textContent=message;
}
function padsFor(visit){
  if(!settings.pads||!navigator.getGamepads||channel.clip)return;
  const poll=WCPads.session(channel.joined);
  let previous=new Map();
  function readButtons(){
    if(!channel||channel.visit!==visit||!current||channel.clip)return;
    let controls=[];
    if(channel.ready){
      try{controls=navigator.getGamepads()||[]}catch{}
      const focused=document.hasFocus()&&!document.hidden;
      const mapping=channel.padKeys||visit.modeId;
      const {joined,missing,wait,toggle}=poll(mapping,controls,focused,channel.paused);
      const changed=String(missing)!==String(channel.missingPads||[])||!!channel.neutralRequired!==wait;
      const lockedBefore=lockedPads();
      channel.joined=joined;channel.missingPads=missing;channel.neutralRequired=wait;
      if(lockedPads()&&!channel.paused)setFrozen(true);
      if(changed){
        channel.padRecovered=lockedBefore&&!lockedPads();
        paintPause();
        if(channel.padRecovered&&channel.paused)$('resume').focus({preventScroll:true});
      }
      if(toggle&&!lockedBefore&&!lockedPads())setFrozen(!channel.paused);
      if(channel.paused)previous.clear();
      else{
        const {signals,held}=WCPads.frame(mapping,focused?controls:[],previous);
        for(const edge of signals)sendFrame({type:'wc:pad',...edge});
        previous=held;
      }
    }
    requestAnimationFrame(readButtons);
  }
  requestAnimationFrame(readButtons);
}
