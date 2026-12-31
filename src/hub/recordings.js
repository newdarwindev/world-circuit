/* v1 film cabinet. Replays launch a separate, inert child and never call the ledger. */
const clipCache=new Map();
let lastClipIssue='', replayOutcome=null;
const clipKey='ndwc.film.v1.';
const safeStore=()=>{try{return localStorage}catch{return null}};
function filmError(message){lastClipIssue=message;return null}
function clipIndex(snap=ledger.snapshot()){return clipKey+snap.epoch+'.'}
function hostAttempt(launch,channel,tick=0){
  const a={v:1,modeId:launch.modeId,modeVersion:'v1',entryId:launch.entryId,
    runId:launch.runId,resultId:'result-'+launch.runId,route:launch.route,seed:channel.visit.seed,
    attempt:launch.ordinal||channel.lastAttempt||1,frame:channel.visit.frame,tick};
  WCFormat.assertAttempt(a);
  return a;
}
function resultRecord(a,r,summary,tick,variant){
  const normalized={v:1,modeId:a.modeId,modeVersion:'v1',entryId:a.entryId,runId:a.runId,resultId:a.resultId,
    outcome:r.outcome,reason:variant==='circuit'?'circuit-match':'round-complete',score:r.score.slice(),assist:r.assisted?'assisted':'standard',
    qualifying:a.route==='standalone'&&r.outcome==='win'&&!r.assisted,tick};
  if(summary)normalized.summary={rally:summary.rally,bankShot:summary.bankShot};
  WCFormat.assertResult(normalized);
  return normalized;
}
function clipFits(clip,m){
  if(!clip||!m||clip.pins?.rulesDigest!==m.rulesDigest||clip.pins?.modeId!==m.mode_id)return false;
  const result=clip.results?.at(-1);
  const s=clip.setup;
  if(!Number.isInteger(s?.ordinal)||s.ordinal<1||s.ordinal>48||!Array.isArray(s.terminals)||
     s.terminals.length!==s.ordinal||typeof s.reduced!=='boolean'||typeof s.challenge!=='boolean'||
     typeof s.venue!=='string'||!/^[a-z][a-z0-9-]{0,39}$/.test(s.venue))return false;
  if(s.trail!==undefined&&(m.mode_id!=='windowball'||typeof s.trail!=='boolean'))return false;
  if(s.block!==undefined&&(m.mode_id!=='windowball'||![null,'spring','turn','sponge','blink'].includes(s.block)))return false;
  if(result?.reason==='circuit-match'&&m.mode_id!=='windowball')return false;
  const last=s.terminals.at(-1);
  return !!result&&clip.results.length===1&&result.runId===clip.attempt?.runId&&
    result.entryId===clip.attempt.entryId&&result.modeId===m.mode_id&&
    result.tick===clip.endTick&&last?.tick===result.tick&&result.outcome===last.outcome&&
    (result.assist==='assisted')===last.assisted&&String(result.score)===String(last.score)&&
    clip.checkpoints?.at(-1)?.tick===clip.endTick&&WCFormat.validateReplayRecord(clip).ok;
}
function stampTerminal(tape,frame,resultId){
  const result=tape.terminals.at(-1);
  const events=tape.events.slice();
  const event=body=>{
    const prior=events.at(-1);
    events.push({tick:result.tick,order:prior?.tick===result.tick?prior.order+1:1,frame:frame,body});
  };
  for(let seat=0;seat<2;seat++)event({type:'score',seat,delta:result.score[seat]});
  event({type:'finished',resultId:resultId,outcome:result.outcome});
  return events;
}
function makeClip(attempt,result,tape,m){
  if(!tape||tape.reason||!tape.tick||tape.terminals.length>48)
    return filmError(tape?.reason||'No complete input track for this round');
  const observed=tape.terminals.at(-1);
  if(observed.tick!==result.tick||observed.outcome!==result.outcome||
     observed.assisted!==(result.assist==='assisted')||String(observed.score)!==String(result.score))return filmError('Terminal mismatch');
  const events=stampTerminal(tape,attempt.frame,attempt.resultId);
  const checkpoints=tape.checkpoints.map(c=>{
    const eventOffset=c.tick===tape.tick?events.length:c.eventOffset;
    return {...c,eventOffset,stateChecksum:WCFormat.checksum(c.state),
      eventChecksum:WCFormat.checksum(events.slice(0,eventOffset))};
  });
  const pins={v:1,build:'wc-'+WCRevision.toLowerCase(),rulesDigest:m.rulesDigest,modeId:m.mode_id,
    modeVersion:'v1',hz:60,rng:'lcg32-v1'};
  const setup={ordinal:tape.terminals.length,terminals:tape.terminals,
    reduced:channel.visit.reduced,challenge:!!channel.visit.challenge,venue:channel.visit.venue};
  if(m.mode_id==='windowball')setup.block=channel.visit.block??null;
  if(m.mode_id==='windowball'&&channel.visit.trail!==undefined)setup.trail=!!channel.visit.trail;
  const clip={v:1,pins,attempt,setup,inputs:tape.inputs,events,results:[result],checkpoints,endTick:tape.tick};
  clip.checksum=WCFormat.checksum(clip);
  const check=WCFormat.validateReplayRecord(clip);
  if(!check.ok)return filmError(check.errors[0].path+' '+check.errors[0].code);
  return clip;
}
function keepClip(attempt,result,tape,m){
  lastClipIssue='';
  let clip=null;
  try{clip=makeClip(attempt,result,tape,m)}catch(e){return filmError('Could not record this game • '+e.message.slice(0,90))}
  if(!clip)return;
  const key=result.resultId;
  clipCache.set(key,clip);
  if(clipCache.size>16)clipCache.delete(clipCache.keys().next().value);
  const snap=ledger.snapshot();
  if(snap.persistence!=='local'||attempt.route!=='standalone')return;
  try{
    // A missing optional film must never block saving a score. Limit this cache independently.
    const row=JSON.stringify(clip), start=clipIndex(snap);
    let used=row.length;
    if(used>320000)throw Error('Large recording');
    // A concurrent film can arrive before its storage event. Only collect
    // recordings backed by known rows in this snapshot. An unseen result is
    // never evidence of expiry, even within the same epoch.
    const seen=new Set(snap.journal.map(r=>r.resultId));
    if(!seen.has(key))throw Error('Result no longer current');
    const keep=new Set(snap.history.map(r=>r.resultId));
    for(const name of Object.keys(localStorage)){
      if(!name.startsWith(start))continue;
      const id=name.slice(start.length);
      if(id!==key&&seen.has(id)&&!keep.has(id))localStorage.removeItem(name);
    }
    localStorage.setItem(start+key,row);
    if(localStorage.getItem(start+key)!==row)throw Error('Storage unavailable');
    // Enforce the string-length budget after proving the write. A later
    // save converges concurrent appends on the same budget.
    for(const r of snap.history.slice().reverse()){
      if(r.resultId===key||!seen.has(r.resultId))continue;
      const name=start+r.resultId,prior=localStorage.getItem(name);
      if(prior===null)continue;
      if(used+prior.length>820000)localStorage.removeItem(name);
      else used+=prior.length;
    }
  }catch{filmError('Replay available here until this tab closes')}
}
function readClip(item,snap){
  const id=item.resultId;
  if(!id)return null;
  if(clipCache.has(id))return clipCache.get(id);
  try{
    const source=localStorage.getItem(clipIndex(snap)+id);
    if(!source||source.length>320000)return null;
    const clip=JSON.parse(source);
    if(!clipFits(clip,catalog.find(m=>m.mode_id===item.modeId))||clip.attempt.resultId!==id)return null;
    clipCache.set(id,clip);
    if(clipCache.size>16)clipCache.delete(clipCache.keys().next().value);
    return clip;
  }catch{return null}
}
function watch(clip,opener){
  const m=catalog.find(m=>m.mode_id===clip?.pins?.modeId);
  if(!clipFits(clip,m)){
    $('notice').textContent='This recording uses different rules. Start a new game to record a fresh one.';
    return;
  }
  if(current)return;
  from=opener;pos=window.scrollY;
  replayOutcome={status:'playing',checks:0,runId:clip.attempt.runId};
  loadFrame(m,clip.attempt.route,null,{clip});
}
function comparePlayback(packet){
  if(replayOutcome?.status!=='playing'||!channel?.clip)return;
  const c=channel.clip, t=packet.tape;
  const bad=packet.reason||t?.reason;
  let checks=0,error=bad||'';
  if(!error)try{
    const events=stampTerminal(t,c.attempt.frame,c.attempt.resultId);
    if(t.tick!==c.endTick)error='terminal timing';
    else if(WCFormat.checksum(t.terminals)!==WCFormat.checksum(c.setup.terminals))error='score or outcome';
    else if(t.checkpoints.length!==c.checkpoints.length||t.checkpoints.at(-1)?.tick!==t.tick)error='checkpoint count';
    else if(WCFormat.checksum(events)!==WCFormat.checksum(c.events))error='event order';
    else for(const [i,v] of t.checkpoints.entries()){
      const offset=v.tick===t.tick?events.length:v.eventOffset;
      const expected=c.checkpoints[i];
      if(v.tick!==expected.tick||v.frame!==expected.frame||WCFormat.checksum(v.state)!==expected.stateChecksum||
         offset!==expected.eventOffset||
         WCFormat.checksum(events.slice(0,offset))!==expected.eventChecksum){
        error='checkpoint at '+v.tick;break;
      }
      checks++;
    }
  }catch{error='invalid checkpoint'}
  replayOutcome={...replayOutcome,status:error?'diverged':'matched',error,checks,tick:t?.tick??null};
  $('wc-progress').textContent=error?'Replay stopped · '+error:'Replay matched · '+checks+' checks';
  $('player').inert=true;
  window.WCCast?.pause(true);
  $('restart').textContent='Watch again';
  $('freeze').disabled=true;
}
