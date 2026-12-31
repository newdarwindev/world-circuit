import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import test from 'node:test';

const HERE = new URL('.', import.meta.url);
const ROOT = new URL('../../', HERE);
const SOURCE_URL = new URL('src/games/windowball/index.html', ROOT);
const SOURCE_PATH = fileURLToPath(SOURCE_URL);
const SOURCE = readFileSync(SOURCE_PATH, 'utf8');
const SOURCE_SHA = createHash('sha256').update(SOURCE).digest('hex');
const PIN = 'd72312e4d01eb7036b5cc37345e6846e701308f82c2dc0547cd57bb13a211124';
const PAIR_RESULTS = [];
const VENUE_IDS = ['canopy','desk','mirror','lantern','cinder','aperture','fold','echo'];

assert.equal(SOURCE_SHA, PIN, 'G06 source changed; review and update the transfer pin explicitly');

function nativeRules() {
  const start = SOURCE.indexOf('const wcRules=(()=>{');
  const close = SOURCE.indexOf('\n})();', start);
  assert.ok(start >= 0 && close > start, 'could not locate the pinned native reducer closure');
  const closure = SOURCE.slice(start, close + '\n})();'.length);
  return vm.runInNewContext(closure + '\nwcRules', Object.create(null), {timeout: 1000});
}

const json = value => JSON.parse(JSON.stringify(value));
function frozen(value) {
  if (value && typeof value === 'object') {
    Object.values(value).forEach(frozen);
    Object.freeze(value);
  }
  return value;
}
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

// This reference is deliberately separate from wcRules.step. It covers the
// single north-aperture contact configured in each adapter-pair fixture.
function oracleNorthTransfer(before, target, focus) {
  const state = json(before);
  state.tick += 1;
  state.elapsed += 1;
  state.runId = 'r-0123456789abcdef0123456789abcdef-1';
  state.ball.id = `ball-${state.runId.slice(0,32)}`;
  state.focus = focus;
  const b = state.ball;
  const tau = Math.PI * 2;
  b.heat = Math.max(0, (Number(b.heat) || 0) - 1 / 120);
  b.spin = (((Number(b.spin) || 0) + b.vx * 0.003) % tau + tau) % tau;
  b.x += b.vx;
  b.y += b.vy;
  assert.ok(b.y < 15 && Math.abs(b.x - 400) <= 62, 'fixture must make one legal north contact');

  const edgeQ16 = clamp(Math.round(b.x / 1200 * 65536), 0, 65536);
  const offset = Math.round((edgeQ16 / 65536 - 0.5) * 1200);
  let vx = b.vx;
  let vy = b.vy;
  for (let turn = 0; turn < target.turn; turn += 1) {
    const next = -vy;
    vy = vx;
    vx = next;
  }
  b.spin = (((b.spin + target.turn * Math.PI / 2) % tau) + tau) % tau;
  if (target.feature === 'conveyor') vx += Math.sign(vx || 1);
  if (target.feature === 'spring') vy += Math.sign(vy || -1) * 2;
  vx = clamp(vx, -8, 8);
  vy = clamp(vy, -8, 8);

  b.x = clamp(600 + offset, 16, 1184);
  b.y = 389;
  b.vx = vx;
  b.vy = vy;
  b.heat = target.feature === 'cooling shelf' ? 0 : b.heat;
  b.gateLockUntil = state.tick + 12;
  state.venue = target.id;
  b.goalArmed = b.lastTouch !== null;
  const transfer = {
    transferId: `g06-t${state.tick}-0`,
    runId: state.runId,
    tick: state.tick,
    ballId: b.id,
    from: before.venue,
    to: target.id,
    edgeQ16,
    positionThousandths: [Math.round(b.x / 1200 * 1000), Math.round(b.y / 420 * 1000)],
    possessor: b.possessor,
    velocity: [b.vx, b.vy],
    lastTouch: b.lastTouch,
    score: [...state.score],
    quarterTurns: target.turn,
    cancelled: false
  };
  state.transfers.push(transfer);
  state.events = [{type:'crossed', ...transfer,gate:'north-window'}];
  state.remaining -= 1;
  return state;
}

function fixture(rules, fromId, focus, runId) {
  const state = rules.initial(108, 'standalone', fromId);
  state.phase = 'play';
  state.tick = 59;
  state.elapsed = 59;
  state.remaining = 120;
  state.runId = 'pending';
  state.score = [2, 1];
  state.focus = focus;
  Object.assign(state.ball, {
    id:'windowball-ball-1', x:400, y:12, vx:6, vy:2, spin:0.375,
    lastTouch:1, possessor:1, goalArmed:false, gateLockUntil:0, heat:0.7
  });
  return {state:frozen(state), input:Object.freeze({focus,runId})};
}

function routedCatalog(rules, fromId, toId, focus) {
  const original = rules.venues.slice();
  const from = original.find(v => v.id === fromId);
  const to = original.find(v => v.id === toId);
  const spare = original.find(v => v.id !== fromId && v.id !== toId);
  const rest = original.filter(v => v.id !== fromId && v.id !== toId && v.id !== spare.id);
  const order = focus === 0 ? [from,to,spare,...rest] : [from,spare,to,...rest];
  rules.venues.splice(0, rules.venues.length, ...order);
  return () => rules.venues.splice(0, rules.venues.length, ...original);
}

test('pinned native reducer produces every one of the 56 directed venue-pair transfers', async t => {
  for (const fromId of VENUE_IDS) {
    for (const toId of VENUE_IDS) {
      if (fromId === toId) continue;
      for (const focus of [0,1]) {
        await t.test(`${fromId} → ${toId} (focus ${focus})`, () => {
          const rules = nativeRules();
          const target = rules.venues.find(v => v.id === toId);
          const restore = routedCatalog(rules, fromId, toId, focus);
          try {
            const {state,input} = fixture(rules, fromId, focus,
              'r-0123456789abcdef0123456789abcdef-1');
            const before = json(state);
            const actual = json(rules.step(state,input));
            assert.deepEqual(json(state), before, 'native reducer must not mutate prior state');
            const expected = oracleNorthTransfer(before,target,focus);
            assert.deepEqual(actual,expected, 'transfer state differs from independent oracle');
            assert.equal(actual.ball.id,`ball-${input.runId.slice(0,32)}`);
            assert.equal(actual.ball.spin,expected.ball.spin, 'spin must evolve continuously across venue transfer');
            assert.deepEqual(actual.score,before.score, 'a transfer tick cannot score');
            assert.equal(actual.tick,before.tick+1);
            assert.equal(actual.elapsed,before.elapsed+1);
            assert.equal(actual.remaining,before.remaining-1);
            assert.equal(actual.transfers.length,1);
            assert.equal(actual.events.filter(event=>event.type==='crossed').length,1);
            assert.equal(actual.events.some(event=>event.type==='goal'),false);
            PAIR_RESULTS.push(`${fromId}->${toId}:f${focus}`);
          } finally {
            restore();
          }
        });
      }
    }
  }
});

test('Canopy accepts only the bounded G01 block key and applies each recipe', () => {
  const rules=nativeRules();
  const arrive=(block,vy=2)=>{
    let state=rules.initial(108,'standalone','echo',block);state.phase='play';state.tick=59;
    Object.assign(state.ball,{x:400,y:12,vx:6,vy,lastTouch:0,possessor:0,spin:.375});
    return rules.step(state,{focus:0});
  };
  const plain=arrive(null),spring=arrive('spring'),turn=arrive('turn'),sponge=arrive('sponge'),blink=arrive('blink');
  assert.equal(plain.venue,'canopy');assert.equal(plain.ball.vy,2);
  assert.equal(spring.block,'spring');assert.equal(spring.ball.vy,0,'spring adds two upward units');
  assert.equal(spring.score[0],0);
  assert.equal(turn.ball.vx,-2);assert.equal(turn.ball.vy,6);assert.equal(turn.transfers[0].quarterTurns,1);
  assert.ok(Math.abs(turn.ball.spin-(((.375+6*.003+Math.PI/2)%(Math.PI*2))+(Math.PI*2))%(Math.PI*2))<1e-12);
  assert.equal(sponge.spongeUsed,true);assert.equal(sponge.ball.freezeUntil,75);
  const x=sponge.ball.x,y=sponge.ball.y;let held=json(sponge);
  for(let tick=61;tick<=74;tick++)held=rules.step(held,{});
  assert.equal(held.ball.x,x);assert.equal(held.ball.y,y);
  held=rules.step(held,{});assert.equal(held.tick,75);assert.notEqual(held.ball.x,x);
  const replaySponge=json(held);replaySponge.venue='echo';replaySponge.ball.x=400;replaySponge.ball.y=12;
  replaySponge.ball.vx=6;replaySponge.ball.vy=2;replaySponge.ball.gateLockUntil=0;
  const spongeReturn=rules.step(replaySponge,{});
  assert.equal(spongeReturn.venue,'canopy');assert.equal(spongeReturn.spongeUsed,true);
  assert.equal(spongeReturn.ball.freezeUntil,75,'the one-use sponge does not freeze a second time');
  assert.equal(blink.blinkUntil,180);
  assert.equal(rules.initial(1,'standalone','canopy','unknown').block,null);

  let active=rules.initial(1,'standalone','canopy','blink');active.phase='play';active.tick=119;
  Object.assign(active.ball,{x:490,y:12,vx:0,vy:2});active=rules.step(active,{});
  assert.equal(active.tick,120);assert.equal(active.venue,'desk','100px Canopy rail remains open through tick 120');
  let expired=rules.initial(1,'standalone','canopy','blink');expired.phase='play';expired.tick=120;
  Object.assign(expired.ball,{x:490,y:12,vx:0,vy:2});expired=rules.step(expired,{});
  assert.equal(expired.tick,121);assert.equal(expired.venue,'canopy','expired rail reflects instead of transferring');
  assert.equal(expired.transfers.length,0);
});

test('fixed production order exposes exactly its two next-venue choices per court', () => {
  const rules=nativeRules();
  const original=json(rules.venues.map(v=>v.id));
  assert.deepEqual(original,VENUE_IDS);
  for (let i=0;i<8;i++) {
    const state=rules.initial(108,'standalone',VENUE_IDS[i]);
    assert.equal(rules.venues[(i+1)%8].id,VENUE_IDS[(i+1)%8]);
    assert.equal(rules.venues[(i+2)%8].id,VENUE_IDS[(i+2)%8]);
    assert.equal(state.venue,VENUE_IDS[i]);
  }
});

test('a crossing stays non-scoring, then the cooldown releases without a bounce loop', () => {
  const rules=nativeRules();
  const {state,input}=fixture(rules,'desk',0,'r-0123456789abcdef0123456789abcdef-1');
  const once=json(rules.step(state,input));
  assert.equal(once.transfers.length,1);
  assert.deepEqual(once.score,[2,1]);
  const trace=[];
  let current=once;
  for(let i=0;i<12;i++){
    const next=json(rules.step(current,{p0:0,p1:0,cpu:false,focus:0}));
    trace.push(next.transfers.length);
    assert.ok(Number.isFinite(next.ball.x)&&Number.isFinite(next.ball.y));
    assert.ok(Math.abs(next.ball.vx)<=8&&Math.abs(next.ball.vy)<=8);
    current=next;
  }
  assert.deepEqual(trace,Array(12).fill(1));
  assert.equal(current.tick,72);
  const next=json(rules.step(current,{p0:0,p1:0,cpu:false,focus:0}));
  assert.ok(next.ball.x!==current.ball.x||next.ball.y!==current.ball.y,'ball must keep moving after cooldown');
  assert.equal(next.transfers.length,1,'cooldown exit is not a duplicate crossing');
  assert.deepEqual(next.score,[2,1]);
});

test('presentation input has no effect on reducer output; replay checkpoints are identical', () => {
  const rules=nativeRules();
  const start=rules.initial(108,'standalone','canopy');
  start.phase='play';
  start.ball.vy=2;
  const canonical=[];
  let a=json(start),b=json(start);
  for(let i=0;i<900;i++){
    const input={p0:(i%100<50?1:-1),p1:(i%80<40?-1:1),cpu:false,focus:i%2,runId:'r-0123456789abcdef0123456789abcdef-1'};
    const withSkin={...input,presentation:VENUE_IDS[i%8]};
    a=json(rules.step(a,input));
    b=json(rules.step(b,withSkin));
    if((i+1)%60===0)canonical.push({tick:a.tick,state:JSON.stringify(a)===JSON.stringify(b)});
    if(a.phase==='end')break;
  }
  assert.ok(canonical.length>=1);
  assert.ok(canonical.every(row=>row.state),canonical);
  assert.deepEqual(a,b,'replayed state and ordered events must match');
});

test('venue painter is read-only with respect to authoritative circuit state', () => {
  const start=SOURCE.indexOf('function paintCircuit(){');
  const end=SOURCE.indexOf('\nconst q3=',start);
  assert.ok(start>=0&&end>start,'pinned circuit painter is present');
  const painter=SOURCE.slice(start,end);
  assert.doesNotMatch(painter,/\bcircuitState\.[A-Za-z_$][\w$]*\s*=(?!=)/);
  assert.doesNotMatch(painter,/\bwcRules\.(?:initial|step)\s*\(/);
});

test('bounded human controls naturally arm and score a side-rally win', () => {
  const rules=nativeRules();
  let s=rules.initial(108,'side-rally','canopy');s.phase='play';
  let armedAt=null,goalAt=null;
  for(let tick=1;tick<=600&&s.phase==='play';tick++){
    s=rules.step(s,{cpu:false,p0:tick<=25?-1:0,p1:tick<=31?1:0,focus:tick>=55?1:0});
    if(s.ball.goalArmed&&armedAt===null)armedAt=tick;
    if(s.events.some(e=>e.type==='goal'))goalAt=tick;
  }
  assert.ok(armedAt>0&&goalAt>armedAt,{armedAt,goalAt});
  assert.equal(s.phase,'end');
  assert.deepEqual(json(s.terminal),{outcome:'win',score:[1,0]});
  assert.ok(s.transfers.length>=1);
});

test('bounded opposing control naturally reaches a side-rally loss', () => {
  const rules=nativeRules();
  let s=rules.initial(108,'side-rally','canopy');s.phase='play';
  for(let tick=1;tick<=900&&s.phase==='play';tick++){
    const p1=Math.sign(320-s.paddles[1]);
    s=rules.step(s,{cpu:false,p0:0,p1,focus:0});
  }
  assert.equal(s.phase,'end');
  assert.deepEqual(json(s.terminal),{outcome:'loss',score:[0,1]});
});

test('30 second side-rally ends naturally as a timed draw', () => {
  const rules=nativeRules();
  let s=rules.initial(108,'side-rally','aperture');s.phase='play';
  for(let tick=0;tick<1800&&s.phase==='play';tick++)s=rules.step(s,{cpu:false,p0:0,p1:0});
  assert.equal(s.tick,1800);
  assert.equal(s.remaining,0);
  assert.deepEqual(json(s.terminal),{outcome:'draw',score:[0,0]});
});

test('writes a compact pinned pair-coverage report', () => {
  const report={
    sourceSha256:SOURCE_SHA,
    pin:PIN,
    directedPairs:56,
    focusesPerPair:2,
    reducerTransferCases:PAIR_RESULTS.length,
    productionChoicesPerVenue:2,
    oracle:'independent north-aperture transition math at simulation tick 60',
    canopyBlocks:['spring','turn','sponge','blink'],
    findings:['state is retained and copied, not mutated','spin, heat, score, possession, last touch, clock and velocity survive adapter transfer','transfer tick does not award a point','Canopy block recipes are allowlisted, replay-pinned, and tested through expiry','fixed-order production topology provides the next two venues; 56 adapter pairs are exercised by isolated order fixtures','renderer source does not write circuit state or invoke reducer'],
    pairs:PAIR_RESULTS
  };
  assert.equal(PAIR_RESULTS.length,112);
  const stamp=new Date().toISOString().replace(/[-:]/g,'').replace(/\.\d{3}Z$/,'Z');
  writeFileSync(fileURLToPath(new URL(`transfer-evidence-${stamp}.json`,HERE)),JSON.stringify(report,null,2)+'\n');
});
