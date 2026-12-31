'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {CameraTagEpisode,SOURCE_SHA256}=require('./port');
const {RouteScript,UniformLegal,TabularQ,ACTIONS}=require('./policies');
const {wilson}=require('./study');
const ROOT=__dirname;
function csv(rows,cols){const esc=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return[cols.join(','),...rows.map(r=>cols.map(k=>esc(r[k])).join(','))].join('\n')+'\n'}
function episode(room,seed,policy,{learn=false,teacher=null,cap=6000}={}){
 const e=new CameraTagEpisode({roomIndex:room,compositionMode:'shutters'});let o=e.observe(),ticks=0;
 while(!o.terminal&&ticks<cap){const before=o,a=learn&&teacher&&policy.rng.random()<.85?teacher.act(before):policy.act(before),r=e.step(a);
  if(!r.accepted)throw new Error(`illegal ${a} at ${before.state.phase}`);
  if(learn)policy.learn(before,a,r,r.observation);o=r.observation;ticks++;
 }
 return{room,seed,ticks,truncated:!o.terminal,outcome:o.terminalResult?.outcome||'truncated',gates:o.state.gates,laps:o.state.laps,
  tags:o.state.tags,score:o.state.points,frames:ticks,runnerGateGoal:o.state.composition.runnerGateGoal,
  finishCount:e.finishCount,replayDigest:o.terminal?e.replayDigest():null};
}
function summarize(rows){const wins=rows.filter(r=>r.outcome==='win').length,[lo,hi]=wilson(wins,rows.length);return{n:rows.length,wins,winRate:wins/rows.length,wilson95:[lo,hi],meanGates:rows.reduce((s,r)=>s+r.gates,0)/rows.length,
  failures:rows.filter(r=>r.outcome!=='win').map(({seed,outcome,gates,laps,tags,frames})=>({seed,outcome,gates,laps,tags,frames}))};}
function main(){
 const cpuStart=process.cpuUsage(),rows=[],training=[];
 for(let run=0;run<2;run++){
  const q=new TabularQ({seed:8400+run,epsilon:.4});
  for(let ep=1;ep<=3;ep++){q.epsilon=.4-(ep-1)*.12;const result=episode(0,84100+run*10+ep,q,{learn:true,teacher:new RouteScript()});training.push({run,episode:ep,...result});}
  q.stopExploration();
  for(let i=0;i<4;i++)rows.push({policy:'tabular_q',run, ...episode(1,84900+run*10+i,q)});
 }
 for(let i=0;i<8;i++){
  const seed=85000+i;rows.push({policy:'source_route_script',run:null,...episode(1,seed,new RouteScript())});
  rows.push({policy:'uniform_legal',run:null,...episode(1,seed,new UniformLegal(seed))});
 }
 const evaluation=Object.fromEntries(['source_route_script','uniform_legal','tabular_q'].map(name=>[name,summarize(rows.filter(r=>r.policy===name))]));
 const cpu=process.cpuUsage(cpuStart);const report={id:'SYN-G04-SHUTTERS-v1',status:'source-pinned local held-out comparison',source:{path:'src/games/camera-tag/index.html',sha256:SOURCE_SHA256},
  mode:{modeId:'G04',variant:'full Shutters challenge',roomTraining:0,roomHeldOut:1,sourceGoals:{runnerGates:5,directorCaptures:3},terminal:'source roundOutcome at time limit or source challenge terminal',finishCount:'one finish per episode'},
  interface:{observation:'public frozen snapshot; includes composition snapshot, shutters, runner, goals, legal action mask',actions:ACTIONS,
   reward:'Q training: prior Classic shaped reward plus public shutter bits in its state; evaluation native win/outcome/gates/score',terminalTicks:6000},
  training:{runs:2,episodesPerRun:3,episodes:6,room:0,seedRange:[84101,84113],teacherRate:.85,frameCap:6000,learner:'tabular Q, alpha .28, gamma .92, epsilon .4 to .16 over three episodes',trainingEpisodes:training},
  evaluation:{room:1,heldOut:true,episodesByPolicy:{source_route_script:8,uniform_legal:8,tabular_q:8},metrics:evaluation,rows},
  limitations:['Only two fixed authored maps exist; independent episode seeds do not create independent maps.',
   'RouteScript uses the native route helper and public props; it does not learn route planning. Q uses this route waypoint as a feature and receives 85% teacher actions while training.',
   'Shutter state is public. The learned policy can choose snap_shutter, but this small sample does not establish robust timing or transfer across maps.',
   'This is a local source-function simulator, not browser, camera, latency, multi-seat, or host integration qualification.']};
 fs.writeFileSync(path.join(ROOT,'shutters-evaluation.csv'),csv(rows,['policy','run','room','seed','ticks','outcome','gates','laps','tags','score','runnerGateGoal','finishCount','replayDigest']),{mode:0o600});
 fs.writeFileSync(path.join(ROOT,'shutters-training.csv'),csv(training,['run','episode','room','seed','ticks','outcome','gates','laps','tags','score']),{mode:0o600});
 report.reportSha256Input=crypto.createHash('sha256').update(JSON.stringify(report)).digest('hex');
 fs.writeFileSync(path.join(ROOT,'shutters-report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify({evaluation,cpuSeconds:(cpu.user+cpu.system)/1e6},null,2));
}
if(require.main===module)main();
