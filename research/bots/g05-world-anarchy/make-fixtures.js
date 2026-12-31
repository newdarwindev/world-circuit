'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {SOURCE_SHA256,WorldAnarchyEpisode}=require('./port');
function hash(x){return crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex')}
function inputAt(seed,tick){let x=(seed+Math.imul(tick+1,0x9e3779b1))>>>0;x^=x>>>16;x=Math.imul(x,0x7feb352d)>>>0;x^=x>>>15;return{right:x%3!==0,left:x%3===0,jump:x%11===0,dash:x%73===0,bridge:false}}
const traces=[];
for(let run=0;run<20;run++){
 const seed=12+run,episode=new WorldAnarchyEpisode({seed});episode.step('start');
 const actions=[],stateSha256ByTick=[hash(episode.observe().state)];
 for(let t=0;t<300;t++){
  const input=inputAt(seed,t),action={type:'control',key:input.dash?'dash':input.jump?'jump':undefined,input};
  actions.push(action);const result=episode.step(action);stateSha256ByTick.push(hash(result.observation.state));
 }
 traces.push({traceId:`g05-trace-${String(run+1).padStart(2,'0')}`,seed,actions,stateSha256ByTick,replaySha256:episode.replayDigest()});
}
const output=path.join(__dirname,'parity-fixtures.json');
fs.writeFileSync(output,JSON.stringify({id:'SYN-G05-COURSE-TRACE-v1',sourceSha256:SOURCE_SHA256,tickHz:60,traces},null,2)+'\n',{mode:0o600});
console.log(JSON.stringify({traces:traces.length,ticks:traces.reduce((n,t)=>n+t.actions.length,0)}));
