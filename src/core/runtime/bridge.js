/* Inside the sandbox. No storage, timers, scoring or machine information. */
(() => {
  'use strict';
  const visit=/*WC_VISIT*/null;
  if(!visit || parent===window)return;
  let attempt=0, open=false, summary=null;
  let assigned=null;
  addEventListener('message',e=>{
    const d=e.data;
    if(e.source===parent && d?.type==='wc:identity' && d.serial===visit.serial && d.attempt===attempt && open)assigned=d.runId;
  });
  const post=(action,fields={})=>WCGame.send({
    type:'ndwc:attempt',mode_id:visit.modeId,modeVersion:visit.modeVersion,
    visit:visit.serial,attempt,action,...fields
  },'*');
  const bridge={
    get runId(){return assigned},
    begin(options){
      if(options!==undefined&&(visit.modeId!=='windowball'||options?.variant!=='circuit'||
            Object.keys(options).length!==1))return;
      assigned=null;
      attempt++;
      open=true;
      summary=null;
      post('begin',options?{variant:'circuit'}:{});
    },
    abandon(){
      if(!open)return;
      open=false;summary=null;
      post('abandon');
    },
    finish(result){
      if(!open)return;
      if(!result || !['win','loss','draw'].includes(result.outcome) ||
          typeof result.assisted!=='boolean' || !Array.isArray(result.score) ||
          result.score.length!==2 || ![0,1].every(i=>Number.isInteger(result.score[i]) &&
          result.score[i]>=-2147483648 && result.score[i]<=2147483647) ||
          Object.keys(result).some(k=>!['outcome','assisted','score'].includes(k)))return;
      open=false;
      post('finish',summary?{result,summary}:{result});
      summary=null;
    }
  };
  if(visit.modeId==='windowball')bridge.matchStats=value=>{
    if(!open || summary!==null || !Number.isInteger(value?.rally) || value.rally<0 ||
        value.rally>2147483647 || typeof value.bankShot!=='boolean')return;
    summary={rally:value.rally,bankShot:value.bankShot};
  };
  Object.defineProperty(window,'WCBridge',{value:Object.freeze(bridge)});
})();
