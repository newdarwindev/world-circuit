'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {distribution,godotInputStats,buildComparison}=require('./summarize.cjs');

test('distribution uses nearest-rank percentiles and strict 16.667 ms exceedance',()=>{
  const value=distribution([17,16.668,16.667,10,NaN]);
  assert.deepEqual(value,{samples:4,p50:16.667,p95:17,p99:17,over_16_667_ms:2});
});

test('empty input samples stay unavailable instead of becoming zero latency',()=>{
  assert.deepEqual(distribution([]),{samples:0,p50:null,p95:null,p99:null,over_16_667_ms:0});
});

test('Godot combines recorded misses and missing acknowledgements without double counting',()=>{
  const rows=[
    {tag:'frame',hit:undefined,source_to_godot_epoch_ms:20},
    {input_seq:1,hit:true,round_trip_ms:15},
    {input_seq:2,hit:false,round_trip_ms:27},
    {hit:false,ray:{hit:false}}
  ];
  const value=godotInputStats(rows,{input_misses:3});
  assert.equal(value.attempted,4);
  assert.equal(value.acknowledged,2);
  assert.equal(value.hit,1);
  assert.equal(value.acknowledged_miss,1);
  assert.equal(value.ray_hit_miss,1);
  assert.equal(value.missing_ack,1);
  assert.equal(value.missed,3);
  assert.equal(value.outcomes_match_summary,true);
});

test('comparison keeps Godot presentation exceedance unknown and WebGL video inputs untested',()=>{
  const godot={renderer:'mobile',adapter:'GPU',summaries:[{stream_count:1,present:{samples:2,frame_interval_ms:{p50:16.6,p95:17,p99:17}},channels:[{channel:0,input_misses:0,source_fps:30}]}]};
  const gdRaw=new Map([['1:0',[{tag:'frame',source_to_godot_epoch_ms:16.667},{tag:'frame',source_to_godot_epoch_ms:16.668},{input_seq:1,hit:true,round_trip_ms:9}]]]);
  const webgl=[{transport:'video',count:1,duration:2,channels:[{i:0,rate:30}]}];
  const wgRaw=new Map([['video:1',{rows:[{i:0,latency:16.668}],intervals:[16.667,16.668],input:[]}]]);
  const report=buildComparison(godot,gdRaw,webgl,wgRaw);
  const c=report.cases[0];
  assert.equal(c.godot.channels[0].source_to_godot_ms.over_16_667_ms,1);
  assert.equal(c.godot.channels[0].present_frame_interval_ms.over_16_667_ms,null);
  assert.equal(c.webgl2[0].channels[0].present_frame_interval_ms.over_16_667_ms,1);
  assert.equal(c.webgl2[0].channels[0].input.status,'not_exercised');
  assert.equal(c.webgl2[0].channels[0].input.missed,0);
});

test('WebGL CDP input misses count boolean misses and absent acknowledgements',()=>{
  const webgl=[{transport:'cdp',count:1,duration:4,channels:[{i:0,rate:29,dropped:2}]}];
  const raw=new Map([['cdp:1',{rows:[],intervals:[],input:[{channel:0,hit:true,ms:8},{channel:0,hit:false,ms:23}]}]]);
  const paired=buildComparison({summaries:[{stream_count:1,channels:[]}]},new Map(),webgl,raw).cases[0].webgl2[0].channels[0];
  assert.equal(paired.input.expected,2);
  assert.equal(paired.input.hit,1);
  assert.equal(paired.input.acknowledged_miss,1);
  assert.equal(paired.input.missing_ack,0);
  assert.equal(paired.input.missed,1);
});
