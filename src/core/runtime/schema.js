/* Strict, dependency-free World Circuit v1 record validation and hashing. */
((root, factory) => {
  'use strict';
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) Object.defineProperty(root, 'WCFormat', { value: Object.freeze(api), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this, () => {
  'use strict';
  const modes = new Set(['portal-arcade','zoo-shift','game-mutation','camera-tag','world-anarchy',
    'windowball','perspective-break','director-cut']);
  const routes = new Set(['standalone','portal-guest','side-rally','practice']);
  const outcomes = new Set(['win','loss','draw']);
  const assists = new Set(['standard','assisted','scripted']);
  const ID = /^[a-z][a-z0-9-]{0,39}$/;
  const ENTRY = /^e-([0-9a-f]{32})-([1-9][0-9]{0,9})$/;
  const RUN = /^r-([0-9a-f]{32})-([1-9][0-9]{0,9})$/;
  const DIGEST = /^[0-9a-f]{64}$/;
  const MAX = 4294967295;
  const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
  const rec = x => x !== null && typeof x === 'object' && !Array.isArray(x);
  const validEntry = x => typeof x === 'string' && ENTRY.test(x) && Number(x.slice(x.lastIndexOf('-')+1)) <= MAX;
  const validRun = x => typeof x === 'string' && RUN.test(x) && Number(x.slice(x.lastIndexOf('-')+1)) <= MAX;
  const safeUInt = x => Number.isSafeInteger(x) && x >= 0 && x <= MAX;
  const safeInt = x => Number.isSafeInteger(x) && x >= -2147483648 && x <= 2147483647;
  const keys = (x, allowed, required, path, errors) => {
    if (!rec(x)) { errors.push({path,code:'type',message:'expected object'}); return false; }
    for (const k of Object.keys(x)) if (!allowed.includes(k) || k === '__proto__' || k === 'constructor')
      errors.push({path:path ? path+'.'+k : k,code:'extra-key',message:'unexpected key'});
    for (const k of required) if (!own(x,k)) errors.push({path:path ? path+'.'+k : k,code:'required',message:'missing key'});
    return true;
  };
  const val = (ok, path, code, message, errors) => { if (!ok) errors.push({path,code,message}); };
  const str = (x, max=160) => typeof x === 'string' && x.length <= max && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(x);
  function jsonData(x, depth=0, seen=new Set(), tokensOnly=true) {
    if (x === null || typeof x === 'boolean') return depth <= 32;
    if (typeof x === 'number') return Number.isSafeInteger(x) && depth <= 32;
    if (typeof x === 'string') return (tokensOnly ? /^[a-zA-Z0-9][a-zA-Z0-9._:-]{0,127}$/.test(x) : str(x,4096)) && depth <= 32;
    if (typeof x !== 'object' || depth > 32 || seen.has(x)) return false;
    if (!Array.isArray(x) && Object.getPrototypeOf(x) !== Object.prototype && Object.getPrototypeOf(x) !== null) return false;
    seen.add(x);
    let ok = true;
    if (Array.isArray(x)) ok = x.length <= 100000 && Object.keys(x).length === x.length && x.every((v,i)=>own(x,i)&&jsonData(v,depth+1,seen,tokensOnly));
    else ok = Object.keys(x).length <= 10000 && Object.keys(x).every(k=>k !== '__proto__' && k !== 'constructor' && /^[\x20-\x7e]{1,128}$/.test(k) && jsonData(x[k],depth+1,seen,tokensOnly));
    seen.delete(x); return ok;
  }
  function canonicalJSON(x) {
    if (!jsonData(x,0,new Set(),false)) throw new TypeError('value is not bounded canonical JSON data');
    const emit = v => {
      if (v === null || typeof v !== 'object') return JSON.stringify(v);
      if (Array.isArray(v)) return '['+v.map(emit).join(',')+']';
      return '{'+Object.keys(v).sort().map(k=>JSON.stringify(k)+':'+emit(v[k])).join(',')+'}';
    };
    return emit(x);
  }
  // Small synchronous SHA-256 implementation so browser and Node hashes match without dependencies.
  function sha256(text) {
    const K=[0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2];
    const bytes=typeof TextEncoder==='function'?Array.from(new TextEncoder().encode(text)):unescape(encodeURIComponent(text)).split('').map(c=>c.charCodeAt(0));
    const bitLen=bytes.length*8; bytes.push(0x80); while(bytes.length%64!==56)bytes.push(0);
    for(let i=7;i>=0;i--)bytes.push(i>=4?0:(bitLen>>>((i&3)*8))&255);
    const H=[0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19],w=new Array(64);
    const rr=(x,n)=>(x>>>n)|(x<<(32-n));
    for(let off=0;off<bytes.length;off+=64){
      for(let i=0;i<16;i++)w[i]=((bytes[off+i*4]<<24)|(bytes[off+i*4+1]<<16)|(bytes[off+i*4+2]<<8)|bytes[off+i*4+3])>>>0;
      for(let i=16;i<64;i++){const a=w[i-15],b=w[i-2],s0=rr(a,7)^rr(a,18)^(a>>>3),s1=rr(b,17)^rr(b,19)^(b>>>10);w[i]=(w[i-16]+s0+w[i-7]+s1)>>>0;}
      let [a,b,c,d,e,f,g,h]=H;
      for(let i=0;i<64;i++){const S1=rr(e,6)^rr(e,11)^rr(e,25),ch=(e&f)^(~e&g),t1=(h+S1+ch+K[i]+w[i])>>>0,S0=rr(a,2)^rr(a,13)^rr(a,22),maj=(a&b)^(a&c)^(b&c),t2=(S0+maj)>>>0;h=g;g=f;f=e;e=(d+t1)>>>0;d=c;c=b;b=a;a=(t1+t2)>>>0;}
      [a,b,c,d,e,f,g,h].forEach((v,i)=>H[i]=(H[i]+v)>>>0);
    }
    return H.map(v=>v.toString(16).padStart(8,'0')).join('');
  }
  const checksum = x => sha256(canonicalJSON(x));
  function validate(name, value, check) {
    const errors=[]; try { check(value,errors); } catch { errors.push({path:'',code:'invalid',message:'record validation failed'}); }
    return errors.length ? {ok:false,errors} : {ok:true,value};
  }
  function checkAttempt(x,e) {
    if(!keys(x,['v','modeId','modeVersion','entryId','runId','resultId','route','seed','attempt','frame','tick'],
      ['v','modeId','modeVersion','entryId','runId','resultId','route','seed','attempt','frame','tick'],'',e))return;
    val(x.v===1,'v','version','expected v1',e); val(modes.has(x.modeId),'modeId','enum','unknown mode',e);
    val(x.modeVersion==='v1','modeVersion','version','unsupported mode version',e); val(routes.has(x.route),'route','enum','unknown route',e);
    val(validEntry(x.entryId),'entryId','format','invalid entry ID',e);
    val(validRun(x.runId),'runId','format','invalid run ID',e);
    val(typeof x.resultId==='string'&&x.resultId==='result-'+x.runId,'resultId','identity','must equal result- plus runId',e);
    for(const k of ['seed','attempt','frame','tick'])val(safeUInt(x[k]),k,'range','expected unsigned 32-bit integer',e);
    val(x.attempt>0,'attempt','range','attempt starts at one',e); val(x.frame>0,'frame','range','frame starts at one',e);
    val(x.tick<=90000,'tick','range','attempt tick limit exceeded',e);
    val(!(x.route==='portal-guest'&&x.modeId!=='camera-tag')&&!(x.route==='side-rally'&&x.modeId!=='windowball'),'route','mode','route is not supported by this mode',e);
  }
  function checkResult(x,e) {
    if(!keys(x,['v','modeId','modeVersion','entryId','runId','resultId','outcome','reason','score','assist','qualifying','tick','summary'],
      ['v','modeId','modeVersion','entryId','runId','resultId','outcome','reason','score','assist','qualifying','tick'],'',e))return;
    checkAttempt({v:x.v,modeId:x.modeId,modeVersion:x.modeVersion,entryId:x.entryId,runId:x.runId,
      resultId:x.resultId,route:'standalone',seed:0,attempt:1,frame:1,tick:x.tick},e);
    val(outcomes.has(x.outcome),'outcome','enum','unknown outcome',e); val(typeof x.reason==='string'&&ID.test(x.reason),'reason','format','invalid reason ID',e);
    val(Array.isArray(x.score)&&x.score.length===2&&x.score.every(safeInt),'score','shape','expected two signed 32-bit integers',e);
    val(assists.has(x.assist),'assist','enum','unknown assist class',e); val(typeof x.qualifying==='boolean','qualifying','type','expected boolean',e);
    val(x.qualifying!==true||(x.outcome==='win'&&x.assist==='standard'),'qualifying','facts','only a standard win can qualify',e);
    if(x.summary!==undefined){val(x.modeId==='windowball','summary','mode','only Windowball has a summary',e);if(keys(x.summary,['rally','bankShot'],['rally','bankShot'],'summary',e)){val(safeUInt(x.summary.rally)&&x.summary.rally<=2147483647,'summary.rally','range','invalid rally',e);val(typeof x.summary.bankShot==='boolean','summary.bankShot','type','expected boolean',e);}}
  }
  function checkPatch(x,e) {
    if(!keys(x,['v','profileId','baseRevision','revision','result','addBadges','addCosmetics','tourSlot'],['v','profileId','baseRevision','revision','result','addBadges','addCosmetics','tourSlot'],'',e))return;
    val(x.v===1,'v','version','expected v1',e);val(typeof x.profileId==='string'&&ID.test(x.profileId),'profileId','format','invalid profile ID',e);
    val(safeUInt(x.baseRevision)&&x.baseRevision<MAX,'baseRevision','range','invalid base revision',e);val(safeUInt(x.revision)&&x.revision===x.baseRevision+1,'revision','sequence','must be baseRevision + 1',e);
    checkResult(x.result,e);val(Array.isArray(x.addBadges)&&x.addBadges.every(m=>modes.has(m))&&new Set(x.addBadges).size===x.addBadges.length&&x.addBadges.every((m,i)=>i===0||x.addBadges[i-1]<m),'addBadges','shape','expected unique sorted mode IDs',e);
    val(x.result?.qualifying===(x.result?.outcome==='win'&&x.result?.assist==='standard'),'result.qualifying','facts','SavePatch must qualify exactly an unassisted win',e);
    val(Array.isArray(x.addCosmetics)&&x.addCosmetics.every(i=>typeof i==='string'&&ID.test(i))&&new Set(x.addCosmetics).size===x.addCosmetics.length&&x.addCosmetics.every((i,n)=>n===0||x.addCosmetics[n-1]<i),'addCosmetics','shape','expected unique sorted IDs',e);
    val(x.tourSlot===null||modes.has(x.tourSlot),'tourSlot','enum','expected mode ID or null',e);
  }
  function checkTarget(t,e,path) {
    if(!keys(t,['kind','selector','path'],['kind'],path,e))return;
    if(t.kind==='selector'){val(Object.keys(t).length===2&&typeof t.selector==='string'&&(/^(#[A-Za-z][A-Za-z0-9_-]{0,63}|\.[A-Za-z][A-Za-z0-9_-]{0,63}|\[data-wc="[a-z][a-z0-9-]{0,39}"\]|(button|input|select|textarea)#[A-Za-z][A-Za-z0-9_-]{0,63})$/).test(t.selector),path,'selector','selector is outside the normalized grammar',e);}
    else if(t.kind==='path'){val(Object.keys(t).length===2&&Array.isArray(t.path)&&t.path.length>0&&t.path.length<=32&&t.path.every(n=>safeUInt(n)&&n<=65535),path,'path','expected 1..32 child indexes in 0..65535',e);}
    else val(false,path+'.kind','enum','unknown target kind',e);
  }
  function checkInput(x,e) {
    if(!keys(x,['tick','seq','frame','seat','target','action'],['tick','seq','frame','seat','action'],'',e))return;
    for(const k of ['tick','seq','frame'])val(safeUInt(x[k]),k,'range','expected unsigned integer',e);
    val(x.tick<=90000,'tick','range','tick outside replay limit',e);val(x.seq>=1&&x.seq<=10000,'seq','range','sequence outside replay limit',e);val(x.frame>=1,'frame','range','frame starts at one',e);val(x.seat===0||x.seat===1,'seat','range','seat must be 0 or 1',e);
    if(x.target!==undefined)checkTarget(x.target,e,'target');
    if(!keys(x.action,['type','control','checked','value','choice','poll','option','game','code','key','pointerId','button','buttons','x','y'],['type'],'action',e))return;
    const a=x.action; const targetRequired=['click','check','select','range','menu'].includes(a.type)||['move','down','up','pointerclick'].includes(a.type);
    val(!targetRequired||x.target!==undefined,'target','required','this action requires a target',e);
    if(['guest','restart','return'].includes(a.type))val(x.seat===0,'seat','route','only seat zero can route',e);
    if(a.type==='axis')val(Object.keys(a).length===4&&['move','view'].includes(a.control)&&Number.isInteger(a.x)&&a.x>=-127&&a.x<=127&&Number.isInteger(a.y)&&a.y>=-127&&a.y<=127,'action','axis','invalid quantized axis',e);
    else if(a.type==='press')val(Object.keys(a).length===2&&['primary','secondary','up','down','left','right'].includes(a.control),'action','press','invalid control press',e);
    else if(a.type==='choose')val(Object.keys(a).length===2&&typeof a.choice==='string'&&ID.test(a.choice),'action','choice','invalid choice ID',e);
    else if(a.type==='vote')val(Object.keys(a).length===3&&typeof a.poll==='string'&&ID.test(a.poll)&&typeof a.option==='string'&&ID.test(a.option),'action','vote','invalid vote IDs',e);
    else if(a.type==='guest')val(Object.keys(a).length===2&&['G04','G06'].includes(a.game)&&x.seat===0,'action','guest','invalid guest route',e);
    else if(a.type==='restart'||a.type==='return')val(Object.keys(a).length===1&&x.seat===0,'action','route','route action is seat-zero only',e);
    else if(a.type==='click')val(Object.keys(a).length===1,'action','shape','click takes no fields',e);
    else if(a.type==='check')val(Object.keys(a).length===2&&typeof a.checked==='boolean','action','shape','check requires Boolean checked',e);
    else if(a.type==='select')val(Object.keys(a).length===2&&typeof a.value==='string'&&a.value.length<=96&&(a.value===''||/^-?[0-9]{1,10}$/.test(a.value)||ID.test(a.value)),'action','shape','select requires an empty, numeric or catalog option value',e);
    else if(a.type==='range')val(Object.keys(a).length===2&&safeInt(a.value),'action','shape','range requires signed integer value',e);
    else if(a.type==='menu')val(Object.keys(a).length===2&&((typeof a.value==='string'&&ID.test(a.value))||safeInt(a.value)),'action','menu','menu input must be a catalog token or safe integer',e);
    else if(a.type==='keydown'||a.type==='keyup')val(Object.keys(a).length===3&&/^(Key[A-Z]|Digit[0-9]|Arrow(Up|Down|Left|Right)|Enter|Escape|Space|Tab|Backspace|Comma|Period|ShiftLeft|ShiftRight|ControlLeft|ControlRight)$/.test(a.code)&&typeof a.key==='string'&&a.key.length<=16&&!/[<>\u0000-\u001f\u007f]/.test(a.key),'action','key','invalid normalized keyboard event',e);
    else if(['move','down','up','pointerclick'].includes(a.type))val(Object.keys(a).length===6&&safeUInt(a.pointerId)&&a.pointerId<=15&&[0,1,2,3,4].includes(a.button)&&safeUInt(a.buttons)&&a.buttons<=31&&safeUInt(a.x)&&a.x<=65535&&safeUInt(a.y)&&a.y<=65535,'action','pointer','invalid normalized pointer event',e);
    else val(false,'action.type','enum','unknown action type',e);
  }
  function checkEvent(x,e) {
    if(!keys(x,['tick','order','frame','body'],['tick','order','frame','body'],'',e))return;
    for(const k of ['tick','order','frame'])val(safeUInt(x[k]),k,'range','expected unsigned integer',e);val(x.frame>=1,'frame','range','frame starts at one',e);val(x.order>=1&&x.order<=100000,'order','range','event order starts at one',e);
    if(!rec(x.body)||typeof x.body.type!=='string'){val(false,'body','type','expected event body',e);return;}
    const b=x.body;
    const shapes={
      decision:[['type','seat','choice'],['type','seat','choice']],
      recipe:[['type','toy','block','cells'],['type','toy','block','cells']],
      contribution:[['type','seat','delta'],['type','seat','delta']],
      opened:[['type','caller','game'],['type','caller','game']],returned:[['type','resume'],['type','resume']],restarted:[['type','prior'],['type','prior']],abandoned:[['type','reason'],['type','reason']],score:[['type','seat','delta'],['type','seat','delta']],pollClosed:[['type','poll','winner','applyTick'],['type','poll','winner','applyTick']],crossed:[['type','ballId','from','gate'],['type','ballId','from','gate']],mimicked:[['type','step','assisted'],['type','step','assisted']],finished:[['type','resultId','outcome'],['type','resultId','outcome']],badge:[['type','id'],['type','id']]};
    const s=Object.hasOwn(shapes,b.type)?shapes[b.type]:null;if(!s){val(false,'body.type','enum','unknown event type',e);return;}keys(b,s[0],s[1],'body',e);
    if(b.type==='opened')val(safeUInt(b.caller)&&typeof b.game==='string'&&/^(G0[1-8])$/.test(b.game),'body','opened','invalid caller or game',e);
    if(b.type==='returned')val(b.resume===null||safeUInt(b.resume),'body.resume','range','invalid resume frame',e);
    if(b.type==='restarted')val(safeUInt(b.prior)&&b.prior>=1,'body.prior','range','invalid prior frame',e);
    if(b.type==='abandoned'||b.type==='badge')val(typeof b.id==='string'&&ID.test(b.id)||b.type==='abandoned'&&typeof b.reason==='string'&&ID.test(b.reason),'body','format','invalid event ID',e);
    if(b.type==='decision'){
      const plain=['vote-open','solo-a','solo-b','solo-pass','solo-continue','table-open','table-cancel','table-confirm'];
      const token=typeof b.choice==='string'&&b.choice.match(/^table-(?:pass-([01])|vote-([01])-[a-z][a-z0-9-]{0,20})$/);
      val((b.seat===0&&plain.includes(b.choice))||(!!token&&Number(token[1]??token[2])===b.seat),
        'body','decision','invalid local ballot decision');
    }
    if(b.type==='recipe'){
      const types=['spring','blink','turn','sponge'];
      val(safeUInt(b.toy)&&b.toy<types.length&&b.block===types[b.toy],'body','recipe','mismatched toy and block',e);
      val(Array.isArray(b.cells)&&b.cells.length>0&&b.cells.length<=4&&
          Array.from(b.cells).every((x,i)=>safeUInt(x)&&x<36&&(!i||x>b.cells[i-1])),
          'body.cells','recipe','expected one to four sorted distinct yard cells',e);
    }
    if(b.type==='score'||b.type==='contribution')val((b.seat===0||b.seat===1)&&safeInt(b.delta),'body','score','invalid score event',e);
    if(b.type==='pollClosed')val(typeof b.poll==='string'&&ID.test(b.poll)&&(b.winner===null||typeof b.winner==='string'&&ID.test(b.winner))&&safeUInt(b.applyTick),'body','poll','invalid poll event',e);
    if(b.type==='crossed')val([b.ballId,b.from,b.gate].every(i=>typeof i==='string'&&ID.test(i)),'body','crossed','invalid crossing IDs',e);
    if(b.type==='mimicked')val(safeUInt(b.step)&&typeof b.assisted==='boolean','body','mimicked','invalid mimic event',e);
    if(b.type==='finished')val(typeof b.resultId==='string'&&RUN.test(b.resultId.slice(7))&&b.resultId==='result-'+b.resultId.slice(7)&&outcomes.has(b.outcome),'body','finished','invalid finished event',e);
  }
  function checkReplay(x,e) {
    if(!keys(x,['v','pins','attempt','setup','inputs','events','results','checkpoints','endTick','checksum'],['v','pins','attempt','setup','inputs','events','results','checkpoints','endTick','checksum'],'',e))return;
    val(x.v===1,'v','version','expected replay v1',e);
    if(keys(x.pins,['v','build','rulesDigest','modeId','modeVersion','hz','rng'],['v','build','rulesDigest','modeId','modeVersion','hz','rng'],'pins',e)){
      const p=x.pins;val(p.v===1&&p.hz===60&&p.rng==='lcg32-v1','pins','version','unsupported replay pin',e);val(typeof p.build==='string'&&ID.test(p.build),'pins.build','format','invalid build pin',e);val(typeof p.rulesDigest==='string'&&DIGEST.test(p.rulesDigest),'pins.rulesDigest','format','invalid rules digest',e);val(modes.has(p.modeId)&&p.modeVersion==='v1','pins.mode','version','invalid mode pin',e);
    }
    checkAttempt(x.attempt,e);val(x.pins?.modeId===x.attempt?.modeId&&x.pins?.modeVersion===x.attempt?.modeVersion,'attempt','pin','attempt does not match mode pin',e);
    val(jsonData(x.setup),'setup','data','setup must be bounded JSON data',e);val(safeUInt(x.endTick)&&x.endTick>=1&&x.endTick<=90000,'endTick','range','invalid replay end tick',e);
    val(Array.isArray(x.inputs)&&x.inputs.length<=10000,'inputs','limit','expected at most 10000 actions',e);
    if(Array.isArray(x.inputs)){let seq=1,lastTick=0,lastSeat=0;for(let i=0;i<x.inputs.length;i++){const a=x.inputs[i];checkInput(a,e);val(a?.seq===seq,'inputs['+i+'].seq','sequence','seq must be consecutive and start at one',e);val(safeUInt(a?.tick)&&a.tick>=lastTick&&a.tick<=x.endTick,'inputs['+i+'].tick','order','ticks must be ordered and within replay',e);if(a?.tick!==lastTick)lastSeat=0;val(a?.seat>=lastSeat,'inputs['+i+'].seat','order','same-tick inputs must be ordered by seat',e);if(safeUInt(a?.tick))lastTick=a.tick;if(a?.seat===0||a?.seat===1)lastSeat=a.seat;seq++;}
      for(let i=0;i<x.inputs.length;i++){const a=x.inputs[i];if(['guest','restart','return'].includes(a?.action?.type))val(x.inputs.filter(b=>b?.tick===a.tick).length===1,'inputs['+i+']','route-batch','route tick must contain exactly one action',e);}}
    val(Array.isArray(x.events)&&x.events.length<=100000,'events','limit','invalid event list',e);
    if(Array.isArray(x.events)){let prevTick=-1,order=0;for(let i=0;i<x.events.length;i++){const a=x.events[i];checkEvent(a,e);if(a?.tick!==prevTick){prevTick=a?.tick;order=1;}else order++;val(a?.order===order,'events['+i+'].order','sequence','event order must be consecutive per tick',e);val(safeUInt(a?.tick)&&a.tick<=x.endTick,'events['+i+'].tick','range','event tick exceeds replay',e);}}
    val(Array.isArray(x.results)&&x.results.length<=10000,'results','limit','invalid result list',e);
    const resultRuns=new Set();if(Array.isArray(x.results))x.results.forEach((r,i)=>{checkResult(r,e);val(!resultRuns.has(r?.runId),'results['+i+'].runId','duplicate','run has multiple results',e);resultRuns.add(r?.runId);val(r?.modeId===x.attempt?.modeId&&r?.modeVersion===x.attempt?.modeVersion&&r?.entryId===x.attempt?.entryId,'results['+i+']','identity','result does not belong to replay entry/mode',e);val(r?.tick<=x.endTick,'results['+i+'].tick','range','result exceeds replay',e);});
    if(Array.isArray(x.results)&&Array.isArray(x.events)){
      const finishes=x.events.filter(ev=>ev?.body?.type==='finished');
      for(let i=0;i<finishes.length;i++){
        const ev=finishes[i], matches=x.results.filter(r=>r?.resultId===ev.body.resultId);
        val(matches.length===1,'events','terminal-identity','each finished event must match exactly one result',e);
        if(matches.length===1)val(matches[0].outcome===ev.body.outcome&&matches[0].tick===ev.tick,'events','terminal-facts','finished event and result facts must match',e);
      }
      for(let i=0;i<x.results.length;i++)val(finishes.filter(ev=>ev.body.resultId===x.results[i]?.resultId).length===1,'results['+i+']','terminal-event','each result must have one finished event',e);
    }
    val(Array.isArray(x.checkpoints)&&x.checkpoints.length>0&&x.checkpoints.length<=400,'checkpoints','limit','expected initial and periodic checkpoints',e);
    if(Array.isArray(x.checkpoints)){let prev=-1;x.checkpoints.forEach((c,i)=>{const p='checkpoints['+i+']';if(keys(c,['tick','frame','state','eventOffset','stateChecksum','eventChecksum'],['tick','frame','state','eventOffset','stateChecksum','eventChecksum'],p,e)){val(safeUInt(c.tick)&&c.tick>prev&&c.tick<=x.endTick,p+'.tick','order','checkpoint ticks must increase',e);prev=c.tick;val(safeUInt(c.frame)&&c.frame>=1,p+'.frame','range','invalid frame',e);val(jsonData(c.state),p+'.state','data','checkpoint must be bounded JSON',e);val(safeUInt(c.eventOffset)&&c.eventOffset<=x.events?.length,p+'.eventOffset','range','invalid event offset',e);val(typeof c.stateChecksum==='string'&&DIGEST.test(c.stateChecksum)&&checksum(c.state)===c.stateChecksum,p+'.stateChecksum','checksum','state checksum mismatch',e);val(typeof c.eventChecksum==='string'&&DIGEST.test(c.eventChecksum)&&checksum((x.events||[]).slice(0,c.eventOffset))===c.eventChecksum,p+'.eventChecksum','checksum','event checksum mismatch',e);if(safeUInt(c.eventOffset)&&Array.isArray(x.events)){val(x.events.slice(0,c.eventOffset).every(ev=>safeUInt(ev?.tick)&&ev.tick<=c.tick),p+'.eventOffset','tick','checkpoint prefix includes a future event',e);val(x.events.slice(c.eventOffset).every(ev=>safeUInt(ev?.tick)&&ev.tick>c.tick),p+'.eventOffset','tick','checkpoint suffix includes a past event',e);}}});val(x.checkpoints[0]?.tick===0,'checkpoints[0].tick','initial','first checkpoint must be tick zero',e);}
    val(typeof x.checksum==='string'&&DIGEST.test(x.checksum),'checksum','format','invalid replay checksum',e);
    if(typeof x.checksum==='string'&&DIGEST.test(x.checksum)){const copy={...x};delete copy.checksum;val(checksum(copy)===x.checksum,'checksum','mismatch','replay checksum mismatch',e);}
  }
  function legacyKey(prefix, value) { return prefix+'-'+sha256(String(value)).slice(0,32)+'-1'; }
  function contextOK(c){return rec(c)&&Object.keys(c).every(k=>k==='route'||k==='tick')&&
    (c.route===undefined||routes.has(c.route))&&(c.tick===undefined||safeUInt(c.tick)&&c.tick<=90000);}
  function resultFor(x, context={}){
    if(!contextOK(context))return null;
    if(!rec(x)||x.type!=='ndwc:finish'||x.modeVersion!=='v1'||!modes.has(x.mode_id)||
       typeof x.entryId!=='string'||!/^e[1-9][0-9]{0,9}$/.test(x.entryId)||Number(x.entryId.slice(1))>MAX||
       typeof x.runId!=='string'||!/^r[1-9][0-9]{0,9}$/.test(x.runId)||Number(x.runId.slice(1))>MAX||
       x.resultId!=='result-'+x.runId||Object.keys(x).some(k=>!['type','mode_id','modeVersion','entryId','runId','resultId','score','outcome','assisted','summary'].includes(k)))return null;
    const entryId=legacyKey('e',x.entryId),runId=legacyKey('r',x.runId);
    const route=context.route??x.route;
    if(route==='portal-guest'&&x.mode_id!=='camera-tag'||route==='side-rally'&&x.mode_id!=='windowball')return null;
    const result={v:1,modeId:x.mode_id,modeVersion:'v1',entryId,runId,resultId:'result-'+runId,
      outcome:x.outcome,reason:'round-complete',score:x.score,assist:x.assisted===true?'assisted':'standard',
      qualifying:route==='standalone'&&x.outcome==='win'&&x.assisted!==true,tick:safeUInt(context.tick)?context.tick:0};
    if(x.summary!==undefined){if(x.mode_id!=='windowball'||!rec(x.summary)||Object.keys(x.summary).some(k=>!['rally','bankShot'].includes(k))||
        !safeUInt(x.summary.rally)||x.summary.rally>2147483647||typeof x.summary.bankShot!=='boolean')return null;
      result.summary={rally:x.summary.rally,bankShot:x.summary.bankShot};}
    return validate('result',result,checkResult).ok?result:null;
  }
  function bridgeFor(x, context={}){
    if(!rec(x)||!contextOK(context))return null;
    if(x.type==='ndwc:finish'){
      const result=resultFor(x,context);return result?{kind:'camera-finish',result}:null;
    }
    if(x.type!=='ndwc:attempt'||!modes.has(x.mode_id)||x.modeVersion!=='v1'||!safeUInt(x.visit)||x.visit<1||
       !safeUInt(x.attempt)||x.attempt<1||!['begin','abandon','finish'].includes(x.action)||
       Object.keys(x).some(k=>!['type','mode_id','modeVersion','visit','attempt','action','variant','result','summary'].includes(k)))return null;
    const row={kind:'attempt',modeId:x.mode_id,modeVersion:'v1',visit:x.visit,attempt:x.attempt,action:x.action};
    if(Object.hasOwn(x,'variant')){
      if(x.mode_id!=='windowball'||x.action!=='begin'||x.variant!=='circuit')return null;
      row.variant=x.variant;
    }
    if(x.action==='finish'){
      if(!rec(x.result)||Object.keys(x.result).some(k=>!['outcome','score','assisted'].includes(k))||
         !outcomes.has(x.result.outcome)||!Array.isArray(x.result.score)||x.result.score.length!==2||!x.result.score.every(safeInt)||typeof x.result.assisted!=='boolean')return null;
      row.result={outcome:x.result.outcome,score:x.result.score.slice(),assisted:x.result.assisted};
      if(x.summary!==undefined){if(x.mode_id!=='windowball'||!rec(x.summary)||Object.keys(x.summary).some(k=>!['rally','bankShot'].includes(k))||!safeUInt(x.summary.rally)||x.summary.rally>2147483647||typeof x.summary.bankShot!=='boolean')return null;row.summary={rally:x.summary.rally,bankShot:x.summary.bankShot};}
    }else if(x.result!==undefined||x.summary!==undefined)return null;
    return row;
  }
  function checkLegacyBridge(x,e){if(!bridgeFor(x))val(false,'','legacy-wire','invalid WCBridge or Camera Tag v1 envelope',e);}
  const api={
    validateAttempt:v=>validate('attempt',v,checkAttempt), validateResult:v=>validate('result',v,checkResult),
    validateSavePatch:v=>validate('save patch',v,checkPatch), validateInputAction:v=>validate('input action',v,checkInput),
    validateGameEvent:v=>validate('game event',v,checkEvent), validateReplayRecord:v=>validate('replay record',v,checkReplay),
    validateLegacyBridge:v=>validate('legacy bridge',v,checkLegacyBridge),
    assertAttempt(v){const r=this.validateAttempt(v);if(!r.ok)throw new TypeError('Invalid Attempt: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    assertResult(v){const r=this.validateResult(v);if(!r.ok)throw new TypeError('Invalid Result: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    assertSavePatch(v){const r=this.validateSavePatch(v);if(!r.ok)throw new TypeError('Invalid SavePatch: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    assertInputAction(v){const r=this.validateInputAction(v);if(!r.ok)throw new TypeError('Invalid InputAction: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    assertGameEvent(v){const r=this.validateGameEvent(v);if(!r.ok)throw new TypeError('Invalid GameEvent: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    assertReplayRecord(v){const r=this.validateReplayRecord(v);if(!r.ok)throw new TypeError('Invalid ReplayRecord: '+r.errors.map(x=>x.path+': '+x.code).join(', '));},
    canonicalJSON,checksum,normalizeLegacyResult:resultFor,normalizeLegacyBridge:bridgeFor
  };
  return api;
});
