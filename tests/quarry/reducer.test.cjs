const assert = require('node:assert/strict');
const {createHash}=require('node:crypto');
const {writeFileSync}=require('node:fs');
const {join}=require('node:path');
const Q = require('../../src/games/world-anarchy/quarry.js');
const source=join(__dirname,'../../src/games/world-anarchy/quarry.js');
const digest=createHash('sha256').update(require('node:fs').readFileSync(source)).digest('hex');
const evidence={source_sha256:digest,cases:{}};

const tick = (state, count, api=Q.fallbackBallot) => {
  for (let i = 0; i < count; i++) state = Q.step(state, {type:'tick'}, api);
  return state;
};
const ready = (seed=107, opts={}) => {
  const api=opts.ballot||Q.fallbackBallot;
  const state=tick(Q.initial(seed,opts),480,api);
  assert.equal(state.phase,'ready');
  return state;
};
const playing = (seed=107,opts={}) => Q.step(ready(seed,opts),{type:'start'},opts.ballot||Q.fallbackBallot);

// Movement is quantized to 15 ticks; primary takes 30 ticks and clears one cell.
let controls=playing(107);
controls=Q.step(controls,{type:'move',dir:1});
assert.equal(controls.player,37);
controls=Q.step(controls,{type:'move',dir:1});
assert.equal(controls.player,37,'second move inside the 15 tick stride is ignored');
controls=tick(controls,15);
controls=Q.step(controls,{type:'move',dir:1});
assert.equal(controls.player,38);
controls=Q.step(controls,{type:'jump'});
assert.equal(controls.jump.landsAt,controls.runTick+30);
controls=tick(controls,29);
assert.equal(controls.player,38);
controls=tick(controls,1);
assert.equal(controls.player,39);
let gap=playing(107);
gap.board.tiles[37].safe=false;gap.board.tiles[37].lava=true;
gap=Q.step(gap,{type:'jump'});
assert.equal(gap.jump.to,38);
gap=tick(gap,30);
assert.equal(gap.player,38,'primary clears one lava cell in 30 ticks');

// Secondary places a six-second bridge in the facing direction.
let bridge=playing(107);
bridge.board.tiles[37].safe=false;bridge.board.tiles[37].lava=true;
bridge=Q.step(bridge,{type:'bridge'});
assert.deepEqual(bridge.bridgesOn,[{from:36,cell:37,until:360}]);
assert.equal(bridge.bridges,1);

// Stable generation and a protected path through every required landmark.
for (const seed of [0,12,107,0xffffffff]) {
  const a=Q.carvedPath(seed,'quarry'), b=Q.carvedPath(seed,'quarry');
  assert.deepEqual(a,b,`seed ${seed} must regenerate exactly`);
  assert.equal(a.tiles.length,81);
  assert.equal(Q.connected(a),true);
  assert.deepEqual(a.beaconOrder,[20,58,24]);
}
const votedWorld=seed=>{
  let s=Q.initial(seed);s=Q.step(s,{type:'vote',seat:0,option:'quarry'});s=Q.step(s,{type:'vote',seat:1,option:'orchard'});
  return tick(s,480);
};
const repeatA=votedWorld(107),repeatB=votedWorld(107);
assert.deepEqual(repeatA,repeatB,'same seed and local ballot must reproduce accepted world');
evidence.cases.determinism={seed:107,repeatEqual:true,world:repeatA.world,layout_sha256:createHash('sha256').update(JSON.stringify(repeatA.board)).digest('hex')};

// L01: four invalid candidates use the fixed quarry; all goals stay connected.
const invalidCandidate=(seed,style)=>{
  const board=Q.carvedPath(seed,style);
  for(const n of board.route.slice(1)) {board.tiles[n].safe=false;board.tiles[n].lava=true;}
  return board;
};
const fallback=Q.selectLayout(107,'orchard',invalidCandidate);
assert.equal(fallback.generation.fallback,true);
assert.equal(fallback.generation.attempts,4);
assert.equal(Q.connected(fallback),true);
let l01=Q.initial(107,{boardGenerator:invalidCandidate});
l01=tick(l01,480);
assert.equal(l01.phase,'ready');
assert.equal(l01.board.generation.fallback,true);
assert.equal(Q.connected(l01.board),true);
evidence.cases.L01={seed:107,attempts:4,fallback:l01.board.generation.fallback,
  accepted:{style:l01.board.style,start:l01.board.start,beacons:l01.board.beaconOrder,exit:l01.board.exit,
    route:l01.board.route,connected:Q.connected(l01.board)}};

// L02: seat 0 casts at 19s. Close is 20s; warning holds through 1319;
// the selected yak appears at the exact effect boundary, tick 1320.
let l02=playing(107);
l02=tick(l02,720);
assert.equal(l02.poll.id,'monster-poll');
assert.equal(l02.poll.closesAt,1200);
l02=tick(l02,420); // t=1140, 19 seconds
l02=Q.step(l02,{type:'vote',seat:0,option:'yak'});
l02=tick(l02,60);
assert.equal(l02.runTick,1200);
assert.equal(l02.monster,null);
assert.equal(l02.pendingMonster,'yak');
l02=tick(l02,119);
assert.equal(l02.runTick,1319);
assert.equal(l02.monster,null);
l02.player=72;l02.board.tiles[72].safe=true;l02.board.tiles[72].lava=false;
l02=tick(l02,1);
assert.equal(l02.runTick,1320);
assert.equal(l02.monster.kind,'yak');
assert.equal(l02.events.find(e=>e.type==='monster-appeared').tick,1320);
evidence.cases.L02={openedAt:720,closesAt:1200,voteAt:1140,warningThrough:1319,
  effectAt:1320,locked:l02.events.find(e=>e.type==='ballot-locked'&&e.kind==='monster'),appeared:l02.events.find(e=>e.type==='monster-appeared'),
  warnedRowRecovery:l02.events.find(e=>e.type==='recovery')};
assert.equal(l02.hearts,2,'yak charges the warned row on its effect tick');
assert.equal(l02.events.find(e=>e.type==='recovery')?.tick,1320);

// Object and hazard schedules have the same 8s ballot + 2s warning boundary.
let object=playing(107);
object=tick(object,1920);
assert.equal(object.poll.id,'object-poll');
object=tick(object,420);
object=Q.step(object,{type:'vote',seat:1,option:'shell'});
object=tick(object,60);
assert.equal(object.pendingObject,'shell');
object=tick(object,119);
assert.equal(object.object,null);
object=tick(object,1);
assert.equal(object.object.kind,'shell');
assert.equal(object.object.until,2880);
evidence.cases.object={openAt:1920,closeAt:2400,effectAt:2520,effect:object.events.find(e=>e.type==='object-appeared')};

let hazard=playing(107);
hazard=tick(hazard,3120);
assert.equal(hazard.poll.id,'hazard-poll');
hazard=tick(hazard,420);
hazard=Q.step(hazard,{type:'vote',seat:0,option:'pair-a'});
hazard=tick(hazard,60);
assert.equal(hazard.pendingHazard,'pair-a');
const hazardPair=[...hazard.board.pairs[0]];
hazard=tick(hazard,119);
assert.equal(hazard.board.tiles[hazardPair[0]].sunk,false);
hazard=tick(hazard,1);
assert.equal(hazard.board.tiles[hazardPair[0]].sunk,true);
assert.equal(Q.connected(hazard.board),true);
assert.equal(hazard.events.find(e=>e.type==='hazard-applied').tick,3720);
evidence.cases.hazard={openAt:3120,closeAt:3600,effectAt:3720,effect:hazard.events.find(e=>e.type==='hazard-applied'),connected:Q.connected(hazard.board)};

// L03: bridge expires at tick 360 while the player occupies its lava tile.
let l03=playing(107);
l03.board.tiles[37].safe=false;l03.board.tiles[37].lava=true;l03.board.tiles[37].route=false;
l03=Q.step(l03,{type:'bridge'});
l03=Q.step(l03,{type:'move',dir:1});
l03=tick(l03,359);
assert.equal(l03.runTick,359);
const l03Before=Q.snapshot(l03);
l03=tick(l03,1);
assert.equal(l03.runTick,360);
const l03At360=Q.snapshot(l03);
assert.equal(l03.hearts,2);
assert.equal(l03.player,l03.board.start);
assert.equal(l03.immunityUntil,480);
l03=tick(l03,1);
assert.equal(l03.hearts,2,'one bridge expiry causes one recovery only');
evidence.cases.L03={at359:l03Before,bridgeState:{from:36,cell:37,until:360},at360:l03At360,
  bridgePlaced:l03.events.find(e=>e.type==='bridge-placed'),recovery:l03.events.find(e=>e.type==='recovery')};

let timeout=playing(107);
timeout=tick(timeout,5400);
assert.equal(timeout.phase,'loss');
assert.equal(timeout.events.at(-1).reason,'time');
evidence.cases.timeout={terminalTick:timeout.runTick,phase:timeout.phase,terminal:timeout.events.at(-1)};

// L04: the pair is rejected as a unit if it cuts the permanent route.
const l04=Q.carvedPath(107,'quarry');
for(const tile of l04.tiles) if(!tile.route){tile.safe=false;tile.lava=true;}
const before=JSON.stringify(l04), routeCell=l04.route[1];
const rejected=Q.applyHazardPair(l04,[routeCell,l04.route[2]]);
assert.equal(rejected.accepted,false);
assert.equal(rejected.reason,'protected-route');
assert.equal(rejected.board,l04);
assert.equal(JSON.stringify(l04),before);
evidence.cases.L04={pair:[routeCell,l04.route[2]],accepted:rejected.accepted,reason:rejected.reason,
  layout_before_sha256:createHash('sha256').update(before).digest('hex'),layout_after_sha256:createHash('sha256').update(JSON.stringify(rejected.board)).digest('hex'),connected:Q.connected(rejected.board)};

// Empty monster ballot is a no-vote slot: no monster appears after warning.
let noVote=playing(107);
noVote=tick(noVote,720+480+120);
assert.equal(noVote.monster,null);
assert.equal(noVote.pendingMonster,null);
let noObject=playing(107);noObject=tick(noObject,1920+480+120);assert.equal(noObject.object,null);
let noHazard=playing(107);noHazard=tick(noHazard,3120+480+120);assert.equal(noHazard.pendingHazard,null);

// Frozen seats and half-open close tick are enforced.
let poll=Q.fallbackBallot.open({id:'check',options:['a','b'],seats:[0,1],tick:10,rotation:0,fallback:null});
const voted=Q.fallbackBallot.cast(poll,1,'b',490);
assert.equal(voted.votes.length,0,'cast at closing tick is rejected');
assert.equal(Q.fallbackBallot.cast(poll,4,'a',11),poll,'non-seat cast is unchanged');

evidence.cases.no_vote={monster:noVote.monster,object:noObject.object,hazardPending:noHazard.pendingHazard};
writeFileSync(join(__dirname,'reducer-evidence.json'),JSON.stringify(evidence,null,2)+'\n');
console.log('quarry reducer: PASS (determinism, L01, L02, L03, L04, no-vote, seats)');
