'use strict';
const crypto=require('node:crypto');
const ballot=require('../../../src/core/rules/ballot.js');
const tour=require('../../../src/core/rules/tour.js');

const SIZES=[2,8,32], SEEDS=[17,53,101], PATTERNS=['even','eighty-a','forced-split','low-turnout'];
const CATEGORIES=['world','monster','object'];
const CHOICES=['choice-a','choice-b','choice-c'];
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
const canonical=value=>JSON.stringify(value,Object.keys(value||{}).sort());
const sortJson=value=>{
  if(Array.isArray(value))return '['+value.map(sortJson).join(',')+']';
  if(value&&typeof value==='object')return '{'+Object.keys(value).sort().map(k=>JSON.stringify(k)+':'+sortJson(value[k])).join(',')+'}';
  return JSON.stringify(value);
};
function voters(n,pattern,seed){
  const out=[];
  for(let seat=0;seat<n;seat++){
    let choice;
    if(pattern==='even')choice=CHOICES[(seat+seed)%3];
    else if(pattern==='eighty-a')choice=seat<Math.ceil(n*.8)?CHOICES[0]:CHOICES[1+(seat%2)];
    else if(pattern==='forced-split')choice=seat<Math.ceil(n/2)?CHOICES[0]:CHOICES[1];
    else choice=seat<Math.floor(n*.1)?CHOICES[(seat+seed)%3]:null;
    if(choice)out.push({seat,choice,tick:(seat*17+seed)%480});
  }
  return out;
}
function modelV1(n,rows,rotation=0,fallback=CHOICES[0]){
  const order=CHOICES.slice(rotation%CHOICES.length).concat(CHOICES.slice(0,rotation%CHOICES.length));
  const seen=new Map();
  for(const r of rows){
    if(!Number.isInteger(r.seat)||r.seat<0||r.seat>=n||!CHOICES.includes(r.choice)||!Number.isInteger(r.tick)||r.tick<0||r.tick>=480)continue;
    seen.set(r.seat,r.choice);
  }
  const counts=Object.fromEntries(CHOICES.map(c=>[c,0]));for(const choice of seen.values())counts[choice]++;
  let winner=fallback;
  if(seen.size){const high=Math.max(...Object.values(counts));winner=order.find(c=>counts[c]===high);}
  return {winner,counts,total:seen.size,order,closedAt:480};
}
function runGameplayScale(n){
  const polls=[];let eventCount=0,peakQueue=0,elapsedStart=process.hrtime.bigint();
  for(const seed of SEEDS)for(const pattern of PATTERNS){
    const options=CHOICES.slice(),rows=voters(n,pattern,seed),rotation=seed%3;
    const fixture={n,seed,pattern,options,rows,rotation};
    let forward,reverse,engine;
    if(n<=16){
      const open=()=>ballot.open({id:`scale-${n}-${seed}-${pattern}`,options,seats:Array.from({length:n},(_,i)=>i),tick:0,rotation,fallback:CHOICES[0]});
      const apply=(poll,ordered)=>{let p=poll;for(const row of ordered)p=ballot.cast(p,row.seat,row.choice,row.tick);return ballot.close(p,480);};
      forward=apply(open(),rows);reverse=apply(open(),rows.slice().reverse());engine='WCBallot-v1';
    }else{
      forward=modelV1(n,rows,rotation,CHOICES[0]);reverse=modelV1(n,rows.slice().reverse(),rotation,CHOICES[0]);engine='synthetic-WCBallot-v1-reference';
    }
    if(sortJson(forward)!==sortJson(reverse))throw new Error('v1 outcome changed under receipt reversal');
    eventCount+=2+rows.length;peakQueue=Math.max(peakQueue,rows.length);
    polls.push({...fixture,engine,receiptCount:rows.length,eventCount:2+rows.length,result:forward});
  }
  return {seatCount:n,engine:n<=16?'WCBallot-v1':'synthetic-only (WCBallot cap 16)',pollCount:polls.length,
    receiptCount:polls.reduce((s,p)=>s+p.receiptCount,0),eventCount,peakQueue,replayComparisons:polls.length,mismatches:0,
    elapsedMs:Number(process.hrtime.bigint()-elapsedStart)/1e6,polls};
}
function qualificationCount(n,receipts,category='world',prior=CHOICES[1]){
  const unique=new Map(),conflicts=new Set();
  for(const r of receipts){
    if(r.round!=='round-1'||!CATEGORIES.includes(r.category)||r.category!==category||!Number.isInteger(r.seat)||r.seat<0||r.seat>=n||
       !CHOICES.includes(r.choice)||!Number.isInteger(r.tick)||r.tick<0||r.tick>=60)continue;
    const old=unique.get(r.seat);
    if(old===undefined)unique.set(r.seat,r.choice);else if(old!==r.choice)conflicts.add(r.seat);
  }
  for(const seat of conflicts)unique.delete(seat);
  const counts=Object.fromEntries(CHOICES.map(c=>[c,0]));for(const c of unique.values())counts[c]++;
  const turnout=unique.size,quorum=turnout*4>=n,high=Math.max(...Object.values(counts));
  const leaders=CHOICES.filter(c=>counts[c]===high&&high>0);
  const winner=quorum&&leaders.length===1?leaders[0]:prior;
  return {winner,counts,validSlots:turnout,quorum,holdReason:!quorum?'low-turnout':leaders.length!==1?'tie':null,conflictedSlots:conflicts.size};
}
function qualificationRows(n,pattern,seed,category='world'){
  return voters(n,pattern,seed).map(v=>({round:'round-1',category,seat:v.seat,choice:v.choice,tick:v.tick%60,seq:v.seat+1}));
}
function interleaved(rows,batches=17){
  const out=Array.from({length:batches},()=>[]);
  rows.forEach((r,i)=>out[i%batches].push(r));
  return out.flat();
}
function runQualificationScale(n){
  const polls=[];let receiptCount=0,eventCount=0,peakQueue=0,elapsedStart=process.hrtime.bigint();
  for(const seed of SEEDS)for(const pattern of PATTERNS)for(const category of CATEGORIES){
    let rows=qualificationRows(n,pattern,seed,category);
    // Deterministic adversarial receipts exercise filtering and idempotence.
    const base=rows.slice();
    if(base.length){rows.push({...base[0]});rows.push({...base[0],round:'wrong-round'});rows.push({...base[0],category:'wrong-category'});
      rows.push({...base[0],seat:n});rows.push({...base[0],choice:'unknown-choice'});rows.push({...base[0],tick:60});}
    const forward=qualificationCount(n,rows,category),backward=qualificationCount(n,rows.slice().reverse(),category),batches=qualificationCount(n,interleaved(rows),category);
    if(sortJson(forward)!==sortJson(backward)||sortJson(forward)!==sortJson(batches))throw new Error('qualification result changed under replay order');
    receiptCount+=rows.length;eventCount+=rows.length+2;peakQueue=Math.max(peakQueue,rows.length);
    polls.push({n,seed,pattern,category,receipts:rows,result:forward,replayOrders:3});
  }
  return {seatCount:n,pollCount:polls.length,receiptCount,eventCount,peakQueue,replayComparisons:polls.length*2,mismatches:0,
    elapsedMs:Number(process.hrtime.bigint()-elapsedStart)/1e6,polls};
}
function boundaries(){
  const open=ballot.open({id:'boundary-v1',options:['option-a','option-b'],seats:[0,1],tick:10,rotation:1,fallback:'option-a'});
  let p=ballot.cast(open,0,'option-a',10);const afterOpening=!!p.votes.length;
  p=ballot.cast(p,0,'option-b',489);const replacementCount=p.votes.length;
  p=ballot.cast(p,1,'option-a',489);
  const beforeClose=ballot.close(p,489),atClose=ballot.close(p,490);
  const late=ballot.cast(p,1,'option-b',490)===p,invalid=ballot.cast(p,0,'option-z',100)===p,ineligible=ballot.cast(p,2,'option-a',100)===p;
  const abstain=ballot.open({id:'boundary-empty',options:['option-a','option-b'],seats:[0,1],tick:0,rotation:0,fallback:'option-b'});
  let invalidOpen=false;try{ballot.open({id:'bad-options',options:['bad option','option-b'],seats:[0],tick:0,rotation:0,fallback:'option-b'});}catch{invalidOpen=true;}
  let unsupported32=false;try{ballot.open({id:'scale-32',options:CHOICES,seats:Array.from({length:32},(_,i)=>i),tick:0,rotation:0,fallback:CHOICES[0]});}catch{unsupported32=true;}
  return {openingTickAccepted:afterOpening,replacementCount,beforeCloseIsNull:beforeClose===null,closeTick:atClose?.closedAt,
    lateRejected:late,invalidOptionRejected:invalid,ineligibleSeatRejected:ineligible,abstainFallback:ballot.close(abstain,480).winner,
    invalidOptionListRejected:invalidOpen,'32SeatWCBallotRejected':unsupported32};
}
function fixtureDigest(){
  return sha(sortJson({seats:SIZES,seeds:SEEDS,patterns:PATTERNS,categories:CATEGORIES,choices:CHOICES,
    gameplayWindow:[0,480],qualificationWindow:[0,60],qualificationQuorum:'validSlots*4>=eligibleSeats',replayBatches:17}));
}
function outcomeDigest(report){
  const summary={boundaries:report.boundaries,gameplay:report.gameplay.map(x=>({seatCount:x.seatCount,polls:x.polls.map(p=>p.result)})),
    qualification:report.qualification.map(x=>({seatCount:x.seatCount,polls:x.polls.map(p=>p.result)}))};
  return sha(sortJson(summary));
}
function makeReport(){
  const gameplay=SIZES.map(runGameplayScale),qualification=SIZES.map(runQualificationScale);
  const report={v:1,qualification:'Offline synthetic CPU only; 32-seat gameplay run is reference-model synthetic because WCBallot caps frozen seats at 16.',
    fixtureDigest:fixtureDigest(),boundaries:boundaries(),gameplay,qualification,
    sourceDigests:{ballot:sha(require('node:fs').readFileSync(require('node:path').join(__dirname,'../../../src/core/rules/ballot.js'))),
      tour:sha(require('node:fs').readFileSync(require('node:path').join(__dirname,'../../../src/core/rules/tour.js')))},
    deterministicOutcomeDigest:null};
  report.deterministicOutcomeDigest=outcomeDigest(report);
  return report;
}
module.exports={SIZES,SEEDS,PATTERNS,CATEGORIES,CHOICES,modelV1,qualificationCount,runGameplayScale,runQualificationScale,boundaries,makeReport,outcomeDigest,fixtureDigest,sortJson};
