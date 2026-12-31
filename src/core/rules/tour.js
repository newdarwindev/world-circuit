/* Pure local three-stop tour reducer. No DOM, ledger, clock, or storage access. */
((root, factory) => {
  'use strict';
  const ballot = root?.WCBallot || (typeof require === 'function' ? require('./ballot.js') : null);
  const api = factory(ballot);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) Object.defineProperty(root, 'WCTour', { value: Object.freeze(api), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this, ballot => {
  'use strict';
  if (!ballot) throw new Error('WCBallot is required');
  const RULES = 'wc-rules-v1', MAX_TICK = 0xffffffff, MAX_OPS = 2048, MAX_RUNS = 512, MAX_JOURNAL = 8192;
  const MODE_ORDER = ['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy','windowball','perspective-break','director-cut'];
  const MODE_SET = new Set(MODE_ORDER), ID = /^[a-z][a-z0-9-]{0,39}$/;
  const ENTRY = /^e-[0-9a-f]{32}-([1-9][0-9]{0,9})$/;
  const RUN = /^r-[0-9a-f]{32}-([1-9][0-9]{0,9})$/;
  const resultIdOk = value => typeof value==='string' && value.startsWith('result-') && RUN.test(value.slice(7)) &&
    Number(value.slice(value.lastIndexOf('-')+1))<=99999;
  const own = (x,k) => Object.prototype.hasOwnProperty.call(x,k);
  const rec = x => x !== null && typeof x === 'object' && !Array.isArray(x) &&
    (Object.getPrototypeOf(x) === Object.prototype || Object.getPrototypeOf(x) === null);
  const tickOk = x => Number.isSafeInteger(x) && x >= 0 && x <= 90000;
  const u32 = x => Number.isSafeInteger(x) && x >= 0 && x <= MAX_TICK;
  const int32 = x => Number.isSafeInteger(x) && x >= -2147483648 && x <= 2147483647;
  const dense = a => Array.isArray(a) && Object.keys(a).length === a.length &&
    Array.from({length:a.length},(_,i)=>own(a,i)).every(Boolean);
  const clone = x => JSON.parse(JSON.stringify(x));
  function freeze(x) {
    if (x && typeof x === 'object' && !Object.isFrozen(x)) {
      for (const k of Object.keys(x)) freeze(x[k]);
      Object.freeze(x);
    }
    return x;
  }
  function canonical(x) {
    if (x === null || typeof x !== 'object') return JSON.stringify(x);
    if (Array.isArray(x)) return '['+x.map(canonical).join(',')+']';
    return '{'+Object.keys(x).sort().map(k=>JSON.stringify(k)+':'+canonical(x[k])).join(',')+'}';
  }
  const exact = (x, keys) => rec(x) && Object.keys(x).sort().join('|') === keys.slice().sort().join('|');
  const fail = message => { throw new TypeError(message); };

  function validConfig(input) {
    if (!exact(input,['id','seats','modes','tick','fallback','rotation'])) return false;
    if (typeof input.id !== 'string' || !ID.test(input.id) || !dense(input.seats) ||
        !((input.seats.length===1&&input.seats[0]===0)||(input.seats.length===2&&input.seats[0]===0&&input.seats[1]===1))) return false;
    if (!dense(input.modes) || input.modes.length > 8 || input.modes.length < 4 ||
        input.modes.some(m=>!MODE_SET.has(m)) || new Set(input.modes).size!==input.modes.length ||
        (input.seats.length===1&&input.modes.includes('perspective-break'))) return false;
    return tickOk(input.tick) && input.tick <= MAX_TICK-480 &&
      typeof input.fallback==='string' && input.modes.includes(input.fallback) &&
      Number.isSafeInteger(input.rotation) && input.rotation>=0 && input.rotation<=0xffffffff;
  }
  function pollId(id,n) { return 'tour-'+n+'-'+id.slice(0,24); }
  function remaining(state) { return state.modes.filter(m=>!state.stamps.some(s=>s.modeId===m)); }
  function openPoll(state,tick,fallback) {
    const options=remaining(state);
    if (options.length<2 || !options.includes(fallback) || !tickOk(tick) || tick>MAX_TICK-480) return null;
    return ballot.open({id:pollId(state.id,state.pollNo+1),options,seats:state.seats,tick,rotation:state.rotation,fallback});
  }
  function start(input) {
    const modes=input?.modes===undefined?MODE_ORDER.slice():input.modes.slice();
    if (input?.seats?.length===1) {
      const i=modes.indexOf('perspective-break'); if(i>=0)modes.splice(i,1);
    }
    const config={id:input?.id,seats:input?.seats?.slice(),modes,tick:input?.tick,fallback:input?.fallback,rotation:input?.rotation??0};
    if(!validConfig(config))fail('invalid tour start');
    const firstPoll=ballot.open({id:pollId(config.id,1),options:config.modes,seats:config.seats,
      tick:config.tick,rotation:config.rotation,fallback:config.fallback});
    return freeze({v:1,rules:RULES,id:config.id,config:freeze(clone(config)),seats:config.seats.slice(),modes:config.modes.slice(),
      phase:'voting',rotation:config.rotation,pollNo:1,poll:firstPoll,pollHistory:[],selectedMode:null,selectedEntryId:null,
      selectedModes:[],attempts:[],activeAttempt:null,history:[],stamps:[],points:0,trailAwarded:false,ops:[]});
  }
  function append(state, operation, changes) {
    if(state.ops.length>=MAX_OPS)fail('tour operation limit reached');
    return freeze({...state,...changes,ops:[...state.ops,freeze(clone(operation))]});
  }
  function vote(state, seat, modeId, tick) {
    if(!state || state.phase!=='voting')return state;
    const poll=ballot.cast(state.poll,seat,modeId,tick);
    if(poll===state.poll)return state;
    return append(state,{type:'vote',seat,modeId,tick},{poll});
  }
  function close(state,tick) {
    if(!state || state.phase!=='voting')return state;
    // A tour ballot is visible for exactly 480 virtual ticks. Applying the
    // close at its boundary keeps tie/order replay independent of host delay.
    if(tick!==state.poll.closesAt)return state;
    const closed=ballot.close(state.poll,tick); if(!closed || !closed.winner || !state.modes.includes(closed.winner) || state.stamps.some(s=>s.modeId===closed.winner))return state;
    const pollHistory=[...state.pollHistory,{poll:state.poll,result:closed}];
    return append(state,{type:'close',tick},{phase:'ready',rotation:state.rotation+1,pollNo:state.pollNo,
      poll:null,pollHistory,selectedMode:closed.winner,selectedEntryId:null,
      selectedModes:[...state.selectedModes,closed.winner]});
  }
  function validAttempt(a) {
    return exact(a,['v','modeId','modeVersion','entryId','runId','resultId','route','seed','attempt','frame','tick']) &&
      a.v===1 && MODE_SET.has(a.modeId) && a.modeVersion==='v1' && ENTRY.test(a.entryId||'') &&
      Number(a.entryId?.slice(a.entryId.lastIndexOf('-')+1))<=MAX_TICK && RUN.test(a.runId||'') &&
      Number(a.runId?.slice(a.runId.lastIndexOf('-')+1))<=99999 && a.resultId==='result-'+a.runId &&
      a.route==='standalone' && u32(a.seed) && Number.isSafeInteger(a.attempt)&&a.attempt>=1&&a.attempt<=99999 &&
      u32(a.frame)&&a.frame>=1&&tickOk(a.tick);
  }
  function launch(state,attempt) {
    if(!state || state.phase!=='ready' || state.activeAttempt || !validAttempt(attempt) || attempt.modeId!==state.selectedMode ||
       attempt.attempt!==1 || state.attempts.length>=MAX_RUNS || state.attempts.some(x=>x.attempt.runId===attempt.runId||x.attempt.entryId===attempt.entryId))return state;
    const selectionNo=state.selectedModes.length, row={selectionNo,attempt:clone(attempt)};
    return append(state,{type:'launch',attempt:clone(attempt)},{phase:'active',activeAttempt:clone(attempt),
      selectedEntryId:attempt.entryId,attempts:[...state.attempts,row]});
  }
  function validResult(r) {
    const keys=['v','modeId','modeVersion','entryId','runId','resultId','outcome','reason','score','assist','qualifying','tick'];
    if(r?.summary!==undefined)keys.push('summary');
    return exact(r,keys) && r.v===1 && MODE_SET.has(r.modeId) && r.modeVersion==='v1' && ENTRY.test(r.entryId||'') && RUN.test(r.runId||'') &&
      r.resultId==='result-'+r.runId && ['win','loss','draw'].includes(r.outcome) && ID.test(r.reason||'') && dense(r.score) &&
      r.score.length===2 && r.score.every(int32) && ['standard','assisted','scripted'].includes(r.assist) && typeof r.qualifying==='boolean' &&
      r.qualifying===(r.outcome==='win'&&r.assist==='standard') && tickOk(r.tick) &&
      (r.summary===undefined || (r.modeId==='windowball'&&exact(r.summary,['rally','bankShot'])&&Number.isSafeInteger(r.summary.rally)&&r.summary.rally>=0&&r.summary.rally<=2147483647&&typeof r.summary.bankShot==='boolean'));
  }
  const resultRow=(r,selectionNo,source='terminal',completedAt=null)=>({selectionNo,resultId:r.resultId,runId:r.runId,modeId:r.modeId,
    score:r.score.slice(),outcome:r.outcome,assist:r.assist,qualifying:r.qualifying,tourPoints:r.qualifying?1:0,tick:r.tick,source,...(completedAt===null?{}:{completedAt})});
  function terminal(state,result) {
    const a=state?.activeAttempt;
    if(!a || state.phase!=='active' || !validResult(result) || result.modeId!==a.modeId || result.modeVersion!==a.modeVersion ||
       result.entryId!==a.entryId || result.runId!==a.runId || result.resultId!==a.resultId || result.modeId!==state.selectedMode)return state;
    const selectionNo=state.selectedModes.length;
    const priorStamp=state.stamps.some(s=>s.modeId===result.modeId);
    const qualifies=result.qualifying && a.route==='standalone' && !priorStamp;
    const row={...resultRow(result,selectionNo),tourPoints:qualifies?1:0};
    const history=[...state.history,row], stamps=qualifies?[...state.stamps,{modeId:result.modeId,resultId:result.resultId,runId:result.runId,score:result.score.slice(),tick:result.tick}]:state.stamps.slice();
    const points=state.points+row.tourPoints, complete=stamps.length>=3;
    return append(state,{type:'terminal',result:clone(result)},{phase:complete?'complete':qualifies?'between':'choice',
      selectedMode:qualifies?null:state.selectedMode,selectedEntryId:qualifies?null:state.selectedEntryId,
      activeAttempt:null,history,stamps,points,trailAwarded:complete});
  }
  function abandon(state,runId,tick) {
    if(!state || state.phase!=='active' || state.activeAttempt?.runId!==runId || !tickOk(tick))return state;
    return append(state,{type:'abandon',runId,tick},{phase:'choice',activeAttempt:null});
  }
  function retry(state,attempt) {
    if(!state || state.phase!=='choice' || state.activeAttempt || !validAttempt(attempt) || attempt.modeId!==state.selectedMode ||
       attempt.entryId!==state.selectedEntryId || attempt.route!=='standalone' || state.attempts.length>=MAX_RUNS)return state;
    const selectionNo=state.selectedModes.length;
    const prev=state.attempts.filter(x=>x.selectionNo===selectionNo).at(-1)?.attempt;
    if(!prev || attempt.attempt!==prev.attempt+1 || attempt.seed!==prev.seed || state.attempts.some(x=>x.attempt.runId===attempt.runId))return state;
    return append(state,{type:'retry',attempt:clone(attempt)},{phase:'active',activeAttempt:clone(attempt),attempts:[...state.attempts,{selectionNo,attempt:clone(attempt)}]});
  }
  function revote(state,input) {
    if(!state || !['ready','choice','between'].includes(state.phase) || state.activeAttempt || !exact(input,['tick','fallback']))return state;
    const lastClose=state.pollHistory.at(-1)?.result.closedAt ?? state.config.tick;
    if(!tickOk(input.tick)||input.tick<lastClose)return state;
    const poll=openPoll(state,input.tick,input.fallback); if(!poll || state.ops.length>=MAX_OPS)return state;
    const pollNo=state.pollNo+1;
    const nextPoll=ballot.open({id:pollId(state.id,pollNo),options:remaining(state),seats:state.seats,
      tick:input.tick,rotation:state.rotation,fallback:input.fallback});
    return append(state,{type:'revote',tick:input.tick,fallback:input.fallback},{phase:'voting',pollNo,poll:nextPoll,
      selectedMode:null,selectedEntryId:null});
  }
  function validJournalRow(row) {
    return exact(row,['resultId','modeId','route','outcome','assisted','score','completedAt']) &&
      resultIdOk(row.resultId) && MODE_SET.has(row.modeId) &&
      row.route==='standalone' && ['win','loss','draw'].includes(row.outcome) && typeof row.assisted==='boolean' && dense(row.score) &&
      row.score.length===2&&row.score.every(int32)&&Number.isSafeInteger(row.completedAt)&&row.completedAt>=0;
  }
  function reconcile(state,rows) {
    if(!dense(rows)||rows.length>MAX_JOURNAL||rows.some(r=>!validJournalRow(r)))return state;
    const byId=new Map();for(const row of rows){if(byId.has(row.resultId)&&canonical(byId.get(row.resultId))!==canonical(row))byId.set(row.resultId,null);else if(!byId.has(row.resultId))byId.set(row.resultId,row);}
    const matched=[];
    for(const ref of state.attempts){
      const a=ref.attempt,row=byId.get(a.resultId);
      if(row&&row.modeId===a.modeId&&row.route===a.route&&row.score.length===2)matched.push({...row,runId:a.runId,selectionNo:ref.selectionNo});
    }
    const matchedIds=new Set(matched.map(r=>r.resultId));
    let history=state.history.filter(h=>h.source==='terminal'&&h.tourPoints===0 || matchedIds.has(h.resultId));
    const existing=new Set(history.map(h=>h.resultId));
    for(const row of matched){
      const prior=history.find(h=>h.resultId===row.resultId);
      if(prior&&(prior.modeId!==row.modeId||prior.outcome!==row.outcome||prior.assist!==(row.assisted?'assisted':'standard')||canonical(prior.score)!==canonical(row.score))){
        history=history.filter(h=>h.resultId!==row.resultId); existing.delete(row.resultId); continue;
      }
      if(!existing.has(row.resultId)){
        const qualifying=row.outcome==='win'&&!row.assisted;
        history.push({selectionNo:row.selectionNo,resultId:row.resultId,runId:row.runId,modeId:row.modeId,score:row.score.slice(),
          outcome:row.outcome,assist:row.assisted?'assisted':'standard',qualifying,tourPoints:qualifying?1:0,tick:null,source:'journal',completedAt:row.completedAt});
        existing.add(row.resultId);
      }
    }
    const seen=new Set();
    history=history.map(h=>{
      const qualifies=h.outcome==='win'&&h.assist==='standard'&&matchedIds.has(h.resultId)&&!seen.has(h.modeId);
      if(qualifies)seen.add(h.modeId);
      return {...h,qualifying:h.outcome==='win'&&h.assist==='standard',tourPoints:qualifies?1:0};
    });
    const stamps=history.filter(h=>h.tourPoints===1).map(h=>({modeId:h.modeId,resultId:h.resultId,runId:h.runId,score:h.score.slice(),tick:h.tick}));
    const points=history.reduce((n,h)=>n+h.tourPoints,0), complete=stamps.length>=3;
    let phase=state.phase, activeAttempt=state.activeAttempt, selectedMode=state.selectedMode, selectedEntryId=state.selectedEntryId;
    const activeRecovered=activeAttempt&&matchedIds.has(activeAttempt.resultId);
    if(activeRecovered){
      const row=matched.find(r=>r.resultId===activeAttempt.resultId);
      activeAttempt=null;phase=row?.outcome==='win'&&!row.assisted?(complete?'complete':'between'):'choice';
      if(phase==='between'||phase==='complete'){selectedMode=null;selectedEntryId=null;}
    }
    if(complete){phase='complete';selectedMode=null;selectedEntryId=null;activeAttempt=null;}
    else if(phase==='complete'){phase='between';selectedMode=null;selectedEntryId=null;activeAttempt=null;}
    return {history,stamps,points,phase,selectedMode,selectedEntryId,activeAttempt,trailAwarded:complete};
  }
  function reconcileOp(state,rows) {
    const changes=reconcile(state,rows);
    if(changes===state || state.ops.length>=MAX_OPS)return state;
    return append(state,{type:'reconcile',rows:clone(rows)},changes);
  }
  function opApply(state,op) {
    if(!rec(op)||typeof op.type!=='string')return null;
    switch(op.type){
      case 'vote': return exact(op,['type','seat','modeId','tick'])?vote(state,op.seat,op.modeId,op.tick):null;
      case 'close': return exact(op,['type','tick'])?close(state,op.tick):null;
      case 'launch': return exact(op,['type','attempt'])?launch(state,op.attempt):null;
      case 'terminal': return exact(op,['type','result'])?terminal(state,op.result):null;
      case 'abandon': return exact(op,['type','runId','tick'])?abandon(state,op.runId,op.tick):null;
      case 'retry': return exact(op,['type','attempt'])?retry(state,op.attempt):null;
      case 'revote': return exact(op,['type','tick','fallback'])?revote(state,{tick:op.tick,fallback:op.fallback}):null;
      case 'reconcile': return exact(op,['type','rows'])?reconcileOp(state,op.rows):null;
      default:return null;
    }
  }
  function verify(state) {
    try{
      const keys=['v','rules','id','config','seats','modes','phase','rotation','pollNo','poll','pollHistory','selectedMode','selectedEntryId','selectedModes','attempts','activeAttempt','history','stamps','points','trailAwarded','ops'];
      if(!exact(state,keys)||state.v!==1||state.rules!==RULES||!validConfig(state.config)||!dense(state.ops)||state.ops.length>MAX_OPS)
        return {ok:false,errors:['snapshot-shape']};
      let rebuilt=start(state.config);
      for(const op of state.ops){const next=opApply(rebuilt,op);if(!next||next===rebuilt)return {ok:false,errors:['invalid-operation']};rebuilt=next;}
      if(canonical(rebuilt)!==canonical(state))return {ok:false,errors:['snapshot-mismatch']};
      return {ok:true,errors:[]};
    }catch{return {ok:false,errors:['invalid-snapshot']};}
  }
  function validate(state) { return verify(state); }
  function save(state) {
    const result=verify(state);if(!result.ok)fail('invalid tour snapshot: '+result.errors.join(','));
    return clone(state);
  }
  function restore(snapshot,journal=[]) {
    const result=verify(snapshot);if(!result.ok||snapshot.ops.length>=MAX_OPS||!dense(journal)||journal.length>MAX_JOURNAL)return null;
    const normalized=[];
    for(const row of journal){
      if(exact(row,['resultId'])&&resultIdOk(row.resultId))continue;
      if(!validJournalRow(row))return null;
      normalized.push(clone(row));
    }
    const relevant=new Set(snapshot.attempts.map(x=>x.attempt.resultId));
    return reconcileOp(snapshot,normalized.filter(row=>relevant.has(row.resultId)));
  }
  function replay(snapshot) {
    const result=verify(snapshot);
    if(!result.ok)return {ok:false,errors:result.errors,state:null};
    return {ok:true,errors:[],state:save(snapshot)};
  }
  return {start,vote,close,launch,terminal,abandon,retry,revote,save,restore,validate,verify,replay};
});
