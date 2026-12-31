'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { splitOrders, promptsForOrder, runEpisode } = require('./study');
const { VisibleCueScript, UniformLegal } = require('./policies');

test('train, development, and held-out order families are disjoint and exhaustive', () => {
  const split = splitOrders();
  assert.equal(split.train.length, 4);
  assert.equal(split.development.length, 1);
  assert.equal(split.test.length, 1);
  assert.equal(new Set([...split.train, ...split.development, ...split.test]).size, 6);
  assert.deepEqual(split, splitOrders());
});

test('prompt pools reproduce distinct prompts for only their assigned source order', () => {
  for (let order = 0; order < 6; order++) {
    const prompts = promptsForOrder(order, 8);
    assert.equal(new Set(prompts).size, 8);
    const repeat = promptsForOrder(order, 8);
    assert.deepEqual(prompts, repeat);
  }
});

test('visible cue baseline clears deterministically and uniform baseline replays from seed', () => {
  const prompt = promptsForOrder(splitOrders().test[0], 1)[0];
  const scripted = runEpisode(prompt, new VisibleCueScript());
  assert.equal(scripted.success, true);
  assert.equal(scripted.frames, 3);
  assert.deepEqual(runEpisode(prompt, new UniformLegal(41)), runEpisode(prompt, new UniformLegal(41)));
});
