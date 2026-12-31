#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { fileURLToPath, pathToFileURL } = require('node:url');
const { chromium } = require('playwright-core');
const { encodePacket } = require('./workspace-protocol.cjs');

const ROOT = path.resolve(__dirname, '../..');
const SEAT_DIR = path.join(ROOT, 'native/partners/seat');
const STEAN_DIR = path.join(ROOT, 'native/partners/stean');
const ENTRY = path.join(SEAT_DIR, 'seat.html');
const STUDIO = path.join(__dirname, 'Studio.html');
const STEAN_PAGE = path.join(STEAN_DIR, 'working-copy.html');
const STEAN_BRIDGE = path.join(STEAN_DIR, 'stean-bridge.js');
const VIEWPORT = Object.freeze({ width: 1024, height: 576 });
const MAX_LINE = 8192;
const MAX_ARGS = 4096;
const INPUT_OPS = new Set(['click', 'move', 'down', 'up', 'wheel', 'key', 'action', 'pause', 'resume', 'stop', 'mode', 'result', 'image']);
const FIXTURES = new Set(['paper-bay/PB-01', 'world-circuit/play-shift', 'world-circuit/free-studio']);
const FIXTURE_COMMANDS = new Set([
  'start-meeting', 'show-deck', 'show-mail', 'close-a', 'close-b', 'switch-board', 'hand-over',
  'wave', 'bow', 'apply-18', 'discard-19', 'restore-17', 'next', 'pause', 'resume', 'stop',
  'show-page', 'write', 'show-screen', 'beads',
]);
const PAPER_ACTIONS = new Set(['play_pause', 'next_cue', 'repeat_fixture', 'stop_run', 'open_receipts', 'close_receipts', 'advance_to', 'seek_cue']);
const ACTIONS = new Set([
  'select_fixture', 'launch_fixture', 'exit_fixture', 'fixture_command', 'paper_action',
  'set_layout', 'cue_mode', 'spoken_mode', 'stage_mode', 'lock_seek',
]);
const KEYS = new Set([
  'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Enter', 'Escape', 'Space', 'Tab', 'Shift+Tab', 'PageDown', 'PageUp', 'Home', 'End',
  ...Array.from({ length: 26 }, (_, i) => `Key${String.fromCharCode(65 + i)}`),
  ...Array.from({ length: 10 }, (_, i) => `Digit${i}`),
]);
const MAX_STDOUT_BACKLOG = 256 * 1024;

function inside(directory, target) {
  const relative = path.relative(directory, target);
  return relative === '' || (!relative.startsWith(`..${path.sep}`) && relative !== '..' && !path.isAbsolute(relative));
}

function checkedFile(file) {
  const resolved = path.resolve(file);
  if (!inside(ROOT, resolved) || !fs.existsSync(resolved) || fs.lstatSync(resolved).isSymbolicLink())
    throw new Error('approved local page is unavailable');
  const real = fs.realpathSync(resolved);
  if (!inside(ROOT, real)) throw new Error('approved local page escaped project root');
  return real;
}

function numericUnit(value) { return Number.isFinite(value) && value >= 0 && value <= 1; }
function onlyKeys(value, keys) { return Object.keys(value).every(key => keys.includes(key)); }

function validCommand(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value) || !INPUT_OPS.has(value.op) ||
      !Number.isSafeInteger(value.seq) || value.seq < 1 || value.seq > 0xffffffff) return false;
  if (value.op === 'click' || value.op === 'move' || value.op === 'down' || value.op === 'up')
    return numericUnit(value.u) && numericUnit(value.v);
  if (value.op === 'wheel') return numericUnit(value.u) && numericUnit(value.v) &&
    Number.isSafeInteger(value.dy) && value.dy !== 0 && Math.abs(value.dy) <= 576 &&
    onlyKeys(value, ['op','seq','u','v','dy']);
  if (value.op === 'key') return KEYS.has(value.key) && onlyKeys(value,['op','seq','key']);
  if (value.op === 'mode') return value.mode === 'push' || value.mode === 'poll';
  if (value.op === 'image') return Number.isSafeInteger(value.frame) && value.frame >= 0 && value.frame <= 0xffffffff &&
    (value.depth === 1 || value.depth === 2) && Number.isInteger(value.part) && value.part >= 0 && value.part < 80 &&
    Number.isInteger(value.parts) && value.parts >= 1 && value.parts <= 80 && value.part < value.parts &&
    typeof value.jpeg === 'string' && value.jpeg.length > 0 && value.jpeg.length <= 2800 &&
    /^[A-Za-z0-9+/]*={0,2}$/.test(value.jpeg) && onlyKeys(value, ['op', 'seq', 'frame', 'depth', 'part', 'parts', 'jpeg']);
  if (value.op === 'action') {
    if (!ACTIONS.has(value.action) || value.args === undefined) return value.action === 'exit_fixture';
    if (!value.args || typeof value.args !== 'object' || Array.isArray(value.args) ||
        Buffer.byteLength(JSON.stringify(value.args)) > MAX_ARGS) return false;
    const args = value.args;
    if (value.action === 'select_fixture') return FIXTURES.has(args.fixtureId) && Object.keys(args).every(k => k === 'fixtureId');
    if (value.action === 'launch_fixture') return FIXTURES.has(args.fixtureId) &&
      (args.entry === undefined || ['catalog', 'workspace', 'task'].includes(args.entry)) &&
      Object.keys(args).every(k => k === 'fixtureId' || k === 'entry');
    if (value.action === 'exit_fixture') return Object.keys(args).length === 0;
    if (value.action === 'fixture_command') return FIXTURE_COMMANDS.has(args.id) && onlyKeys(args, ['id', 'nonce']) &&
      (args.nonce === undefined || (Number.isSafeInteger(args.nonce) && args.nonce > 0 && args.nonce <= 2000000000));
    if (value.action === 'paper_action') return PAPER_ACTIONS.has(args.action) && onlyKeys(args, ['action', 'args', 'expected_revision']) &&
      (args.expected_revision === undefined || (Number.isSafeInteger(args.expected_revision) && args.expected_revision >= 1 && args.expected_revision <= 2147483647)) &&
      (args.args === undefined ||
      (args.args && typeof args.args === 'object' && !Array.isArray(args.args) &&
       Buffer.byteLength(JSON.stringify(args.args)) <= 1024 &&
       (['seek_cue', 'advance_to'].includes(args.action) ? Number.isInteger(args.args.time_seconds) &&
         args.args.time_seconds >= 0 && args.args.time_seconds <= 475 && args.args.time_seconds % 5 === 0 : Object.keys(args.args).length === 0)));
    if (value.action === 'set_layout') return onlyKeys(args, ['mode']) && ['full', 'focus', 'native'].includes(args.mode);
    if (value.action === 'cue_mode') return onlyKeys(args, ['value']) && ['guided', 'manual', 'hold'].includes(args.value);
    if (value.action === 'spoken_mode') return onlyKeys(args, ['value']) && typeof args.value === 'boolean';
    if (value.action === 'stage_mode') return onlyKeys(args, ['value']) && ['preview', 'rehearsal', 'show'].includes(args.value);
    if (value.action === 'lock_seek') return onlyKeys(args, ['locked']) && typeof args.locked === 'boolean';
    return false;
  }
  if (value.op === 'result') return value.data && typeof value.data === 'object' && !Array.isArray(value.data) &&
    Buffer.byteLength(JSON.stringify(value.data)) <= 4096;
  return true;
}

function createRuntime() {
  let launching;
  let creatingContext;
  let page;
  let cdp;
  let mode = 'push';
  let paused = false;
  let stopping = false;
  let closing;
  let packetSeq = 0;
  let lastAck = 0;
  let lastInputSeq = 0;
  let lastFrameTick = -1;
  let latestPageTick = 0;
  let latestStateText = '';
  let pollTimer = null;
  let stateTimer = null;
  let screenshotBusy = false;
  let cdpStarted = false;
  let timeOrigin = 0;
  let frameHashes = new Map();
  let dispatch = Promise.resolve();
  let eventTail = Promise.resolve();
  let queuedInputs = 0;
  let imageAssembly = null;
  let latestImageFrame = -1;
  const completedImageFrame = { 1: -1, 2: -1 };

  function packet(tag, { image = Buffer.alloc(0), format = null, tick = performance.now(), state = null,
    event = null, detail = null } = {}) {
    const data = {
      seq: ++packetSeq, width: image.length ? VIEWPORT.width : 0, height: image.length ? VIEWPORT.height : 0,
      format: image.length ? format : null, tag, tick: Number.isFinite(tick) ? tick : 0,
      state, ack: lastAck, event, detail,
    };
    if (stopping || process.stdout.destroyed || process.stdout.writableLength > MAX_STDOUT_BACKLOG) return false;
    try {
      const bytes = encodePacket(data, image);
      return process.stdout.write(bytes);
    } catch (error) {
      process.stderr.write(`workspace packet: ${error.message}\n`);
      return false;
    }
  }

  async function snapshot() {
    if (!page || page.isClosed()) return null;
    try {
      const state = await page.evaluate(() => window.WCSeat?.state?.() ?? null);
      if (state === null) return null;
      const text = JSON.stringify(state);
      if (Buffer.byteLength(text) > 48 * 1024) return { error: 'seat state exceeds limit' };
      return JSON.parse(text);
    } catch (error) {
      if (page.isClosed()) return null;
      return { error: String(error.message).slice(0, 240) };
    }
  }

  async function emitState(force = false) {
    const state = await snapshot();
    if (state === null) return;
    const text = JSON.stringify(state);
    if (!force && text === latestStateText) return;
    latestStateText = text;
    const tick = await page.evaluate(() => performance.now()).catch(() => performance.now());
    latestPageTick = Math.max(latestPageTick, tick);
    packet(state.error ? 'error' : 'state', { state, tick });
  }

  function startPolling() {
    if (stopping) return;
    stopPolling();
    pollTimer = setInterval(() => { void capturePoll(); }, 40);
  }

  function stopPolling() {
    if (pollTimer) clearInterval(pollTimer);
    pollTimer = null;
  }

  async function capturePoll() {
    if (stopping || paused || mode !== 'poll' || screenshotBusy || !page || page.isClosed()) return;
    screenshotBusy = true;
    try {
      const image = await page.screenshot({ type: 'jpeg', quality: 72, animations: 'disabled', caret: 'hide', timeout: 1200 });
      const tick = await page.evaluate(() => performance.now());
      const hash = require('node:crypto').createHash('sha1').update(image).digest('hex');
      if (frameHashes.get('poll') !== hash && tick > lastFrameTick) {
        frameHashes.set('poll', hash);
        lastFrameTick = tick;
        packet('frame', { image, format: 'jpeg', tick });
      }
    } catch (error) {
      if (!stopping) packet('error', { detail: String(error.message).slice(0, 240) });
    } finally { screenshotBusy = false; }
  }

  async function startPush() {
    if (stopping || !cdp || cdpStarted) return;
    await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 72, maxWidth: VIEWPORT.width,
      maxHeight: VIEWPORT.height, everyNthFrame: 1 });
    cdpStarted = true;
  }

  async function stopPush() {
    if (!cdp || !cdpStarted) return;
    cdpStarted = false;
    await cdp.send('Page.stopScreencast').catch(() => {});
  }

  async function setMode(next) {
    mode = next;
    if (next === 'push') {
      stopPolling();
      if (!paused) await startPush();
    } else {
      await stopPush();
      if (!paused) startPolling();
    }
  }

  async function stateAndAck() {
    const state = await snapshot();
    if (state !== null) {
      latestStateText = JSON.stringify(state);
      const tick = await page.evaluate(() => performance.now()).catch(() => performance.now());
      latestPageTick = Math.max(latestPageTick, tick);
      packet(state.error ? 'error' : 'state', { state, tick });
    }
  }

  async function acceptImagePart(command) {
    if (command.frame < latestImageFrame) return;
    if (command.frame > latestImageFrame) {
      latestImageFrame = command.frame;
      imageAssembly = null;
    }
    if (!imageAssembly) {
      if (command.part !== 0 || command.frame <= completedImageFrame[command.depth]) return;
      imageAssembly = { frame: command.frame, depth: command.depth, parts: command.parts, next: 0, chunks: [], chars: 0 };
    }
    const current = imageAssembly;
    if (current.frame !== command.frame || current.depth !== command.depth || current.parts !== command.parts || current.next !== command.part) {
      imageAssembly = null;
      return;
    }
    current.chunks.push(command.jpeg);
    current.chars += command.jpeg.length;
    current.next++;
    const maxEncoded = Math.ceil(160 * 1024 / 3) * 4;
    if (current.chars > maxEncoded) { imageAssembly = null; return; }
    if (current.next !== current.parts) return;

    imageAssembly = null;
    const jpeg = current.chunks.join('');
    current.chunks.length = 0;
    if (jpeg.length % 4 !== 0) return;
    const bytes = Buffer.from(jpeg, 'base64');
    if (bytes.length > 160 * 1024 || bytes.toString('base64') !== jpeg ||
        bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8 ||
        bytes[bytes.length - 2] !== 0xff || bytes[bytes.length - 1] !== 0xd9) return;
    const detail = { frame: current.frame, depth: current.depth, jpeg };
    const accepted = await page.evaluate(data => Boolean(window.WCSeat?.image?.(data)), detail);
    completedImageFrame[current.depth] = current.frame;
    lastAck = command.seq;
    packet('event', { event: 'native.image', detail: { frame: current.frame, depth: current.depth, accepted },
      tick: await page.evaluate(() => performance.now()).catch(() => performance.now()) });
  }

  async function dispatchCommand(command) {
    if (stopping) return;
    if (!validCommand(command)) {
      packet('error', { detail: 'invalid command' });
      return;
    }
    if (command.seq <= lastInputSeq) {
      packet('error', { detail: 'input sequence must increase' });
      return;
    }
    lastInputSeq = command.seq;
    if (command.op === 'image') {
      await acceptImagePart(command);
      if (command.part + 1 < command.parts) {
        lastAck = command.seq;
        packet('state', { detail: 'image-credit' });
      }
      return;
    }
    if (command.op === 'stop') {
      lastAck = command.seq;
      packet('state', { detail: 'stopping' });
      await shutdown();
      return;
    }
    if (command.op === 'pause') {
      paused = true;
      await stopPush();
      stopPolling();
      lastAck = command.seq;
      await stateAndAck();
      return;
    }
    if (command.op === 'resume') {
      paused = false;
      if (mode === 'push') await startPush(); else startPolling();
      lastAck = command.seq;
      await stateAndAck();
      return;
    }
    if (command.op === 'mode') {
      await setMode(command.mode);
      lastAck = command.seq;
      await stateAndAck();
      return;
    }
    let operationTag = null;
    let operationDetail = null;
    if (command.op === 'move' || command.op === 'click' || command.op === 'down' || command.op === 'up') {
      const x = command.u * VIEWPORT.width;
      const y = command.v * VIEWPORT.height;
      if (command.op === 'move') await page.mouse.move(x, y);
      else if (command.op === 'click') await page.mouse.click(x, y);
      else if (command.op === 'down') await page.mouse.move(x, y).then(() => page.mouse.down());
      else await page.mouse.move(x, y).then(() => page.mouse.up());
    } else if (command.op === 'wheel') {
      await page.mouse.move(command.u * VIEWPORT.width, command.v * VIEWPORT.height);
      await page.mouse.wheel(0, command.dy);
    } else if (command.op === 'key') {
      await page.keyboard.press(command.key);
    } else if (command.op === 'action') {
      const result = await page.evaluate(async ({ action, args }) => {
        if (!window.WCSeat || typeof window.WCSeat.action !== 'function') return { accepted: false, reason: 'seat-api-unavailable' };
        return window.WCSeat.action(action, args || {});
      }, { action: command.action, args: command.args || {} });
      operationTag = result?.accepted ? 'state' : 'error';
      operationDetail = { action: command.action, result };
    } else if (command.op === 'result') {
      const accepted = await page.evaluate(data => Boolean(window.WCSeat?.result?.(data)), command.data);
      operationTag = accepted ? 'event' : 'error';
      operationDetail = { accepted };
    }
    lastAck = command.seq;
    if (operationTag) packet(operationTag, { event: command.op === 'result' ? 'result' : null,
      detail: operationDetail, state: await snapshot() });
    await stateAndAck();
  }

  async function open() {
    const seatFile = checkedFile(ENTRY);
    if (!inside(SEAT_DIR, seatFile) || path.basename(seatFile) !== 'seat.html') throw new Error('seat target is not approved');
    const approvedFiles = new Set([seatFile, checkedFile(STUDIO), checkedFile(STEAN_PAGE), checkedFile(STEAN_BRIDGE),
      ...['harbor-blue.svg','harbor-amber.svg'].map(name => checkedFile(path.join(STEAN_DIR,name)))]);
    const chromeOverride = process.env.WC_CHROME;
    if (chromeOverride && (!path.isAbsolute(chromeOverride) || !fs.existsSync(chromeOverride) ||
        !fs.statSync(chromeOverride).isFile() || !(fs.statSync(chromeOverride).mode & 0o111)))
      throw new Error('WC_CHROME must name an executable browser file');
    launching = require('./owned-browser.cjs').ownedLaunch(chromium, { ...(chromeOverride ? { executablePath: chromeOverride } : { channel: 'chrome' }), headless: true, args: [
      '--enable-gpu', '--ignore-gpu-blocklist', '--disable-background-networking', '--disable-sync',
      '--metrics-recording-only', '--disable-component-update', '--no-first-run', '--no-default-browser-check', '--mute-audio',
    ] });
    const browser = await launching;
    if (stopping) return closing;
    creatingContext = browser.newContext({ viewport: VIEWPORT, deviceScaleFactor: 1, serviceWorkers: 'block',
      acceptDownloads: false, reducedMotion: 'reduce', offline: true });
    const context = await creatingContext;
    if (stopping) return closing;
    await context.route('**/*', async route => {
      try {
        const requestUrl = new URL(route.request().url());
        if (requestUrl.protocol !== 'file:') return route.abort('blockedbyclient');
        const target = path.resolve(fileURLToPath(requestUrl));
        const real = fs.realpathSync(target);
        if (approvedFiles.has(real) &&
            !fs.lstatSync(target).isSymbolicLink())
          return route.continue();
      } catch { }
      return route.abort('blockedbyclient');
    });
    page = await context.newPage();
    await page.addInitScript(() => {
      Object.defineProperty(window, '__wcWorkspaceTick', { configurable: false, value: () => performance.now() });
    });
    await page.exposeFunction('__wcWorkspaceEvent', async detail => {
      if (stopping) return;
      if (detail?.type === 'native.image') return;
      eventTail = eventTail.then(async () => {
        let state = null;
        try { state = await snapshot(); } catch { }
        const type = typeof detail?.type === 'string' ? detail.type.slice(0, 80) : 'unknown';
        packet('event', { event: type, detail, state, tick: await page.evaluate(() => performance.now()).catch(() => performance.now()) });
      }).catch(error => packet('error', { detail: String(error.message).slice(0, 240) }));
      await eventTail;
    });
    await page.addInitScript(() => {
      window.addEventListener('wc-seat', event => {
        const detail = event?.detail;
        try { void window.__wcWorkspaceEvent(JSON.parse(JSON.stringify(detail ?? {}))); } catch { }
      });
    });
    const url = pathToFileURL(seatFile).href;
    await page.goto(url, { waitUntil: 'load', timeout: 5000 });
    await page.waitForFunction(() => window.WCSeat && typeof window.WCSeat.state === 'function' &&
      typeof window.WCSeat.action === 'function' && typeof window.WCSeat.result === 'function', { timeout: 4000 });
    timeOrigin = await page.evaluate(() => performance.timeOrigin);
    cdp = await context.newCDPSession(page);
    await cdp.send('Page.enable');
    cdp.on('Page.screencastFrame', async frame => {
      void cdp.send('Page.screencastFrameAck', { sessionId: frame.sessionId }).catch(() => {});
      if (stopping || paused || mode !== 'push' || process.stdout.writableLength > MAX_STDOUT_BACKLOG) return;
      const image = Buffer.from(frame.data, 'base64');
      let tick = Number.isFinite(frame.metadata?.timestamp)
        ? frame.metadata.timestamp * 1000 - timeOrigin : NaN;
      if (!Number.isFinite(tick) || tick < 0 || tick > 86_400_000) {
        tick = await page.evaluate(() => performance.now()).catch(() => performance.now());
      }
      if (latestPageTick > 0 && latestPageTick - tick > 180) return;
      if (tick <= lastFrameTick) return;
      lastFrameTick = tick;
      latestPageTick = Math.max(latestPageTick, tick);
      packet('frame', { image, format: 'jpeg', tick });
    });
    await startPush();
    await emitState(true);
    packet('ready', { state: await snapshot(), tick: await page.evaluate(() => performance.now()) });
    // CDP screencast begins on the next compositor invalidation; seed the
    // stream with the current visible surface so consumers never wait for input.
    const initialImage = await page.screenshot({ type: 'jpeg', quality: 72, animations: 'disabled', caret: 'hide' });
    const initialTick = await page.evaluate(() => performance.now());
    lastFrameTick = initialTick;
    packet('frame', { image: initialImage, format: 'jpeg', tick: initialTick });
    if (!stopping) stateTimer = setInterval(() => { void emitState(); }, 50);
  }

  function shutdown() {
    if (closing) return closing;
    stopping = true;
    closing = closeSession();
    return closing;
  }

  async function closeContext() {
    const context = await creatingContext?.catch(() => null);
    await stopPush();
    await context?.close().catch(() => {});
  }

  async function closeSession() {
    if (!process.stdin.destroyed) process.stdin.pause();
    if (stateTimer) clearInterval(stateTimer);
    stopPolling();
    // Never abandon an in-flight launch. Once we have the owned handle,
    // a stalled CDP or context must not prevent closing that browser.
    const browser = await launching?.catch(() => null);
    let timer;
    try {
      await Promise.race([
        closeContext(),
        new Promise(resolve => { timer = setTimeout(resolve, 1000); }),
      ]);
    } finally { clearTimeout(timer); }
    await require('./owned-browser.cjs').closeOwned(browser).catch(() => { process.exitCode = 1; });
    setImmediate(() => process.exit(process.exitCode ?? 0));
  }

  function input(text) {
    if (Buffer.byteLength(text) > MAX_LINE) { packet('error', { detail: 'input line exceeds limit' }); return; }
    let value;
    try { value = JSON.parse(text); } catch { packet('error', { detail: 'invalid JSON line' }); return; }
    if (queuedInputs >= 128) { packet('error', { detail: 'input queue is full' }); return; }
    queuedInputs++;
    dispatch = dispatch.then(() => dispatchCommand(value)).catch(error => {
      packet('error', { detail: String(error?.message || error).slice(0, 240) });
    }).finally(() => { queuedInputs = Math.max(0, queuedInputs - 1); });
  }

  async function run() {
    process.umask(0o077);
    let pending = '';
    process.stdin.setEncoding('utf8');
    process.stdin.on('data', chunk => {
      pending += chunk;
      if (pending.length > MAX_LINE && !pending.includes('\n')) {
        pending = '';
        packet('error', { detail: 'input line exceeds limit' });
        return;
      }
      let newline;
      while ((newline = pending.indexOf('\n')) >= 0) {
        const line = pending.slice(0, newline).replace(/\r$/, '');
        pending = pending.slice(newline + 1);
        if (line) input(line);
      }
    });
    process.stdin.on('end', () => { if (pending.trim()) input(pending); void shutdown(); });
    process.stdin.on('close', () => { void shutdown(); });
    process.stdin.on('error', () => { void shutdown(); });
    process.stdout.on('error', () => { void shutdown(); });
    process.on('SIGINT', () => { void shutdown(); });
    process.on('SIGTERM', () => { void shutdown(); });
    try { await open(); }
    catch (error) {
      if (stopping) return closing;
      packet('error', { detail: String(error?.message || error).slice(0, 240) });
      process.exitCode = 1;
      await shutdown();
    }
  }

  return { run };
}

if (require.main === module) createRuntime().run();
module.exports = { createRuntime, validCommand, numericUnit, checkedFile, ROOT, ENTRY, VIEWPORT };
