/* Local append-only SavePatch journal. Patches are immutable per-result facts;
   profile revisions reduce as a set union, so tabs never race on one JSON blob. */
function createCircuitLedger(store, allowedModes=['camera-tag'], legacyCourt=null) {
  const version='v1', modes=new Set(allowedModes);
  const legacyKey='ndwc.c1.cosmetics.v1';
  const resetKey='ndwc.c1.reset.v2';
  const resultPrefix='ndwc.c1.patch.v2.';
  const localPatches=new Map(), sessionAccepted=new Map(), sessionResultByRun=new Map(), accepted=new Map(), pageAccepted=new Map(), pageResults=[], listeners=new Set(), log=[];
  let cachedRecords=new Map(), recordGroups=new Map();
  const defaultProfile=()=>({v:1,revision:0,badges:[],cosmetics:[],commits:[],history:[]});
  const number=n=>Number.isSafeInteger(n) && n>=0 && n<2147483647;
  const validMode=x=>typeof x==='string' && modes.has(x);
  const validId=x=>typeof x==='string' && /^[a-z][a-z0-9-]{0,39}$/.test(x);
  const validNonce=x=>typeof x==='string' && /^[0-9a-f]{32}$/.test(x);
  const validRun=id=>typeof id==='string' && (/^r[1-9][0-9]{0,9}$/.test(id) || /^r-[0-9a-f]{32}-[1-9][0-9]{0,4}$/.test(id)) && (id[1]!=='-' ? number(Number(id.slice(1))) : true);
  const validEntry=id=>typeof id==='string' && (/^e[1-9][0-9]{0,9}$/.test(id) || /^e-[0-9a-f]{32}-[1-9][0-9]{0,4}$/.test(id)) && (id[1]!=='-' ? number(Number(id.slice(1))) : true);
  const scoreOk=s=>Array.isArray(s) && s.length===2 && [0,1].every(i=>Number.isInteger(s[i]) && s[i]>=-2147483648 && s[i]<=2147483647);
  const courtOk=x=>!!x && number(x.count) && Number.isInteger(x.rally) && x.rally>=0 && x.rally<=2147483647 && typeof x.bank==='boolean' && typeof x.last==='string';
  const cmp=(a,b)=>a<b?-1:a>b?1:0;
  const cleanCourt=x=>courtOk(x)?{count:x.count,bank:x.bank,rally:x.rally,last:x.last}:{count:0,bank:false,rally:0,last:''};
  const randomNonce=()=>{
    const bytes=new Uint8Array(16);
    try { if(globalThis.crypto?.getRandomValues){globalThis.crypto.getRandomValues(bytes);return [...bytes].map(x=>x.toString(16).padStart(2,'0')).join('')} } catch {}
    return Array.from({length:4},()=>Math.floor(Math.random()*0x100000000).toString(16).padStart(8,'0')).join('');
  };
  const pageNonce=randomNonce();
  let counter=0, epoch='legacy-v1', base=defaultProfile(), profile=defaultProfile(), block=null, earned={}, journal=[];
  let court=cleanCourt(legacyCourt), active=null, recent=null, writes=0, durableWrites=0;
  let storageOk=!!store, persistenceError=!store, seenSignature='';

  function parseProfile(x) {
    if(!x || x.v!==1 || !number(x.revision) || !['badges','cosmetics','commits'].every(k=>Array.isArray(x[k]) && x[k].every(v=>typeof v==='string')))return null;
    if(x.commits.some(v=>!v.startsWith('result-') || !validRun(v.slice(7))) || new Set(x.commits).size!==x.commits.length)return null;
    if(x.history!==undefined && (!Array.isArray(x.history) || x.history.some(r=>!r || typeof r.modeId!=='string' || !validRun(r.runId) || !scoreOk(r.score) || !['win','loss','draw'].includes(r.outcome) || typeof r.assisted!=='boolean')))return null;
    if(x.courtV1!==undefined && !courtOk(x.courtV1))return null;
    return {v:1,revision:x.revision,badges:[...new Set(x.badges)].sort(),cosmetics:[...new Set(x.cosmetics)].sort(),commits:[...new Set(x.commits)].sort(),history:Array.isArray(x.history)?x.history:[],...(x.courtV1?{courtV1:cleanCourt(x.courtV1)}:{})};
  }
  function readText(key) {
    if(!storageOk)return null;
    try{return store.getItem(key)}catch{storageOk=false;persistenceError=true;return null}
  }
  function loadGeneration() {
    const resetText=readText(resetKey);
    if(!storageOk)return;
    try {
      const marker=JSON.parse(resetText);
      if(marker?.v===2 && validNonce(marker.epoch) && parseProfile(marker.base)) {epoch=marker.epoch;base=parseProfile(marker.base);return}
    } catch {}
    if(resetText!==null){storageOk=false;persistenceError=true;return}
    if(epoch!=='legacy-v1'){storageOk=false;persistenceError=true;return}
    const legacyText=readText(legacyKey);
    if(!storageOk)return;
    if(legacyText===null){epoch='legacy-v1';base=defaultProfile();return}
    try {
      const legacy=parseProfile(JSON.parse(legacyText));
      if(legacy){epoch='legacy-v1';base=legacy;return}
    } catch {}
    storageOk=false;persistenceError=true;epoch='session-'+pageNonce;base=defaultProfile();
  }
  function listPatchKeys() {
    if(!storageOk)return [];
    try {
      if(!Number.isInteger(store.length) || typeof store.key!=='function')throw new Error('Storage enumeration unavailable');
      const keys=[];
      for(let i=0;i<store.length;i++){const key=store.key(i);if(typeof key==='string' && key.startsWith(resultPrefix))keys.push(key)}
      return keys.sort();
    } catch {storageOk=false;persistenceError=true;return []}
  }
  function readRecords() {
    const grouped=new Map();
    for(const key of listPatchKeys()){
      let text;try{text=store.getItem(key)}catch{storageOk=false;persistenceError=true;continue}
      let row;try{row=JSON.parse(text)}catch{continue}
      if(!validStoredPatch(row) || row.epoch!==epoch)continue;
      addRecord(grouped,row);
    }
    if(storageOk)cachedRecords=cloneGroups(grouped);
    else {grouped.clear();for(const [id,variants] of cachedRecords)grouped.set(id,new Map(variants))}
    for(const row of localPatches.values())if(row.epoch===epoch)addRecord(grouped,row);
    return grouped;
  }
  function addRecord(groups,row){
    const id=row.patch.result.runId;
    if(!groups.has(id))groups.set(id,new Map());
    const variants=groups.get(id),prior=variants.get(row.signature);
    if(!prior||row.completedAt<prior.completedAt||(row.completedAt===prior.completedAt&&row.patch.baseRevision<prior.patch.baseRevision))variants.set(row.signature,row);
  }
  function cloneGroups(groups){return new Map([...groups].map(([id,variants])=>[id,new Map(variants)]))}
  function groupsWithLocal(){const groups=cloneGroups(cachedRecords);for(const row of localPatches.values())if(row.epoch===epoch)addRecord(groups,row);return groups}
  function clearPageGeneration(){pageAccepted.clear();pageResults.length=0;log.length=0;writes=0;durableWrites=0}
  function checkEpoch() {
    if(!storageOk)return;
    let resetText;
    try{resetText=store.getItem(resetKey)}catch{storageOk=false;persistenceError=true;return}
    if(resetText===null){
      if(epoch!=='legacy-v1'){storageOk=false;persistenceError=true}
      return;
    }
    let marker;
    try{marker=JSON.parse(resetText)}catch{storageOk=false;persistenceError=true;return}
    const nextBase=parseProfile(marker?.base);
    if(marker?.v!==2 || !validNonce(marker.epoch) || !nextBase){storageOk=false;persistenceError=true;return}
    if(marker.epoch!==epoch){
      epoch=marker.epoch;base=nextBase;active=null;recent=null;localPatches.clear();sessionAccepted.clear();sessionResultByRun.clear();cachedRecords.clear();recordGroups.clear();
      clearPageGeneration();derive(new Map());emitIfChanged();
    }
  }
  function legalCourt(score,outcome,tick,route,start) {
    const [a,b]=score;
    const circuit=start!==undefined,short=route==='side-rally';
    const target=circuit?(short?1:3):5;
    if(score.some(n=>n<0||n>target)||Math.min(a,b)>=target)return false;
    if(!circuit)return a!==b && outcome===(a>b?'win':'loss');
    if(!number(start)||tick<start)return false;
    const elapsed=tick-start;
    if(a===b)return outcome==='draw'&&elapsed>=(short?1800:9000);
    if(outcome!==(a>b?'win':'loss'))return false;
    return Math.max(a,b)===target || (!short&&elapsed>=7200);
  }
  function recipeOk(r){
    const blocks=['spring','blink','turn','sponge'];
    return !!r&&Object.keys(r).sort().join('|')==='block|cells|toy|type'&&r.type==='recipe'&&
      Number.isInteger(r.toy)&&r.toy>=0&&r.toy<4&&blocks[r.toy]===r.block&&
      Array.isArray(r.cells)&&r.cells.length>=1&&r.cells.length<=4&&
      Array.from(r.cells).every((n,i)=>Number.isInteger(n)&&n>=0&&n<36&&(!i||r.cells[i-1]<n));
  }
  // Preserve the exact RC2 signature for every round without new optional facts.
  function extras(recipe){
    return recipe?[[recipe.toy,recipe.block,recipe.cells]]:[];
  }
  function validStoredPatch(row) {
    const p=row?.patch, r=p?.result;
    if(!row || row.v!==2 || (row.epoch!=='legacy-v1'&&!validNonce(row.epoch)) || row.route!=='standalone' || !Number.isSafeInteger(row.completedAt) || row.completedAt<0 || typeof row.signature!=='string' || p?.v!==1 || !validId(p.profileId) || !number(p.baseRevision) || p.revision!==p.baseRevision+1 || r?.v!==1 || !validMode(r.modeId) || r.modeVersion!==version || !validEntry(r.entryId) || !validRun(r.runId) || r.resultId!=='result-'+r.runId || !['win','loss','draw'].includes(r.outcome) || !validId(r.reason) || !scoreOk(r.score) || !['standard','assisted','scripted'].includes(r.assist) || r.qualifying!==(r.outcome==='win'&&r.assist==='standard') || !number(r.tick))return false;
    if(r.modeId==='windowball'){
      if((r.reason==='circuit-match')!==(row.courtStart!==undefined)||
         !legalCourt(r.score,r.outcome,r.tick,row.route,row.courtStart))return false;
    }else if(row.courtStart!==undefined||r.reason==='circuit-match')return false;
    if(row.recipe!==undefined&&(r.modeId!=='portal-arcade'||!r.qualifying||!recipeOk(row.recipe)))return false;
    const patchKeys=['addBadges','addCosmetics','baseRevision','profileId','result','revision','tourSlot','v'].sort();
    const resultKeys=['assist','entryId','modeId','modeVersion','outcome','qualifying','reason','resultId','runId','score','tick','v'];
    if(r.summary!==undefined)resultKeys.push('summary');
    if(Object.keys(p).sort().join('|')!==patchKeys.join('|') || Object.keys(r).sort().join('|')!==resultKeys.sort().join('|'))return false;
    if(!Array.isArray(p.addBadges) || p.addBadges.some(id=>!validMode(id)) || new Set(p.addBadges).size!==p.addBadges.length || p.addBadges.some((id,i)=>i>0&&p.addBadges[i-1]>=id) || !Array.isArray(p.addCosmetics) || p.addCosmetics.some(id=>!validId(id)) || new Set(p.addCosmetics).size!==p.addCosmetics.length || p.addCosmetics.some((id,i)=>i>0&&p.addCosmetics[i-1]>=id) || (p.tourSlot!==null&&!validMode(p.tourSlot)))return false;
    const expectedBadges=r.qualifying?[r.modeId]:[];
    if(JSON.stringify(p.addBadges)!==JSON.stringify(expectedBadges))return false;
    if(r.summary!==undefined && (r.modeId!=='windowball' || !r.summary || typeof r.summary!=='object' || Array.isArray(r.summary) || Object.keys(r.summary).sort().join('|')!=='bankShot|rally' || !Number.isInteger(r.summary.rally) || r.summary.rally<0 || r.summary.rally>2147483647 || typeof r.summary.bankShot!=='boolean'))return false;
    const summary=row.summary;
    if(summary!==null && (r.modeId!=='windowball' || !summary || typeof summary!=='object' || Array.isArray(summary) || Object.keys(summary).sort().join('|')!=='bankShot|rally' || !Number.isInteger(summary.rally) || summary.rally<0 || summary.rally>2147483647 || typeof summary.bankShot!=='boolean'))return false;
    const signature=JSON.stringify([r.modeId,r.modeVersion,r.entryId,r.runId,r.resultId,r.score,r.outcome,r.assist==='assisted',row.route,summary?.rally??null,summary?.bankShot??null,r.tick,...extras(row.recipe)]);
    const sameSummary=r.summary===undefined?summary===null:summary!==null&&r.summary.rally===summary.rally&&r.summary.bankShot===summary.bankShot;
    return row.signature===signature && sameSummary;
  }
  function derive(groups=readRecords()) {
    recordGroups=groups;
    const rows=[], commits=new Set(base.commits), badges=new Set(base.badges), cosmetics=new Set(base.cosmetics);
    let addedCount=0, courtRows=[], cabinets=[];
    for(const [id,variants] of [...groups].sort((a,b)=>cmp(a[0],b[0]))) {
      if(variants.size!==1)continue;
      const row=[...variants.values()][0], result={...row.patch.result,route:'standalone',assisted:row.patch.result.assist==='assisted',completedAt:row.completedAt};
      if(base.commits.includes(result.resultId))continue;
      rows.push({...result});commits.add(result.resultId);addedCount++;
      if(result.route==='standalone' && result.outcome==='win' && !result.assisted)badges.add(result.modeId);
      if(result.modeId==='windowball')courtRows.push(row);
      if(row.recipe)cabinets.push(row);
    }
    if(modes.size===8 && [...modes].every(m=>badges.has(m)))cosmetics.add('circuit-frame');
    const byTime=(a,b)=>(a.completedAt||0)-(b.completedAt||0)||((a.resultId||'result-'+a.runId)<(b.resultId||'result-'+b.runId)?-1:(a.resultId||'result-'+a.runId)>(b.resultId||'result-'+b.runId)?1:0);
    const legacyHistory=(base.history||[]).filter(r=>!Number.isSafeInteger(r.completedAt));
    const timestampedHistory=[...(base.history||[]).filter(r=>Number.isSafeInteger(r.completedAt)),...rows].sort(byTime);
    const history=[...legacyHistory,...timestampedHistory].slice(-12);
    earned={};
    const allResults=[...legacyHistory,...timestampedHistory].map(r=>({...r,completedAt:r.completedAt||0,route:r.route||'standalone'}));
    for(const result of allResults)if(result.outcome==='win'&&!result.assisted&&result.route!=='portal-guest'&&validMode(result.modeId)&&!earned[result.modeId])earned[result.modeId]=result.resultId||'result-'+result.runId;
    const resultById=new Map();
    for(const result of base.history||[])resultById.set(result.resultId||'result-'+result.runId,result);
    for(const result of rows)resultById.set(result.resultId,result);
    journal=[...new Set([...base.commits,...rows.map(r=>r.resultId)])].sort().map(resultId=>{
      const result=resultById.get(resultId);
      return result?{resultId,modeId:result.modeId,route:result.route||'standalone',outcome:result.outcome,assisted:!!result.assisted,score:[...result.score],completedAt:result.completedAt||0}:{resultId};
    });
    let profileCourt=base.courtV1?cleanCourt(base.courtV1):cleanCourt(legacyCourt);
    const sortedCourt=courtRows.sort((a,b)=>a.completedAt-b.completedAt||cmp(a.patch.result.resultId,b.patch.result.resultId));
    if(sortedCourt.length){profileCourt={count:profileCourt.count+sortedCourt.length,bank:profileCourt.bank||sortedCourt.some(x=>x.summary?.bankShot===true),rally:Math.max(profileCourt.rally,...sortedCourt.map(x=>x.summary?.rally||0)),last:sortedCourt.at(-1).patch.result.score.join('–')}}
    profile={v:1,revision:base.revision+addedCount,badges:[...badges].sort(),cosmetics:[...cosmetics].sort(),commits:[...commits].sort(),history,...(base.courtV1||sortedCourt.length?{courtV1:profileCourt}:{})};
    court=profileCourt;
    block=cabinets.sort((a,b)=>a.completedAt-b.completedAt||cmp(a.patch.result.resultId,b.patch.result.resultId)).at(-1)?.recipe?.block??null;
    accepted.clear();for(const [id,variants] of groups)accepted.set(id,variants.size===1?[...variants.keys()][0]:null);
    for(const [id,sig] of sessionAccepted)accepted.set(id,sig);
  }
  function emitIfChanged(force=false) {
    const signature=JSON.stringify([epoch,profile,block,active?.runId||null,storageOk]);
    if(force || signature!==seenSignature){seenSignature=signature;for(const fn of [...listeners]){try{fn(snapshot())}catch{}}}
  }
  function clearObservedEpoch(before){
    if(epoch===before)return false;
    active=null;recent=null;localPatches.clear();sessionAccepted.clear();sessionResultByRun.clear();cachedRecords.clear();recordGroups.clear();clearPageGeneration();
    return true;
  }
  function refresh(change=null) {
    const key=typeof change==='string'?change:(change&&typeof change==='object'&&'key' in change?change.key:null);
    if(key===null){
      const before=epoch;if(storageOk)loadGeneration();clearObservedEpoch(before);derive();emitIfChanged();return snapshot();
    }
    if(key===resetKey || key===legacyKey){
      const before=epoch;
      // A later verified reset also retires undurable results. A failed
      // local reset keeps its session-only fence.
      if(key===resetKey&&!storageOk&&!epoch.startsWith('session-')&&store){
        try{
          const marker=JSON.parse(store.getItem(resetKey)),next=parseProfile(marker?.base);
          if(marker?.v===2&&validNonce(marker.epoch)&&marker.epoch!==epoch&&next){
            epoch=marker.epoch;base=next;storageOk=true;persistenceError=false;
          }
        }catch{/* Remain session-only if a new marker is unavailable. */}
      }else if(storageOk)loadGeneration();
      clearObservedEpoch(before);derive();emitIfChanged();return snapshot();
    }
    if(typeof key==='string' && key.startsWith(resultPrefix)){
      const before=epoch;checkEpoch();
      if(clearObservedEpoch(before)){derive();emitIfChanged();return snapshot()}
      if(storageOk){
        try{
          const text=store.getItem(key);
          if(text!==null){
            const row=JSON.parse(text);
            if(validStoredPatch(row)&&row.epoch===epoch){addRecord(cachedRecords,row);derive(groupsWithLocal());emitIfChanged();return snapshot()}
          }
        }catch{storageOk=false;persistenceError=true}
      }
      derive();emitIfChanged();return snapshot();
    }
    const before=epoch;checkEpoch();
    if(clearObservedEpoch(before)){derive();emitIfChanged()}
    return snapshot();
  }
  loadGeneration();derive();
  const record=(status,runId)=>{log.push({status,runId,activeRunId:active?.runId??null});if(log.length>256)log.shift();return status};
  function nextId(prefix){if(counter>=99999)throw new Error('page id limit');counter++;return `${prefix}-${pageNonce}-${counter}`}
  function begin(route,previous=null,mode=previous?.modeId??'camera-tag',variant,startTick=0) {
    if(variant!==undefined&&(mode!=='windowball'||variant!=='circuit'))throw new Error('unknown variant');
    if(!number(startTick))throw new Error('invalid attempt start');
    checkEpoch();
    if(!validMode(mode) || !['portal-guest','standalone','practice','side-rally'].includes(route) || (route==='portal-guest' && mode!=='camera-tag') || (route==='side-rally' && mode!=='windowball'))throw new Error('unknown route');
    if(previous && (previous.route!==route || previous.modeId!==mode || previous.modeVersion!==version || previous.runId!==recent?.runId || previous.entryId!==recent?.entryId))throw new Error('stale restart');
    const entryId=previous?previous.entryId:nextId('e');
    const ordinal=previous?(recent.ordinal||1)+1:1;
    const launch={modeId:mode,modeVersion:version,entryId,runId:nextId('r'),route,ordinal,...(variant?{variant,startTick}:{})};
    recent=active=Object.freeze({...launch,epoch});record(previous?'restarted':'started',active.runId);emitIfChanged();return {...launch};
  }
  function cancel(){if(!active)return;const id=active.runId;active=null;record('cancelled',id);emitIfChanged()}
  function suspend(){
    checkEpoch();
    const context={active,recent,epoch};
    let spent=false;
    active=null;recent=null;emitIfChanged();
    // Only the owner of this one-shot closure can resume the parent, once the
    // nested game has ended or been cancelled in the same reset generation.
    return ()=>{
      checkEpoch();
      if(spent||active||context.epoch!==epoch)return false;
      spent=true;
      active=context.active;recent=context.recent;emitIfChanged();return true;
    };
  }
  function rejoin(state,scope){
    checkEpoch();
    if(active||scope!==epoch||typeof WCTour==='undefined'||state?.phase!=='choice'||
      !WCTour.verify(state).ok)return null;
    const a=state.attempts.at(-1)?.attempt;
    if(!a||a.route!=='standalone'||a.modeId!==state.selectedMode||a.entryId!==state.selectedEntryId||
      !validMode(a.modeId)||!validRun(a.runId)||!validEntry(a.entryId))return null;
    const wanted=new Set(state.attempts.map(x=>x.attempt.resultId));
    const verified=WCTour.restore(state,journal.filter(r=>wanted.has(r.resultId)));
    if(verified?.phase!=='choice'||verified.stamps.some(s=>s.modeId===a.modeId))return null;
    const anchor={entryId:a.entryId,runId:a.runId,modeId:a.modeId,modeVersion:a.modeVersion,
      route:a.route,ordinal:a.attempt};
    recent=Object.freeze({...anchor,epoch});return anchor;
  }
  function patchKey(row){return resultPrefix+encodeURIComponent(row.patch.result.resultId)+'.'+String(row.patch.baseRevision).padStart(10,'0')+'.'+String(row.completedAt).padStart(16,'0')+'.'+encodeURIComponent(row.signature)}
  // Reclaim only verified journal rows identified before checking the reset marker.
  // Another reset may already have opened a new generation with different result keys.
  function retireOldRows(markerText) {
    const keys=[];
    try{
      for(let i=0;i<store.length;i++){
        const key=store.key(i);
        if(typeof key==='string'&&key.startsWith(resultPrefix))keys.push(key);
      }
      if(store.getItem(resetKey)!==markerText)return;
    }catch{return}
    for(const key of keys)try{
      const row=JSON.parse(store.getItem(key));
      if(row?.epoch!==epoch && validStoredPatch(row) && patchKey(row)===key)store.removeItem(key);
    }catch{/* A bad or temporarily locked row must not strand later entries. */}
  }
  function commitRecord(row) {
    const key=patchKey(row), text=JSON.stringify(row);
    if(!storageOk){persistenceError=true;return false}
    function unconfirmed(){
      // Another tab may have retired the just-written key. Read the marker
      // before downgrading this page to session-only play.
      checkEpoch();
      if(epoch===row.epoch){storageOk=false;persistenceError=true}
      return false;
    }
    try{
      const old=store.getItem(key);
      if(old!==null){
        if(old===text)return true;
        const prior=JSON.parse(old);
        if(validStoredPatch(prior)&&prior.epoch===row.epoch&&prior.signature===row.signature)return true;
        return unconfirmed();
      }
      store.setItem(key,text);
      const readback=store.getItem(key);
      if(readback===text)return true;
      if(readback!==null){const prior=JSON.parse(readback);if(validStoredPatch(prior)&&prior.epoch===row.epoch&&prior.signature===row.signature)return true}
      return unconfirmed();
    }catch{return unconfirmed()}
  }
  function finish(d,summary=null,tick=0,recipe=null) {
    checkEpoch();
    const id=validRun(d?.runId)?d.runId:'';
    if(!id || d.type!=='ndwc:finish' || !validMode(d.mode_id) || d.modeVersion!==version || !validEntry(d.entryId) || typeof d.resultId!=='string' || !scoreOk(d.score) || !['win','loss','draw'].includes(d.outcome) || (d.assisted!==undefined && typeof d.assisted!=='boolean') || !number(tick) || Object.keys(d).some(k=>!['type','mode_id','modeVersion','entryId','runId','resultId','score','outcome','assisted'].includes(k)))return record('invalid',id);
    const isCourt=d.mode_id==='windowball';
    if(isCourt && !d.score.every(n=>n>=0&&n<=5))return record('invalid',id);
    if(summary!==null && (!isCourt || !Number.isInteger(summary?.rally) || summary.rally<0 || summary.rally>2147483647 || typeof summary.bankShot!=='boolean' || Object.keys(summary).some(k=>!['rally','bankShot'].includes(k))))return record('invalid',id);
    const launch=active;
    const resultId='result-'+id;
    if(d.resultId!==resultId)return record('invalid',id);
    const priorRows=[...(recordGroups.get(id)?.values?.()||[])];
    const route=priorRows[0]?.route??sessionResultByRun.get(id)?.route??(launch?.runId===id?launch.route:null);
    if(recipe!==null&&(d.mode_id!=='portal-arcade'||d.assisted||route!=='standalone'||d.outcome!=='win'||
        !recipeOk(recipe)))return record('invalid',id);
    const facts=JSON.stringify([d.mode_id,d.modeVersion,d.entryId,id,resultId,d.score,d.outcome,!!d.assisted,route,summary?.rally??null,summary?.bankShot??null,tick,...extras(recipe)]);
    if(accepted.has(id))return record(accepted.get(id)===facts?'duplicate':'conflict',id);
    if(!launch || launch.epoch!==epoch || launch.modeId!==d.mode_id || launch.runId!==id || launch.entryId!==d.entryId)return record('stale',id);
    const currentGroup=recordGroups.get(id);if(currentGroup?.size)return record(currentGroup.size===1 && currentGroup.has(facts)?'duplicate':'conflict',id);
    if(isCourt && !legalCourt(d.score,d.outcome,tick,launch.route,launch.startTick))return record('invalid',id);
    const isStandalone=launch.route==='standalone';
    const result={v:1,modeId:d.mode_id,modeVersion:version,entryId:d.entryId,runId:id,resultId,outcome:d.outcome,reason:launch.variant==='circuit'?'circuit-match':'round-complete',score:[...d.score],assist:d.assisted?'assisted':'standard',qualifying:isStandalone&&d.outcome==='win'&&!d.assisted,tick,...(summary?{summary:{rally:summary.rally,bankShot:summary.bankShot}}:{})};
    const completedAt=Date.now();
    const localResult={...result,route:launch.route,assisted:!!d.assisted,completedAt};
    pageAccepted.set(id,facts);pageResults.push(localResult);if(pageResults.length>24)pageResults.shift();
    if(!isStandalone){
      sessionAccepted.set(id,facts);sessionResultByRun.set(id,localResult);active=null;record('accepted',id);derive(recordGroups);emitIfChanged();return 'accepted';
    }
    const badge=result.qualifying?[result.modeId]:[];
    const newCosmetics=modes.size===8 && badge.length && [...modes].every(m=>profile.badges.includes(m)||m===result.modeId)?['circuit-frame']:[];
    const patch={v:1,profileId:'local-profile',baseRevision:profile.revision,revision:profile.revision+1,result,addBadges:badge,addCosmetics:newCosmetics,tourSlot:null};
    const signature=facts;
    const row={v:2,epoch,route:launch.route,completedAt,patch,...(recipe?{recipe:{...recipe,cells:recipe.cells.slice()}}:{}),...(launch.variant?{courtStart:launch.startTick}:{}),summary:summary?{rally:summary.rally,bankShot:summary.bankShot}:null,signature};
    localPatches.set(signature,row);active=null;writes++;
    const groups=cloneGroups(recordGroups);addRecord(groups,row);
    const durable=commitRecord(row);
    if(durable)checkEpoch();
    // Even a missing readback can observe a different generation.
    if(epoch!==row.epoch){
      try{
        const key=patchKey(row);
        if(store.getItem(key)===JSON.stringify(row))store.removeItem(key);
      }catch{}
      return record('stale',id);
    }
    if(durable){addRecord(cachedRecords,row);durableWrites++}
    derive(groups);
    if(durable)localPatches.delete(signature);
    record('accepted',id);emitIfChanged();return 'accepted';
  }
  function reset() {
    const next=randomNonce(), marker={v:2,epoch:next,base:{...defaultProfile(),courtV1:{count:0,bank:false,rally:0,last:''}}};
    let durable=false;
    if(storageOk){try{const text=JSON.stringify(marker);store.setItem(resetKey,text);durable=store.getItem(resetKey)===text;if(!durable){storageOk=false;persistenceError=true}}catch{storageOk=false;persistenceError=true}}
    else persistenceError=true;
    // Reset is the page's result-session boundary too; keep pageNonce/counter so IDs never recycle.
    epoch=durable?next:'session-'+next;base=marker.base;localPatches.clear();sessionAccepted.clear();sessionResultByRun.clear();cachedRecords.clear();recordGroups.clear();accepted.clear();active=null;recent=null;clearPageGeneration();
    if(durable)retireOldRows(JSON.stringify(marker));
    derive();emitIfChanged(true);
    return durable;
  }
  function snapshot() {
    return JSON.parse(JSON.stringify({modeId:recent?.modeId??'camera-tag',modeVersion:version,activeRunId:active?.runId??null,entryId:active?.entryId??null,route:active?.route??null,resultCount:pageAccepted.size,acceptedRunIds:[...pageAccepted.keys()].slice(-32),results:pageResults,dispositions:log.slice(-32).map(r=>r.status),log:log.slice(-32).map(({status,runId,activeRunId})=>({status,runId,activeRunId})),profileWrites:writes,durableWrites,badges:profile.badges,cosmetics:profile.cosmetics,court,block,identityScope:storageOk?'profile':'page',history:profile.history||[],profileRevision:profile.revision,persistence:storageOk?'local':'session-only',persistenceError,epoch,earned:{...earned},journal}));
  }
  function subscribe(fn){if(typeof fn!=='function')throw new TypeError('listener must be a function');listeners.add(fn);return ()=>listeners.delete(fn)}
  return {begin,cancel,finish,snapshot,refresh,reset,subscribe,suspend,rejoin};
}
