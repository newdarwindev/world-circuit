#!/usr/bin/env node
'use strict';
// Deterministic offline aggregation for the saved Godot and WebGL rehearsal outputs.
const fs = require('node:fs');
const path = require('node:path');
const THRESHOLD_MS = 16.667;

function finite(values) { return values.filter(Number.isFinite).sort((a,b)=>a-b); }
function percentile(sorted, p) {
  if (!sorted.length) return null;
  return sorted[Math.max(0, Math.min(sorted.length - 1, Math.ceil(sorted.length * p) - 1))];
}
function distribution(values) {
  const sorted = finite(values);
  return {samples:sorted.length,p50:percentile(sorted,.5),p95:percentile(sorted,.95),p99:percentile(sorted,.99),
    over_16_667_ms:sorted.filter(v=>v>THRESHOLD_MS).length};
}
function godotInputStats(rows, summary) {
  const inputs = rows.filter(r => Object.hasOwn(r,'hit') && r.kind !== 'summary' && !r.tag);
  const acked = inputs.filter(r => r.receipt===true || (r.receipt===undefined && Object.hasOwn(r,'input_seq')));
  const ackedHits = acked.filter(r => r.hit === true).length;
  const ackedMisses = acked.filter(r => r.hit === false).length;
  const rayMisses = inputs.filter(r => r.outcome==='ray-miss' || (!Object.hasOwn(r,'input_seq') && r.hit === false)).length;
  const observedTimeouts = inputs.filter(r => r.outcome==='timeout').length;
  const reportedMisses = Number(summary.input_misses || 0);
  const missingAck = observedTimeouts + Math.max(0, reportedMisses - ackedMisses - rayMisses - observedTimeouts);
  const misses = ackedMisses + rayMisses + missingAck;
  return {status:'tested',attempted:acked.length + rayMisses + missingAck,acknowledged:acked.length,
    hit:ackedHits,missed:misses,acknowledged_miss:ackedMisses,ray_hit_miss:rayMisses,missing_ack:missingAck,observed_timeouts:observedTimeouts,
    outcomes_match_summary:misses===reportedMisses,
    round_trip_ms:distribution(acked.filter(r=>Number.isFinite(Number(r.round_trip_ms))).map(r=>Number(r.round_trip_ms)))};
}
function godotChannel(group, summary, rows, presentRows = null) {
  const frameRows = rows.filter(r=>r.tag==='frame');
  const frameLatency = frameRows.map(r=>Number(r.source_to_godot_epoch_ms));
  const input = godotInputStats(rows,summary);
  const present = group.present || {};
  const intervals = present.frame_interval_ms || {};
  const rawIntervals=Array.isArray(presentRows)?presentRows.filter(r=>r.kind==='frame_post_draw_interval').map(r=>Number(r.interval_ms)) : null;
  const presentDistribution=rawIntervals===null?null:distribution(rawIntervals);
  const mixedFromRaw=rawIntervals===null?null:(rawIntervals.some(x=>x<=25)&&rawIntervals.some(x=>x>25));
  return {channel:Number(summary.channel),frames:frameRows.length,
    source_to_godot_ms:distribution(frameLatency),
    present_frame_interval_ms:{samples:presentDistribution?.samples??Number(present.samples||0),p50:presentDistribution?.p50??intervals.p50??null,
      p95:presentDistribution?.p95??intervals.p95??null,p99:presentDistribution?.p99??intervals.p99??null,
      over_16_667_ms:presentDistribution?.over_16_667_ms??intervals.over_16_667_ms??null,
      mixed_interval_flag:present.mixed_interval_flag??mixedFromRaw,
      exceedance_note:presentDistribution?'computed from raw frame_post_draw intervals':(intervals.over_16_667_ms===undefined?'older report has no raw interval samples':'copied from new Godot summary')},
    input,
    source_sequence_gaps:Number(summary.source_sequence_gaps||0),receiver_decode_drops:Number(summary.receiver_decode_drops||0),
    drop_count_note:'Source sequence gaps and receiver decoder drops are shown separately; they can overlap and are not summed.',
    source_fps:summary.source_fps??null,late_over_50ms:Number(summary.late_over_50ms||0),pointer_uv_correct:summary.pointer_uv_correct??null,
    unobserved_source_marker_ticks:Number(summary.unobserved_source_marker_ticks??summary.source_sequence_gaps??0),
    video_frame_gaps:summary.video_frame_gaps===undefined?null:Number(summary.video_frame_gaps),
    unobserved_workspace_uploads:summary.unobserved_workspace_uploads===undefined?null:Number(summary.unobserved_workspace_uploads),
    markers_logged:Number(summary.markers_logged??frameRows.length),
    markers_projected_in_viewport:summary.markers_projected_in_viewport===undefined?null:Number(summary.markers_projected_in_viewport),
    marker_textures_assigned:summary.marker_textures_assigned===undefined?null:Number(summary.marker_textures_assigned),marker_projection_rate:summary.marker_projection_rate??null,
    input_receipts:Number(summary.input_receipts??input.acknowledged),input_hits:Number(summary.input_hits??input.hit)};
}
function webglChannel(run, channel, raw) {
  const i=Number(channel.i);
  const rows=(raw?.rows||[]).filter(r=>Number(r.i)===i);
  const inputs=(raw?.input||[]).filter(r=>Number(r.channel)===i);
  const transport=run.transport;
  let input;
  if (transport==='video') input={status:'not_exercised',attempted:0,acknowledged:0,hit:0,missed:0,missing_ack:0,
    round_trip_ms:distribution([])};
  else {
    const expected=Math.ceil(Number(run.duration||0)/2);
    const hits=inputs.filter(r=>r.hit===true).length;
    const misses=inputs.filter(r=>r.hit===false).length;
    const missing=Math.max(0,expected-inputs.length);
    input={status:'tested',expected,attempted:inputs.length+missing,acknowledged:inputs.length,hit:hits,missed:misses+missing,
      acknowledged_miss:misses,missing_ack:missing,
      round_trip_ms:distribution(inputs.map(r=>Number(r.ms)))};
  }
  return {channel:i,uploads:rows.length,source_to_webgl_ms:distribution(rows.map(r=>Number(r.latency))),
    present_frame_interval_ms:distribution(raw?.intervals||[]),input,dropped_source_packets:Number(channel.dropped||0),
    source_fps:channel.rate??null,late_over_50ms:null};
}
function buildComparison(godot, godotRaw, webglRuns, webglRaw, godotPresent = new Map()) {
  const cases=[];
  const godotGroups=[...(godot.summaries||[])].sort((a,b)=>a.stream_count-b.stream_count);
  for (const group of godotGroups) {
    const count=Number(group.stream_count);
    const gChannels=[...(group.channels||[])].sort((a,b)=>a.channel-b.channel).map(ch=>{
      const key=`${count}:${Number(ch.channel)}`;
      return godotChannel(group,ch,godotRaw.get(key)||[],godotPresent.has(String(count))?godotPresent.get(String(count)):null);
    });
    const wRuns=webglRuns.filter(r=>Number(r.count)===count).sort((a,b)=>a.transport.localeCompare(b.transport));
    const wResults=wRuns.map(run=>{
      const raw=webglRaw.get(`${run.transport}:${count}`);
      return {transport:run.transport,renderer:run.renderer??null,errors:run.errors||[],channels:[...(run.channels||[])].sort((a,b)=>a.i-b.i).map(ch=>webglChannel(run,ch,raw))};
    });
    cases.push({stream_count:count,godot:{renderer:godot.renderer??null,adapter:godot.adapter??null,present_fps_cap:godot.present_fps_cap??null,vsync_mode:godot.vsync_mode??null,channels:gChannels},webgl2:wResults});
  }
  return {schema:'wc-surface-comparison-summary/1',threshold_ms:THRESHOLD_MS,
    percentile_method:'nearest rank: sorted[ceil(n*p)-1]',source:'supplied Godot and WebGL benchmark artifacts',cases,
    interpretation_limits:[
      'Godot and WebGL source-to-render latency use the saved per-frame host epoch samples; they are not physical display scanout measurements.',
      'Older Godot artifacts that contain only presentation quantiles retain a null exact 16.667 ms exceedance count; new artifacts include raw frame_post_draw intervals.',
      'WebGL video transport has no input test; its input status is not_exercised, not zero misses.',
      'Godot source sequence gaps count unsampled source-page animation sequence values and are distinct from decoder drops; these categories may overlap.',
      'The CDP path includes Node-to-page input acknowledgements; local-video has no input acknowledgement path.'
    ]};
}
function readJson(file) { return JSON.parse(fs.readFileSync(file,'utf8')); }
function summaryPath(input, name) {
  const resolved=path.resolve(input);
  return fs.statSync(resolved).isDirectory()?path.join(resolved,name):resolved;
}
function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  return fs.readFileSync(file,'utf8').split(/\r?\n/).filter(Boolean).map((line,i)=>{
    try{return JSON.parse(line)}catch(e){throw new Error(`${file}:${i+1}: ${e.message}`)}
  });
}
function cli(argv) {
  const args=argv.slice(2);
  let godotArg,webglArg,outArg;
  for(let i=0;i<args.length;i++) {
    if(args[i]==='--godot' && args[i+1]) godotArg=args[++i];
    else if(args[i]==='--webgl' && args[i+1]) webglArg=args[++i];
    else if(args[i]==='--out' && args[i+1]) outArg=args[++i];
    else throw new Error(`unknown or incomplete option: ${args[i]}`);
  }
  if(!godotArg||!webglArg)throw new Error('usage: node summarize.cjs --godot <summary.json|dir> --webgl <summary.json|dir> [--out <file>]');
  const godotFile=summaryPath(godotArg,'godot-summary.json');
  const webglFile=summaryPath(webglArg,'summary.json');
  const godot=readJson(godotFile),webgl=readJson(webglFile);
  const godotDir=path.dirname(godotFile),webglDir=path.dirname(webglFile),godotRaw=new Map(),godotPresent=new Map(),webglRaw=new Map();
  for(const group of godot.summaries||[])for(const ch of group.channels||[]) {
    const n=Number(group.stream_count),i=Number(ch.channel),file=path.join(godotDir,`godot-${n}-streams-channel-${i}.jsonl`);
    godotRaw.set(`${n}:${i}`,readJsonl(file));
  }
  for(const group of godot.summaries||[]) {
    const n=Number(group.stream_count),file=path.join(godotDir,`godot-${n}-streams-present.jsonl`);
    if(fs.existsSync(file))godotPresent.set(String(n),readJsonl(file));
  }
  for(const run of webgl) for(let i=0;i<Number(run.count);i++) {
    const file=path.join(webglDir,`${run.transport}-${run.count}-raw.json`);
    webglRaw.set(`${run.transport}:${run.count}`,fs.existsSync(file)?readJson(file):null);
  }
  const result=buildComparison(godot,godotRaw,webgl,webglRaw,godotPresent);
  const text=JSON.stringify(result,null,2)+'\n';
  if(outArg)fs.writeFileSync(path.resolve(outArg),text);else process.stdout.write(text);
  return result;
}
if(require.main===module) {
  try { cli(process.argv); } catch(error) { process.stderr.write(`surface summary: ${error.message}\n`); process.exitCode=2; }
}
module.exports={THRESHOLD_MS,distribution,godotInputStats,buildComparison,cli};
