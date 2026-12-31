'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const { SOURCE_PATH, SOURCE_SHA256, NATIVE, ParcelEpisode } = require('./port');

function clearEpisode() {
  const env = new ParcelEpisode();
  env.step('start');
  while (!env.observe().terminal) {
    const s = env.observe().state;
    if (s.flight) env.step('wait');
    else {
      const targetAim = s.targetShape === 1 ? 2 : -2;
      if (s.aim < targetAim) env.step('move_right');
      else if (s.aim > targetAim) env.step('move_left');
      else env.step('launch');
    }
  }
  return env;
}

test('source digest and extracted Parcel game data are pinned', () => {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  assert.equal(crypto.createHash('sha256').update(source).digest('hex'), SOURCE_SHA256);
  assert.deepEqual(NATIVE.game.base, [1, 1, 30]);
  assert.equal(NATIVE.game.target, 6);
});

test('source-authored rule cards are observable and resettable as separate tasks',()=>{
  const env=new ParcelEpisode({ruleTuple:[3,1,30]});
  assert.deepEqual(env.observe().state.visibleRules,[3,1,30]);
  assert.throws(()=>new ParcelEpisode({ruleTuple:[3,9,30]}),/source-authored/);
});

test('visible-hint script clears all six native targets without a hidden state feature', () => {
  const env = clearEpisode();
  assert.equal(env.observe().terminal, true);
  assert.deepEqual(env.observe().terminalResult, { outcome:'win', score:6, delivered:6,
    elapsedTicks:env.run.tick });
  assert.equal(env.finishCount, 1);
});

test('missed target is resolved by native arrival and remains recoverable', () => {
  const env = new ParcelEpisode();
  env.step('start');
  env.step('launch');
  for (let i=0; i<26; i++) env.step('wait');
  assert.equal(env.run.count, 0);
  assert.equal(env.run.score, 0);
  assert.equal(env.observe().state.flight, null);
  assert.equal(env.step('move_right').accepted, true);
});

test('same public action trace replays to the same result and digest', () => {
  const one = clearEpisode(), two = clearEpisode();
  assert.deepEqual(one.observe(), two.observe());
  assert.equal(one.replayDigest(), two.replayDigest());
});

test('20 exported source-derived traces replay every public state digest', () => {
  const fixtures = JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'parity-fixtures.json'),'utf8'));
  assert.equal(fixtures.sourceSha256,SOURCE_SHA256);
  assert.equal(fixtures.fixtures.length,20);
  for(const fixture of fixtures.fixtures){
    const env=new ParcelEpisode();
    for(const expected of fixture.transitions){
      const result=env.step(expected.action);
      assert.equal(result.accepted,true,`${fixture.fixtureId}:${expected.action}`);
      const digest=crypto.createHash('sha256').update(JSON.stringify(result.observation.state)).digest('hex');
      assert.equal(digest,expected.stateSha256,fixture.fixtureId);
      assert.deepEqual(result.events,expected.events,fixture.fixtureId);
    }
    assert.deepEqual(env.observe().terminalResult,fixture.terminalResult,fixture.fixtureId);
    assert.equal(env.replayDigest(),fixture.replayDigest,fixture.fixtureId);
  }
});
