'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {SOURCE_SHA256,CameraTagEpisode}=require('./port');
const {UniformLegal}=require('./policies');
const hash=x=>crypto.createHash('sha256').update(JSON.stringify(x)).digest('hex');
const fixtures=[];
for(let i=0;i<20;i++){
 const roomIndex=i%2,policySeed=900+i,policy=new UniformLegal(policySeed),env=new CameraTagEpisode({roomIndex});
 env.step('start');const actions=[],states=[hash(env.observe().state)];
 for(let t=0;t<300;t++){
  const action=policy.act(env.observe());actions.push(action);const result=env.step(action);states.push(hash(result.observation.state));
 }
 fixtures.push({fixtureId:`g04-trace-${String(i+1).padStart(2,'0')}`,roomIndex,policySeed,actions,stateSha256ByTick:states,replaySha256:env.replayDigest()});
}
const output=path.join(__dirname,'parity-fixtures.json');
fs.writeFileSync(output,JSON.stringify({id:'SYN-G04-CAMERA-TAG-v1',sourceSha256:SOURCE_SHA256,tickHz:60,fixtures},null,2)+'\n',{mode:0o600});
console.log(JSON.stringify({traces:fixtures.length,ticks:fixtures.reduce((n,x)=>n+x.actions.length,0)}));
