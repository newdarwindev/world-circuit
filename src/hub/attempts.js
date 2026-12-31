function acceptGame(wire,attempt,summary,packet){
  const tick=Number.isSafeInteger(packet.tick)&&packet.tick>=0?packet.tick:0;
  // The ledger still evaluates duplicate, conflicting and late RC1 wire deliveries.
  const latest=packet.tape?.events?.at(-1);
  const recipe=wire.mode_id==='portal-arcade'&&wire.outcome==='win'&&!wire.assisted&&
    attempt.route==='standalone'&&latest?.tick===tick&&latest.body?.type==='recipe'&&
    WCFormat.validateGameEvent(latest).ok?latest.body:null;
  const status=ledger.finish(wire,summary,tick,recipe);
  if(status!=='accepted')return status;
  const result=resultRecord(attempt,wire,summary,tick,effectiveLaunch?.variant);
  keepClip(attempt,result,packet.tape,current);
  window.WCCampaign?.terminal(channel.visit,result);
  return status;
}
function receiveAttempt(d,packet){
  if(!channel || !bridgedModes.includes(current.mode_id)||d.mode_id!==current.mode_id ||
      d.visit!==channel.visit.serial || !WCFormat.normalizeLegacyBridge(d))return;
  if(d.action==='begin'){
    if(d.attempt!==channel.lastAttempt+1)return;
    effectiveLaunch=ledger.begin(channel.visit.route,effectiveLaunch??channel.prior,
      current.mode_id,d.variant,packet.tick||0);
    channel.lastAttempt=d.attempt;
    const bound=hostAttempt(effectiveLaunch,channel,Math.min(90000,packet.tick||0));
    window.WCCampaign?.begin(channel.visit,bound);
    channel.attempts.set(d.attempt,bound);
    channel.attempts.delete(d.attempt-32);
    sendFrame({type:'wc:identity',attempt:d.attempt,runId:bound.runId});
    updateProgress();return;
  }
  const launch=channel.attempts.get(d.attempt);
  if(!launch)return;
  if(d.action==='abandon'&&d.attempt===channel.lastAttempt){
    window.WCCampaign?.abandon(channel.visit,packet.tick);
    ledger.cancel();updateProgress();return;
  }
  if(d.action!=='finish')return;
  const result={type:'ndwc:finish',mode_id:launch.modeId,modeVersion:launch.modeVersion,
    entryId:launch.entryId,runId:launch.runId,resultId:launch.resultId,...d.result};
  acceptGame(result,launch,d.summary??null,packet);
  renderProfile();
}
