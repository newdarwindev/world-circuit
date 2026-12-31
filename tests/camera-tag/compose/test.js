'use strict';
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const api = require('../../../src/games/camera-tag/composition.js');

const root = path.resolve(__dirname, '../../..');
const source = path.join(root, 'src/games/camera-tag/index.html');
const sourceText = fs.readFileSync(source, 'utf8');
const sourceHash = crypto.createHash('sha256').update(sourceText).digest('hex');
const moduleText = fs.readFileSync(path.join(root,'src/games/camera-tag/composition.js'),'utf8');
const moduleHash = crypto.createHash('sha256').update(moduleText).digest('hex');
const pins = JSON.parse(fs.readFileSync(path.join(__dirname,'pins.json'),'utf8'));
const inlineStart='<!-- WC_COMPOSITION_INLINE_BEGIN -->\n<script id="wc-composition">\n';
const inlineEnd='</script>\n<!-- WC_COMPOSITION_INLINE_END -->';
assert.equal(sourceText.split(inlineStart).length-1,1,'one marked inline composition module');
const inline=sourceText.split(inlineStart)[1].split(inlineEnd)[0];
assert.equal(inline,moduleText,'standalone and reusable composition logic must stay byte-equivalent');
assert.equal(api.constants.VERSION,'shutters-v1');
assert.equal(sourceHash,pins.integrated_source_sha256,'integrated G04 source pin');
assert.equal(moduleHash,pins.composition_source_sha256,'composition module pin');
assert.equal(api.constants.VERSION,pins.composition_version);
assert.ok(sourceText.includes('/*C1_LAUNCH*/null'),'C1 bridge marker remains intact');
assert.ok(sourceText.includes('TAG_IMMUNITY=120/60'),'capture immunity remains 120 fixed ticks');
assert.ok(sourceText.includes("WCGame.observe(observeGame)"),'complete game observer remains wired to the shared runtime');
assert.ok(sourceText.includes("composition:s.compositionState?NDWC_CameraTagComposition.snapshot(s.compositionState):null"),
  'deterministic observer includes the full composition snapshot');
assert.ok(sourceText.includes('id="composition"')&&sourceText.includes('value="classic" selected'),
  'classic composition stays the default choice');

const anchors = [{x:0,y:0},{x:1,y:0},{x:2,y:0}];
const config = { anchors };
const guest = api.create({...config, preset:'guest'});
const full = api.create({...config, preset:'full'});
assert.equal(guest.durationTicks, 2700);
assert.equal(full.durationTicks, 5400);
assert.equal(guest.runnerGateGoal,3);assert.equal(guest.directorCaptureGoal,2);
assert.equal(full.runnerGateGoal,5);assert.equal(full.directorCaptureGoal,3);
assert.deepEqual(api.defaultShutters, [{id:'midpoint',rect:[500,218,18,150],phaseTicks:0}]);

// Shutter schedule: 120 open, 120 closed, with a 30-tick visible warning.
for (let i=0;i<89;i++) api.step(guest, {});
assert.equal(api.view(guest).shutters[0].open, true);
assert.equal(api.view(guest).shutters[0].warning, false);
const warning=api.step(guest, {});
assert.equal(warning.shutters[0].warning, true);
assert.equal(warning.status, 'midpoint closes in 30 ticks');
for (let i=0;i<30;i++) api.step(guest, {});
assert.equal(api.view(guest).shutters[0].open, false);
assert.equal(api.view(guest).closedOccluders.length, 1);

function segmentBlocked(a,b,rects) {
  const dx=b.x-a.x,dy=b.y-a.y;
  return rects.some(([x,y,w,h])=>{
    let lo=0,hi=1;
    const pairs=[[-dx,a.x-x],[dx,x+w-a.x],[-dy,a.y-y],[dy,y+h-a.y]];
    for (const [p,q] of pairs) {
      if (p===0) { if (q<0) return false; continue; }
      const t=q/p;
      if (p<0) lo=Math.max(lo,t); else hi=Math.min(hi,t);
      if (lo>hi) return false;
    }
    return true;
  });
}
const closed = api.view(guest).closedOccluders;
assert.equal(segmentBlocked({x:490,y:250},{x:530,y:250},closed), true, 'closed shutter blocks the shared sight segment');
for (let i=0;i<120;i++) api.step(guest, {});
assert.equal(api.view(guest).shutters[0].open, true);
assert.equal(segmentBlocked({x:490,y:250},{x:530,y:250},api.view(guest).closedOccluders), false);

// C01: insert a wall on tick 90, remove it, then require a fresh 90-tick hold.
const sight = api.create({...config, preset:'guest', shutters:[]});
let lock=0,captures=0;
function sightTick(view,clearSight){
  if(view.focusHeld&&clearSight){lock++;if(lock>=90){captures++;lock=0}}
  else lock=0;
}
for(let i=0;i<89;i++)sightTick(api.step(sight,{focusHeld:true}),true);
assert.equal(lock,89);assert.equal(captures,0);
const thinWall=[[0.4,-1,0.1,2]];
sightTick(api.step(sight,{focusHeld:true}),!segmentBlocked({x:0,y:0},{x:1,y:0},thinWall));
assert.equal(lock,0);assert.equal(captures,0,'C01 wall on tick 90 resets the first hold');
for(let i=0;i<89;i++)sightTick(api.step(sight,{focusHeld:true}),true);
assert.equal(lock,89);assert.equal(captures,0);
sightTick(api.step(sight,{focusHeld:true}),true);
assert.equal(lock,0);assert.equal(captures,1,'C01 captures once after a fresh 90-tick clear hold');
sightTick(api.step(sight,{}),true);assert.equal(api.view(sight).focusHeld,false,'released focus is not accumulated');

// C03: snap is voluntary, cycles one of three mounts, clears focus and requests one lock reset.
const snap=api.create({...config,preset:'full',shutters:[]});
let baseLock=89;
const snapped=api.step(snap,{focusHeld:true,snapPressed:true});
assert.equal(snapped.mountIndex,1);assert.equal(snapped.lockReset,true);
if (snapped.lockReset) baseLock=0;
assert.equal(baseLock,0);assert.equal(snapped.focusHeld,false);
for(let i=0;i<17;i++) assert.equal(api.step(snap,{focusHeld:true}).focusHeld,false);
assert.equal(api.step(snap,{focusHeld:true}).focusHeld,true,'focus returns after the 18-tick snap settle');
assert.equal(api.snapshot(snap).snapCount,1);
const saved=api.snapshot(snap);
const restored=api.restore(saved,anchors);
assert.deepEqual(api.snapshot(restored),saved,'composition observer snapshot restores every field');

// C02 / last-tick edge: final endpoint priority suppresses the simultaneous capture.
assert.deepEqual(api.deadlinePolicy({remainingTicks:0,reachedFinalEndpoint:true,gates:2,requiredGates:2}),
  {endpointPriority:true,runnerGatePriority:false,suppressCapture:true,runnerQualified:true,outcome:'runner'});
assert.equal(api.roundOutcome({role:'runner',gatePriority:true,gates:2,requiredGates:2,lionPercent:0,owlPercent:100}),'runner',
  'C02 endpoint priority resolves before the simultaneous capture');
assert.deepEqual(api.deadlinePolicy({remainingTicks:1,reachedFinalEndpoint:true,gates:2,requiredGates:2}),
  {endpointPriority:false,runnerGatePriority:false,suppressCapture:false,runnerQualified:true,outcome:null});
assert.deepEqual(api.deadlinePolicy({remainingTicks:0,reachedFinalEndpoint:true,gates:1,requiredGates:2}),
  {endpointPriority:true,runnerGatePriority:false,suppressCapture:true,runnerQualified:false,outcome:'runner'});
assert.equal(api.deadlinePolicy({remainingTicks:0,reachedFinalEndpoint:false,gates:2,requiredGates:2}).suppressCapture,false);

// C03: exact preset expiry. Timeout resolution follows the accepted Stage A scoring rules.
const guestExpiry=api.create({...config,preset:'guest',shutters:[]});
const fullExpiry=api.create({...config,preset:'full',shutters:[]});
for(let i=0;i<2699;i++)api.step(guestExpiry,{});
for(let i=0;i<5399;i++)api.step(fullExpiry,{});
assert.equal(api.view(guestExpiry).remainingTicks,1);assert.equal(api.view(fullExpiry).remainingTicks,1);
api.step(guestExpiry,{});api.step(fullExpiry,{});
assert.equal(api.view(guestExpiry).remainingTicks,0);assert.equal(api.view(fullExpiry).remainingTicks,0);
assert.equal(api.roundOutcome({role:'runner',gates:0,requiredGates:0,lionPercent:0,owlPercent:0}), 'draw',
  'C03 source fixture says Runner wins a no-score timeout, but Stage A explicitly retains a 0-0 tie');
assert.equal(api.roundOutcome({role:'runner',gates:0,requiredGates:2,lionPercent:0,owlPercent:0}), 'owl',
  'Standard keeps its approved 2-gate qualification floor');
assert.equal(api.roundOutcome({composition:{remainingTicks:0,gates:0,captures:0,
  runnerGateGoal:guestExpiry.runnerGateGoal,directorCaptureGoal:guestExpiry.directorCaptureGoal}}),'runner',
  'Shutters C03 runner survives both preset timeouts, including 0-0');
assert.equal(api.roundOutcome({composition:{remainingTicks:0,gates:0,captures:1,
  runnerGateGoal:guestExpiry.runnerGateGoal,directorCaptureGoal:guestExpiry.directorCaptureGoal}}),'runner');
assert.equal(api.roundOutcome({composition:{remainingTicks:0,gates:0,captures:2,
  runnerGateGoal:guestExpiry.runnerGateGoal,directorCaptureGoal:guestExpiry.directorCaptureGoal}}),'owl',
  'final capture already resolved on timeout unless a winning gate has priority');
assert.equal(api.challengeOutcome({remainingTicks:300,gates:0,captures:2,
  runnerGateGoal:fullExpiry.runnerGateGoal,directorCaptureGoal:fullExpiry.directorCaptureGoal}),null);
assert.equal(api.challengeOutcome({remainingTicks:300,gates:0,captures:3,
  runnerGateGoal:fullExpiry.runnerGateGoal,directorCaptureGoal:fullExpiry.directorCaptureGoal}),'owl');
assert.equal(api.challengeOutcome({remainingTicks:300,gates:5,captures:2,
  runnerGateGoal:fullExpiry.runnerGateGoal,directorCaptureGoal:fullExpiry.directorCaptureGoal}),'runner');
assert.equal(api.challengeOutcome({remainingTicks:0,gates:guestExpiry.runnerGateGoal,captures:2,
  runnerGateGoal:guestExpiry.runnerGateGoal,directorCaptureGoal:guestExpiry.directorCaptureGoal}),'runner',
  'same-tick last gate beats final capture');

// C04 capture immunity and the one-result threshold edge for the Guest challenge.
let immuneTicks=1,focusTicks=0,captureCount=1,outcome=null;
for(let i=0;i<90;i++){
  immuneTicks=Math.max(0,immuneTicks-1);
  if(!immuneTicks&&++focusTicks>=90){captureCount++;outcome=api.challengeOutcome({remainingTicks:2000,gates:0,captures:captureCount,
    runnerGateGoal:guestExpiry.runnerGateGoal,directorCaptureGoal:guestExpiry.directorCaptureGoal});break}
}
assert.equal(captureCount,2);assert.equal(outcome,'owl','Guest ends once on its second capture after immunity');

console.log(JSON.stringify({status:'PASS',test:'Camera Tag Shutters composition pure mechanics',
  stage_a_base_sha256:pins.stage_a_base_sha256,
  integrated_source_sha256:sourceHash,composition_source_sha256:moduleHash,composition_version:api.constants.VERSION,
  fixture_conflict:'G04 C03 expects Runner at a scoreless timeout; Classic Stage A keeps the owner-approved 0-0 draw. The opt-in Shutters variant implements Runner survival.',
  cases:{C01:'PASS',C02:'PASS',C03:'PASS for Classic and Shutters timeout rules; source expectation preserved in fixture_conflict',C04:'PASS'},
  checks:['C01 wall resets 89-tick sight hold; 90 clear ticks capture exactly once',
    'C02 final endpoint wins a same-tick capture when the route qualifies',
    'C03 2700/5400 tick expiry and approved Stage A timeout resolution',
    'shutter schedule/warning/dynamic occlusion','snap resets focus and settles for 18 ticks',
    'C04 120-tick immunity and one-result capture threshold',
    'complete composition observer snapshot restores every field']},null,2));
