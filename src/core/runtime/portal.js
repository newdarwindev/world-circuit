/* Bound inside the Portal module. Only a finite game recipe enters a replay. */
function recordDraft(){
  const q=parse($('prompt').value);
  const token=q.id<0?'cabinet-other':q.id===4?'cabinet-guest':
    ['cabinet',q.id,q.seed,Number(q.alt),Number(q.slow)].join('-');
  WCGame.record({type:'choose',choice:token});
  draft('',true,q);
}
function returnGuest(reward){
  if(!wcSuspended)return;
  WCGame.record({type:'choose',choice:reward==='one-block'?'return-block':'return-home'});
  WCGame.event({type:'returned',resume:1});
  restorePortal({source:parent,data:{type:'ndwc:resume',reward}});
}
WCGame.choices(token=>{
  if(token==='return-block'||token==='return-home'){
    if(!wcSuspended)throw Error('Portal not suspended');
    return returnGuest(token==='return-block'?'one-block':'none');
  }
  if(token==='cabinet-other')return draft('',true,{id:-1});
  if(token==='cabinet-guest')return draft('',true,{id:4});
  const match=/^cabinet-([0-3])-(\d{1,5})-([01])-([01])$/.exec(token);
  if(!match||Number(match[2])>65521)throw Error('Invalid cabinet recipe');
  const id=Number(match[1]), seed=Number(match[2]), alt=match[3]==='1', slow=match[4]==='1';
  const seconds=slow&&id!==2?40:[20,20,0,25][id];
  draft('',true,Object.freeze({id,alt,seed,seconds,slow}));
});
