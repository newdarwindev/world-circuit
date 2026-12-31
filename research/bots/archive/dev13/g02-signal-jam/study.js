'use strict';

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {SignalJamEpisode,SOURCE_SHA256,RULES}=require('./port');
const {VisibleMemoryScript,UniformLegal,TabularQ}=require('./policies');
const ROOT=__dirname,RUNS=5,TRAIN_EPISODES=100,CHECK_EVERY=20;
function sha(file){return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')}
function digestState(state){return shaBuffer(JSON.stringify(state))}
function shaBuffer(text){return crypto.createHash('sha256').update(text).digest('hex')}
function csv(rows,cols){const esc=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return [cols.join(','),...rows.map(r=>cols.map(k=>esc(r[k])).join(','))].join('\n')+'\n'}
function runEpisode(policy,{learn=false,capture=false}={}){
  const env=new SignalJamEpisode(),transitions=[];let obs=env.observe(),frames=0,actions=0,returnSum=0;
  while(!obs.terminal&&frames<3000){
    const before=obs,action=policy.act(before),result=env.step(action);
    if(!result.accepted)throw new Error(`illegal policy action ${action}`);
    if(action!=='wait')actions++;
    if(learn&&policy instanceof TabularQ)returnSum+=policy.learn(before,action,result,result.observation);
    if(capture)transitions.push({action,stateSha256:digestState(result.observation.state),reward:result.reward,events:result.events});
    obs=result.observation;frames++;
  }
  if(!obs.terminal)throw new Error('Signal Jam exceeded timeout bound');
  return {success:obs.terminalResult.outcome==='win',result:obs.terminalResult,frames,actions,returnSum,
    replayDigest:env.replayDigest(),transitions:capture?transitions:undefined};
}
function train(run){
  const q=new TabularQ({seed:5_500_000+run,epsilon:.5,alpha:.2,gamma:.95}),rows=[],curve=[];
  let score=0,clears=0,frames=0;
  for(let episode=1;episode<=TRAIN_EPISODES;episode++){
    q.epsilon=Math.max(.05,.5*(1-(episode-1)/(TRAIN_EPISODES*.8)));
    const out=runEpisode(q,{learn:true});rows.push({run,episode,epsilon:q.epsilon,sourceSeed:104,clear:out.success,
      score:out.result.score[0],signals:out.result.signals,errors:out.result.errors,frames:out.frames,
      shapedReturn:out.returnSum,replayDigest:out.replayDigest});
    score+=out.result.score[0];clears+=Number(out.success);frames+=out.frames;
    if(episode%CHECK_EVERY===0){curve.push({run,episodesSeen:episode,clearRate:clears/CHECK_EVERY,
      meanScore:score/CHECK_EVERY,meanFrames:frames/CHECK_EVERY,epsilon:q.epsilon});score=clears=frames=0;}
  }
  q.stopExploration();return {q,rows,curve};
}
function cloneTable(map){return new Map([...map].map(([k,v])=>[k,v.slice()]))}
function main(){
  const cpuStart=process.cpuUsage(),trainRows=[],curve=[],evalRows=[],qTables=[];
  for(let run=0;run<RUNS;run++){
    const result=train(run);trainRows.push(...result.rows);curve.push(...result.curve);qTables.push({run,table:[...result.q.table]});
    for(let index=0;index<5;index++){
      const policySeed=7_000_000+run*100+index;
      const q=Object.assign(new TabularQ({seed:policySeed}),{table:cloneTable(result.q.table)});q.stopExploration();
      for(const [name,policy] of [['visible_memory_script',new VisibleMemoryScript()],['uniform_legal',new UniformLegal(policySeed)],['tabular_q',q]]){
        const out=runEpisode(policy);evalRows.push({run,policy:name,policySeed,sourceSeed:104,
          success:out.success,outcome:out.result.outcome,score:out.result.score[0],signals:out.result.signals,
          errors:out.result.errors,frames:out.frames,actionCount:out.actions,replayDigest:out.replayDigest});
      }
    }
  }
  const metrics={};for(const name of ['visible_memory_script','uniform_legal','tabular_q']){
    const rows=evalRows.filter(r=>r.policy===name);metrics[name]={episodes:rows.length,successes:rows.filter(r=>r.success).length,
      clearRate:rows.filter(r=>r.success).length/rows.length,meanScore:rows.reduce((a,r)=>a+r.score,0)/rows.length,
      meanErrors:rows.reduce((a,r)=>a+r.errors,0)/rows.length,meanFrames:rows.reduce((a,r)=>a+r.frames,0)/rows.length,
      timeouts:rows.filter(r=>r.outcome==='loss'&&r.signals<4&&r.errors<3).length};
  }
  const failures=evalRows.filter(r=>!r.success),fixtures=[];
  for(let i=0;i<20;i++){
    const policy=i%2?new UniformLegal(8_000+i):new VisibleMemoryScript(),out=runEpisode(policy,{capture:true});
    fixtures.push({fixtureId:`g02-trace-${String(i+1).padStart(2,'0')}`,sourceSeed:104,
      policy:i%2?'uniform_legal':'visible_memory_script',transitions:out.transitions,
      terminalResult:out.result,replayDigest:out.replayDigest});
  }
  const trainCsv=csv(trainRows,['run','episode','epsilon','sourceSeed','clear','score','signals','errors','frames','shapedReturn','replayDigest']);
  const curveCsv=csv(curve,['run','episodesSeen','clearRate','meanScore','meanFrames','epsilon']);
  const evalCsv=csv(evalRows,['run','policy','policySeed','sourceSeed','success','outcome','score','signals','errors','frames','actionCount','replayDigest']);
  const failCsv=csv(failures,['run','policy','policySeed','sourceSeed','outcome','score','signals','errors','frames','actionCount','replayDigest']);
  const outputs={'training-episodes.csv':trainCsv,'training-curve.csv':curveCsv,'evaluation.csv':evalCsv,
    'held-out-failures.csv':failCsv,'q-tables.json':JSON.stringify(qTables,null,2)+'\n',
    'parity-fixtures.json':JSON.stringify({id:'SYN-G02-SIGNAL-TRACE-v1',sourceSha256:SOURCE_SHA256,rules:RULES,fixtures},null,2)+'\n'};
  for(const [name,data]of Object.entries(outputs))fs.writeFileSync(path.join(ROOT,name),data,{mode:0o600});
  const cpu=process.cpuUsage(cpuStart),artifacts=Object.fromEntries(Object.keys(outputs).map(name=>[name,{sha256:sha(path.join(ROOT,name)),bytes:fs.statSync(path.join(ROOT,name)).size}]));
  const report={id:'SYN-G02-SIGNAL-JAM-v1',status:'source-derived simulator; independent source parity pending',
    mode:{modeId:'G02-Signal-Jam',sourcePath:'dist/dev13/source/src/games/zoo-shift/index.html',sourceSha256:SOURCE_SHA256,
      variant:'solo pass-and-play Signal Jam only',sourceRules:'native 3/4-symbol signals, shuffled four-room legend, four cleared signals, three-error loss, one first-error penalty, optional 2-second replay cost',
      contentSeed:104},
    interface:{reset:'SignalJamEpisode({seed:104,rules})',step:'switch, room_0..room_3, wait; one action then one 60 Hz timer update',
      observe:'transmitter sees code; receiver sees shuffled room legend; policies retain prior observations',
      reward:'native score delta, signal delta, and error delta'},
    split:{patternFamilies:1,trainEpisodes:RUNS*TRAIN_EPISODES,heldOutRecords:evalRows.length,
      caveat:'The source content seed is fixed to 104 in every reset. Policy-seed rows repeat the same deterministic content and are not held-out layout families.'},
    experiment:{trainingRuns:RUNS,episodesPerRun:TRAIN_EPISODES,policies:['visible_memory_script','uniform_legal','tabular_q'],
      q:{state:'remembered next shape, visible shuffled room legend, public step count',actions:['room_0','room_1','room_2','room_3'],
        alpha:.2,gamma:.95,epsilon:'linear from .5 to .05 by 80% of training',reward:'native score delta + 1 per signal - 2 per added error'},
      metrics,heldOutFailureCount:failures.length,parityFixtureCount:fixtures.length},
    resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:RUNS*TRAIN_EPISODES,evaluationRecords:evalRows.length},
    sourceParity:{status:'PENDING',fixture:'parity-fixtures.json',limit:'20 action/state traces prepared for separate source QA replay; current tests cover visibility, deterministic reset, and terminal rules.'},
    limitations:['Only Signal Jam in solo pass-and-play mode is ported; other Zoo Shift games and duo behavior are excluded.',
      'The policy can remember the code shown during transmitter view, matching the intended game information flow.',
      'Every episode uses source content seed 104; the reported evaluation reuses one deterministic sequence family.',
      'The wrapper supplies a 60 Hz action/timer boundary but does not exercise browser events, rendering, or WCBridge.',
      'This is not full G02 shift or circuit evidence and does not establish general 60 Hz qualification.'],
    sourcePins:{'dist/dev13/source/src/games/zoo-shift/index.html':SOURCE_SHA256,
      'research/bots/g02-signal-jam/port.js':sha(path.join(ROOT,'port.js')),
      'research/bots/g02-signal-jam/policies.js':sha(path.join(ROOT,'policies.js')),
      'research/bots/g02-signal-jam/study.js':sha(path.join(ROOT,'study.js'))},artifacts};
  fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
  console.log(JSON.stringify({status:report.status,metrics,resources:report.resources},null,2));
}
if(require.main===module)main();
module.exports={runEpisode};
