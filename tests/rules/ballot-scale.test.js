'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const B = require('../../src/core/rules/ballot.js');

const options=['a','b','c','d'];
const winner=(counts,order)=>{
  const max=Math.max(...Object.values(counts));
  return order.find(id=>counts[id]===max)??null;
};
const votersFor=n=>Array.from({length:n},(_,i)=>options[(i*7+(i%3))%options.length]);
const fullOracle=votes=>{
  const counts=Object.fromEntries(options.map(id=>[id,0]));
  for(const choice of votes)counts[choice]++;
  return counts;
};
const aggregateOracle=votes=>Object.fromEntries(options.map(id=>[id,votes.filter(choice=>choice===id).length]));
function medianMs(fn,repeats){
  fn(); const samples=[];
  for(let i=0;i<repeats;i++){
    const start=process.hrtime.bigint(); fn(); samples.push(Number(process.hrtime.bigint()-start)/1e6);
  }
  samples.sort((a,b)=>a-b);
  return +samples[Math.floor(samples.length/2)].toFixed(4);
}

test('CPU-only synthetic voter populations match an independent aggregate oracle',t=>{
  const cases=[['gameplay',2],['gameplay',8],['gameplay',32],
    ['R1',12],['R1',120],['R1',1200],['R1',12000],
    ['kit',8],['kit',100],['kit',1000],['kit',10000],['kit',100000]];
  const measured=[];
  for(const [profile,n] of cases){
    const votes=votersFor(n), rotation=n%options.length;
    const order=options.slice(rotation).concat(options.slice(0,rotation));
    const actual=fullOracle(votes),oracle=aggregateOracle(votes);
    assert.deepEqual(actual,oracle,profile+' synthetic count mismatch at '+n);
    assert.equal(winner(actual,order),winner(oracle,order));
    if(n<=16){
      let poll=B.open({id:'synthetic-poll',options,seats:Array.from({length:n},(_,i)=>i),tick:0,rotation,fallback:null});
      for(let seat=0;seat<n;seat++)poll=B.cast(poll,seat,votes[seat],1);
      const closed=B.close(poll,480);
      assert.deepEqual(closed.counts,oracle);
      assert.equal(closed.winner,winner(oracle,order));
    }
    const repeats=n>=10000?7:21;
    measured.push({profile,voters:n,fullMs:medianMs(()=>fullOracle(votes),repeats),aggregateMs:medianMs(()=>aggregateOracle(votes),repeats),repeats,matched:true,
      productSeatCap:16,productApiUsed:n<=16});
  }
  console.log('CPU_SYNTHETIC_ONLY '+JSON.stringify(measured));
});
