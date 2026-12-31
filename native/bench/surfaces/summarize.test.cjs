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

test('explicit Godot timeouts are missed input attempts but not receipts or RTT samples',()=>{
  const rows=[
    {input_seq:1,receipt:true,hit:true,round_trip_ms:8},
    {input_seq:2,receipt:true,hit:false,round_trip_ms:19},
    {input_seq:3,receipt:false,outcome:'timeout',hit:false,timeout_ms:2001},
    {receipt:false,outcome:'ray-miss',hit:false}
  ];
  const value=godotInputStats(rows,{input_misses:3});
  assert.equal(value.attempted,4);
  assert.equal(value.acknowledged,2);
  assert.equal(value.hit,1);
  assert.equal(value.missed,3);
  assert.equal(value.observed_timeouts,1);
  assert.equal(value.missing_ack,1);
  assert.equal(value.round_trip_ms.samples,2);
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

test('new Godot raw post-draw intervals recover exact exceedances and mixed cadence',()=>{
  const godot={summaries:[{stream_count:1,present:{samples:3,frame_interval_ms:{p50:25,p95:33,p99:33}},channels:[{channel:0,input_misses:1,markers_logged:3,markers_projected_in_viewport:2,input_receipts:2,input_hits:1}]}]};
  const raw=new Map([['1:0',[{tag:'frame',source_to_godot_epoch_ms:17},{tag:'frame',source_to_godot_epoch_ms:15},{tag:'frame',source_to_godot_epoch_ms:18}]]]);
  const intervals=new Map([['1',[{kind:'frame_post_draw_interval',interval_ms:16.666},{kind:'frame_post_draw_interval',interval_ms:25},{kind:'frame_post_draw_interval',interval_ms:33.334}]]]);
  const channel=buildComparison(godot,raw,[],new Map(),intervals).cases[0].godot.channels[0];
  assert.deepEqual(channel.present_frame_interval_ms,{samples:3,p50:25,p95:33.334,p99:33.334,over_16_667_ms:2,mixed_interval_flag:true,exceedance_note:'computed from raw frame_post_draw intervals'});
  assert.equal(channel.markers_projected_in_viewport,2);
  assert.equal(channel.input_receipts,2);
  assert.equal(channel.input_hits,1);
  assert.equal(channel.source_to_godot_ms.over_16_667_ms,2);
});

test('older Godot artifacts preserve percentiles and leave unavailable counts unknown',()=>{
  const godot={summaries:[{stream_count:1,present:{samples:3,frame_interval_ms:{p50:16,p95:17,p99:17}},channels:[{channel:0,input_misses:0,source_fps:30}]}]};
  const report=buildComparison(godot,new Map(),[],new Map());
  const channel=report.cases[0].godot.channels[0];
  assert.deepEqual(channel.present_frame_interval_ms,{samples:3,p50:16,p95:17,p99:17,over_16_667_ms:null,mixed_interval_flag:null,exceedance_note:'older report has no raw interval samples'});
  assert.equal(channel.video_frame_gaps,null);
  assert.equal(channel.unobserved_workspace_uploads,null);
  assert.equal(channel.markers_projected_in_viewport,null);
  assert.equal(channel.marker_textures_assigned,null);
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
