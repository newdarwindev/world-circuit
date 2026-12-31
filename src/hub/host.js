const ledger=createCircuitLedger(safeStore(),catalog.map(m=>m.mode_id),stats);
let parentVisit=null, effectiveLaunch=null, guestEffects=0, serial=0, channel=null;
let activeEpoch=ledger.snapshot().epoch;
function profileView(){
  const snap=ledger.snapshot();
  if(window.WCCampaign?.earned()&&!snap.cosmetics.includes('tour-trail'))snap.cosmetics.push('tour-trail');
  return snap;
}
const statusNode=$('wc-progress');
const canPlay=m=>m&&Object.hasOwn(modules,m.mode_id);
const lookup=id=>catalog.find(m=>m.mode_id===id);
const gameCode=id=>'G0'+(catalog.findIndex(m=>m.mode_id===id)+1);
const dataScript=value=>JSON.stringify(value).replace(/</g,'\\u003c').replace(/\u2028/g,'\\u2028').replace(/\u2029/g,'\\u2029');
const gameScript=text=>'<script>'+text+'<\/script>';
const seedFor=()=>crypto.getRandomValues(new Uint32Array(1))[0];
Object.defineProperty(window,'wcSnapshot',{value:()=>({...profileView(),
    activeMode:current?.mode_id??null,guestEffects,callerFrozen:!!parentVisit,
    ...(window.WCCampaign?{tour:WCCampaign.info()}:{}),
    clipIssue:lastClipIssue,clips:[...clipCache.keys()],replay:replayOutcome?{...replayOutcome}:null,
    paused:!!channel?.paused,waitingFor:[...(channel?.missingPads||[])],padNeutral:!!channel?.neutralRequired,frameReady:!!channel?.ready,
    ...(channel?.inSetup && effectiveLaunch ? {entryId:effectiveLaunch.entryId}: {})})});
function sendFrame(data){
  if(current&&channel)player.contentWindow?.postMessage({...data,serial:channel.visit.serial},'*');
}
function buildPage(m,v,launch,clip){
  const cfg={...v,bindings:WCLayouts.bindings(settings.layout,m.mode_id),pads:settings.pads&&!clip};
  if(clip)cfg.playback={inputs:clip.inputs,ordinal:clip.setup.ordinal,endTick:clip.endTick};
  const wire=WCPackage.wire.replace('/*WC_VISIT*/null',()=>dataScript(v));
  const engine=(WCPackage.display?gameScript($('wc-renderer').textContent):'')+gameScript('const WCConfig='+dataScript(cfg)+';\n'+WCPackage.runtime+'\n'+(WCPackage.display||''));
  return modules[m.mode_id]
    .replace('/* WC_STYLES */',()=>'<style>'+WCPackage.layout+'</style>')
    .replace('/* WC_ENGINE */',()=>engine)
    .replace('/* WC_WIRE */',()=>gameScript(wire))
    .replace('/*C1_LAUNCH*/null',()=>dataScript(launch));
}
function loadFrame(m,route='standalone',prior=null,options={}){
  const clip=options.clip, target=player, movie=!!clip;
  current=m;
  const visit={serial:++serial,modeId:m.mode_id,modeVersion:'v1',game:gameCode(m.mode_id),
    seed:clip?.attempt.seed??options.seed??seedFor(),route,frame:clip?.attempt.frame??(parentVisit?2:1),
    reduced:clip?.setup.reduced??reduced,venue:clip?.setup.venue??options.venue??'canopy',
    challenge:clip?.setup.challenge??!!options.challenge,speed:settings.speed};
  if(!movie&&options.tour&&route==='standalone')visit.tour=options.tour;
  window.WCCampaign?.prepare(visit,clip);
  if(m.mode_id==='windowball'){
    // A film or restart keeps the exact original socket, including an empty one.
    visit.block=movie?clip.setup.block??null:'block' in options?options.block:ledger.snapshot().block;
  }
  channel={visit,lastAttempt:0,attempts:new Map(),prior,clip,paused:false,ready:false};
  if(!movie)replayOutcome=null;
  effectiveLaunch=null;
  if(m.mode_id==='camera-tag'){
    effectiveLaunch=clip?.attempt??ledger.begin(route,prior);
    channel.lastAttempt=1;
    channel.bound=hostAttempt(effectiveLaunch,channel);
    if(!movie)window.WCCampaign?.begin(visit,channel.bound);
  }
  $('room').textContent=m.title+({practice:' · Practice','portal-guest':' · Portal guest',
    'side-rally':' · Side rally'}[route]||'');
  $('leave').textContent=parentVisit?'‹ Return to '+(parentVisit.mode.mode_id==='portal-arcade'?'Portal':'game'):'‹ Back to hub';
  $('lobby').hidden=true;$('session').hidden=false;
  $('restart').textContent=movie?'Watch again':'Restart ↻';
  $('freeze').disabled=false;$('freeze').textContent='Pause';
  $('paused').hidden=true;
  paintPause();
  target.inert=movie;
  target.title=m.title+(movie?' replay':'');
  target.onload=()=>{
    if(channel?.visit!==visit||target!==player)return;
    if(!movie){
      visits.add(m.mode_id);
      if(ledger.snapshot().persistence==='local')try{
        const a=JSON.parse(localStorage.getItem(album)||'[]');
        if(Array.isArray(a))localStorage.setItem(album,JSON.stringify([...new Set([...a,...visits])]));
      }catch{saved=false}
      target.focus({preventScroll:true});
    }else $('freeze').focus({preventScroll:true});
    sendFrame({type:'aniagents:motion',reduced:visit.reduced});
    updateAlbum();stamps();updateProgress();
  };
  target.srcdoc=buildPage(m,visit,effectiveLaunch,clip);
  padsFor(visit);
  window.WCCast?.enter(m,visit);
  window.WCCampaign?.enter(visit);
  updateProgress();
}
function enter(m,button,options={}){
  if(!canPlay(m)||current)return;
  pos=window.scrollY;from=button;transition();
  loadFrame(m,options.practice?'practice':'standalone',options.prior||null,options);
}
function openGuest(){
  if(parentVisit||channel.clip||current?.mode_id!=='portal-arcade'||ledger.snapshot().activeRunId)return;
  nested('portal-guest');
}
function nested(route){
  const rally=route==='side-rally';
  if(!channel||parentVisit||channel.clip||lockedPads()||
      (rally&&(!channel.paused||current.mode_id==='windowball')))return false;
  const destination=rally?'windowball':'camera-tag';
  const venue=rally?courtStops[catalog.indexOf(current)]:'canopy';
  sendFrame({type:'wc:freeze',value:true});
  parentVisit={element:player,mode:current,channel,effectiveLaunch,route,resume:ledger.suspend()};
  player.hidden=true;player.inert=true;player.id='wc-suspended';
  const child=document.createElement('iframe');
  child.id='player';child.setAttribute('sandbox','allow-scripts');
  player.after(child);player=child;
  loadFrame(lookup(destination),route,null,{venue,challenge:rally});
  return true;
}
function resumePortal(won){
  if(!parentVisit)return;
  const prior=parentVisit,old=player;
  const rally=prior.route==='side-rally';
  player=prior.element;current=prior.mode;channel=prior.channel;effectiveLaunch=prior.effectiveLaunch;
  parentVisit=null;old.onload=null;old.remove();
  player.id='player';player.inert=rally;player.hidden=false;
  const restored=prior.resume();
  if(!restored){sendFrame({type:'wc:stop'});exit();return}
  $('room').textContent=current.title;
  $('leave').textContent='‹ Back to hub';
  $('freeze').textContent=rally?'Resume':'Pause';$('paused').hidden=!rally;
  if(!rally){
    if(won)guestEffects++;
    player.focus({preventScroll:true});
    sendFrame({type:'wc:freeze',value:false});
    sendFrame({type:'ndwc:resume',reward:won?'one-block':'none'});
  }
  paintPause();padsFor(channel.visit);
  window.WCCast?.enter(current,channel.visit);
  if(rally){$('resume').focus();window.WCCast?.pause(true)}
  window.WCCampaign?.returned(rally);
  updateProgress();
}
function restartCircuit(){
  if(!current||lockedPads())return;
  if(channel.clip){
    replayOutcome={status:'playing',checks:0,runId:channel.clip.attempt.runId};
    loadFrame(current,channel.visit.route,null,{clip:channel.clip});
    return;
  }
  const prior=effectiveLaunch??channel.prior??null;
  window.WCCampaign?.abandon(channel.visit);
  ledger.cancel();
  loadFrame(current,channel.visit.route,prior,channel.visit);
}
function exit(){
  if(!current)return;
  if(!channel.clip){window.WCCampaign?.abandon(channel.visit);ledger.cancel()}
  if(parentVisit){resumePortal(false);return}
  window.WCCast?.leave();
  window.WCCampaign?.leave(channel.visit);
  current=null;channel=null;effectiveLaunch=null;player.onload=null;transition();
  player.inert=false;player.removeAttribute('srcdoc');$('session').hidden=true;$('lobby').hidden=false;
  $('paused').hidden=true;
  renderProfile();
  window.scrollTo(0,pos);
  if(from?.dataset?.run)from=Array.from(document.querySelectorAll('.watch')).find(el=>el.dataset.run===from.dataset.run)||from;
  if(from?.isConnected&&!from.disabled)from.focus({preventScroll:true});else $('featured').focus({preventScroll:true});
}
function setFrozen(frozen){
  if(!channel||(!frozen&&lockedPads())||$('freeze').disabled)return;
  channel.paused=frozen;
  window.WCCast?.pause(frozen);
  player.inert=frozen||!!channel.clip;
  sendFrame({type:'wc:freeze',value:frozen});
  $('freeze').textContent=frozen?'Resume':'Pause';
  $('paused').hidden=!frozen;
  paintPause();
  if(frozen)$(lockedPads()?'pause-exit':'resume').focus();
  else if(!channel.clip)player.focus({preventScroll:true});
  else $('freeze').focus();
}
function receiveCamera(d,packet){
  if(current?.mode_id!=='camera-tag'||!effectiveLaunch)return;
  if(d.type==='ndwc:quit'){
    if(d.mode_id!==effectiveLaunch.modeId||d.modeVersion!==effectiveLaunch.modeVersion||
       d.entryId!==effectiveLaunch.entryId||d.runId!==effectiveLaunch.runId||
       d.runId!==ledger.snapshot().activeRunId)return;
    window.WCCampaign?.abandon(channel.visit,packet.tick);
    ledger.cancel();channel.inSetup=true;updateProgress();return;
  }
  if(d.type==='ndwc:again'){
    if(d.runId!==effectiveLaunch.runId)return;
    channel.inSetup=false;
    effectiveLaunch=ledger.begin(effectiveLaunch.route,effectiveLaunch);
    channel.lastAttempt++;
    channel.bound=hostAttempt(effectiveLaunch,channel,Math.min(90000,packet.tick||0));
    window.WCCampaign?.begin(channel.visit,channel.bound);
    sendFrame({type:'ndwc:identity',launch:effectiveLaunch});
    updateProgress();return;
  }
  if(d.type!=='ndwc:finish'||d.mode_id!=='camera-tag')return;
  const status=acceptGame(d,channel.bound,null,packet);
  if(status==='accepted'&&parentVisit)resumePortal(d.outcome==='win');
  renderProfile();
}
function receiveFrame(packet){
  const isFrame=packet.type==='wc:frame';
  if(isFrame&&(packet.serial!==channel.visit.serial||packet.modeId!==current.mode_id))return;
  if(isFrame&&packet.ready){channel.ready=true;window.WCCast?.ready();return}
  if(isFrame&&packet.cast){window.WCCast?.frame(packet.cast);return}
  if(channel.clip){
    if(isFrame&&packet.replay)comparePlayback(packet);
    return;
  }
  const d=isFrame?packet.data:packet;
  if(!d||typeof d!=='object')return;
  if(isFrame&&current.mode_id==='director-cut'&&d.type==='wc:pad-mode'){
    channel.padKeys=d.mode==='second'?'director-partner':'director-cut';return;
  }
  if(isFrame&&current.mode_id==='zoo-shift'&&d.type==='wc:pad-mode'){
    channel.padKeys=['raid','duel','signal'].includes(d.mode)?'zoo-'+d.mode:'zoo-shift';return;
  }
  if(d.type==='ndwc:attempt')return receiveAttempt(d,packet);
  if(['ndwc:finish','ndwc:again','ndwc:quit'].includes(d.type))return receiveCamera(d,packet);
  if(current.mode_id==='portal-arcade'&&d.source==='portal-arcade'&&d.type==='open-mode'&&d.mode_id==='camera-tag')return openGuest();
  if(d.mode_id!==current.mode_id)return;
  if(d.type==='aniagents:back'||d.type==='back-to-hub')exit();
}
