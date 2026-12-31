'use strict';
const fs=require('node:fs'),path=require('node:path');
const {wilson}=require('./common/metrics');
const root=__dirname;
const slots=['g01-last-light','g02-signal-jam','g03-parcel-pinball','g04-camera-tag','g05-world-anarchy','g06-windowball','g07-perspective-break','g08-mimic'];
function main(){
 const modes={};
 for(const slot of slots){
  const folder=path.join(root,slot),report=JSON.parse(fs.readFileSync(path.join(folder,'report.json'),'utf8'));
  const metrics=report.experiment?.metrics||report.evaluation?.metrics||report.metrics;
  if(!metrics)throw new Error(`no evaluation metrics in ${slot}`);
  const policies={};
  for(const[name,m]of Object.entries(metrics)){
   const trials=m.episodes??0,successes=m.wins??m.successes??0;
   policies[name]={trials,successes,rate:trials?successes/trials:null,wilson95:wilson(successes,trials)};
  }
  const failuresFile=path.join(folder,'held-out-failures.csv');
  const failureRows=fs.existsSync(failuresFile)?Math.max(0,fs.readFileSync(failuresFile,'utf8').trimEnd().split('\n').length-1):null;
  modes[slot]={sourcePath:(report.mode||report.task).sourcePath,sourceSha256:(report.mode||report.task).sourceSha256,
   heldOutScope:report.split||null,policies,failureRows,
   independenceLimit:slot==='g02-signal-jam'?'one fixed source-content sequence; repeats are policy seeds, not independent layouts':
    slot==='g03-parcel-pinball'?'one source seed and one held-out authored rule card':
    slot==='g01-last-light'?'one held-out order family; prompt wording variants are correlated':
    slot==='g04-camera-tag'?'two deterministic rooms; policy-seed repetitions do not add layouts':
    slot==='g07-perspective-break'?'only two route-variation bits exist in source':
    slot==='g06-windowball'?'four held-out venue IDs; 20 deterministic seeds share these authored venues':
    slot==='g05-world-anarchy'?'five held-out course seeds':
    'held-out permutation families are sampled with per-pattern deterministic seed pools'};
 }
 const output={id:'SYN-WC-PER-MODE-CI-v1',method:'Wilson score 95% interval for per-mode binary success/win rate; no normal approximation',modes,
  limits:['Trials with repeated deterministic content are reported with their actual repeated task scope; intervals do not imply independent layouts.',
   'Mean-score intervals are omitted here because reward scales differ by game and source/game studies retain any mode-specific score analysis.']};
 fs.writeFileSync(path.join(root,'mode-confidence.json'),JSON.stringify(output,null,2)+'\n',{mode:0o600});
 console.log(JSON.stringify(Object.fromEntries(Object.entries(modes).map(([k,v])=>[k,v.policies])),null,2));
}
if(require.main===module)main();module.exports={main};
