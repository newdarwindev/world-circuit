'use strict';

const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {MODES,THREE_STOP,runCircuit,wilson}=require('./harness');
const ROOT=__dirname, REPS=8, THREE_REPS=12;
function sha(file){return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')}
function csv(rows,cols){const esc=v=>{const s=v==null?'':typeof v==='object'?JSON.stringify(v):String(v);return /[",\n]/.test(s)?`"${s.replaceAll('"','""')}"`:s};return[cols.join(','),...rows.map(r=>cols.map(k=>esc(r[k])).join(','))].join('\n')+'\n'}
function main(){
 const freshEnsemble=process.argv.includes('--fresh-ensemble');
 const split=freshEnsemble?'test-fresh':'test';
 const suffix=freshEnsemble?'-ensemble-fresh':'';
 const start=process.cpuUsage(),circuitRows=[],stageRows=[];
 for(let i=0;i<REPS;i++){
  const seed=0x5eed0000+i*7919;
  for(const policy of ['random','scripted','learned']){
   const run=runCircuit(seed,policy,{split});
   circuitRows.push({route:run.route,policy,run:i,seed,success:run.complete,successfulStops:run.successfulStops,totalStops:run.totalStops,
     normalizedReward:run.normalizedReward,failureSlot:run.stages.find(s=>!s.success)?.slot||'',failureOutcome:run.stages.find(s=>!s.success)?.outcome||'',
     decisions:run.stages.reduce((a,s)=>a+s.decisions,0)});
   for(const s of run.stages)stageRows.push({...s,route:run.route,run:i});
  }
 }
 for(let i=0;i<THREE_REPS;i++){
  const seed=0x3c1c0000+i*104729;
  for(const policy of ['random','scripted','learned']){
   const run=runCircuit(seed,policy,{threeStop:true,split});
   circuitRows.push({route:run.route,policy,run:i,seed,success:run.complete,successfulStops:run.successfulStops,totalStops:run.totalStops,
     normalizedReward:run.normalizedReward,failureSlot:run.stages.find(s=>!s.success)?.slot||'',failureOutcome:run.stages.find(s=>!s.success)?.outcome||'',
     decisions:run.stages.reduce((a,s)=>a+s.decisions,0)});
   for(const s of run.stages)stageRows.push({...s,route:run.route,run:i});
  }
 }
 const summaries=[];
 for(const route of ['full-eight-stop','heldout-three-stop'])for(const policy of ['random','scripted','learned']){
  const rows=circuitRows.filter(x=>x.route===route&&x.policy===policy),wins=rows.filter(x=>x.success).length;
  const wilson95=wilson(wins,rows.length);
  summaries.push({route,policy,episodes:rows.length,complete:wins,completionRate:wins/rows.length,
    wilson95Low:wilson95[0],wilson95High:wilson95[1],meanStops:rows.reduce((a,x)=>a+x.successfulStops,0)/rows.length,
    failureCounts:Object.fromEntries((route==='full-eight-stop'?MODES:THREE_STOP).map(slot=>[slot,rows.filter(x=>x.failureSlot===slot).length]))});
 }
 const failures=circuitRows.filter(x=>!x.success),perMode=[];
 for(const route of ['full-eight-stop','heldout-three-stop'])for(const slot of (route==='full-eight-stop'?MODES:THREE_STOP))for(const policy of ['random','scripted','learned']){
  const rows=stageRows.filter(x=>x.route===route&&x.slot===slot&&x.policy===policy),wins=rows.filter(x=>x.success).length,ci=wilson(wins,rows.length);
  perMode.push({route,slot,policy,episodes:rows.length,wins,winRate:rows.length?wins/rows.length:null,
    wilson95Low:ci?.[0]??null,wilson95High:ci?.[1]??null,meanNativeReward:rows.length?rows.reduce((a,x)=>a+x.nativeReward,0)/rows.length:null,
    meanDecisions:rows.length?rows.reduce((a,x)=>a+x.decisions,0)/rows.length:null});
 }
 const outputs={
  [`circuit${suffix}-evaluation.csv`]:csv(circuitRows,['route','policy','run','seed','success','successfulStops','totalStops','normalizedReward','failureSlot','failureOutcome','decisions']),
  [`circuit${suffix}-stage-evaluation.csv`]:csv(stageRows,['route','run','slot','policy','circuitSeed','policySeed','seed','terminal','success','outcome','decisions','nativeReward','score','digest']),
  [`circuit${suffix}-failures.csv`]:csv(failures,['route','policy','run','seed','success','successfulStops','totalStops','failureSlot','failureOutcome','decisions']),
 };
 for(const [name,body]of Object.entries(outputs))fs.writeFileSync(path.join(ROOT,name),body,{mode:0o600});
 const cpu=process.cpuUsage(start),tables=Object.fromEntries([...MODES].map(slot=>{
  const qFile=path.resolve(ROOT,'..',slot,'q-tables.json'),reportFile=path.resolve(ROOT,'..',slot,'report.json');
  const file=fs.existsSync(qFile)?qFile:reportFile;
  return[slot,{file:path.relative(path.resolve(ROOT,'..','..'),file),sha256:sha(file)}];
 }));
 const report={id:freshEnsemble?'SYN-WC-CIRCUIT-ENSEMBLE-FRESH-v1':'SYN-WC-CIRCUIT-v1',status:'source-derived simulator evaluation; aggregate success is all required stops won',
  interface:{reset:'createEpisode(slot,circuitSeed,split)',observe:'frozen public episode observation and explicit native legal action mask',
   step:'one game-specific public action; adapters preserve each native game tick/decision boundary',reward:'record native reward per stop; report normalized successful-stop fraction and binary all-stop success; no cross-game raw score sum is treated as meaningful',
   terminal:'each stop must expose native terminal win; a capped or rejected episode counts as a failed stop'},
  routes:{full:{slots:MODES,repetitions:REPS,split:freshEnsemble?'fresh-test prompt variants or reset seeds from the declared held-out mode family':'each mode’s published held-out task where one exists'},
   threeStop:{slots:THREE_STOP,repetitions:THREE_REPS,split:'fixed held-out room / venues / route-seed variants for G04, G06, G07'}},
  policies:['random','scripted','learned'],policyProvenance:{learnedTables:tables,sourceManifest:require('../stage-b-source-manifest.json'),
   note:freshEnsemble?'For each mode, learned action values are the statewise arithmetic mean across all saved training runs; the resulting ensemble is frozen for evaluation. Tables remain mode-specific.':'Learned tables are mode-specific artifacts; their training budgets and held-out limits are reported per mode. No cross-mode transfer or common reward scale is claimed.'},
  summary:summaries,perMode,
  confidenceIntervals:{method:'Wilson 95% interval for win/completion proportions',note:'Intervals treat each seeded circuit trial as one observation; deterministic content families may be repeated and are not independent layout samples.'},
  failureAnalysis:{failureRows:failures.length,files:{allStops:'circuit'+suffix+'-stage-evaluation.csv',failedCircuits:'circuit'+suffix+'-failures.csv'},firstFailureCounts:Object.fromEntries(summaries.map(s=>[`${s.route}:${s.policy}`,s.failureCounts]))},
  resources:{cpuSeconds:(cpu.user+cpu.system)/1e6,fullCircuitRuns:REPS*3,threeStopRuns:THREE_REPS*3},
  limitations:['This is a local synthetic evaluator. It does not use browsers, real inputs, application control, or game data outside these source files.',
   'The three-stop route is a focused regression on G04/G06/G07, not a random sample of every possible three-game subset.',
   'The full eight-stop route combines mode-specific held-out tasks; it does not establish World Circuit product acceptance or general 60 Hz performance.',
   'Confidence intervals do not turn repeated policy seeds on one deterministic layout into independent layout evidence.']};
 report.artifacts=Object.fromEntries(Object.keys(outputs).map(name=>[name,{sha256:sha(path.join(ROOT,name)),bytes:fs.statSync(path.join(ROOT,name)).size}]));
 const reportName=freshEnsemble?'ensemble-fresh-report.json':'report.json';
 fs.writeFileSync(path.join(ROOT,reportName),JSON.stringify(report,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify({summaries,perMode,resources:report.resources},null,2));
}
if(require.main===module)main();
module.exports={main,csv};
