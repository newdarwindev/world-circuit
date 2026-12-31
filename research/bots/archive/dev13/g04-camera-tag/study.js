'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {CameraTagEpisode,SOURCE_SHA256}=require('./port');
const {RouteScript,UniformLegal,TabularQ,ACTIONS}=require('./policies');
const {Lcg32}=require('../common/rng');
const ROOT=__dirname,RUNS=3,TRAIN_EPISODES=3,EVAL_PER_RUN=4,MAX_FRAMES=6000,TRAIN_FRAME_CAP=6000;
function sha(f){return crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex')}
function csv(rows,cols){const esc=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return[cols.join(','),...rows.map(r=>cols.map(k=>esc(r[k])).join(','))].join('\n')+'\n'}
function wilson(success,n,z=1.96){if(!n)return[null,null];const p=success/n,d=1+z*z/n,c=(p+z*z/(2*n))/d,h=z*Math.sqrt((p*(1-p)+z*z/(4*n))/n)/d;return[Math.max(0,c-h),Math.min(1,c+h)]}
function play(roomIndex,policySeed,policy,{learn=false,maxFrames=MAX_FRAMES,teacher=null}={}){
 const env=new CameraTagEpisode({roomIndex}),log=[];let obs=env.observe(),frames=0,returnSum=0;
 while(!obs.terminal&&frames<maxFrames){
  const before=obs,action=learn&&teacher&&policy.rng.random()<.85?teacher.act(before):policy.act(before),result=env.step(action);
  if(!result.accepted)throw new Error(`illegal G04 action ${action}`);
  if(learn&&policy instanceof TabularQ)returnSum+=policy.learn(before,action,result,result.observation);
  obs=result.observation;frames++;
  if(!learn)log.push({frame:frames-1,phase:before.state.phase,action,goal:before.state.goalIndex,
   gates:obs.state.gates,score:obs.state.points,terminal:obs.terminal});
 }
 if(!obs.terminal)return{roomIndex,policySeed,success:false,truncated:true,result:null,frames,returnSum,log};
 return{roomIndex,policySeed,success:obs.terminalResult.outcome==='win',truncated:false,result:obs.terminalResult,
  frames,returnSum,log,replayDigest:env.replayDigest()};
}
function metrics(rows){const wins=rows.filter(r=>r.success).length,ci=wilson(wins,rows.length);return{episodes:rows.length,wins,winRate:wins/rows.length,
 winRateWilson95:ci,meanRunnerScore:rows.reduce((a,r)=>a+(Array.isArray(r.score)?r.score[0]:0),0)/rows.length,
 meanFrames:rows.reduce((a,r)=>a+r.frames,0)/rows.length,truncations:rows.filter(r=>r.truncated).length,
 failureReasons:Object.fromEntries([...new Set(rows.filter(r=>!r.success).map(r=>(r.truncated?'frame_cap':(r.result?.reason||`native_${r.result?.outcome||'loss'}`))))].map(reason=>[reason,rows.filter(r=>!r.success&&((r.truncated?'frame_cap':(r.result?.reason||`native_${r.result?.outcome||'loss'}`)))===reason).length]))}}
function main(){
 const cpuStart=process.cpuUsage(),checkpoints=[],trainSummary=[],evalRows=[],qTables=[];let firstDevClear=null;
 for(let run=0;run<RUNS;run++){
  const q=new TabularQ({seed:61_000+run,epsilon:.4,alpha:.28,gamma:.92});let trainWins=0,trainFrames=0;
  for(let episode=1;episode<=TRAIN_EPISODES;episode++){
   q.epsilon=Math.max(.05,.4*(1-(episode-1)/(TRAIN_EPISODES*.8)));
   const policySeed=61_000+run*100+episode,out=play(0,policySeed,q,{learn:true,maxFrames:TRAIN_FRAME_CAP});
   trainWins+=Number(out.success);trainFrames+=out.frames;
   if(episode%1===0){
    trainSummary.push({run,episodesSeen:episode,trainWins,trainWinRate:trainWins,meanFrames:trainFrames,epsilon:q.epsilon,frameCap:TRAIN_FRAME_CAP});trainWins=0;trainFrames=0;
    if(run===0){const dev=new TabularQ({seed:61_900+episode});dev.table=new Map([...q.table].map(([k,v])=>[k,v.slice()]));dev.stopExploration();
     const validation=play(1,61_900+episode,dev);checkpoints.push({episodesSeen:episode,success:validation.success,score:validation.result?.score?.[0]??0,frames:validation.frames});
     if(validation.success&&firstDevClear===null)firstDevClear=episode;}
   }
  }
  q.stopExploration();qTables.push({run,table:[...q.table].map(([k,v])=>[k,v.slice()])});
  for(let i=0;i<EVAL_PER_RUN;i++){
   const testSeed=72_000+run*EVAL_PER_RUN+i;
   const model=new TabularQ({seed:testSeed});model.table=new Map([...q.table].map(([k,v])=>[k,v.slice()]));model.stopExploration();
   const learned=play(1,testSeed,model);
   evalRows.push(row('tabular_q',1,testSeed,learned,run));
  }
 }
 for(let i=0;i<8;i++){
  const seed=74_000+i;
  for(const[name,policy]of [['source_route_script',new RouteScript()],['uniform_legal',new UniformLegal(seed)]])
   evalRows.push(row(name,1,seed,play(1,seed,policy),null));
 }
 function row(policy,roomIndex,policySeed,out,run){return{policy,run,roomIndex,policySeed,success:out.success,truncated:out.truncated,
  outcome:out.result?.outcome||'truncated',winner:out.result?.winner||null,score:out.result?.score||[0,0],gates:out.result?.gates||0,
  laps:out.result?.laps||0,tags:out.result?.tags||0,frames:out.frames,replayDigest:out.replayDigest||null};}
 const policyNames=['source_route_script','uniform_legal','tabular_q'],summary=Object.fromEntries(policyNames.map(n=>[n,metrics(evalRows.filter(r=>r.policy===n))]));
 const failures=evalRows.filter(r=>!r.success),evaluationCsv=csv(evalRows,['policy','run','roomIndex','policySeed','success','truncated','outcome','winner','score','gates','laps','tags','frames','replayDigest']);
 const failureCsv=csv(failures,['policy','run','roomIndex','policySeed','truncated','outcome','winner','score','gates','laps','tags','frames','replayDigest']);
 fs.writeFileSync(path.join(ROOT,'evaluation.csv'),evaluationCsv,{mode:0o600});fs.writeFileSync(path.join(ROOT,'held-out-failures.csv'),failureCsv,{mode:0o600});
 const cpu=process.cpuUsage(cpuStart),report={id:'SYN-G04-CAMERA-TAG-v2',status:'Stage B source-pinned simulator; fixed-budget route-feature Q comparison',
  mode:{modeId:'G04',sourcePath:'dist/dev13/source/src/games/camera-tag/index.html',sourceSha256:SOURCE_SHA256,
   variant:'Classic Runner vs native CPU Owl; two source-authored room maps; no camera/browser inputs'},
  interface:{reset:'CameraTagEpisode({roomIndex,level:"standard"})',observe:'frozen public round snapshot + legal action mask',
   actions:['start','wait','eight compass moves','dash','dash_right'],reward:'training shaped reward: normalized progress toward first native route waypoint + native score delta + gate completion; evaluation: native win, score, gate/lap counts only',
   terminal:'one native round outcome at time zero; training cap 6000 decision ticks is recorded as truncation'},
  split:{trainingRoom:0,heldOutRoom:1,trainingEpisodesPerRun:TRAIN_EPISODES,runs:RUNS,trainingFrameCap:TRAIN_FRAME_CAP,heldOutEvaluationEpisodes:{tabular_q:RUNS*EVAL_PER_RUN,source_route_script:8,uniform_legal:8},
   limits:'Only two deterministic authored rooms exist; independent episode seeds vary Q/random policy RNG, not the map or native initial state.'},
  learner:{kind:'tabular Q-learning',state:'sign of x/y offset and distance bin to next waypoint computed by the public native route helper, plus dash-ready bit; no private simulator fields',actions:ACTIONS,
   alpha:.28,gamma:.92,epsilon:'0.4 linearly to 0.05 over 80% of 3 episodes per run',runs:RUNS,trainingEpisodes:RUNS*TRAIN_EPISODES,trainingFrameCap:TRAIN_FRAME_CAP,
   reward:'0.35 times normalized waypoint distance reduction + source score delta / 100 + 1 per newly reached gate + 2 for win / -2 for loss; 85% teacher behavior from the public route script supplies structured transitions, with Q-selected exploration on the remainder'},
  development:{room:1,checkpointEvery:1,run:0,firstWinEpisode:firstDevClear,checkpoints},
  evaluation:{metrics:summary,failures:failures.length,files:{all:'evaluation.csv',failures:'held-out-failures.csv'}},
  trainingSummary:trainSummary,learnedTables:qTables,resources:{cpuSeconds:(cpu.user+cpu.system)/1e6},
  sourceParity:{status:'LOCAL_TESTS_PASS; INDEPENDENT_QA_PENDING',limit:'The local adapter calls extracted source functions. Independent host/browser parity is not measured.'},
  limitations:['The learner uses the game native shortest-route helper to define a waypoint feature; it learns the motor action mapping and does not learn route planning from scratch.',
   'Held-out evidence is one room map. Replicate tests are repeated policy seeds on a deterministic simulator and do not create independent map samples.',
   'Classic mode only; Shutters challenge, Director, duo, and browser/device input are excluded. This is not an end-to-end circuit claim.']};
 report.sourcePins={'dist/dev13/source/src/games/camera-tag/index.html':SOURCE_SHA256,'research/bots/g04-camera-tag/port.js':sha(path.join(ROOT,'port.js')),
  'research/bots/g04-camera-tag/policies.js':sha(path.join(ROOT,'policies.js')),'research/bots/g04-camera-tag/study.js':sha(path.join(ROOT,'study.js'))};
 fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify({status:report.status,evaluation:summary,firstDevClear,resources:report.resources},null,2));
}
if(require.main===module)main();
module.exports={play,metrics,wilson};
