'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {spawnSync}=require('node:child_process');
const crypto=require('node:crypto');
const scale=require('./scale.cjs');
const root=path.resolve(__dirname,'../../..');
const gameTest=path.join(root,'tests/game-mutation/ballot.test.cjs');
const run=spawnSync(process.execPath,[gameTest],{cwd:root,encoding:'utf8'});
if(run.status!==0)throw new Error(run.stderr||run.stdout||'Game Mutation ballot CPU fixture failed');
const hash=file=>crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const report=scale.makeReport();
report.gameMutationCpu={status:'passed',stdout:run.stdout.trim(),testSha256:hash(gameTest),
  command:'node tests/game-mutation/ballot.test.cjs'};
const output=path.join(__dirname,'report.json');
fs.writeFileSync(output,JSON.stringify(report,null,2)+'\n',{mode:0o600});
process.stdout.write(JSON.stringify({output:path.relative(root,output),fixtureDigest:report.fixtureDigest,
  deterministicOutcomeDigest:report.deterministicOutcomeDigest,
  gameplay:report.gameplay.map(({seatCount,engine,pollCount,receiptCount,eventCount,peakQueue,replayComparisons,mismatches,elapsedMs})=>
    ({seatCount,engine,pollCount,receiptCount,eventCount,peakQueue,replayComparisons,mismatches,elapsedMs})),
  qualification:report.qualification.map(({seatCount,pollCount,receiptCount,eventCount,peakQueue,replayComparisons,mismatches,elapsedMs})=>
    ({seatCount,pollCount,receiptCount,eventCount,peakQueue,replayComparisons,mismatches,elapsedMs})),
  gameMutation:report.gameMutationCpu.status})+'\n');
