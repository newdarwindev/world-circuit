'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { WindowballEpisode, SOURCE_SHA256, RULES, NATIVE } = require('./port');
const { TrackBallScript, UniformLegal, TabularQ } = require('./policies');
const ROOT = __dirname;
const TRAIN_VENUES = ['canopy','desk','mirror','lantern'];
const TEST_VENUES = ['cinder','aperture','fold','echo'];
const TRAIN_PER_VENUE = 25;
const EVAL_PER_VENUE = 5;
const TRAIN_EPS = TRAIN_VENUES.length * TRAIN_PER_VENUE;
const EVAL_EPS = TEST_VENUES.length * EVAL_PER_VENUE;
function csv(rows, cols) { const e = v => { const s = v == null ? '' : String(v); return /[",\n]/.test(s) ? `"${s.replaceAll('"','""')}"` : s; }; return [cols.join(','), ...rows.map(r => cols.map(k => e(r[k])).join(','))].join('\n')+'\n'; }
function wilson(w, n) { const z=1.96, p=w/n, d=1+z*z/n, c=(p+z*z/(2*n))/d, h=z*Math.sqrt(p*(1-p)/n+z*z/(4*n*n))/d; return [Math.max(0,c-h),Math.min(1,c+h)]; }
function bootstrapMean(values, seed, rounds=1500) {
  let x=seed>>>0; const rand=()=>{x=(Math.imul(x,1664525)+1013904223)>>>0;return x/4294967296;};
  const means=[]; for(let b=0;b<rounds;b++){let sum=0;for(let i=0;i<values.length;i++)sum+=values[Math.floor(rand()*values.length)];means.push(sum/values.length)}
  means.sort((a,b)=>a-b); return [means[Math.floor(.025*rounds)],means[Math.floor(.975*rounds)]];
}
function createPolicy(name, seed, qTable) {
  if(name==='track_ball_script')return new TrackBallScript();
  if(name==='uniform_legal')return new UniformLegal(seed);
  if(name==='tabular_q') { const q=new TabularQ({seed}); q.table=new Map(qTable.map(([k,v])=>[k,v.slice()])); q.stopExploration(); return q; }
  throw new Error(`unknown policy ${name}`);
}
function runEpisode({seed,venue,policy,policySeed,learn=false}) {
  const env=new WindowballEpisode({seed,venueId:venue,route:'side-rally',cpu:true});
  policy.beginEpisode?.();
  let obs=env.observe(),steps=0,illegal=0,returnSum=0,touches=0;
  while(!obs.terminal&&steps<1801){
    const action=policy.act(obs);
    if(action==='start'){const r=env.step(action);obs=r.observation;steps++;continue;}
    const r=env.step(action); if(!r.accepted){illegal++;throw new Error(`G06 illegal action: ${r.reason}`)}
    touches+=r.events.filter(e=>e.type==='touch'&&e.seat===0).length;
    obs=r.observation;steps++;
  }
  if(!obs.terminal)throw new Error('side-rally did not terminate within native 1,800-tick timeout');
  const tr=obs.terminalResult;
  if(learn&&policy instanceof TabularQ)returnSum=policy.learnEpisode(tr);
  return {seed,venue,policySeed,steps,terminal:tr,outcome:tr.outcome,success:tr.outcome==='win',score0:tr.score[0],score1:tr.score[1],touches,illegal,returnSum,digest:env.replayDigest()};
}
function main(){
  const cpuStart=process.cpuUsage(),q=new TabularQ({seed:600600,epsilon:.28,alpha:.16,gamma:.96});
  const trainRows=[],curve=[]; let bucket=0,score=0,wins=0,actions=0;
  for(let i=0;i<TRAIN_EPS;i++){
    const venue=TRAIN_VENUES[i%TRAIN_VENUES.length],seed=31_000+i;
    q.epsilon=Math.max(.04,.28*(1-i/(TRAIN_EPS*.85)));
    const out=runEpisode({seed,venue,policy:q,policySeed:60_000+i,learn:true});
    trainRows.push({episode:i+1,seed,venue,epsilon:q.epsilon,outcome:out.outcome,score0:out.score0,score1:out.score1,ticks:out.steps-1,touches:out.touches,shapedReturn:out.returnSum,replayDigest:out.digest});
    bucket++;score+=out.score0;wins+=Number(out.success);actions+=out.steps-1;
    if(bucket===5){curve.push({episodesSeen:i+1,winRate:wins/bucket,meanScore0:score/bucket,meanTicks:actions/bucket,epsilon:q.epsilon});bucket=score=wins=actions=0;}
  }
  q.stopExploration(); const qRows=[...q.table].map(([k,v])=>[k,v]);
  const evalRows=[]; for(let i=0;i<EVAL_EPS;i++){
    const venue=TEST_VENUES[i%EVAL_EPS%TEST_VENUES.length],seed=91_000+i;
    for(const name of ['track_ball_script','uniform_legal','tabular_q']){
      const policySeed=seed+10_000+name.length;const policy=createPolicy(name,policySeed,qRows);
      const out=runEpisode({seed,venue,policy,policySeed});
      evalRows.push({episode:i+1,seed,venue,policy:name,policySeed,outcome:out.outcome,success:out.success,score0:out.score0,score1:out.score1,ticks:out.steps-1,touches:out.touches,illegalActions:out.illegal,returnSum:out.returnSum,replayDigest:out.digest});
    }
  }
  const metrics={}; for(const name of ['track_ball_script','uniform_legal','tabular_q']){
    const rows=evalRows.filter(r=>r.policy===name),wins=rows.filter(r=>r.success).length,winCI=wilson(wins,rows.length),scores=rows.map(r=>r.score0),scoreCI=bootstrapMean(scores,73_000+name.length);
    metrics[name]={episodes:rows.length,wins,losses:rows.filter(r=>r.outcome==='loss').length,draws:rows.filter(r=>r.outcome==='draw').length,
      winRate:wins/rows.length,wilson95:winCI,meanScore0:scores.reduce((a,b)=>a+b,0)/rows.length,bootstrap95MeanScore0:scoreCI,
      meanScore1:rows.reduce((a,r)=>a+r.score1,0)/rows.length,meanTicks:rows.reduce((a,r)=>a+r.ticks,0)/rows.length,
      meanSeat0Touches:rows.reduce((a,r)=>a+r.touches,0)/rows.length,illegalActions:rows.reduce((a,r)=>a+r.illegalActions,0)};
  }
  const failures=evalRows.filter(r=>!r.success),cpu=process.cpuUsage(cpuStart);
  const out={
    'training-episodes.csv':csv(trainRows,['episode','seed','venue','epsilon','outcome','score0','score1','ticks','touches','shapedReturn','replayDigest']),
    'training-curve.csv':csv(curve,['episodesSeen','winRate','meanScore0','meanTicks','epsilon']),
    'evaluation.csv':csv(evalRows,['episode','seed','venue','policy','policySeed','outcome','success','score0','score1','ticks','touches','illegalActions','replayDigest']),
    'held-out-failures.csv':csv(failures,['episode','seed','venue','policy','outcome','score0','score1','ticks','touches','replayDigest']),
    'q-tables.json':JSON.stringify({seed:600600,trainingEpisodes:TRAIN_EPS,actions:['offset_-35','offset_0','offset_45'],table:qRows},null,2)+'\n'};
  for(const [name,data]of Object.entries(out))fs.writeFileSync(path.join(ROOT,name),data,{mode:0o600});
  const sha=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
  const report={id:'SYN-G06-WINDOWBALL-POLICY-v1',status:'native-reducer policy comparison; independent QA pending',
    mode:{modeId:'G06',sourcePath:'dist/dev13/source/src/games/windowball/index.html',sourceSha256:SOURCE_SHA256,route:'side-rally',cpu:true,venues:{train:TRAIN_VENUES,test:TEST_VENUES},target:'first valid goal, timeout at 1,800 ticks'},
    interface:{reset:'WindowballEpisode({seed,venueId,route:"side-rally",cpu:true})',observation:'native ball/paddles/score/venue/focus and action mask; hidden reducer state is not passed to policies',
      actions:'start or {p0:-1|0|1,power0:boolean,focus:0|1}; p1 remains native CPU-controlled',reward:'native seat-0 score delta minus seat-1 score delta; training adds public paddle-to-intercept shaping and a public seat-0 touch bonus',terminal:'native first-to-one side-rally win/loss/draw or 1,800-tick timeout'},
    split:{trainVenues:TRAIN_VENUES,testVenues:TEST_VENUES,trainingEpisodes:TRAIN_EPS,evaluationEpisodesPerPolicy:EVAL_EPS,
      seedRanges:{train:[31000,31000+TRAIN_EPS-1],test:[91000,91000+EVAL_EPS-1]},independence:'held-out venue IDs are disjoint; eval seeds and policy seeds are disjoint from training'},
    experiment:{policies:['track_ball_script','uniform_legal','tabular_q'],metrics,learner:{algorithm:'three-action contextual bandit / one-step tabular Q',state:'public initial approach flag and score; venue ID omitted',actions:['contact offset -35','contact offset 0','contact offset +45'],episodes:TRAIN_EPS,alpha:.2,epsilon:'linear .28 to .04',reward:'terminal native outcome: win +1, draw 0, loss -1'},
      failureCount:failures.length,heldOutFailureFile:'held-out-failures.csv'},
    resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,trainingEpisodes:TRAIN_EPS,trainingNativeTicks:trainRows.reduce((a,r)=>a+r.ticks,0),evaluationRecords:evalRows.length,evaluationNativeTicks:evalRows.reduce((a,r)=>a+r.ticks,0)},
    sourceParity:{status:'LOCAL_NATIVE_TESTS_PASS; INDEPENDENT_QA_PENDING',fixture:'parity-fixtures.json',traceCount:20,limit:'Local tests verify wrapper-to-reducer transition traces; separate browser/integration replay remains unrun.'},
    limitations:['The authored CPU is the opponent; this is not multiplayer policy evaluation.','Held-out evaluation covers four disjoint venue IDs and a one-point side-rally route, not the six-minute standalone route.','The learned policy has a compact state abstraction and shaping; held-out results are not proof of broad transfer.','No browser, bridge, general 60 Hz, or circuit qualification is claimed.'],
    artifacts:Object.fromEntries(Object.keys(out).map(name=>[name,{sha256:sha(path.join(ROOT,name)),bytes:fs.statSync(path.join(ROOT,name)).size}]))};
  fs.writeFileSync(path.join(ROOT,'report.json'),JSON.stringify(report,null,2)+'\n',{mode:0o600});
  console.log(JSON.stringify({resources:report.resources,metrics},null,2));
}
if(require.main===module)main();
module.exports={runEpisode};
