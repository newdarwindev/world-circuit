/* Measure the fixed-seed route across isolated takeoff delay profiles. No browser or game edits. */
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';
import { runInNewContext } from 'node:vm';
const source=fs.readFileSync(process.argv[2]||'src/games/world-anarchy/index.html','utf8');
const test=JSON.parse(fs.readFileSync(new URL('../hub/lava-standard-input-v1.json',import.meta.url),'utf8'));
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

const out={source:createHash('sha256').update(source).digest('hex'),kind:'Fixed-step simulation only',
  recipe:'No buffered inputs between steps. 5 pulse profiles. Label denotes the maximum delivery delay (ticks).',
  results:[]};
for (let index=0;index<4;index++){
  const plan=test.rooms[index].jump_steps;
  const windows=plan.map((n,i)=>tolerance(index,plan,i,1));
  const biases={
    original:plan.map(()=>3),
    fixed4:plan.map(()=>4),
    fixed5:plan.map(()=>5),
    guided:windows.map(([early])=>Math.min(6,early-2)),
    buffer:windows.map(([early])=>Math.min(6,early-1)),
  };
  const rows=[];
  for(const [id,bias] of Object.entries(biases)){
    const launch=plan.map((n,i)=>n-bias[i]);
    const plain=tryGate(index,launch,1).cleared;
    const tests={};
    for(const max of [3,6,8,10,12]){
      const byTime=[];
      for(let i=0;i<launch.length;i++){
        let passed=0;
        for(let offset=0;offset<=max;offset++){
          const delayed=launch.slice();
          delayed[i]+=offset;
          if(tryGate(index,delayed,1).cleared)passed++;
        }
        byTime.push(passed);
      }
      tests[max]={passed:byTime.reduce((x,y)=>x+y,0),total:(max+1)*launch.length,
        missedAt:byTime.flatMap((c,i)=>c<max+1?[i+1]:[])};
    }
    rows.push({id,bias,plain,tests});
  }
  out.results.push({room:index+1,windows,rows});
}
console.log(JSON.stringify(out,null,2));
