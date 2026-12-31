'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { SOURCE_PATH, SOURCE_SHA256, NATIVE, WindowballEpisode } = require('./port');
const { TrackBallScript, UniformLegal, TabularQ, reflectedY, intercept } = require('./policies');
const { runEpisode } = require('./study');

function inputAt(seed, tick) {
  let x = (seed + Math.imul(tick + 1, 0x9e3779b1)) >>> 0;
  x ^= x >>> 16; x = Math.imul(x, 0x7feb352d) >>> 0; x ^= x >>> 15;
  const p0 = [-1, 0, 1][x % 3];
  const p1 = [-1, 0, 1][(x >>> 4) % 3];
  return { p0, p1, cpu: false, power0: x % 37 === 0, power1: x % 41 === 0, focus: (x >>> 8) % 2 };
}

test('source digest is pinned and native wcInitial/wcStep are extracted from source', () => {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  assert.equal(crypto.createHash('sha256').update(source).digest('hex'), SOURCE_SHA256);
  assert.equal(typeof NATIVE.wcInitial, 'function');
  assert.equal(typeof NATIVE.wcStep, 'function');
  assert.equal(NATIVE.WC_VENUES.length, 8);
});

test('20 fixed scripted traces match the native pure functions every 60 Hz tick', () => {
  for (let run = 0; run < 20; run++) {
    const seed = 108 + run;
    const route = run % 2 ? 'standalone' : 'side-rally';
    const episode = new WindowballEpisode({ seed, route, cpu: false });
    let expected = NATIVE.wcInitial(seed, route);
    expected.phase = 'ready';
    const started = episode.step('start');
    expected.phase = 'play';
    assert.deepEqual(started.observation.state, expected, `run ${run} start`);
    for (let tick = 0; tick < 300; tick++) {
      const action = inputAt(seed, tick);
      const actual = episode.step(action);
      expected = NATIVE.wcStep(expected, action);
      assert.equal(actual.accepted, true);
      assert.deepEqual(actual.observation.state, expected, `run ${run} tick ${tick + 1}`);
      if (expected.phase === 'end') break;
    }
  }
});

test('inert input is rejected without advancing tick, and CPU paddle mask is explicit', () => {
  const episode = new WindowballEpisode({ seed: 108, cpu: true });
  assert.deepEqual(episode.observe().actionMask, { actionTypes: ['start'] });
  episode.step('start');
  assert.deepEqual(episode.observe().actionMask.p1, []);
  const before = episode.observe();
  const rejected = episode.step({ p0: 2 });
  assert.equal(rejected.accepted, false);
  assert.equal(rejected.reason, 'invalid_p0');
  assert.deepEqual(rejected.observation, before);
  assert.equal(episode.step({ p0: 0, p1: 1 }).accepted, false);
});

test('native CPU scores the idle standalone match once at its first-to-three terminal', () => {
  const episode = new WindowballEpisode({ seed: 108, route: 'standalone', cpu: true });
  episode.step('start');
  let final;
  for (let tick = 1; tick <= 9000; tick++) {
    final = episode.step({ p0: 0, focus: 0 });
    if (final.terminal) break;
  }
  assert.equal(final.observation.state.tick, 7200);
  assert.deepEqual(final.observation.terminalResult, { outcome: 'loss', score: [0, 1] });
  assert.equal(episode.finishCount, 1);
});

test('policy helpers use only observed state and emit seat-0 controls inside the mask', () => {
  assert.equal(reflectedY(15), 15);
  assert.equal(reflectedY(405), 405);
  assert.equal(reflectedY(415), 395);
  const episode = new WindowballEpisode({ seed: 111, venueId: 'cinder', route: 'side-rally', cpu: true });
  const start = episode.observe();
  assert.equal(new TrackBallScript().act(start), 'start');
  episode.step('start');
  const obs = episode.observe();
  assert.ok(Number.isFinite(intercept(obs)));
  for (const policy of [new TrackBallScript(), new UniformLegal(55), new TabularQ({ seed: 56, epsilon: 0.2 })]) {
    const action = policy.act(obs);
    assert.ok([-1, 0, 1].includes(action.p0));
    assert.ok([0, 1].includes(action.focus));
    assert.equal(typeof action.power0, 'boolean');
    assert.equal(action.p1, undefined, 'seat 1 remains native CPU-controlled');
  }
});

test('compact Q learner updates from public score/touch rewards and stops exploration', () => {
  const q = new TabularQ({ seed: 57, epsilon: 0.2 });
  const episode = new WindowballEpisode({ seed: 112, venueId: 'aperture', route: 'side-rally', cpu: true });
  episode.step('start');
  const before = episode.observe(); q.act(before);
  const reward = q.learnEpisode({ outcome: 'win' });
  assert.ok(Number.isFinite(reward));
  assert.equal(q.table.size > 0, true);
  q.stopExploration();
  assert.equal(q.explore, false);
  assert.equal(q.epsilon, 0);
});

test('held-out evaluation freezes Q values and abstracts away venue IDs', () => {
  const q = new TabularQ({ seed: 60, epsilon: 0 });
  q.table.set('approach:0;score:0-0', [0.7, 0, 0]); q.stopExploration();
  const before = JSON.stringify([...q.table]);
  const first = new WindowballEpisode({ seed: 113, venueId: 'canopy', route: 'side-rally', cpu: true });
  const second = new WindowballEpisode({ seed: 114, venueId: 'echo', route: 'side-rally', cpu: true });
  first.step('start'); second.step('start');
  assert.equal(q.state(first.observe()), q.state(second.observe()));
  const out = runEpisode({ seed: 91_999, venue: 'echo', policy: q, policySeed: 90_999, learn: false });
  assert.ok(['win','loss','draw'].includes(out.outcome));
  assert.equal(JSON.stringify([...q.table]), before);
});

test('20 exported traces retain every public native state digest for parent QA replay', () => {
  const fixturePath = path.join(__dirname, 'parity-fixtures.json');
  const fixtures = JSON.parse(fs.readFileSync(fixturePath, 'utf8'));
  assert.equal(fixtures.sourceSha256, SOURCE_SHA256);
  assert.equal(fixtures.traces.length, 20);
  for (const trace of fixtures.traces) {
    const episode = new WindowballEpisode({ seed: trace.seed, route: trace.route, cpu: trace.cpu });
    episode.step('start');
    const states = [crypto.createHash('sha256').update(JSON.stringify(episode.observe().state)).digest('hex')];
    for (const action of trace.actions) {
      const result = episode.step(action);
      states.push(crypto.createHash('sha256').update(JSON.stringify(result.observation.state)).digest('hex'));
    }
    assert.deepEqual(states, trace.stateSha256ByTick, trace.traceId);
    assert.equal(episode.replayDigest(), trace.replaySha256, trace.traceId);
  }
});
