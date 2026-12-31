'use strict';

const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { setTimeout: delay } = require('node:timers/promises');

const root = path.resolve(__dirname, '../../..');
const bridge = path.join(root, 'native/bridge/bridge.cjs');
const scratch = path.resolve(root, 'private/dec31/atelier/bridge/perf');
const chrome = process.env.CHROMIUM || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const MEASURE_MS = 6000;

function percentile(values, p) {
  if (!values.length) return null;
  const sorted = values.slice().sort((a,b)=>a-b);
  return sorted[Math.min(sorted.length-1, Math.ceil(p * sorted.length)-1)];
}

function frameSize(frame) { return frame.length; }

function lumaQuantizerMean(jpeg) {
  let offset=2;
  while(offset+4<jpeg.length){
    if(jpeg[offset]!==0xff){offset++;continue;}
    while(jpeg[offset]===0xff)offset++;
    const marker=jpeg[offset++];
    if(marker===0xda||marker===0xd9)break;
    if(marker>=0xd0&&marker<=0xd7)continue;
    const length=jpeg.readUInt16BE(offset);offset+=2;
    if(marker===0xdb){
      const end=offset+length-2;
      while(offset<end){
        const descriptor=jpeg[offset++],precision=descriptor>>4,tableId=descriptor&15;
        const width=precision===0?1:2,count=64;
        if(tableId===0){let sum=0;for(let i=0;i<count;i++)sum+=width===1?jpeg[offset+i]:jpeg.readUInt16BE(offset+i*2);return sum/count;}
        offset+=count*width;
      }
    } else offset+=length-2;
  }
  return null;
}

async function sample(capture) {
  const saveDir = fs.mkdtempSync(path.join(scratch, `save-${capture}-`));
  const child = spawn(process.execPath, [bridge], { cwd:path.dirname(bridge),
    env:{...process.env, WC_CAPTURE:capture, WC_SAVE_DIR:saveDir}, stdio:['pipe','pipe','pipe'] });
  let buffer=Buffer.alloc(0), status=null, stderr='', measured=false, startAt=0, stopAt=0;
  const frames=[]; let lastArrival=null; let intervals=[]; let idleFrameCount=0;let idleStartAt=Infinity;let lumaMean=null;
  child.stderr.setEncoding('utf8'); child.stderr.on('data',chunk=>{stderr+=chunk;});
  child.stdout.on('data',chunk=>{
    buffer=Buffer.concat([buffer,chunk]);
    while(buffer.length>=5){
      const now=Number(process.hrtime.bigint())/1e6;
      const length=buffer.readUInt32LE(0);
      if(length<1||length>1_500_000)throw new Error(`invalid ${capture} record length ${length}`);
      if(buffer.length<length+4)return;
      const tag=String.fromCharCode(buffer[4]);const data=buffer.subarray(5,length+4);buffer=buffer.subarray(length+4);
      if(tag==='S'){status=JSON.parse(data.toString('utf8'));continue;}
      if(tag!=='J')throw new Error(`unknown ${capture} record ${tag}`);
      if(data[0]!==0xff||data[1]!==0xd8||data[data.length-2]!==0xff||data[data.length-1]!==0xd9)
        throw new Error(`invalid ${capture} JPEG`);
      if(measured&&now>=startAt&&now<=stopAt){
        if(lastArrival!==null)intervals.push(now-lastArrival);
        lastArrival=now;
        frames.push(frameSize(data));
        if(lumaMean===null)lumaMean=lumaQuantizerMean(data);
        if(frames.length===60)fs.writeFileSync(path.join(scratch,`${capture}-sharpness-sample.jpg`),data,{mode:0o600});
      } else if(now>=idleStartAt)idleFrameCount++;
    }
  });
  const waitFor = async (predicate,label,timeout=10000) => {
    const expires=Date.now()+timeout;
    while(Date.now()<expires){if(predicate(status))return status;await delay(25);}
    throw new Error(`${capture} timed out waiting for ${label}; status=${JSON.stringify(status)} stderr=${stderr}`);
  };
  const send = command => child.stdin.write(`${JSON.stringify(command)}\n`);
  try {
    await waitFor(s=>s?.mode==='hub'&&s.ready,'hub');
    send({op:'open',mode:'camera-tag'});
    await waitFor(s=>s?.mode==='camera-tag'&&s.ready,'Camera Tag');
    await waitFor(s=>s?.focusId==='player','game frame focus');
    send({op:'move',x:0.92,y:0.88});send({op:'wheel',dy:620});
    await delay(500);
    send({op:'click',x:0.84,y:0.85});
    await delay(700);
    measured=true; startAt=Number(process.hrtime.bigint())/1e6;stopAt=startAt+MEASURE_MS;
    const controls=['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'];
    for(let i=0;i<controls.length*3;i++){
      const key=controls[i%controls.length];send({op:'key',key,down:true});await delay(360);
      send({op:'key',key,down:false});await delay(140);
    }
    const remaining=stopAt-Number(process.hrtime.bigint())/1e6;
    if(remaining>0)await delay(remaining+100);
    send({op:'pause',value:true});
    idleStartAt=Number(process.hrtime.bigint())/1e6;
    await delay(800);
    measured=false;
    const durationSeconds=(stopAt-startAt)/1000;
    const fps=frames.length/durationSeconds;
    const sizeSorted=frames.slice().sort((a,b)=>a-b);
    return {capture,mode:'camera-tag',workload:'Start chase button then alternating arrow-key movement holds',durationSeconds,
      frames:frames.length,fps,intervalMs:{p50:percentile(intervals,.50),p95:percentile(intervals,.95),p99:percentile(intervals,.99)},
      jpegBytes:{min:Math.min(...frames),p50:percentile(sizeSorted,.50),p95:percentile(sizeSorted,.95),max:Math.max(...frames)},
      lumaQuantizerMean:lumaMean,framesDuring800msPausedScene:idleFrameCount,statusCapture:status?.capture};
  } finally {
    const exited=new Promise(resolve=>child.once('exit',resolve));
    send({op:'close'});await Promise.race([exited,delay(12000)]);
    if(child.exitCode===null)child.kill('SIGTERM');
    fs.rmSync(saveDir,{recursive:true,force:true});
  }
}

(async()=>{
  fs.mkdirSync(scratch,{recursive:true,mode:0o700});
  const snapshot=await sample('snapshot');
  const screencast=await sample('screencast');
  const samplePaths=['snapshot','screencast'].map(capture=>path.join(scratch,`${capture}-sharpness-sample.jpg`));
  let sharpness=null;
  try {
    const py=`from PIL import Image\nimport numpy as np,sys\na=np.asarray(Image.open(sys.argv[1]).convert('L'),dtype=np.float32)\nl=4*a[1:-1,1:-1]-a[:-2,1:-1]-a[2:,1:-1]-a[1:-1,:-2]-a[1:-1,2:]\nprint(float(np.var(l)))`;
    const values=samplePaths.map(file=>Number(execFileSync('python3',['-c',py,file],{encoding:'utf8'}).trim()));
    sharpness={method:'grayscale Laplacian variance (larger retains more edge energy)',snapshot:values[0],screencast:values[1],ratio:values[0]===0?null:values[1]/values[0]};
  } catch { sharpness={method:'unavailable (Pillow/numpy not installed)',snapshot:null,screencast:null,ratio:null}; }
  if(process.env.WC_PERF_KEEP!=='1')for(const file of samplePaths)try{fs.unlinkSync(file);}catch{}
  console.log(JSON.stringify({snapshot,screencast,sharpness},null,2));
})().catch(error=>{console.error(error);process.exitCode=1;});
