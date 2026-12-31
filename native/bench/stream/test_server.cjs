#!/usr/bin/env node
'use strict';
const assert = require('node:assert/strict');
const http = require('node:http');
const { spawn } = require('node:child_process');
const readline = require('node:readline');
const path = require('node:path');
const child = spawn(process.execPath,[path.join(__dirname,'server.cjs'),'0'],{stdio:['pipe','pipe','pipe']});
const lines = readline.createInterface({input:child.stdout,crlfDelay:Infinity});
let readyResolve, readyReject;
const ready = new Promise((resolve,reject)=>{readyResolve=resolve;readyReject=reject});
const timer=setTimeout(()=>readyReject(new Error('server ready timeout')),8000);
lines.once('line',line=>{clearTimeout(timer);try{readyResolve(JSON.parse(line))}catch(e){readyReject(e)}});
child.stderr.on('data',data=>process.stderr.write(data));
function request(port,path){return new Promise((resolve,reject)=>{const req=http.get({host:'127.0.0.1',port,path},res=>{let b='';res.setEncoding('utf8');res.on('data',c=>b+=c);res.on('end',()=>resolve({status:res.statusCode,headers:res.headers,body:b}))});req.on('error',reject)})}
(async()=>{
 let config;
 try {
  config=await ready;
  assert.equal(config.version,1);assert.equal(config.host,'127.0.0.1');assert.equal(config.path,'/v1/film.mjpg');
  let health;
  for(let i=0;i<30;i++){try{health=await request(config.port,'/v1/status');if(health.status===200)break}catch{}await new Promise(r=>setTimeout(r,100))}
  assert.equal(health.status,200);const status=JSON.parse(health.body);assert.equal(status.source,'bundled-synthetic-mjpeg');assert.equal(status.frame_count,60);assert.ok(status.fixture_bytes<4*1024*1024);
  const notFound=await request(config.port,'/v1/arbitrary');assert.equal(notFound.status,404);
  const first=await new Promise((resolve,reject)=>{const req=http.get({host:'127.0.0.1',port:config.port,path:'/v1/film.mjpg'},res=>{let data=Buffer.alloc(0);res.on('data',chunk=>{data=Buffer.concat([data,chunk]);const m=data.toString('latin1');if((m.match(/X-Frame-Sequence:/g)||[]).length>=2){res.destroy();resolve({headers:res.headers,data})}});res.on('error',()=>{});setTimeout(()=>{res.destroy();reject(new Error('did not receive two multipart JPEG frames'))},2500).unref()});req.on('error',reject)});
  assert.match(String(first.headers['content-type']),/multipart\/x-mixed-replace; boundary=wc-mjpeg-v1/);
  const wire=first.data.toString('latin1');
  assert.match(wire,/Content-Type: image\/jpeg\r\nContent-Length: \d+\r\nX-Frame-Sequence: \d+/);
  const stamps=[...wire.matchAll(/X-Frame-Sequence: (\d+)\r\nX-Source-Time-Ms: (\d+)/g)].slice(0,2);
  assert.equal(stamps.length,2);assert.ok(Number(stamps[1][1])>Number(stamps[0][1]));assert.ok(Number(stamps[1][2])>Number(stamps[0][2]));
  const slow=http.get({host:'127.0.0.1',port:config.port,path:'/v1/film.mjpg'},res=>res.pause());
  await new Promise(r=>setTimeout(r,3500));
  const slowStatus=await request(config.port,'/v1/status');
  const slowMetrics=JSON.parse(slowStatus.body);
  slow.destroy();
  assert.ok(slowMetrics.client_drops>0,'slow subscriber should cause fresh frames to be skipped instead of queued');assert.ok(slowMetrics.queue_highwater_bytes<=slowMetrics.queue_limit_bytes,'client queue exceeded its hard bound');
  process.stdout.write('HTTP_FILM_SERVER_TEST '+JSON.stringify({version:1,health:true,route_404:true,multipart_frames:2,bundled_bytes:status.fixture_bytes,slow_client_drops:slowMetrics.client_drops,queue_highwater_bytes:slowMetrics.queue_highwater_bytes})+'\n');
 } finally {
  if(child.exitCode===null){child.stdin.write('{"version":1,"op":"stop"}\n');child.stdin.end();await new Promise(resolve=>{const kill=setTimeout(()=>{child.kill('SIGTERM');resolve()},500).unref();child.once('exit',()=>{clearTimeout(kill);resolve()})})}
 }
})().catch(error=>{process.stderr.write(`HTTP_FILM_SERVER_TEST_ERROR ${error.stack||error}\n`);process.exitCode=1});
