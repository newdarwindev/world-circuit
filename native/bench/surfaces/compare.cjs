#!/usr/bin/env node
'use strict';
const path = require('node:path');
const fs = require('node:fs');
const { chromium } = require('../../bridge/node_modules/playwright-core');
const { spawn } = require('node:child_process');
const { decodePacket } = require('../../bridge/workspace-protocol.cjs');
const { setTimeout: wait } = require('node:timers/promises');
const epoch=()=>performance.timeOrigin+performance.now();
const out=path.resolve(__dirname,'../../../out',process.env.SURFACE_OUT||'webgl');
const platform='http://127.0.0.1:8765';
const duration=Number(process.env.SURFACE_SECONDS||60),warm=Number(process.env.SURFACE_WARMUP||10);
const percentile=(points,p)=>points.length?points[Math.max(0,Math.ceil(points.length*p)-1)]:null;
const report=list=>{
  const a=list.filter(Number.isFinite).sort((a,b)=>a-b);
  return {samples:a.length,p50:percentile(a,.50),p95:percentile(a,.95),p99:percentile(a,.99),over_16_667:a.filter(x=>x>16.667).length};
};
const producer=(i,page,results)=>{
  const child=spawn(process.execPath,[path.join(__dirname,'source.cjs'),'--id',String(i)],{stdio:['pipe','pipe','inherit']});
  const source={child,seq:0,pending:new Map(),busy:false,newest:null,dropped:0,stopped:false};
  async function paint(){
    source.busy=true;
    try {
      while(source.newest && !source.stopped) {
        const {metadata:meta,image}=source.newest;
        source.newest=null;
        await page.evaluate(value=>window.push(value),{index:i,jpeg:image.toString('base64'),meta});
      }
    } catch(e) { if(!source.stopped) results.errors.push(String(e).slice(0,170)); }
    finally {source.busy=false;}
  }
  let tail=Buffer.alloc(0);
  child.stdout.on('data',data=>{
    tail=Buffer.concat([tail,data]);
    let packet;
    while((packet=decodePacket(tail))) {
      tail=tail.subarray(packet.next);
      const m=packet.metadata;
      if(m.tag==='frame'){
        if(source.newest) source.dropped++;
        source.newest=packet;
        if(!source.busy) void paint();
      } else if(m.event==='input-ack'){
        const start=source.pending.get(m.ack);
        if(!start) continue;
        source.pending.delete(m.ack);
        results.input.push({channel:i,seq:m.ack,ms:epoch()-start,hit:m.detail.hit,source:m.detail.source_seq});
      } else if(m.tag==='error') results.errors.push('source '+i+': '+m.detail);
    }
  });
  child.stdin.on('error',err=>{if(!source.stopped)results.errors.push(err.message)});
  source.send=(u,v,at)=>{
    source.pending.set(++source.seq,at);
    child.stdin.write(JSON.stringify({op:'click',seq:source.seq,u,v})+'\n');
  };
  source.stop=async()=>{
    source.stopped=true;
    const done=new Promise(resolve=>child.once('exit',resolve));
    child.stdin.end(JSON.stringify({op:'stop',seq:++source.seq})+'\n');
    if(child.exitCode==null) await Promise.race([done,wait(2200)]);
    if(child.exitCode==null)child.kill('SIGTERM');
  };
  return source;
};

async function run(browser,transport,count) {
  const page=await browser.newPage({viewport:{width:1600,height:900},serviceWorkers:'block'});
  const sources=[],run={transport,count,duration,warm,input:[],errors:[]};
  page.on('pageerror',e=>run.errors.push(String(e)));
  await page.route('**/*',route=>new URL(route.request().url()).origin===platform?route.continue():route.abort());
  const name=transport+'-'+count;
  try{
    await page.goto(platform+'/receiver.html?transport='+transport+'&n='+count);
    if(run.errors.length) throw Error(run.errors[0]);
    if(transport==='cdp')for(let i=0;i<count;i++) sources.push(producer(i,page,run));
    await page.waitForFunction(()=>window.loaded().every(v=>v>3),null,{timeout:15000});
    await wait(warm*1000);
    await page.screenshot({path:path.join(out,name+'.png'),type:'png'});
    const start=epoch();
    await page.evaluate(()=>window.go());
    for(let tick=0;tick<duration*1000;tick+=2000){
      await wait(Math.max(0,start+tick-epoch()));
      for(let i=0;i<sources.length;i++){
        const pos=await page.evaluate(i=>window.aim(i),i);
        if(!pos) {run.errors.push('no projected point');continue;}
        const at=epoch();
        await page.mouse.click(pos.x,pos.y);
        const pick=await page.evaluate(()=>window.pick);
        if(!pick || pick.i!==i) {run.errors.push('ray hit wrong panel');continue;}
        sources[i].send(pick.u,pick.v,at);
      }
    }
    await wait(Math.max(0,start+duration*1000-epoch()));
    const data=await page.evaluate(()=>window.end());
    run.renderer=data.adapter;
    run.intervals=report(data.intervals);
    if(data.error)run.errors.push(String(data.error));
    fs.writeFileSync(path.join(out,name+'-raw.json'),JSON.stringify({...data,input:run.input}));
    run.channels=Array.from({length:count},(_,i)=>{
      const frames=data.rows.filter(r=>r.i===i);
      const inputs=run.input.filter(r=>r.channel===i);
      const first=frames[0]?.decoded, last=frames.at(-1)?.decoded;
      if (!(last>first))run.errors.push('No advancing video on '+i);
      if (transport==='cdp' && inputs.length!==Math.ceil(duration/2))run.errors.push('Missing input acknowledgment '+i);
      return {i,uploads:frames.length,rate:frames.length/duration,decoded:last-first,latency:report(frames.map(r=>r.latency)),dropped:sources[i]?.dropped,
        input:report(inputs.map(q=>q.ms)),misses:inputs.filter(q=>!q.hit).length};
    });
    delete run.input;
    console.log(name,run.renderer,JSON.stringify(run.intervals),run.channels.map(x=>x.rate.toFixed(1)).join(' '),run.errors.length);
    return run;
  } finally {
    await Promise.all(sources.map(s=>s.stop()));
    await page.close();
  }
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({executablePath:process.env.WC_CHROME||undefined,channel:process.env.WC_CHROME?undefined:'chrome',headless:true,
    args:['--mute-audio','--autoplay-policy=no-user-gesture-required','--enable-webgl','--enable-gpu','--disable-background-timer-throttling','--disable-renderer-backgrounding',
      ...(process.env.SURFACE_VULKAN==='1'?['--use-angle=vulkan','--enable-features=Vulkan','--ignore-gpu-blocklist']:[])]});
  const report=[];
  try {
    // Prime the graphics device before the measured WebGL contexts are created.
    const primer=await browser.newPage({viewport:{width:1600,height:900}});
    await primer.goto(platform+'/receiver.html?transport=video&n=1');
    await wait(2400);
    const preflight=await primer.evaluate(()=>window.end());
    console.log("Initialization",preflight.adapter,preflight.error);
    fs.writeFileSync(path.join(out,"startup.json"),JSON.stringify(preflight));
    await primer.close();
    for (const t of ['cdp','video']){
      for(let count=1;count<=3;count++){
        report.push(await run(browser,t,count));
        fs.writeFileSync(path.join(out,'summary.json'),JSON.stringify(report,null,2));
      }
    }
    if(report.some(r=>r.errors.length))process.exitCode=1;
  } finally {await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
