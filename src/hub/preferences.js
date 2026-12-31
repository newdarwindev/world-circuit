/* Only player-chosen, device-independent bindings. No hardware identifier is read or recorded. */
const settingsKey='ndwc.controls.v1';
const validLayouts=['native','left','alternate'];
function preferences(){
  let row={};
  try{row=JSON.parse(localStorage.getItem(settingsKey)||'{}')||{}}catch{}
  const layout=validLayouts.includes(row.layout)?row.layout:'native';
  return {layout,speed:[1,2,4].includes(row.speed)?row.speed:1,
    pads:row.pads===true,contrast:row.contrast===true,
    motion:typeof row.motion==='boolean'?row.motion:null};
}
const settings=preferences();
if(settings.motion!==null)reduced=settings.motion;
function rememberSettings(){
  document.documentElement.classList.toggle('wc-contrast',settings.contrast);
  try{
    const {layout,speed,pads,contrast,motion}=settings;
    localStorage.setItem(settingsKey,JSON.stringify({layout,speed,pads,contrast,motion}));
  }catch{$('notice').textContent='Control preferences will last until this tab closes.'}
}
function showNotice(message){
  $('notice').textContent=message;
}
function renderProfile(){
  const snap=ledger.snapshot();
  stats=snap.court;
  saved=snap.persistence==='local';
  updateAlbum();stamps();updateProgress();
}
function refreshProfile(event){
  ledger.refresh(event);
  const epoch=ledger.snapshot().epoch;
  window.WCCampaign?.refresh(ledger.snapshot());
  if(activeEpoch!==epoch){
    activeEpoch=epoch;clipCache.clear();
    if(current){
      if(parentVisit)resumePortal(false);
      exit();
    }
    showNotice('Progress was reset. Start a new game when you’re ready.');
  }
  renderProfile();
}
