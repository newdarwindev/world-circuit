#!/usr/bin/env node
'use strict';
// v1 fixed-input loopback MJPEG fixture. Node-only at runtime; no network fetch or transcoder.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');
const VERSION = 1;
const HOST = '127.0.0.1';
const BOUNDARY = 'wc-mjpeg-v1';
const MAX_FILE_BYTES = 4 * 1024 * 1024;
const MAX_JPEG_BYTES = 90 * 1024; // Keeps one complete part below the 96 KiB subscriber queue cap.
const MAX_FRAMES = 120;
const CLIENT_QUEUE_LIMIT = 96 * 1024;
const FPS = 30;
const FIXTURE = path.join(__dirname, 'fixtures', 'game-loop.mjpg');
const frameBytes = fs.readFileSync(FIXTURE);
if (frameBytes.length > MAX_FILE_BYTES) throw new Error('bundled MJPEG fixture exceeds 4 MiB');
const frames = [];
for (let cursor = 0; cursor < frameBytes.length;) {
  const start = frameBytes.indexOf(Buffer.from([0xff,0xd8]), cursor);
  if (start < 0) break;
  const end = frameBytes.indexOf(Buffer.from([0xff,0xd9]), start + 2);
  if (end < 0) throw new Error('bundled MJPEG fixture ends mid-frame');
  const image = frameBytes.subarray(start, end + 2);
  if (image.length > MAX_JPEG_BYTES || image.length < 128) throw new Error('bundled JPEG outside frame bound');
  if (!hasExpectedDimensions(image)) throw new Error('bundled JPEG dimensions are not 640x360');
  frames.push(image);
  cursor = end + 2;
  if (frames.length > MAX_FRAMES) throw new Error('bundled MJPEG fixture contains too many frames');
}
if (frames.length < 2) throw new Error('bundled MJPEG fixture has too few frames');
function hasExpectedDimensions(jpeg) {
  let i = 2;
  while (i + 4 < jpeg.length) {
    if (jpeg[i] !== 0xff) { i++; continue; }
    while (i < jpeg.length && jpeg[i] === 0xff) i++;
    const marker = jpeg[i++];
    if (marker === 0xd8 || marker === 0xd9 || marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
    if (i + 2 > jpeg.length) return false;
    const size = jpeg.readUInt16BE(i);
    if (size < 2 || i + size > jpeg.length) return false;
    if ([0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf].includes(marker)) {
      if (size < 7) return false;
      const height = jpeg.readUInt16BE(i + 3), width = jpeg.readUInt16BE(i + 5);
      return width === 640 && height === 360;
    }
    i += size;
  }
  return false;
}
let port = Number(process.argv[2] || 0);
if (!Number.isInteger(port) || port < 0 || port > 65535) process.exit(2);
let stopping = false, frameIndex = 0, frameSeq = 0, produced = 0, clientDrops = 0, timer = null, queueHighwater = 0;
const clients = new Set();
const stats = () => ({version:VERSION,source:'bundled-synthetic-mjpeg',width:640,height:360,
  fps:FPS,frame_count:frames.length,fixture_bytes:frameBytes.length,produced,client_drops:clientDrops,clients:clients.size,queue_limit_bytes:CLIENT_QUEUE_LIMIT,queue_highwater_bytes:queueHighwater});
function broadcast() {
  if (stopping) return;
  const image = frames[frameIndex];
  frameIndex = (frameIndex + 1) % frames.length;
  frameSeq = (frameSeq + 1) >>> 0;
  produced++;
  const prefix = Buffer.from(`--${BOUNDARY}\r\nContent-Type: image/jpeg\r\nContent-Length: ${image.length}\r\nX-Frame-Sequence: ${frameSeq}\r\nX-Source-Time-Ms: ${Date.now()}\r\n\r\n`, 'ascii');
  const suffix = Buffer.from('\r\n', 'ascii');
  const packet = Buffer.concat([prefix, image, suffix]);
  for (const response of clients) {
    if (response.destroyed || response.writableEnded) { clients.delete(response); continue; }
    if (response.writableLength + packet.length > CLIENT_QUEUE_LIMIT) { clientDrops++; continue; }
    try { response.write(packet); queueHighwater = Math.max(queueHighwater, response.writableLength); }
    catch { clientDrops++; clients.delete(response); }
  }
  let due = launchAt + Math.floor(produced * 1000 / FPS);
  const now = Date.now();
  if (due < now - Math.ceil(1000 / FPS)) {
    launchAt = now - Math.floor(produced * 1000 / FPS);
    due = launchAt + Math.floor(produced * 1000 / FPS);
  }
  timer = setTimeout(broadcast, Math.max(1, due - now));
}
function loopback(req) {
  const address = req.socket.remoteAddress || '';
  return address === HOST || address === '::ffff:' + HOST;
}
const server = http.createServer((req, res) => {
  if (!loopback(req)) { res.writeHead(403); res.end('loopback only'); return; }
  if (req.method === 'GET' && req.url === '/v1/status') {
    res.writeHead(200, {'content-type':'application/json','cache-control':'no-store'}); res.end(JSON.stringify(stats())); return;
  }
  if (req.method !== 'GET' || req.url !== '/v1/film.mjpg') { res.writeHead(404); res.end('not found'); return; }
  res.writeHead(200, {'content-type':`multipart/x-mixed-replace; boundary=${BOUNDARY}`,
    'cache-control':'no-store, no-cache, must-revalidate','connection':'close','x-wc-film-version':String(VERSION)});
  clients.add(res);
  req.on('close', () => clients.delete(res));
  res.on('close', () => clients.delete(res));
});
server.on('error', error => { process.stderr.write(`http-film listen: ${error.message}\n`); process.exit(2); });
let launchAt = 0;
server.listen(port, HOST, () => {
  port = server.address().port;
  process.stdout.write(JSON.stringify({version:VERSION,ready:true,host:HOST,port,path:'/v1/film.mjpg',width:640,height:360,fps:FPS,frames:frames.length})+'\n');
  launchAt = Date.now();
  broadcast();
});
function stop() {
  if (stopping) return;
  stopping = true;
  clearTimeout(timer);
  for (const response of clients) response.end(`--${BOUNDARY}--\r\n`);
  clients.clear();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 500).unref();
}
const control = readline.createInterface({input:process.stdin,crlfDelay:Infinity});
control.on('line', line => { try { const value=JSON.parse(line); if(value?.version===VERSION && value?.op==='stop') stop(); } catch {} });
control.on('close', () => { if (!stopping) stop(); });
process.on('SIGINT', stop);
process.on('SIGTERM', stop);
