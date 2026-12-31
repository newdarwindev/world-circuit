'use strict';

const test=require('node:test');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const fs=require('node:fs');
const {SOURCE_PATH,SOURCE_SHA256,NATIVE,SignalJamEpisode}=require('./port');
const {VisibleMemoryScript}=require('./policies');

function play(policy){const e=new SignalJamEpisode();let o=e.observe();while(!o.terminal){const r=e.step(policy.act(o));assert.equal(r.accepted,true);o=r.observation}return e}

test('source hash pins native Signal Jam mode and deterministic content RNG',()=>{
  const source=fs.readFileSync(SOURCE_PATH,'utf8');
  assert.equal(crypto.createHash('sha256').update(source).digest('hex'),SOURCE_SHA256);
  assert.equal(NATIVE.digest,SOURCE_SHA256);
  const a=new SignalJamEpisode().observe(),b=new SignalJamEpisode().observe();
  assert.deepEqual(a.state.visibleCode,b.state.visibleCode);
});

test('transmitter and receiver observations expose disjoint native information',()=>{
  const e=new SignalJamEpisode(),transmit=e.observe();
  assert.ok(Array.isArray(transmit.state.visibleCode));
  assert.equal(transmit.state.visibleLayout,null);
  const receive=e.step('switch').observation;
  assert.equal(receive.state.visibleCode,null);
  assert.ok(Array.isArray(receive.state.visibleLayout));
  assert.equal(receive.state.visibleLayout.length,4);
});

test('memory script clears all four signals from public prior observations',()=>{
  const e=play(new VisibleMemoryScript());
  assert.equal(e.observe().terminalResult.outcome,'win');
  assert.equal(e.observe().terminalResult.signals,4);
  assert.equal(e.finishCount,1);
});

test('third wrong room choice ends the native attempt and first error costs once',()=>{
  const e=new SignalJamEpisode(),initial=e.observe();e.step('switch');
  let o=e.observe();const wrongShape=(initial.state.visibleCode[0]+1)%4;
  let wrongRoom=o.state.visibleLayout.indexOf(wrongShape);
  let first=e.step(`room_${wrongRoom}`);assert.equal(first.observation.state.errors,1);
  assert.equal(first.observation.state.time,48-3-2/60);
  for(let i=0;i<2;i++){
    o=e.observe();
    const code=o.state.visibleCode;
    if(o.state.phase==='transmit')e.step('switch');
    o=e.observe();wrongRoom=o.state.visibleLayout.indexOf((code[0]+1)%4);
    const result=e.step(`room_${wrongRoom}`);
    if(i===1)assert.equal(result.terminal,true);
  }
  assert.equal(e.observe().terminalResult.outcome,'loss');
});

test('same action trace has a stable replay digest',()=>{
  const a=play(new VisibleMemoryScript()),b=play(new VisibleMemoryScript());
  assert.equal(a.replayDigest(),b.replayDigest());
});

test('20 exported action traces replay all visible state and event hashes',()=>{
  const fixture=JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'parity-fixtures.json'),'utf8'));
  assert.equal(fixture.sourceSha256,SOURCE_SHA256);assert.equal(fixture.fixtures.length,20);
  for(const row of fixture.fixtures){
    const env=new SignalJamEpisode();
    for(const expected of row.transitions){
      const result=env.step(expected.action);assert.equal(result.accepted,true,row.fixtureId);
      const digest=crypto.createHash('sha256').update(JSON.stringify(result.observation.state)).digest('hex');
      assert.equal(digest,expected.stateSha256,row.fixtureId);assert.deepEqual(result.events,expected.events,row.fixtureId);
    }
    assert.deepEqual(env.observe().terminalResult,row.terminalResult,row.fixtureId);
    assert.equal(env.replayDigest(),row.replayDigest,row.fixtureId);
  }
});
