'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const ROOT = __dirname;
const sha = p => crypto.createHash('sha256').update(fs.readFileSync(path.resolve(ROOT, p))).digest('hex');
function parseCsv(text) {
  const rows=[]; let row=[], cell='', quoted=false;
  for (let i=0;i<text.length;i++) {
    const c=text[i];
    if (quoted) { if (c==='"' && text[i+1]==='"') { cell+='"'; i++; } else if (c==='"') quoted=false; else cell+=c; }
    else if (c==='"') quoted=true;
    else if (c===',') { row.push(cell); cell=''; }
    else if (c==='\n') { row.push(cell); rows.push(row); row=[]; cell=''; }
    else if (c!=='\r') cell+=c;
  }
  if (cell.length || row.length) { row.push(cell); rows.push(row); }
  const [header,...body]=rows;
  return body.filter(r=>r.length===header.length).map(r=>Object.fromEntries(header.map((h,i)=>[h,r[i]])));
}
const bool = v => v === 'true' || v === '1';
const n = v => v === '' || v == null ? null : Number(v);
const baseline = { episodes:0, algorithm:'none; hand-coded policy', checkpointEfficiency:null };
const configs = [
 {game:'G01',variant:'Last Light',dir:'g01-last-light',csv:'evaluation.csv',report:'report.json',sourceKey:'g01-last-light',learnedTable:'q-tables.json',policies:{visible_cue_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:2000,detail:'5 training runs × 400 episodes'},reward:r=>n(r.score),unit:'native score points (0–3)',coverage:'5 held-out prompts × 5 policy realizations; one held-out order family',outcome:'outcome'},
 {game:'G02',variant:'Signal Jam',dir:'g02-signal-jam',csv:'evaluation.csv',report:'report.json',sourceKey:'g02-signal-jam',learnedTable:'q-tables.json',policies:{visible_memory_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:500,detail:'5 runs × 100 episodes'},reward:r=>n(r.score),unit:'native score points',coverage:'25 policy-seed trials on fixed source content seed 104 (one content family)',outcome:'outcome'},
 {game:'G03',variant:'Parcel Pinball',dir:'g03-parcel-pinball',csv:'evaluation.csv',report:'report.json',sourceKey:'g03-parcel-pinball',learnedTable:'q-tables.json',policies:{visible_hint_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:500,detail:'5 runs × 100 episodes; checkpoint every 20'},reward:r=>n(r.score),unit:'native delivered parcel score points',coverage:'25 policy-seed trials on source seed 1729 and held-out P03 rule card (one card family)',outcome:'outcome'},
 {game:'G04',variant:'Camera Tag Classic',dir:'g04-camera-tag',csv:'evaluation.csv',report:'report.json',sourceKey:'g04-camera-tag',policies:{source_route_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:9,detail:'3 runs × 3 episodes; 85% source-route teacher in Q training'},reward:r=>n((r.score||'').split(',')[0]),unit:'runner native score points (first score component)',coverage:'8 scripted, 8 random, 12 learned trials on held-out authored room 1; training room 0',outcome:'outcome'},
 {game:'G04',variant:'Camera Tag Shutters',dir:'g04-camera-tag',csv:'shutters-evaluation.csv',report:'shutters-report.json',trainingFile:'shutters-training.csv',sourceKey:'g04-camera-tag',policies:{source_route_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:6,detail:'2 runs × 3 episodes; 85% source-route teacher'},reward:r=>n(r.score),unit:'runner native score points',coverage:'8 held-out room-1 episodes per policy; terminal outcomes and gate counts retained',outcome:'outcome'},
 {game:'G05',variant:'World Anarchy',dir:'g05-world-anarchy',csv:'evaluation.csv',report:'report.json',sourceKey:'g05-world-anarchy',learnedTable:'q-tables.json',policies:{edge_jump_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:200,detail:'5 runs × 40 episodes'},reward:r=>n(r.score),unit:'native score points',coverage:'5 held-out environment seeds × 5 policy realizations; fixed four-room course',outcome:'outcome'},
 {game:'G06',variant:'Windowball',dir:'g06-windowball',csv:'evaluation.csv',report:'report.json',sourceKey:'g06-windowball',learnedTable:'q-tables.json',policies:{track_ball_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:100,detail:'100 one-step contextual bandit episodes'},reward:r=>n(r.score0),unit:'seat-0 native goals (point count); seat-1 score reported separately',coverage:'20 held-out side-rally trials across four disjoint venue IDs; seat 0 vs authored CPU',outcome:'outcome'},
 {game:'G07',variant:'Perspective Break',dir:'g07-perspective-break',csv:'evaluation.csv',report:'report.json',sourceKey:'g07-perspective-break',learnedTable:'q-tables.json',policies:{cooperative_route_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:150,detail:'5 runs × 30 episodes; one public route demonstration per run and 3000-frame cap'},reward:r=>n(r.score),unit:'native team score points',coverage:'50 policy-seed trials on held-out source seed 107; source has two route variation bits',outcome:'outcome'},
 {game:'G08',variant:'Monster Mimic ordinary',dir:'g08-mimic',csv:'fresh-evaluation.csv',report:'fresh-report.json',trainingFile:'fresh-training-episodes.csv',sourceKey:'g08-mimic',learnedTable:'fresh-q-tables.json',policies:{memory_script:'scripted',uniform_legal:'random',tabular_q:'learned'},budgets:{episodes:2000,detail:'5 runs × 400 episodes; disjoint train/development/test pattern families'},reward:r=>n(r.reward),unit:'native normalized reward units (P1 score / 100)',coverage:'120 held-out rows per policy across 24 unseen full-pattern codes (5 run/policy realizations)',outcome:'outcome'},
];
function typedEpisode(row) {
  const out={};
  for (const [k,v] of Object.entries(row)) {
    if (v==='true'||v==='false') out[k]=bool(v);
    else if (v!=='' && Number.isFinite(Number(v))) out[k]=Number(v);
    else if ((k==='score'||k.endsWith('Json')) && /^[{[]/.test(v)) {
      try { out[k]=JSON.parse(v); } catch { out[k]=v; }
    }
    else out[k]=v;
  }
  return out;
}
const sha256Text = text => crypto.createHash('sha256').update(text).digest('hex');
function failureCauses(rows, outcomeField) {
  const fail=rows.filter(r=>String(r[outcomeField]||'').toLowerCase()!=='win');
  const causes={};
  for (const row of fail) {
    for (const k of ['outcome','terminalReason','winner','truncated','timeout','timeouts','illegalActions','errors','failureSlot','failureOutcome']) {
      const v=row[k]; if (v!==undefined && v!=='' && v!=='false' && v!=='0') causes[`${k}=${v}`]=(causes[`${k}=${v}`]||0)+1;
    }
  }
  return {failedEpisodes:fail.length, observed:causes};
}
function build() {
 const manifest=JSON.parse(fs.readFileSync(path.join(ROOT,'stage-b-source-manifest.json'),'utf8'));
 if (manifest.releaseReference) {
   const releasePath=path.resolve(ROOT,'../..',manifest.releaseReference.path);
   if (sha(releasePath)!==manifest.releaseReference.sha256 || manifest.productSha256!==manifest.releaseReference.sha256) throw new Error('sealed product release digest mismatch');
 }
 for (const [id,pin] of Object.entries(manifest.games)) {
   if (sha(path.resolve(ROOT,'../..',pin.path))!==pin.sha256) throw new Error(`source digest mismatch: ${id}`);
   if (pin.extractedGameplaySha256) {
     const source=fs.readFileSync(path.resolve(ROOT,'../..',pin.path),'utf8');
     const start=source.indexOf('const rooms=['), end=source.indexOf('// All art is drawn',start);
     if (start<0||end<0||sha256Text(source.slice(start,end))!==pin.extractedGameplaySha256) throw new Error(`extracted gameplay digest mismatch: ${id}`);
   }
 }
 const games=[];
 for (const c of configs) {
   const rawPath=`${c.dir}/${c.csv}`, reportPath=`${c.dir}/${c.report}`;
   const rows=parseCsv(fs.readFileSync(path.join(ROOT,rawPath),'utf8'));
   const report=JSON.parse(fs.readFileSync(path.join(ROOT,reportPath),'utf8'));
   const groups=new Map();
   for (const r of rows) { const p=r.policy; if (!groups.has(p)) groups.set(p,[]); groups.get(p).push(r); }
   for (const [policy,kind] of Object.entries(c.policies)) {
     const rs=groups.get(policy)||[];
     if (!rs.length) throw new Error(`no episodes for ${c.game}/${c.variant}/${policy}`);
     const wins=rs.filter(r=>String(r[c.outcome]||'').toLowerCase()==='win' || bool(r.success)).length;
     const draws=rs.filter(r=>String(r[c.outcome]||'').toLowerCase()==='draw').length;
     const losses=rs.length-wins-draws;
     const rewards=rs.map(c.reward).filter(Number.isFinite);
     const summary={game:c.game,variant:c.variant,policy:kind,policyId:policy,episodes:rs.length,
       wins,draws,losses,meanActualReward:rewards.length?rewards.reduce((a,b)=>a+b,0)/rewards.length:null,rewardUnit:c.unit,
       trainingBudget:kind==='learned'?c.budgets:baseline,
       checkpointEfficiency:kind==='learned'?(report.experiment?.sampleEfficiency||report.sampleEfficiency||report.training?.sampleEfficiency||report.learner?.sampleEfficiency||null):null,
       heldOutCoverage:c.coverage,failureCauses:failureCauses(rs,c.outcome),limitations:Array.isArray(report.limitations)?report.limitations:[report.split?.limits||report.mode?.variant||'No additional mode-specific limitations declared in the source report.'],
       rawDataPaths:[rawPath],episodeRows:rs.map(typedEpisode),
       provenance:{sourcePath:manifest.games[c.sourceKey].path,sourceSha256:manifest.games[c.sourceKey].sha256,
         reportPath,reportSha256:sha(reportPath),rawCsvSha256:sha(rawPath),policyPath:`${c.dir}/policies.js`,policySha256:sha(`${c.dir}/policies.js`),
         trainingDataPath:kind==='learned'&&(c.trainingFile||'training-episodes.csv')&&fs.existsSync(path.join(ROOT,c.dir,c.trainingFile||'training-episodes.csv'))?`${c.dir}/${c.trainingFile||'training-episodes.csv'}`:null,
         trainingDataSha256:kind==='learned'&&fs.existsSync(path.join(ROOT,c.dir,c.trainingFile||'training-episodes.csv'))?sha(`${c.dir}/${c.trainingFile||'training-episodes.csv'}`):null,
         learnedTablePath:kind==='learned'&&c.learnedTable&&fs.existsSync(path.join(ROOT,c.dir,c.learnedTable))?`${c.dir}/${c.learnedTable}`:null,
         learnedTableSha256:kind==='learned'&&c.learnedTable&&fs.existsSync(path.join(ROOT,c.dir,c.learnedTable))?sha(`${c.dir}/${c.learnedTable}`):null}};
     games.push(summary);
   }
 }
 const circuitRows=parseCsv(fs.readFileSync(path.join(ROOT,'circuit/circuit-ensemble-fresh-evaluation.csv'),'utf8'));
 const stageRows=parseCsv(fs.readFileSync(path.join(ROOT,'circuit/circuit-ensemble-fresh-stage-evaluation.csv'),'utf8'));
 const circuitReport=JSON.parse(fs.readFileSync(path.join(ROOT,'circuit/ensemble-fresh-report.json'),'utf8'));
 const circuit=[];
 for (const route of ['full-eight-stop','heldout-three-stop']) for (const policy of ['random','scripted','learned']) {
   const rs=circuitRows.filter(r=>r.route===route&&r.policy===policy);
   const vals=rs.map(r=>n(r.normalizedReward)).filter(Number.isFinite);
   circuit.push({route,policy,episodes:rs.length,wins:rs.filter(r=>bool(r.success)).length,draws:0,losses:rs.filter(r=>!bool(r.success)).length,
     meanActualReward:vals.length?vals.reduce((a,b)=>a+b,0)/vals.length:null,rewardUnit:'normalized successful-stop fraction (successfulStops / totalStops); same circuit route only',
     trainingBudget:policy==='learned'?{episodes:'pretrained per-game tables; no circuit training',detail:'loaded tables recorded in circuit report'}:baseline,
     checkpointEfficiency:null,heldOutCoverage:route==='full-eight-stop'?'8 held-out full-circuit seeds across all eight stops':'12 held-out three-stop circuit seeds across G04/G06/G07',
     failureCauses:{failedEpisodes:rs.filter(r=>!bool(r.success)).length,observed:Object.fromEntries(rs.filter(r=>!bool(r.success)).map(r=>[`${r.failureSlot}:${r.failureOutcome}`,(rs.filter(x=>!bool(x.success)&&`${x.failureSlot}:${x.failureOutcome}`===`${r.failureSlot}:${r.failureOutcome}`).length)]))},
     limitations:['Circuit success requires every selected stop to win; native per-game rewards remain separate and are not summed.', 'Simulator-level policy evaluation, not human or browser control.'],
     rawDataPaths:['circuit/circuit-ensemble-fresh-evaluation.csv','circuit/circuit-ensemble-fresh-stage-evaluation.csv'],episodeRows:rs.map(typedEpisode),
     stageEpisodeRows:stageRows.filter(r=>r.route===route&&r.policy===policy).map(typedEpisode),
     provenance:{reportPath:'circuit/ensemble-fresh-report.json',reportSha256:sha('circuit/ensemble-fresh-report.json'),
       harnessPath:'circuit/harness.js',harnessSha256:sha('circuit/harness.js'),sourceManifestPath:'stage-b-source-manifest.json',sourceManifestSha256:sha('stage-b-source-manifest.json'),
       learnedTablePins:circuitReport.policyProvenance?.learnedTables||null,
       evaluationSha256:sha('circuit/circuit-ensemble-fresh-evaluation.csv'),stageEvaluationSha256:sha('circuit/circuit-ensemble-fresh-stage-evaluation.csv')}});
 }
 const sourcePins=Object.fromEntries(Object.entries(manifest.games).map(([k,v])=>[k,{path:v.path,sha256:v.sha256,...(v.extractedGameplaySha256?{extractedGameplaySha256:v.extractedGameplaySha256,extractedGameplayRegion:v.extractedGameplayRegion,priorFullFileSha256:v.priorFullFileSha256}:{})}]));
 return {schema:'wc-game-only-results-v2',scope:'Synthetic game-only simulator results; no real-world control.',sourceSnapshot:manifest.sourceSnapshot,productSha256:manifest.productSha256,releaseReference:manifest.releaseReference,
   metricsNote:'Mean actual reward is only comparable within a game variant and its named unit. Across variants, reward fields are intentionally not pooled.',gamePolicyRows:games,circuitPolicyRows:circuit,
   parityEvidence:{g08:{status:'PASS_NARROW_NATIVE_VM',evidencePath:'g08-mimic/native-parity-report-v2.json',evidenceSha256:sha('g08-mimic/native-parity-report-v2.json'),episodes:20,steps:820,supplementalLossCases:3,limitations:JSON.parse(fs.readFileSync(path.join(ROOT,'g08-mimic/native-parity-report-v2.json'),'utf8')).limitations}},
   provenance:{sourceManifestPath:'stage-b-source-manifest.json',sourceManifestSha256:sha('stage-b-source-manifest.json'),releaseReference:manifest.releaseReference,sourcePins,circuitReportPath:'circuit/ensemble-fresh-report.json',circuitReportSha256:sha('circuit/ensemble-fresh-report.json'),circuitEvaluationSha256:sha('circuit/circuit-ensemble-fresh-evaluation.csv'),circuitStageEvaluationSha256:sha('circuit/circuit-ensemble-fresh-stage-evaluation.csv')}};
}
const outPath=path.join(ROOT,'GAME-ONLY-RESULTS.json');
const rendered=JSON.stringify(build(),null,2)+'\n';
if (process.argv.includes('--check')) {
 if (!fs.existsSync(outPath)||fs.readFileSync(outPath,'utf8')!==rendered) { console.error('GAME-ONLY-RESULTS.json differs from current pinned evidence; run node research/bots/build-game-only-results.js'); process.exitCode=1; }
 else console.log('GAME-ONLY-RESULTS.json verified (27 per-game policy rows; 6 circuit policy rows).');
} else { fs.writeFileSync(outPath,rendered); console.log(`wrote ${path.relative(process.cwd(),outPath)}`); }
