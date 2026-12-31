#!/usr/bin/env node
'use strict';
// One bounded local Chromium source. WCS1 binary frames on stdout, JSON commands on stdin.
const path=require('node:path');
const readline=require('node:readline');
const {chromium}=require(path.resolve(__dirname,'../../bridge/node_modules/playwright-core'));
const {encodePacket}=require('../../bridge/workspace-protocol.cjs');
const ID_ARG=process.argv.indexOf('--id');
const id=ID_ARG>=0?Number(process.argv[ID_ARG+1]):NaN;
if(!Number.isInteger(id)||id<0||id>2){process.stderr.write('surface source: --id must be 0, 1, or 2\n');process.exit(2)}
const ORIGIN='http://127.0.0.1:8765',sourceURL=`${ORIGIN}/stream.html?id=${id}`;
const MAX_LINE=1024,MAX_BACKLOG=256*1024;
let browser,page,cdp,packetSeq=0,frameSeq=0,lastAck=0,inputSeq=0,stopping=false;
function emit(meta,image=Buffer.alloc(0)){if(stopping||process.stdout.destroyed||process.stdout.writableLength>MAX_BACKLOG)return false;try{return process.stdout.write(encodePacket({seq:++packetSeq,width:image.length?1280:0,height:image.length?720:0,format:image.length?'jpeg':null,tick:meta.tick??0,tag:meta.tag,state:meta.state??null,event:meta.event??null,detail:meta.detail??null,ack:lastAck,...meta},image))}catch(e){process.stderr.write(`surface source packet: ${e.message}\n`);return false}}
async function command(v){if(!v||typeof v!=='object'||Array.isArray(v)||!Number.isSafeInteger(v.seq)||v.seq<=inputSeq||v.seq>0xffffffff)return;
 if(v.op==='stop'){inputSeq=v.seq;emit({tag:'state',detail:'stopping'});await shutdown();return}
 if(v.op!=='click'||typeof v.u!=='number'||!Number.isFinite(v.u)||v.u<0||v.u>1||typeof v.v!=='number'||!Number.isFinite(v.v)||v.v<0||v.v>1){emit({tag:'error',detail:'invalid input command'});return}
 inputSeq=v.seq;
 try{await page.evaluate(n=>{window.__pendingInputSeq=n},inputSeq);await page.mouse.click(v.u*1280,v.v*720,{delay:0});const ack=await page.evaluate(()=>window.__ack||null);if(!ack||ack.id!==inputSeq)throw Error('page did not acknowledge pointer');lastAck=inputSeq;emit({tag:'event',event:'input-ack',detail:{input_seq:inputSeq,u:v.u,v:v.v,source_seq:ack.seq,source_tick:ack.at,hit:ack.hit===true}})}catch(e){emit({tag:'error',detail:String(e.message).slice(0,200)})}}
const rl=readline.createInterface({input:process.stdin,crlfDelay:Infinity});rl.on('line',line=>{if(line.length>MAX_LINE){emit({tag:'error',detail:'command too large'});return}let v;try{v=JSON.parse(line)}catch{emit({tag:'error',detail:'invalid JSON'});return}void command(v)});
async function shutdown(){if(stopping)return;stopping=true;try{await cdp?.send('Page.stopScreencast').catch(()=>{});await browser?.close()}catch{}process.exit(0)}
async function main(){
 const executablePath=process.env.WC_CHROME||process.env.CHROMIUM||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
 browser=await chromium.launch({headless:true,executablePath,args:['--mute-audio','--autoplay-policy=no-user-gesture-required','--disable-background-timer-throttling','--disable-renderer-backgrounding','--enable-webgl']});
 const context=await browser.newContext({viewport:{width:1280,height:720},deviceScaleFactor:1});
 await context.route('**/*',route=>{const u=new URL(route.request().url());if(u.protocol==='http:'&&u.hostname==='127.0.0.1'&&u.port==='8765')return route.continue();return route.abort('blockedbyclient')});
 page=await context.newPage();page.on('pageerror',e=>emit({tag:'error',detail:String(e.message).slice(0,200)}));
 await page.goto(sourceURL,{waitUntil:'domcontentloaded',timeout:10000});await page.locator('video').evaluate(v=>v.play());
 await page.waitForFunction(()=>window.__bench&&window.__bench.seq>1,{timeout:5000});
 cdp=await context.newCDPSession(page);await cdp.send('Page.startScreencast',{format:'jpeg',quality:72,maxWidth:1280,maxHeight:720,everyNthFrame:1});
 cdp.on('Page.screencastFrame',async event=>{const sid=event.sessionId;void cdp.send('Page.screencastFrameAck',{sessionId:sid}).catch(()=>{});if(stopping)return;frameSeq++;try{const source=await page.evaluate(()=>({seq:window.__bench.seq,tick:performance.now(),source_epoch_ms:performance.timeOrigin+window.__bench.src,video:document.querySelector('video').getVideoPlaybackQuality().totalVideoFrames,x:window.__bench.x,y:window.__bench.y,color:window.__bench.color}));const image=Buffer.from(event.data,'base64');emit({tag:'frame',tick:source.tick,source_epoch_ms:source.source_epoch_ms,compositor_ms:event.metadata?.timestamp*1000,decoded_video:source.video,frame_seq:frameSeq,source_seq:source.seq,stream_id:id,marker:{u:source.x,v:source.y,color:source.color},ack:lastAck},image)}catch(e){emit({tag:'error',detail:String(e.message).slice(0,200)})}});
 const state=await page.evaluate(()=>({id:window.__bench.id,seq:window.__bench.seq,source_epoch_ms:performance.timeOrigin+performance.now(),width:1280,height:720,transport:'local-page-screencast'}));emit({tag:'ready',state,tick:await page.evaluate(()=>performance.now())});
}
rl.on('close',()=>void shutdown());process.on('SIGTERM',()=>void shutdown());process.on('SIGINT',()=>void shutdown());
main().catch(async e=>{process.stderr.write(`surface source: ${String(e.stack||e)}\n`);stopping=true;rl.close();try{await browser?.close()}catch{}process.exitCode=1});
