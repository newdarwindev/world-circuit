/* Fixed-input scoring and launch-window probes. No browser control. */
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { runInNewContext } from 'node:vm';
const source=fs.readFileSync(process.argv[2]||'src/games/world-anarchy/index.html','utf8');
const test=JSON.parse(fs.readFileSync(new URL('./lava-standard-input-v1.json',import.meta.url),'utf8'));
const start=source.indexOf('// Pure fixed-step rules.');
const end=source.indexOf('// All art is drawn',start);
assert.ok(start>0&&end>start);
const {fresh,openRoom,step,action,vote}=runInNewContext(
  source.slice(start,end)+'\n;({fresh,openRoom,step,action,vote})'
);
function tryGate(index,plan,lead=1){
  const s=fresh(Number(test.seed));openRoom(s,index);
  s.mode='run';
  for(let k=0;k<lead;k++)step(s,{},false);
  vote(s,Number(test.rooms[index].vote)-1);
  let turn=0;
  const trace=[];
  for(let tick=0;tick<1500&&s.mode==='run';tick++){
    if(tick===plan[turn]){
      action(s,'jump');
      turn++;
    }
    const before=s.score;
    step(s,{right:true},false);
    if(s.score>before)trace.push([s.t,s.score-before]);
    if(s.hp!==3)break;
  }
  const cleared=s.mode===(index===3?'won':'cleared');
  return {gate:index+1,cleared,score:s.score,hp:s.hp,goal:s.ground,stop:s.t,trace};
}

function tolerance(index,plan,idx,lead){
  const limit=[0,0];
  for(let dir=0;dir<2;dir++){
    for(let dt=1;dt<=9;dt++){
      const trial=plan.slice();
      trial[idx]+=dir===0?-dt:dt;
      if(!tryGate(index,trial,lead).cleared)break;
      limit[dir]=dt;
    }
  }
  return limit;
}
const proof={sha256:createHash('sha256').update(source).digest('hex'),note:'Isolated fixed inputs. Timing tolerance varies by attempted step. Browser input may differ.',rooms:[]};
for(const [index,item] of test.rooms.entries()){
  const plan=item.jump_steps.slice();
  const original=tryGate(index,plan);
  assert.equal(original.cleared,true,JSON.stringify(original));
  const launch=plan.map((v,i)=>{
    const [early,late]=tolerance(index,plan,i,1);
    return {step:v,early,late,aim:v-3};
  });
  const centered=launch.map(r=>r.aim);
  assert.ok(launch.every(x=>x.early>=3),'outside tolerance');
  let rng=7;
  const trials=[];
  for(let i=0;i<100;i++){
    const dt=()=>((rng=(Math.imul(1664525,rng)+1013904223)>>>0)>>>16)%4;
    const run=tryGate(index,centered.map(v=>v+dt()),dt());
    trials.push(run.cleared?run.score:null);
  }
  proof.rooms.push({original,launch,centered,trials,observations:Array.from({length:6},(_,n)=>{
    const {cleared,score,goal,stop}=tryGate(index,centered.map(v=>v+n),n);
    return {n,cleared,score,goal,stop};
  })});
}
console.log(JSON.stringify(proof,null,2));
