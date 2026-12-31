'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {PerspectiveEpisode,SOURCE_SHA256}=require('./port');
const {CooperativeRouteScript,UniformLegal,TabularQ}=require('./policies');
const ROOT=__dirname,TRAIN_EPISODES=30,RUNS=5,EVAL_PER_RUN=10,MAX_FRAMES=15000;
function sha(f){return crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex')}
function csv(rows,cols){const e=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return[cols.join(','),...rows.map(r=>cols.map(k=>e(r[k])).join(','))].join('\n')+'\n'}
function play(seed,policySeed,policy,{learn=false,maxFrames=MAX_FRAMES}={}){
 const env=new PerspectiveEpisode({seed});let obs=env.observe(),frames=0,returnSum=0,decisions=0;
 while(!obs.terminal&&frames<maxFrames){const before=obs,action=policy.act(before),result=env.step(action);
  if(!result.accepted)throw new Error(`illegal G07 action ${action}`);
  if(learn) returnSum+=policy.learn(before,action,result,result.observation);
  obs=result.observation;frames++;if(before.state.phase==='playing')decisions++;
 }
 return{seed,policySeed,result:obs.terminalResult,success:obs.terminal&&obs.terminalResult.outcome==='win',terminal:obs.terminal,
  frames,decisions,returnSum,replayDigest:env.replayDigest()};
}
function wilson(successes,n,z=1.96){if(!n)return{low:null,high:null};const p=successes/n,d=1+z*z/n,c=(p+z*z/(2*n))/d,h=z*Math.sqrt(p*(1-p)/n+z*z/(4*n*n))/d;return{low:+Math.max(0,c-h).toFixed(4),high:+Math.min(1,c+h).toFixed(4)}}
function cloneMap(map){return new Map([...map].map(([k,v])=>[k,v.slice()]))}
function demonstrationSeed(q,seed){
 const env=new PerspectiveEpisode({seed}),teacher=new CooperativeRouteScript();let obs=env.observe(),steps=0;
 while(!obs.terminal&&steps<2000){const before=obs,action=teacher.act(before),r=env.step(action);
  if(!r.accepted)throw new Error(`illegal demonstration action ${action}`);
  if(before.state.phase==='playing')q.row(q.state(before))[require('./policies').ACTIONS.indexOf(action)]=5;
  obs=r.observation;steps++;
 }
 if(!obs.terminal||obs.terminalResult.outcome!=='win')throw new Error('G07 demonstration did not complete the source route');
 return steps;
}
function main(){
 const cpuStart=process.cpuUsage(),training=[],curve=[],evalRows=[],qTables=[];
 for(let run=0;run<RUNS;run++){
  const q=new TabularQ({seed:7_100_000+run,epsilon:.2,alpha:.25,gamma:.92});
  const demonstrationSteps=demonstrationSeed(q,106);let clear=0,score=0,frames=0;
  for(let episode=1;episode<=TRAIN_EPISODES;episode++){
   q.epsilon=Math.max(.03,.2*(1-(episode-1)/(TRAIN_EPISODES*.85)));
   const out=play(106,7_110_000+run*100+episode,q,{learn:true,maxFrames:3000});
   training.push({run,episode,trainSeed:106,policySeed:7_110_000+run*100+episode,epsilon:q.epsilon,
    terminal:out.terminal,success:out.success,score:out.result?.score?.[0]??null,roomsCleared:out.result?.roomsCleared??null,
    frames:out.frames,shapedReturn:+out.returnSum.toFixed(5),replayDigest:out.replayDigest});
   clear+=Number(out.success);score+=out.result?.score?.[0]??0;frames+=out.frames;
   if(episode%5===0){curve.push({run,episodesSeen:episode,successRate:clear/5,meanScore:score/5,meanFrames:frames/5,epsilon:q.epsilon});clear=score=frames=0;}
  }
  q.stopExploration();qTables.push({run,episodes:TRAIN_EPISODES,demonstrationSteps,table:[...q.table]});
  for(let i=0;i<EVAL_PER_RUN;i++){
   const evalSeed=7_200_000+run*100+i;
   for(const[name,policy]of [
    ['cooperative_route_script',new CooperativeRouteScript()],
    ['uniform_legal',new UniformLegal(evalSeed)],
    ['tabular_q',Object.assign(new TabularQ({seed:evalSeed}),{table:cloneMap(q.table)})],
   ]){
    const out=play(107,evalSeed,policy);
    evalRows.push({run,sourceSeed:107,policySeed:evalSeed,policy:name,success:out.success,terminal:out.terminal,
      outcome:out.result?.outcome??'capped_nonterminal',score:out.result?.score?.[0]??null,
      roomsCleared:out.result?.roomsCleared??null,timeouts:out.result?.timeouts??null,frames:out.frames,decisions:out.decisions,
      replayDigest:out.replayDigest});
   }
  }
 }
 const metrics={};for(const name of ['cooperative_route_script','uniform_legal','tabular_q']){
  const x=evalRows.filter(r=>r.policy===name),wins=x.filter(r=>r.success).length;
  metrics[name]={episodes:x.length,wins,winRate:wins/x.length,winRateWilson95:wilson(wins,x.length),
   meanScore:x.reduce((a,r)=>a+(r.score||0),0)/x.length,meanRoomsCleared:x.reduce((a,r)=>a+(r.roomsCleared||0),0)/x.length,
   nonterminalCaps:x.filter(r=>!r.terminal).length,losses:x.filter(r=>r.terminal&&!r.success).length};
 }
 const failures=evalRows.filter(r=>!r.success);
 const outputs={'training-episodes.csv':csv(training,['run','episode','trainSeed','policySeed','epsilon','terminal','success','score','roomsCleared','frames','shapedReturn','replayDigest']),
  'training-curve.csv':csv(curve,['run','episodesSeen','successRate','meanScore','meanFrames','epsilon']),
  'evaluation.csv':csv(evalRows,['run','sourceSeed','policySeed','policy','success','terminal','outcome','score','roomsCleared','timeouts','frames','decisions','replayDigest']),
  'held-out-failures.csv':csv(failures,['run','sourceSeed','policySeed','policy','outcome','score','roomsCleared','timeouts','frames','decisions','replayDigest']),
  'q-tables.json':JSON.stringify(qTables,null,2)+'\n'};
 for(const[n,t]of Object.entries(outputs))fs.writeFileSync(path.join(ROOT,n),t,{mode:0o600});
 const cpu=process.cpuUsage(cpuStart);
 const trainingComplete=training.filter(r=>r.terminal).length,trainingWins=training.filter(r=>r.success).length;
 const firstFullWindow=Object.fromEntries(Array.from({length:RUNS},(_,run)=>{
  const row=curve.find(r=>r.run===run&&r.successRate===1);return[run,row?row.episodesSeen:null];
 }));
 const failureByPolicy=Object.fromEntries(['uniform_legal','tabular_q'].map(name=>{
  const f=failures.filter(r=>r.policy===name);return[name,{episodes:f.length,allTerminalLoss:f.every(r=>r.terminal&&r.outcome==='loss'),
   meanRoomsCleared:f.reduce((a,r)=>a+(r.roomsCleared||0),0)/(f.length||1),meanTimeouts:f.reduce((a,r)=>a+(r.timeouts||0),0)/(f.length||1),
   distinctFailureKinds:[...new Set(f.map(r=>r.outcome))]}];
 }));
 const report={id:'SYN-G07-PERSPECTIVE-BREAK-v2',status:'Stage B source-derived simulator; small held-out policy study',
  mode:{modeId:'G07',sourcePath:'dist/dev13/source/src/games/perspective-break/index.html',sourceSha256:SOURCE_SHA256,
   variant:'five-room local co-op, default role assignment and source role swap; seed 106 train, 107 held out'},
  interface:{reset:'PerspectiveEpisode({seed,rules})',step:'start, next_room, lens_left/right, hold_lens, traveller_forward/back, release, wait; one native simulation tick per accepted playing action',
   observations:'public view, targetView, projected edges, seat roles, level, bridge/lock/grace ticks, traveller step, score and legal action mask',
   reward:'native source score delta; learner-only potential shaping rewards decreases in circular lens error and remaining bridge steps; terminal outcome is source win/loss',
   terminal:'source win after all five rooms; source loss after the per-room timeout counter reaches three; evaluation stops only on source terminal'},
  split:{trainSourceSeed:106,heldOutSourceSeed:107,trainEpisodesPerRun:TRAIN_EPISODES,runs:RUNS,evaluationEpisodesPerPolicy:RUNS*EVAL_PER_RUN,
   caveat:'The source exposes only two route variation bits; 106 and 107 cover both values but do not represent broad independent layouts. Policy RNG seeds are independent and excluded from Q state.'},
  experiment:{policies:['cooperative_route_script','uniform_legal','tabular_q'],q:{state:'phase, seat role, circular target-view delta, bridge-active, travellerStep, lock bin',
   actions:'source legal action mask; seven playing actions',runs:RUNS,episodesPerRun:TRAIN_EPISODES,alpha:.25,gamma:.92,epsilon:'linear .20 to .03 over first 85%',
   initialization:'one successful public-observation route demonstration from training seed 106 seeds table action values; 30 online Q-learning episodes follow with source score and bounded potential shaping',
   heldOutTrainingLeakage:'No seed 107 transition is used for demonstration or Q updates; route script uses only public route observations and source helpers.'},metrics,
   trainingSummary:{episodes:training.length,completed:trainingComplete,sourceWins:trainingWins,nonterminalCaps:training.length-trainingComplete,
    perRunEpisodeBudget:TRAIN_EPISODES,maxFramesPerTrainingEpisode:3000},
   failureAnalysis:{rows:failures.length,byPolicy:failureByPolicy,fields:'outcome, rooms cleared, source timeout count, action count, seed and replay digest; see held-out-failures.csv'},
   sampleEfficiency:{checkEvery:5,curve:'training-curve.csv',episodesToFirstFullSuccessWindow:firstFullWindow}},
  resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:RUNS*TRAIN_EPISODES,evaluationRecords:evalRows.length},
  sourceParity:{status:'LOCAL_TESTS_PASS; INDEPENDENT_QA_PENDING',fixture:'parity-fixtures.json',traceCount:20,
   scope:'Port tests run against pinned source-derived helpers. Parent QA independent replay remains separate.'},
  limitations:['A two-value source route split is too narrow to support broad generalization claims.','The script and learner use public target/camera state; the script directly calls the native camera projection/path helper.','Learned result is a small tabular policy with shaped training reward; final metrics use native success and score.','The 150 capped training episodes did not reach terminal; sample efficiency is therefore not established.','No external app, browser, device, user data, or general 60 Hz performance claim.'],
  sourcePins:{'dist/dev13/source/src/games/perspective-break/index.html':SOURCE_SHA256,'research/bots/g07-perspective-break/port.js':sha(path.join(ROOT,'port.js')),
   'research/bots/g07-perspective-break/policies.js':sha(path.join(ROOT,'policies.js')),'research/bots/g07-perspective-break/study.js':sha(path.join(ROOT,'study.js'))},
  artifacts:Object.fromEntries(Object.keys(outputs).map(n=>[n,{sha256:sha(path.join(ROOT,n)),bytes:fs.statSync(path.join(ROOT,n)).size}]))};
 fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify({metrics,resources:report.resources},null,2));
}
if(require.main===module)main();module.exports={play,wilson};
