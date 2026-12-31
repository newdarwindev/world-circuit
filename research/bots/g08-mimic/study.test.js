'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeSplit, runEpisode, seedPools } = require('./study');
const { MemoryScript } = require('./policies');
const { patternForSeed } = require('./port');

test('train, development and test pattern families are disjoint and exhaustive', () => {
  const split = makeSplit();
  assert.equal(split.train.length, 72);
  assert.equal(split.development.length, 24);
  assert.equal(split.test.length, 24);
  const code = group => new Set(group.map(x => x.join('')));
  const a = code(split.train), b = code(split.development), c = code(split.test);
  assert.equal(new Set([...a, ...b, ...c]).size, 120);
  assert.equal([...a].some(x => b.has(x) || c.has(x)), false);
  assert.equal([...b].some(x => c.has(x)), false);
});

test('seed pools reproduce only their assigned full permutations', () => {
  const split = makeSplit();
  const pools = seedPools(split.test, 4_000_000, 2);
  assert.equal(pools.size, 24);
  for (const pattern of split.test) {
    const seeds = pools.get(pattern.join(''));
    assert.equal(seeds.length, 2);
    for (const seed of seeds) assert.deepEqual(patternForSeed(seed), pattern);
  }
});

test('memory script uses public demo cues and clears the actual game-derived episode', () => {
  const episode = runEpisode(42, new MemoryScript());
  assert.equal(episode.success, true);
  assert.equal(episode.result.score[0], 1200);
  assert.equal(episode.result.movesAttempted, 12);
  assert.equal(episode.decisions, 12);
});
