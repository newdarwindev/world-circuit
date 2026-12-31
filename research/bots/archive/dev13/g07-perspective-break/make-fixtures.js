'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {SOURCE_SHA256,PerspectiveEpisode}=require('./port');const {UniformLegal}=require('./policies');
const hash=x=>crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex'),fixtures=[];
for(let i=0;i<20;i++){
 const seed=106+(i%2),policySeed=5000+i,env=new PerspectiveEpisode({seed}),policy=new UniformLegal(policySeed);
 env.step('start');const actions=[],stateSha256ByTick=[hash(env.observe().state)];
 for(let t=0;t<300;t++){const action=policy.act(env.observe());actions.push(action);const r=env.step(action);stateSha256ByTick.push(hash(r.observation.state))}
 fixtures.push({fixtureId:`g07-trace-${String(i+1).padStart(2,'0')}`,seed,policySeed,actions,stateSha256ByTick,replaySha256:env.replayDigest()});
}
const output=path.join(__dirname,'parity-fixtures.json');fs.writeFileSync(output,JSON.stringify({id:'SYN-G07-PERSPECTIVE-TRACE-v1',sourceSha256:SOURCE_SHA256,tickHz:60,fixtures},null,2)+'\n',{mode:0o600});
console.log(JSON.stringify({traces:fixtures.length,ticks:fixtures.reduce((n,x)=>n+x.actions.length,0)}));
