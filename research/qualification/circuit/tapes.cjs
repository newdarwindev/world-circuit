'use strict';
// Archive full policy decisions separately from the compact readable panorama.
// Playback needs no policy. Every new observation, event and reward feeds the
// same per-step chain as the pinned evaluation, including the response clock.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {gzipSync,gunzipSync} = require('node:zlib');
const {createHash} = require('node:crypto');
const {plan,makeEnv,runStop,ResourceLimit} = require('./evaluate.cjs');
const panorama = require('./panorama.json');
const filename = path.join(__dirname,'actions.json.gz');
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const stamp = sha(fs.readFileSync(path.join(__dirname,'panorama.json')));
const digest = data => sha(JSON.stringify(data));
function replay(index, stage, tape, budget) {
  assert.equal(tape.length,stage.decisions,'action count differs');
  assert.equal(digest(tape),stage.actionDigest,'input digest differs');
  const {table,replayMatched,...expected}=stage;
  assert.equal(replayMatched,true);
  const actual=runStop(index,stage.trial,stage.policy,budget,makeEnv(index,stage.trial),tape);
  assert.deepEqual(JSON.parse(JSON.stringify(actual.facts)),expected,'observation chain or result differs');
}
function openTapes(bytes=fs.readFileSync(filename)) {
  const obj=JSON.parse(gunzipSync(bytes,{maxOutputLength:48000000}));
  assert.equal(obj.format,'wc.actions/1');
  assert.equal(obj.study,stamp);
  assert.equal(Object.keys(obj.tapes).length,panorama.routes.reduce((sum,r)=>sum+r.stages.length,0));
  return obj.tapes;
}
const label = s => [s.trial,s.policy,s.mode].join('/');
function main() {
  process.umask(0o077);
  const record=process.argv.includes('--record');
  const budget=new ResourceLimit();
  const tapes=record?{}:openTapes();
  let count=0,decisions=0;
  for(const route of panorama.routes) {
    for(const stage of route.stages) {
      const index=Number(stage.mode.slice(1))-1;
      assert.equal(stage.trial,route.trial);
      assert.equal(stage.policy,route.policy);
      assert.equal(route.seed,plan.seeds[route.trial]);
      const key=label(stage);
      if(record) {
        assert.ok(!(key in tapes));
        const {tape}=runStop(index,stage.trial,stage.policy,budget);
        assert.equal(digest(tape),stage.actionDigest);
        tapes[key]=tape;
      }else{
        replay(index,stage,tapes[key],budget);
      }
      ++count;
      decisions+=stage.decisions;
    }
  }
  assert.equal(count,plan.seeds.length*plan.policies.length*8);
  if(record) {
    const bytes=gzipSync(JSON.stringify({format:'wc.actions/1',study:stamp,tapes}),{level:9});
    openTapes(bytes);
    fs.writeFileSync(filename,bytes,{flag:'wx'});
  }
  console.log(JSON.stringify({status:'PASS',operation:record?'record':'playback',count,decisions,
    steps:budget.steps,study:stamp,compressedSha256:sha(fs.readFileSync(filename))}));
}
module.exports={openTapes,label,replay};
if(require.main===module)main();
