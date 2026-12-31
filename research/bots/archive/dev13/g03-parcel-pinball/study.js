'use strict';

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {Lcg32}=require('../common/rng');
const {ParcelEpisode,SOURCE_SHA256,RULES}=require('./port');
const {VisibleHintScript,UniformLegal,TabularQ}=require('./policies');

const ROOT=__dirname, RUNS=5, TRAIN_EPISODES=100, CHECK_EVERY=20;
const TRAIN_RULES=[{card:'BASE',tuple:[1,1,30]},{card:'P01',tuple:[2,1,30]},{card:'P02',tuple:[1,2,30]}];
const HELD_OUT={card:'P03',tuple:[3,1,30]};
function sha(file){return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')}
function csv(rows,cols){const esc=v=>{const s=v==null?'':String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return [cols.join(','),...rows.map(r=>cols.map(k=>esc(r[k])).join(','))].join('\n')+'\n'}
function digestState(state){return crypto.createHash('sha256').update(JSON.stringify(state)).digest('hex')}
function runEpisode(policy,{learn=false,fixture=false,ruleTuple=[1,1,30]}={}){
  const env=new ParcelEpisode({ruleTuple});let obs=env.observe(),frames=0,actionCount=0,returnSum=0;const transitions=[];
  while(!obs.terminal&&frames<1900){
    const before=obs,action=policy.act(before),result=env.step(action);
    if(!result.accepted)throw new Error(`illegal policy action ${action}`);
    if(action!=='wait'&&action!=='start')actionCount++;
    if(learn&&policy instanceof TabularQ)returnSum+=policy.learn(before,action,result,result.observation);
    if(fixture)transitions.push({action,stateSha256:digestState(result.observation.state),reward:result.reward,events:result.events});
    obs=result.observation;frames++;
  }
  if(!obs.terminal)throw new Error('Parcel episode exceeded timeout bound');
  return {success:obs.terminalResult.outcome==='win',result:obs.terminalResult,frames,actionCount,
    returnSum,replayDigest:env.replayDigest(),transitions:fixture?transitions:undefined};
}
function cloneTable(map){return new Map([...map].map(([k,v])=>[k,v.slice()]));}
function train(run){
  const q=new TabularQ({seed:6_500_000+run,epsilon:.35,alpha:.2,gamma:.95});const rng=new Lcg32(31_000+run);
  const rows=[],curve=[],snapshots=[];let score=0,clears=0,frames=0;
  for(let episode=1;episode<=TRAIN_EPISODES;episode++){
    q.epsilon=Math.max(.05,.35*(1-(episode-1)/(TRAIN_EPISODES*.8)));
    const chosen=TRAIN_RULES[rng.int(TRAIN_RULES.length)],out=runEpisode(q,{learn:true,ruleTuple:chosen.tuple});rows.push({run,episode,epsilon:q.epsilon,
      sourceSeed:1729,ruleCard:chosen.card,ruleTuple:chosen.tuple.join('.'),
      clear:out.success,score:out.result.score,delivered:out.result.delivered,frames:out.frames,
      shapedReturn:out.returnSum,replayDigest:out.replayDigest});
    score+=out.result.score;clears+=Number(out.success);frames+=out.frames;
    if(episode%CHECK_EVERY===0){curve.push({run,episodesSeen:episode,clearRate:clears/CHECK_EVERY,
      meanScore:score/CHECK_EVERY,meanFrames:frames/CHECK_EVERY,epsilon:q.epsilon});
      snapshots.push({episodesSeen:episode,table:cloneTable(q.table)});score=clears=frames=0;}
  }
  q.stopExploration();return {q,rows,curve,snapshots};
}
function main(){
  const cpuStart=process.cpuUsage(),trainRows=[],trainCurve=[],devRows=[],evalRows=[],qTables=[];
  for(let run=0;run<RUNS;run++){
    const learned=train(run);trainRows.push(...learned.rows);trainCurve.push(...learned.curve);
    qTables.push({run,table:[...learned.q.table]});
    for(const snap of learned.snapshots){const dev=new TabularQ({seed:7_000_000+run,epsilon:0});dev.table=cloneTable(snap.table);dev.stopExploration();
      const out=runEpisode(dev,{ruleTuple:HELD_OUT.tuple});devRows.push({run,episodesSeen:snap.episodesSeen,heldOutCard:HELD_OUT.card,
        success:out.success,score:out.result.score,delivered:out.result.delivered,frames:out.frames,replayDigest:out.replayDigest});}
    for(let episode=0;episode<5;episode++){
      const taskSeed=1_729_000+run*100+episode;
      for(const [policyName,policy] of [
        ['visible_hint_script',new VisibleHintScript()],
        ['uniform_legal',new UniformLegal(taskSeed)],
        ['tabular_q',Object.assign(new TabularQ({seed:taskSeed}),{table:cloneTable(learned.q.table)})],
      ]){
        if(policy instanceof TabularQ)policy.stopExploration();
        const out=runEpisode(policy,{ruleTuple:HELD_OUT.tuple});
        evalRows.push({run,policy:policyName,policySeed:taskSeed,taskSeed,sourceSeed:1729,ruleCard:HELD_OUT.card,ruleTuple:HELD_OUT.tuple.join('.'),
          success:out.success,outcome:out.result.outcome,score:out.result.score,delivered:out.result.delivered,
          frames:out.frames,actionCount:out.actionCount,illegalActions:0,replayDigest:out.replayDigest});
      }
    }
  }
  const sampleEfficiency=Object.fromEntries(Array.from({length:RUNS},(_,run)=>{const row=devRows.find(r=>r.run===run&&r.success);return[run,row?row.episodesSeen:null]}));
  const metrics={};for(const name of ['visible_hint_script','uniform_legal','tabular_q']){
    const rows=evalRows.filter(r=>r.policy===name);metrics[name]={episodes:rows.length,successes:rows.filter(r=>r.success).length,
      clearRate:rows.filter(r=>r.success).length/rows.length,meanScore:rows.reduce((a,r)=>a+r.score,0)/rows.length,
      meanDelivered:rows.reduce((a,r)=>a+r.delivered,0)/rows.length,meanFrames:rows.reduce((a,r)=>a+r.frames,0)/rows.length,
      illegalActions:rows.reduce((a,r)=>a+r.illegalActions,0)};
  }
  const parity=[];for(let i=0;i<20;i++){
    const policy=i%2?new UniformLegal(9_000+i):new VisibleHintScript();
    const out=runEpisode(policy,{fixture:true});parity.push({fixtureId:`g03-trace-${String(i+1).padStart(2,'0')}`,
      sourceSeed:1729,policy:i%2?'uniform_legal':'visible_hint_script',transitions:out.transitions,
      terminalResult:out.result,replayDigest:out.replayDigest});
  }
  const trainCsv=csv(trainRows,['run','episode','epsilon','sourceSeed','ruleCard','ruleTuple','clear','score','delivered','frames','shapedReturn','replayDigest']);
  const curveCsv=csv(trainCurve,['run','episodesSeen','clearRate','meanScore','meanFrames','epsilon']);
  const devCsv=csv(devRows,['run','episodesSeen','heldOutCard','success','score','delivered','frames','replayDigest']);
  const evalCsv=csv(evalRows,['run','policy','policySeed','taskSeed','sourceSeed','ruleCard','ruleTuple','success','outcome','score','delivered','frames','actionCount','illegalActions','replayDigest']);
  const failures=evalRows.filter(r=>!r.success);
  const failureCsv=csv(failures,['run','policy','policySeed','taskSeed','sourceSeed','ruleCard','ruleTuple','outcome','score','delivered','frames','actionCount','replayDigest']);
  const outputs={'training-episodes.csv':trainCsv,'training-curve.csv':curveCsv,'development-curve.csv':devCsv,'evaluation.csv':evalCsv,
    'held-out-failures.csv':failureCsv,'q-tables.json':JSON.stringify(qTables,null,2)+'\n',
    'parity-fixtures.json':JSON.stringify({id:'SYN-G03-PARCEL-TRACE-v1',rules:RULES,sourceSha256:SOURCE_SHA256,fixtures:parity},null,2)+'\n'};
  for(const [name,data] of Object.entries(outputs))fs.writeFileSync(path.join(ROOT,name),data,{mode:0o600});
  const cpu=process.cpuUsage(cpuStart), artifacts=Object.fromEntries(Object.keys(outputs).map(name=>[name,{sha256:sha(path.join(ROOT,name)),bytes:fs.statSync(path.join(ROOT,name)).size}]));
  const report={id:'SYN-G03-PARCEL-PINBALL-v1',status:'source-derived simulator; independent source parity pending',
    mode:{modeId:'G03',toy:'Parcel Pinball',sourcePath:'dist/dev13/source/src/games/game-mutation/index.html',sourceSha256:SOURCE_SHA256,
      sourceRules:'native seed 1729, target 6, base rules [1,1,30]; source aim/launch/arrival/tick/checkEnd functions',
      score:'source gate points plus wall-bounce bonus; matching target and bounce limit required'},
    interface:{reset:'ParcelEpisode({seed:1729,rules})',step:'start, move_left, move_right, launch, wait; one fixed 60 Hz tick per accepted action',
      observe:'visible native hint, score, deliveries, aim, flight, legal action list',reward:'native score delta and delivered count delta'},
    split:{sourceSeed:1729,trainingRuleCards:TRAIN_RULES.map(x=>x.card),heldOutRuleCard:HELD_OUT.card,
      independentLayoutFamilies:1,note:'The held-out task is a source-authored rule card, not a new layout; game seed remains fixed and there is no per-episode RNG.',
      leakage:'Policies receive only visible rule values, hint-derived target shape, aim presentation, score, and public flight status.'},
    experiment:{trainingRuns:RUNS,episodesPerRun:TRAIN_EPISODES,heldOutRecords:evalRows.length,
      policies:['visible_hint_script','uniform_legal','tabular_q'],
      q:{state:'visible rule tuple, target shape, visible aim position, and visible flight status',actions:['move_left','wait','move_right','launch'],
        alpha:.2,gamma:.95,epsilon:'linear from 0.35 to 0.05 by 80% of training',reward:'source score delta + 0.5 per delivery'},
      sampleEfficiency:{firstSuccessfulHeldOutCardEpisodeByRun:sampleEfficiency,checkEveryEpisodes:CHECK_EVERY},
      metrics,heldOutFailureCount:failures.length,parityFixtureCount:parity.length},
    resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:RUNS*TRAIN_EPISODES,evaluationRecords:evalRows.length},
    sourceParity:{status:'PENDING',fixture:'parity-fixtures.json',limit:'20 adapter traces are prepared; parent QA must compare observations, scores, deliveries, and terminal tick with independent source runs.'},
    limitations:['Only fixed-seed Parcel Pinball is covered; the held-out task changes an authored rule card, not the target-layout family.',
      'The visible hint already names the target shape, so the scripted baseline has direct task information.',
      'The Q table sees source card families in training and one different card at development/evaluation; this is narrow rule-card transfer only.',
      'This is not a browser input-event, full four-toy mutation series, full-circuit, or general 60 Hz result.'],
    sourcePins:{'dist/dev13/source/src/games/game-mutation/index.html':SOURCE_SHA256,
      'research/bots/g03-parcel-pinball/port.js':sha(path.join(ROOT,'port.js')),
      'research/bots/g03-parcel-pinball/policies.js':sha(path.join(ROOT,'policies.js')),
      'research/bots/g03-parcel-pinball/study.js':sha(path.join(ROOT,'study.js'))},artifacts};
  fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
  console.log(JSON.stringify({status:report.status,metrics,resources:report.resources},null,2));
}
if(require.main===module)main();
module.exports={runEpisode};
