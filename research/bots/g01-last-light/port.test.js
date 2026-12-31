'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const { SOURCE_PATH, SOURCE_SHA256, NATIVE, LastLightEpisode, FRAME_DT } = require('./port');

function promptForOrder(target) {
  for (let n = 0; n < 20; n++) {
    const prompt = 'Light lanterns ' + 'glow '.repeat(n);
    const q = NATIVE.parse(prompt);
    if (q.id === 1 && q.seed % 6 === target && !q.slow && q.seconds === 20) return prompt;
  }
  throw new Error(`could not make source-approved prompt for order ${target}`);
}

test('source revision is pinned and native Last Light rules are extracted from it', () => {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  assert.equal(crypto.createHash('sha256').update(source).digest('hex'), SOURCE_SHA256);
  assert.equal(typeof NATIVE.parse, 'function');
  assert.equal(typeof NATIVE.init, 'function');
  assert.equal(typeof NATIVE.inputGame, 'function');
  assert.equal(NATIVE.orders.length, 6);
});

test('prompt generation reaches each exact source order without a slow or assist variant', () => {
  for (let order = 0; order < 6; order++) {
    const q = NATIVE.parse(promptForOrder(order));
    assert.equal(q.id, 1);
    assert.equal(q.seed % 6, order);
    assert.equal(q.seconds, 20);
    assert.equal(q.slow, false);
  }
});

test('visible status script clears all three source actions in three 60 Hz steps', () => {
  const prompt = promptForOrder(4);
  const q = NATIVE.parse(prompt);
  const sourceState = NATIVE.init(q);
  const env = new LastLightEpisode({ prompt });
  assert.equal(env.observe().state.visibleGoal, NATIVE.goal(q, sourceState));
  assert.match(env.observe().state.visibleStatus, /Next lamp [1-3]/);
  const expected = sourceState.order;
  for (const key of expected) {
    const result = env.step(key);
    assert.equal(result.accepted, true);
  }
  assert.equal(env.observe().state.phase, 'end');
  assert.equal(env.result().outcome, 'win');
  assert.equal(env.result().score[0], 3);
  assert.equal(env.result().elapsedFrames, 3);
  assert.equal(env.result().assisted, false);
});

test('wrong lamp uses native reset-to-zero behavior and remains recoverable', () => {
  const prompt = promptForOrder(2);
  const q = NATIVE.parse(prompt);
  const env = new LastLightEpisode({ prompt });
  env.step(q.seed % 6 === 2 ? (NATIVE.orders[2][0] === '1' ? '2' : '1') : '1');
  assert.equal(env.observe().state.score, 0);
  assert.match(env.observe().state.visibleFeedback, /Wrong lamp/);
  for (const key of NATIVE.orders[2]) env.step(key);
  assert.equal(env.result().outcome, 'win');
});

test('the native progress simulation times out at the regular 20-second limit', () => {
  const env = new LastLightEpisode({ prompt: promptForOrder(1) });
  let last;
  for (let i = 0; i < 1200; i++) last = env.step('wait');
  assert.equal(last.observation.state.phase, 'end');
  assert.equal(last.observation.state.outcome, 'loss');
  assert.equal(env.result().elapsedFrames, 1200);
  assert.equal(env.result().elapsedSeconds, 20);
  assert.equal(FRAME_DT, 1 / 60);
});

test('invalid input is rejected without changing the state', () => {
  const env = new LastLightEpisode({ prompt: promptForOrder(0) });
  const before = env.observe();
  const result = env.step('4');
  assert.equal(result.accepted, false);
  assert.equal(result.reason, 'action_not_legal');
  assert.deepEqual(result.observation, before);
});
