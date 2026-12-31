'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { ACTIONS, MimicEpisode, RULES, SOURCE_SHA256, patternForSeed } = require('./port');

const SOURCE = path.resolve(__dirname, '../../../src/games/director-cut/index.html');
const sourceText = fs.readFileSync(SOURCE, 'utf8');

function goToLive(env) {
  const seen = [];
  while (env.observe().phase === 'watch') {
    seen.push(env.observe().cue);
    env.step('continue');
  }
  assert.equal(env.observe().phase, 'ready');
  env.step('continue');
  assert.equal(env.observe().phase, 'live');
  return seen;
}

test('source revision is pinned and source seededRandom matches the port LCG', () => {
  const digest = crypto.createHash('sha256').update(sourceText).digest('hex');
  assert.equal(digest, SOURCE_SHA256);
  const match = sourceText.match(/function seededRandom\(seed\)\{[\s\S]*?\n\}/);
  assert.ok(match, 'source seededRandom function must remain present');
  const sourceFactory = new Function(`${match[0]}; return seededRandom;`);
  const sourceRandom = sourceFactory();
  for (const seed of [0, 1, 110, 0xffffffff, 2901, 800001]) {
    const expected = sourceRandom(seed);
    const actual = patternForSeed(seed);
    const reference = [0, 1, 2, 3, 4];
    for (let i = 4; i > 0; i--) {
      const j = Math.floor(expected() * (i + 1));
      [reference[i], reference[j]] = [reference[j], reference[i]];
    }
    assert.deepEqual(actual, reference, `seed ${seed}`);
  }
});

test('watch exposes cues incrementally, while recall hides the current target', () => {
  const seed = 12345;
  const env = new MimicEpisode({ seed });
  const observation = env.observe();
  assert.equal(observation.phase, 'watch');
  assert.equal(observation.cue, patternForSeed(seed)[0]);
  assert.deepEqual(observation.legalActions, ['continue']);
  const seen = goToLive(env);
  assert.deepEqual(seen, patternForSeed(seed).slice(0, 3));
  const recall = env.observe();
  assert.equal(recall.cue, null);
  assert.deepEqual(recall.legalActions, [0, 1, 2, 3, 4]);
  assert.equal(Object.hasOwn(recall, 'pattern'), false);
  assert.equal(Object.hasOwn(recall, 'seed'), false);
  assert.equal(Object.hasOwn(env, 'pattern'), false);
  assert.equal(Object.hasOwn(env, 'seed'), false);
  assert.equal(Object.hasOwn(env, '_pattern'), false);
});

test('correct center-window script clears all 12 actions for score 1200', () => {
  const seed = 103;
  const pattern = patternForSeed(seed);
  const env = new MimicEpisode({ seed });
  let clearMoves = 0;
  while (!env.observe().terminal) {
    const obs = env.observe();
    if (obs.phase === 'watch') env.step('continue');
    else if (obs.phase === 'ready' || obs.phase === 'next') env.step('continue');
    else {
      const result = env.step(pattern[obs.cueIndex]);
      assert.equal(result.accepted, true);
      assert.equal(result.reward, 1);
      assert.equal(result.observation.responseRecorded,true);
      assert.equal(result.observation.phase,'live');
      env.advanceResponse();
      clearMoves++;
    }
  }
  assert.equal(clearMoves, 12);
  assert.deepEqual(env.result(), { outcome: 'win', score: [1200, 0], assisted: false,
    movesCorrect: 12, movesAttempted: 12, failedRound: null });
});

test('wrong move exposes source feedback and ends only at response deadline', () => {
  const seed = 987;
  const target = patternForSeed(seed)[0];
  const env = new MimicEpisode({ seed });
  goToLive(env);
  const miss = env.step((target + 1) % ACTIONS.length);
  assert.equal(miss.observation.phase, 'live');
  assert.equal(miss.observation.terminal,false);
  assert.equal(miss.observation.responseRecorded,true);
  assert.equal(miss.observation.feedback,`Wanted ${['Bow','Hop','Wave','Gasp','Grin'][target]}`);
  assert.deepEqual(miss.observation.legalActions,[]);
  assert.equal(miss.rewardComponents.sourceScoreDelta, 0);
  assert.equal(env.advanceResponse().observation.phase,'miss');
  assert.equal(env.result().outcome,'loss');
  assert.equal(env.result().assisted, false);

  for (const q of [0.199, 0.801]) {
    const timed = new MimicEpisode({ seed });
    goToLive(timed);
    const o = timed.observe();
    const result = timed.step(target, { elapsedMs: o.responseDurationMs * q });
    assert.equal(result.observation.phase, 'live');
    assert.equal(result.observation.terminal,false);
    assert.equal(result.observation.feedback,q<.2?'Too early':'Too late');
    assert.equal(result.events[0].reason, 'timing_window');
    assert.equal(timed.advanceResponse().observation.phase,'miss');
  }
});

test('the source green-window endpoints are inclusive and the spot band scores 100', () => {
  for (const q of [0.2, 0.8]) {
    const seed = 44;
    const env = new MimicEpisode({ seed });
    goToLive(env);
    const obs = env.observe();
    const result = env.step(patternForSeed(seed)[0], { elapsedMs: obs.responseDurationMs * q });
    assert.equal(result.observation.phase, 'live');
    assert.equal(result.rewardComponents.sourceScoreDelta, 70);
    assert.equal(result.observation.cueIndex,0);
    assert.equal(env.advanceResponse().observation.cueIndex,1);
  }
  const seed = 45;
  const env = new MimicEpisode({ seed });
  goToLive(env);
  const obs = env.observe();
  assert.equal(env.step(patternForSeed(seed)[0], { elapsedMs: obs.responseDurationMs * 0.5 }).reward, 1);
  env.advanceResponse();
});

test('out-of-mask input is rejected without changing the observation', () => {
  const env = new MimicEpisode({ seed: 55 });
  const before = env.observe();
  const result = env.step(0);
  assert.equal(result.accepted, false);
  assert.equal(result.reason, 'action_not_legal');
  assert.deepEqual(result.observation, before);
});

test('same seed and same public action trace produce the same observations and digest', () => {
  function replay(seed) {
    const env = new MimicEpisode({ seed });
    while (!env.observe().terminal) {
      const o = env.observe();
      if (o.phase !== 'live') env.step('continue');
      else { env.step(patternForSeed(seed)[o.cueIndex]); if(env.observe().responseRecorded)env.advanceResponse(); }
    }
    return { result: env.result(), digest: env.replayDigest() };
  }
  assert.deepEqual(replay(721), replay(721));
});
