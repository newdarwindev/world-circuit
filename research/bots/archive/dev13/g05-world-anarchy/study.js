'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {WorldAnarchyEpisode,SOURCE_SHA256,RULES}=require('./port');
const {EdgeJumpScript,UniformLegal,TabularQ}=require('./policies');
const ROOT=__dirname,RUNS=5,TRAIN_EPISODES=40,CHECK_EVERY=10;
const TRAIN_SEEDS=[12,13,14,15,16],TEST_SEEDS=[18,19,20,21,22];
function sha(f){return crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex')}
function csv(rows,cols){const enc=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return[cols.join(','),...rows.map(r=>cols.map(k=>enc(r[k])).join(','))].join('\n')+'\n'}
function runEpisode(seed,policy,{learn=false}={}){
 const env=new WorldAnarchyEpisode({seed}),actionLog=[];let obs=env.observe(),frames=0,shapedReturn=0;
 while(!obs.terminal&&frames<10_000){
  const before=obs,action=policy.act(before),result=env.step(action);if(!result.accepted)throw new Error('policy returned an illegal control');
  if(learn&&policy instanceof TabularQ)shapedReturn+=policy.learn(before,action,result,result.observation);
  actionLog.push({action,tick:before.state.tick,room:before.state.roomIndex,score:result.observation.state.score,
   mode:result.observation.state.mode,reward:result.reward});obs=result.observation;frames++;
 }
 if(!obs.terminal)throw new Error('course exceeded full-route bound');
 return{seed,success:obs.terminalResult.outcome==='win',result:obs.terminalResult,frames,shapedReturn,
  replayDigest:env.replayDigest(),actionLog};
}
function cloneTable(m){return new Map([...m].map(([k,v])=>[k,v.slice()]))}
function train(run){
 const q=new TabularQ({seed:6_000_000+run,epsilon:.5,alpha:.15,gamma:.98}),rows=[],curve=[];let wins=0,score=0,ticks=0;
 for(let episode=1;episode<=TRAIN_EPISODES;episode++){
  q.epsilon=Math.max(.05,.5*(1-(episode-1)/(TRAIN_EPISODES*.8)));
  const seed=TRAIN_SEEDS[(episode+run)%TRAIN_SEEDS.length],out=runEpisode(seed,q,{learn:true});
  rows.push({run,episode,environmentSeed:seed,qSeed:6_000_000+run,epsilon:q.epsilon,clear:out.success,
   outcome:out.result.outcome,score:out.result.score[0],roomsCleared:out.result.roomsCleared,frames:out.frames,
   shapedReturn:out.shapedReturn,replayDigest:out.replayDigest});
  wins+=Number(out.success);score+=out.result.score[0];ticks+=out.frames;
  if(episode%CHECK_EVERY===0){curve.push({run,episodesSeen:episode,clearRate:wins/CHECK_EVERY,
   meanScore:score/CHECK_EVERY,meanFrames:ticks/CHECK_EVERY,epsilon:q.epsilon});wins=score=ticks=0}
 }
 q.stopExploration();return{q,rows,curve};
}
function main(){
 const cpuStart=process.cpuUsage(),training=[],curve=[],evaluation=[],tables=[];
 for(let run=0;run<RUNS;run++){
  const trained=train(run);training.push(...trained.rows);curve.push(...trained.curve);tables.push({run,table:[...trained.q.table]});
  for(let i=0;i<TEST_SEEDS.length;i++){
   const seed=TEST_SEEDS[i],policySeed=7_000_000+run*100+i;
   const q=Object.assign(new TabularQ({seed:policySeed}),{table:cloneTable(trained.q.table)});q.stopExploration();
   for(const [name,policy]of [['edge_jump_script',new EdgeJumpScript()],['uniform_legal',new UniformLegal(policySeed)],['tabular_q',q]]){
    const out=runEpisode(seed,policy);evaluation.push({run,policy:name,policySeed,environmentSeed:seed,success:out.success,
     outcome:out.result.outcome,score:out.result.score[0],roomsCleared:out.result.roomsCleared,
     frames:out.frames,illegalActions:0,replayDigest:out.replayDigest});
   }
  }
 }
 const metrics={};for(const name of ['edge_jump_script','uniform_legal','tabular_q']){
  const r=evaluation.filter(x=>x.policy===name);metrics[name]={episodes:r.length,wins:r.filter(x=>x.success).length,
   winRate:r.filter(x=>x.success).length/r.length,meanScore:r.reduce((a,x)=>a+x.score,0)/r.length,
   meanRoomsCleared:r.reduce((a,x)=>a+x.roomsCleared,0)/r.length,meanFrames:r.reduce((a,x)=>a+x.frames,0)/r.length};
 }
 const fails=evaluation.filter(x=>!x.success),trainCsv=csv(training,['run','episode','environmentSeed','qSeed','epsilon','clear','outcome','score','roomsCleared','frames','shapedReturn','replayDigest']);
 const curveCsv=csv(curve,['run','episodesSeen','clearRate','meanScore','meanFrames','epsilon']);
 const evalCsv=csv(evaluation,['run','policy','policySeed','environmentSeed','success','outcome','score','roomsCleared','frames','illegalActions','replayDigest']);
 const failCsv=csv(fails,['run','policy','policySeed','environmentSeed','outcome','score','roomsCleared','frames','replayDigest']);
 const outputs={'training-episodes.csv':trainCsv,'training-curve.csv':curveCsv,'evaluation.csv':evalCsv,
  'held-out-failures.csv':failCsv,'q-tables.json':JSON.stringify(tables,null,2)+'\n'};
 for(const[n,t]of Object.entries(outputs))fs.writeFileSync(path.join(ROOT,n),t,{mode:0o600});
 const cpu=process.cpuUsage(cpuStart),artifacts=Object.fromEntries(Object.keys(outputs).concat('parity-fixtures.json').map(n=>[n,{sha256:sha(path.join(ROOT,n)),bytes:fs.statSync(path.join(ROOT,n)).size}]));
 const report={id:'SYN-G05-WORLD-ANARCHY-v1',status:'source-derived simulator; independent source parity pending',
  mode:{modeId:'G05',sourcePath:'dist/dev13/source/src/games/world-anarchy/index.html',sourceSha256:SOURCE_SHA256,route:'unassisted 4-room course',sourceRules:'native fresh/openRoom/vote/action/step with seeded LCG course and per-room 36-second timer'},
  interface:{reset:'WorldAnarchyEpisode({seed,rules,assist:false})',step:'start, next_room, vote_0/1, or control+one native 60 Hz step',
   observe:'public position, platform map, score, hearts, bridges, ballot totals/options, and mode; secret future ballot sequence omitted',reward:'native score delta and heart delta'},
  split:{trainingSeeds:TRAIN_SEEDS,heldOutSeeds:TEST_SEEDS,pattern:'seeded course/platform layouts; seeds are disjoint'},
  experiment:{trainingRuns:RUNS,episodesPerRun:TRAIN_EPISODES,heldOutRecords:evaluation.length,
   policies:['edge_jump_script','uniform_legal','tabular_q'],q:{state:'room, platform, distance-to-edge band, airborne flag, hearts',
    actions:['idle','right','left','jump-right','dash-right','jump-dash-right'],alpha:.15,gamma:.98,
    epsilon:'linear from .5 to .05 through 80% of training',reward:'native score delta'},metrics,
   sampleEfficiency:{firstWinEpisodeByRun:Object.fromEntries(Array.from({length:RUNS},(_,run)=>{const x=training.find(r=>r.run===run&&r.clear);return[run,x?x.episode:null]}))},
   heldOutFailureCount:fails.length},
  resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:RUNS*TRAIN_EPISODES,evaluationRecords:evaluation.length},
  sourceParity:{status:'PENDING',fixture:'parity-fixtures.json',limit:'20 source-derived 300-tick traces are prepared for separate QA replay.'},
  limitations:['The wrapper calls the native course/physics functions but hand-wraps lifecycle actions and public observations.',
   'The script follows visible platform edges; Q state and observation exclude hidden future vote draws.',
   'Only four-room unassisted course mode is included; optional Quarry challenge is a separate native surface.',
   'No app/browser input, product integration, full-circuit performance, or general 60 Hz claim is made.'],
  sourcePins:{'dist/dev13/source/src/games/world-anarchy/index.html':SOURCE_SHA256,'research/bots/g05-world-anarchy/port.js':sha(path.join(ROOT,'port.js')),
   'research/bots/g05-world-anarchy/policies.js':sha(path.join(ROOT,'policies.js')),'research/bots/g05-world-anarchy/study.js':sha(path.join(ROOT,'study.js'))},artifacts};
 fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify({status:report.status,metrics,resources:report.resources},null,2));
}
if(require.main===module)main();
module.exports={runEpisode};
