#!/usr/bin/env node
'use strict';
// Loopback-only source fixture for projected-surface comparisons.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const root = path.resolve(__dirname, '../../../out/surfaces');
const video = path.join(root, 'motion.mp4');
const portArg = process.argv.indexOf('--port');
const port = portArg >= 0 ? Number(process.argv[portArg + 1]) : 8765;
if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('invalid port');
fs.mkdirSync(root, { recursive: true });
if (!fs.existsSync(video)) {
  const ffmpeg = process.env.FFMPEG || '/opt/homebrew/bin/ffmpeg';
  const result = spawnSync(ffmpeg, ['-hide_banner','-loglevel','error','-y','-f','lavfi','-i','testsrc2=size=1280x720:rate=30:duration=10','-an','-c:v','libx264','-preset','ultrafast','-tune','zerolatency','-pix_fmt','yuv420p','-movflags','+faststart',video], { encoding:'utf8' });
  if (result.status !== 0) throw new Error(`ffmpeg failed: ${result.stderr}`);
}
const html = `<!doctype html><meta charset="utf-8"><title>Surface fixture</title>
<style>*{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#101722;font:20px ui-monospace,monospace;color:white}video{width:100%;height:100%;object-fit:cover}.shade{position:absolute;inset:0;background:linear-gradient(120deg,#09152622,#07101d44)}#mark{position:absolute;width:44px;height:44px;border:5px solid white;border-radius:50%;box-shadow:0 0 0 4px #000a,0 0 22px #fff;transform:translate(-50%,-50%)}#label{position:absolute;left:20px;top:20px;padding:9px 12px;background:#001c;color:#fff;border:1px solid #fff8;white-space:pre}</style>
<video id="video" autoplay muted loop playsinline src="/motion.mp4"></video><div class="shade"></div><div id="mark"></div><div id="label"></div>
<script>
const q=new URLSearchParams(location.search), sid=Number(q.get('id')||0); if(!Number.isInteger(sid)||sid<0||sid>2)throw Error('bad stream id');
const palette=['#29e6a2','#ffd43b','#ff5577'];const mark=document.querySelector('#mark'),label=document.querySelector('#label');mark.style.borderColor=palette[sid];
let seq=0,lastInput=null,markerX=.5,markerY=.5;function tick(){const now=performance.now(),t=now/1000;seq++;const x=.12+.76*(.5+.5*Math.sin(t*1.7+sid*.8)),y=.18+.64*(.5+.5*Math.cos(t*1.13+sid*.6));markerX=x;markerY=y;mark.style.left=(x*100)+'%';mark.style.top=(y*100)+'%';label.textContent='STREAM '+sid+'  FRAME '+seq+'\\nSRC '+now.toFixed(2)+' ms'+(lastInput?'\\nINPUT '+lastInput.id+' ACK '+lastInput.at.toFixed(2):'');window.__bench={id:sid,seq,src:now,x,y,color:palette[sid]};requestAnimationFrame(tick)}requestAnimationFrame(tick);
window.__receiveInput=(id,u,v)=>{const at=performance.now(),hit=Math.abs(u-markerX)<=.035&&Math.abs(v-markerY)<=.045;lastInput={id,at,u,v,hit};window.__ack={id,at,seq,hit};return window.__ack};document.addEventListener('pointerdown',e=>{const u=e.clientX/innerWidth,v=e.clientY/innerHeight;window.__receiveInput(window.__pendingInputSeq||0,u,v)});
</script>`;
const server = http.createServer((req,res)=>{
  const host = req.headers.host || '';
  if (!['127.0.0.1','localhost'].some(h=>host.startsWith(h+':')) && host!=='127.0.0.1') { res.writeHead(403); return res.end('loopback only'); }
  const pathname = new URL(req.url || '/', `http://127.0.0.1:${port}`).pathname;
  if (pathname === '/receiver.html') {
    res.writeHead(200,{'content-type':'text/html; charset=utf-8','cache-control':'no-store'});
    return fs.createReadStream(path.join(__dirname,'receiver.html')).pipe(res);
  }
  if (pathname === '/stream.html') { res.writeHead(200,{'content-type':'text/html; charset=utf-8','cache-control':'no-store'}); return res.end(html); }
  if (pathname === '/motion.mp4') { const st=fs.statSync(video);res.writeHead(200,{'content-type':'video/mp4','content-length':st.size,'cache-control':'no-store','accept-ranges':'bytes'});return fs.createReadStream(video).pipe(res); }
  res.writeHead(404);res.end('not found');
});
server.listen(port,'127.0.0.1',()=>console.log(`surface fixture http://127.0.0.1:${port}/stream.html?id=0 (loopback only)`));
