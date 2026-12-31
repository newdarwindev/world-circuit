#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');
const crypto = require('node:crypto');
const { pathToFileURL } = require('node:url');
const { chromium } = require('playwright-core');
const { ownedLaunch, closeOwned } = require('./owned-browser.cjs');

const PRODUCT = path.join(__dirname, process.argv.includes('--studio') ? 'Studio.html' : 'World-Circuit.html');
const PRODUCT_URL = pathToFileURL(PRODUCT).href;
const MODES = Object.freeze({
  'portal-arcade': 'Portal Arcade',
  'zoo-shift': 'Zoo Shift',
  'game-mutation': 'Game Mutation',
  'camera-tag': 'Camera Tag',
  'world-anarchy': 'Floor Is Lava — World Anarchy',
  windowball: 'Windowball',
  'perspective-break': 'Perspective Break',
  'director-cut': "Director's Cut",
});
const STORAGE_KEYS = Object.freeze([
  'ndwc.controls.v1',
  'ndwc.c1.cosmetics.v1',
  'ndwc.c1.reset.v2',
  'ndwc.c1.visits.v1',
  'aniagents.worldcircuit.windowball.r1',
]);
const KEY_NAMES = new Set([
  'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Enter', 'Escape', 'Space',
  'Tab', 'Backspace', 'Comma', 'Period', 'ShiftLeft', 'ShiftRight',
  'ControlLeft', 'ControlRight', ...Array.from({ length: 26 }, (_, i) => `Key${String.fromCharCode(65 + i)}`),
  ...Array.from({ length: 10 }, (_, i) => `Digit${i}`),
]);
const keyName = new Map([
  ['Space', ' '], ['Comma', ','], ['Period', '.'], ['Backspace', 'Backspace'],
  ['Enter', 'Enter'], ['Escape', 'Escape'], ['Tab', 'Tab'],
  ['ArrowLeft', 'ArrowLeft'], ['ArrowRight', 'ArrowRight'],
  ['ArrowUp', 'ArrowUp'], ['ArrowDown', 'ArrowDown'],
  ['ShiftLeft', 'Shift'], ['ShiftRight', 'Shift'],
  ['ControlLeft', 'Control'], ['ControlRight', 'Control'],
  ...Array.from({ length: 26 }, (_, i) => [`Key${String.fromCharCode(65 + i)}`, String.fromCharCode(97 + i)]),
  ...Array.from({ length: 10 }, (_, i) => [`Digit${i}`, String(i)]),
]);
const MAX_LINE = 8192;
const MAX_SAVE_BYTES = 1_500_000;
const FRAME_INTERVAL_MS = 40; // 25 fps ceiling
const FRAME_QUEUE_LIMIT = 1_200_000;
const STREAM_IDLE_MS = 300;
const CAPTURE_FRAME_MAX_BYTES = 1_200_000;
const SAVE_DIR = process.env.WC_SAVE_DIR
  ? path.resolve(process.env.WC_SAVE_DIR)
  : __dirname;
const SAVE_PATH = path.join(SAVE_DIR, '.wc-save.json');
const cryptoRandom = () => crypto.randomBytes(6).toString('hex');

// RC6 ledger.patchKey includes two padded counters AND the entire encoded
// result signature. A bare run slug only describes early fixture keys.
const PATCH = /^ndwc\.c1\.patch\.v2\.result-r(?:[1-9][0-9]{0,9}|-[0-9a-f]{32}-[1-9][0-9]{0,4})\.[0-9]{10}\.[0-9]{16}\.%5B(?:[a-zA-Z0-9_.'!~()*-]|%[0-9A-F]{2})+%5D$/;
const TOUR = /^ndwc\.c1\.tour\.v1\.(?:legacy-v1|[0-9a-f]{32})\.[a-z][a-z0-9-]{0,39}$/;
const ALLOWED_PATTERNS = [PATCH, TOUR, /^ndwc\.c1\.patch\.v2\.[a-z0-9-]{1,96}$/,
  /^ndwc\.film\.v1\.[a-z0-9-]{1,160}\.[a-z0-9-]{1,96}$/];
const ALLOWED_KEYS = [...STORAGE_KEYS, 'ndwc.tour.show.v1'];
function allowedStorageKey(key) {
  return typeof key === 'string' && key.length <= 4096 &&
    (ALLOWED_KEYS.includes(key) || ALLOWED_PATTERNS.some(test => test.test(key)));
}

function parseSave(text) {
  if (Buffer.byteLength(text) > MAX_SAVE_BYTES) return { ok: false, code: 'save-too-large', storage: {} };
  let parsed;
  try { parsed = JSON.parse(text); }
  catch { return { ok: false, code: 'malformed-save', storage: {} }; }
  if (!parsed || parsed.version !== 1 || !parsed.storage || typeof parsed.storage !== 'object' || Array.isArray(parsed.storage))
    return { ok: false, code: 'unsupported-or-partial-save', storage: {} };
  const storage = {};
  let partial = false;
  for (const [key, value] of Object.entries(parsed.storage)) {
    if (!allowedStorageKey(key) || typeof value !== 'string' || value.length > 820000 || !validStorageText(key, value)) { partial = true; continue; }
    storage[key] = value;
  }
  return { ok: true, code: partial ? 'partial-save-recovered' : null, storage };
}

function validStorageText(key, value) {
  if (key === 'ndwc.tour.show.v1') return value === 'on' || value === 'off';
  try {
    const parsed = JSON.parse(value);
    if (key === 'ndwc.c1.visits.v1') return Array.isArray(parsed);
    if (PATCH.test(key)) {
      const p = parsed?.patch;
      return parsed?.v === 2 && typeof parsed.signature === 'string' && p?.result &&
        key === 'ndwc.c1.patch.v2.' + encodeURIComponent(p.result.resultId) + '.' +
          String(p.baseRevision).padStart(10,'0') + '.' + String(parsed.completedAt).padStart(16,'0') +
          '.' + encodeURIComponent(parsed.signature);
    }
    if (TOUR.test(key)) return parsed?.v === 1 && key === 'ndwc.c1.tour.v1.' + parsed.epoch + '.' + parsed.id;
    return parsed !== null && typeof parsed === 'object';
  } catch { return false; }
}

function mergeStorage(disk, incoming, resetChanged = false, previous = {}) {
  // Three-way merge. Another app can finish in between our checkpoints.
  // A stale view is never allowed to restore a receipt pruned elsewhere.
  const merged = { ...disk };
  for (const [key, value] of Object.entries(incoming)) {
    if (value !== previous[key]) merged[key] = value;
  }
  for (const [key, value] of Object.entries(previous)) {
    if (Object.hasOwn(incoming, key) || disk[key] !== value) continue;
    if (key.startsWith('ndwc.film.v1.') || TOUR.test(key)) delete merged[key];
  }
  const diskVisits = parseJsonArray(disk['ndwc.c1.visits.v1']);
  const incomingVisits = parseJsonArray(incoming['ndwc.c1.visits.v1']);
  if (diskVisits || incomingVisits) {
    merged['ndwc.c1.visits.v1'] = JSON.stringify([...new Set([...(diskVisits || []), ...(incomingVisits || [])])]);
  }
  if (!resetChanged && Object.hasOwn(disk, 'ndwc.c1.reset.v2')) merged['ndwc.c1.reset.v2'] = disk['ndwc.c1.reset.v2'];
  if (Object.hasOwn(disk, 'ndwc.c1.cosmetics.v1')) merged['ndwc.c1.cosmetics.v1'] = disk['ndwc.c1.cosmetics.v1'];
  const priorCourt = parseCourt(disk['aniagents.worldcircuit.windowball.r1']);
  const nextCourt = parseCourt(incoming['aniagents.worldcircuit.windowball.r1']);
  if (priorCourt && (!nextCourt || priorCourt.count > nextCourt.count)) merged['aniagents.worldcircuit.windowball.r1'] = disk['aniagents.worldcircuit.windowball.r1'];
  for (const [key, value] of Object.entries(merged))
    if (!allowedStorageKey(key) || typeof value !== 'string' || value.length > 820000 || !validStorageText(key, value)) delete merged[key];
  // RC6 resets are generation fences. Keep other windows' current rows, but
  // never let old receipts or optional movies fill up a new generation.
  const marker = merged['ndwc.c1.reset.v2'];
  if (marker) {
    const epoch = JSON.parse(marker).epoch;
    if (/^[0-9a-f]{32}$/.test(epoch)) {
      for (const [key, value] of Object.entries(merged)) {
        if ((PATCH.test(key) || TOUR.test(key)) && JSON.parse(value).epoch !== epoch) delete merged[key];
        if (/^ndwc\.film\.v1\.(?:legacy-v1|[0-9a-f]{32})\./.test(key) && !key.startsWith('ndwc.film.v1.'+epoch+'.')) delete merged[key];
      }
    }
  }
  return merged;
}

function parseJsonArray(value) {
  if (typeof value !== 'string' || value.length > 100000) return null;
  try { const parsed = JSON.parse(value); return Array.isArray(parsed) && parsed.length <= 256 ? parsed.filter(x => typeof x === 'string' && x.length <= 80) : null; }
  catch { return null; }
}

function parseCourt(value) {
  if (typeof value !== 'string' || value.length > 2048) return null;
  try {
    const parsed = JSON.parse(value);
    return parsed && Number.isSafeInteger(parsed.count) && parsed.count >= 0 ? parsed : null;
  } catch { return null; }
}

function resetConflict(diskReset, observedReset) {
  return (diskReset ?? null) !== (observedReset ?? null);
}

function staleLockDecision(lockText, ageMs, ownerAlive) {
  if (ageMs < 15_000) return 'wait';
  let lock;
  try { lock = JSON.parse(lockText); } catch { return 'remove'; }
  if (!lock || !Number.isSafeInteger(lock.pid) || lock.pid <= 0 || !Number.isSafeInteger(lock.at)) return 'remove';
  if (ageMs >= 120_000) return 'remove';
  return ownerAlive ? 'wait' : 'remove';
}

function safeTerminal(data) {
  const ids = new Set(Object.keys(MODES));
  if (!data || typeof data !== 'object' || !ids.has(data.mode_id)) return null;
  let result;
  if (data.type === 'ndwc:attempt' && data.action === 'finish') result = data.result;
  else if (data.type === 'ndwc:finish') result = data;
  else return null;
  if (!result || !['win', 'loss', 'draw'].includes(result.outcome) || !Array.isArray(result.score)
    || result.score.length !== 2 || !result.score.every(n => Number.isSafeInteger(n) && n >= -2147483648 && n <= 2147483647)
    || (result.assisted !== undefined && typeof result.assisted !== 'boolean')) return null;
  const summary = data.summary && data.mode_id === 'windowball'
    && Number.isSafeInteger(data.summary.rally) && data.summary.rally >= 0 && data.summary.rally <= 2147483647
    && typeof data.summary.bankShot === 'boolean'
    ? { rally: data.summary.rally, bankShot: data.summary.bankShot } : undefined;
  return { status: 'complete', mode: data.mode_id, outcome: result.outcome, score: result.score.slice(),
    assisted: result.assisted ?? null, ...(summary ? { summary } : {}) };
}

function safeRound(value, fallbackMode = null) {
  const statuses = new Set(['idle', 'ready', 'playing', 'paused', 'complete', 'abandoned']);
  const status = statuses.has(value?.status) ? value.status : 'ready';
  const mode = Object.hasOwn(MODES, value?.mode) ? value.mode : (Object.hasOwn(MODES, fallbackMode) ? fallbackMode : null);
  const score = Array.isArray(value?.score) && value.score.length === 2
    && value.score.every(n => Number.isSafeInteger(n) && n >= -2147483648 && n <= 2147483647) ? value.score.slice() : null;
  const outcome = ['win', 'loss', 'draw'].includes(value?.outcome) ? value.outcome : null;
  const assisted = typeof value?.assisted === 'boolean' ? value.assisted : null;
  const summary = value?.summary && mode === 'windowball' && Number.isSafeInteger(value.summary.rally)
    && value.summary.rally >= 0 && value.summary.rally <= 2147483647 && typeof value.summary.bankShot === 'boolean'
    ? { rally: value.summary.rally, bankShot: value.summary.bankShot } : undefined;
  return { status, mode, outcome, score, assisted, ...(summary ? { summary } : {}) };
}

function pickExecutable() {
  const override = process.env.WC_CHROME || process.env.CHROMIUM;
  if (override) {
    if (!path.isAbsolute(override) || !fs.existsSync(override) || !fs.statSync(override).isFile()) return null;
    return override;
  }
  const candidates = process.platform === 'darwin'
    ? ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome']
    : ['/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium',
      '/usr/bin/chromium-browser', '/usr/lib/chromium/chromium', '/opt/google/chrome/chrome'];
  return candidates.find(candidate => fs.existsSync(candidate));
}

function emit(tag, payload) {
  const data = Buffer.isBuffer(payload) ? payload : Buffer.from(payload, 'utf8');
  const length = data.length + 1;
  // A short Linux pipe can fill between two renderer frames. Superseded
  // pictures are disposable. Keep headroom for state and input receipts.
  const backlog = process.stdout.writableLength;
  if (length > MAX_SAVE_BYTES || backlog > FRAME_QUEUE_LIMIT) return false;
  if (tag === 'J' && backlog > 155000) return false;
  if (tag === 'V' && backlog > FRAME_QUEUE_LIMIT - 16384) return false;
  const record = Buffer.allocUnsafe(length + 4);
  record.writeUInt32LE(length, 0);
  record[4] = tag.charCodeAt(0);
  data.copy(record, 5);
  process.stdout.write(record);
  return true;
}

function main() {
  process.umask(0o077);
  let browser;
  let page;
  let context;
  let inputBuffer = '';
  let dispatchTail = Promise.resolve();
  let bootPromise = Promise.resolve();
  let queuedCommands = 0;
  let screenshotBusy = false;
  let screenshotTask = null;
  let cdpSession = null;
  let screencastActive = false;
  let lastScreencastAt = 0;
  let lastSnapshotAt = 0;
  let captureState = process.env.WC_CAPTURE === 'snapshot' ? 'snapshot' : 'starting';
  let paused = false;
  let frame = 0;
  let mode = 'hub';
  let lastOpenerMode = null;
  let lastOpenerFeatured = false;
  let closed = false;
  let shutdownPromise;
  let loadedReset = null;
  let previousStorage = {};
  let lastCheckpoint = -1;
  let writeTail = Promise.resolve();
  let saveBlocked = false;
  let saveInfo = { state: 'new', issue: null };
  let badgeBaseline = null;
  let lastReward = null;
  let lastError = null;
  let lastCommand = null;
  const held = new Set();
  const timers = [];

  const status = async () => {
    if (!page || page.isClosed()) return;
    const state = await page.evaluate(() => {
      const room = document.querySelector('#room')?.textContent?.trim() || '';
      const lobby = document.querySelector('#lobby');
      const session = document.querySelector('#session');
      const achievement = document.querySelector('#achievement-count')?.textContent?.trim() || '0 / 8 badges';
      const earned = [...document.querySelectorAll('#badge-line .mark.bright')]
        .map(el => el.getAttribute('aria-label') || el.title || el.textContent.trim()).filter(Boolean);
      const progress = document.querySelector('#wc-progress')?.textContent?.trim() || '';
      const bridgeRound = window.__ndwcNativeBridge?.round || null;
      const pausedLayer = document.querySelector('#paused');
      const visible = el => !!el && !el.hidden && getComputedStyle(el).display !== 'none';
      const active = document.activeElement;
      return {
        room,
        hub: visible(lobby) && !visible(session),
        ready: !!room || (visible(lobby) && !visible(session)),
        badges: { count: achievement, earned },
        score: null,
        progress,
        paused: visible(pausedLayer),
        round: bridgeRound,
        storageCount: (() => { try { return localStorage.length; } catch { return 0; } })(),
        storageRevision: window.__ndwcNativeBridge?.storageRevision || 0,
        focusId: active?.id || active?.closest?.('article[id]')?.id || (active?.tagName === 'IFRAME' ? 'player' : null),
      };
    });
    if (state.hub) mode = 'hub';
    else {
      const found = Object.entries(MODES).find(([, title]) => title.toUpperCase() === state.room.toUpperCase());
      if (found) mode = found[0];
    }
    paused = state.paused;
    const badges = {
      count: typeof state.badges?.count === 'string' ? state.badges.count.slice(0, 64) : '0 / 8 badges',
      earned: Array.isArray(state.badges?.earned) ? state.badges.earned.filter(value => typeof value === 'string').map(value => value.slice(0, 96)).slice(0, 8) : [],
    };
    const earned = new Set(badges.earned);
    if (!closed && !saveBlocked && lastCheckpoint !== state.storageRevision) {
      lastCheckpoint = state.storageRevision;
      await checkpoint();
    }
    if (badgeBaseline === null) badgeBaseline = earned;
    else if (state.round?.status === 'complete') {
      const newlyEarned = [...earned].filter(value => !badgeBaseline.has(value));
      if (newlyEarned.length) lastReward = { type: 'badge', label: newlyEarned[0], mode: state.round.mode || mode };
      badgeBaseline = earned;
    }
    let round = safeRound(state.round, mode === 'hub' ? null : mode);
    // Camera Tag predates the attempt-begin protocol. Its own start and
    // finish handlers set/clear body.playing and show/hide the countdown.
    // Observe the live UI for phase only. It cannot grant a score or badge.
    if (mode === 'camera-tag' && !closed) {
      const frame = page.frames().find(f => f.parentFrame() === page.mainFrame() && f.url() === 'about:srcdoc');
      const phase = frame && await frame.evaluate(() => {
        if (!document.body?.classList.contains('playing') || !document.getElementById('pause')) return '';
        if (document.getElementById('dialog')?.open) return 'paused';
        if (document.getElementById('ready')?.hidden !== true) return 'ready';
        return 'playing';
      }).catch(() => '');
      if (phase && mode === 'camera-tag') round = {status:phase, mode, outcome:null, score:null, assisted:null, phaseSource:'game-ui'};
    }
    const normalizedRound = { ...round, status: paused ? 'paused' : round.status };
    emit('S', JSON.stringify({ mode, frame, ready: state.ready, badges,
      score: round.score, outcome: round.outcome, assisted: round.assisted, round: normalizedRound,
      lastReward, progress: state.progress, focusId: state.focusId, paused, offline: true,
      storageRevision: state.storageRevision, storageCount: state.storageCount,
      save: saveInfo, error: lastError, lastCommand,
      capture: captureState === 'snapshot' ? 'snapshot' : (screencastActive && Date.now() - lastScreencastAt <= STREAM_IDLE_MS ? 'screencast' : 'snapshot-fallback') }));
  };

  async function ensureHub() {
    if (mode === 'hub') {
      await page.locator('#lobby').waitFor({ state: 'visible', timeout: 5000 });
      await page.locator('#session').waitFor({ state: 'hidden', timeout: 5000 });
      return;
    }
    const exit = page.locator('#leave');
    if (await exit.isVisible().catch(() => false)) await exit.click();
    else {
      const pauseExit = page.locator('#pause-exit');
      if (await pauseExit.isVisible().catch(() => false)) await pauseExit.click();
    }
    await page.locator('#lobby').waitFor({ state: 'visible', timeout: 5000 });
    await page.locator('#session').waitFor({ state: 'hidden', timeout: 5000 });
    const child = page.frames().find(frameObject => frameObject.parentFrame() === page.mainFrame());
    if (child) await child.waitForURL('about:blank', { timeout: 3000 }).catch(() => {});
    await page.waitForTimeout(80);
    if (lastOpenerMode && Object.hasOwn(MODES, lastOpenerMode)) {
      const opener = lastOpenerFeatured
        ? page.locator('#featured')
        : page.getByRole('button', { name: `Play ${MODES[lastOpenerMode]}`, exact: true });
      await opener.focus({ timeout: 1500 }).catch(() => {});
    }
    await page.evaluate(() => {
      const round = window.__ndwcNativeBridge?.round;
      if (round && round.status !== 'complete') Object.assign(round, { status: 'idle', mode: null, outcome: null, score: null, assisted: null });
      if (round && round.status !== 'complete') delete round.summary;
    });
    mode = 'hub';
    paused = false;
  }

  async function runCommand(command) {
    // EOF/SIGTERM may already own shutdown and be waiting for this queue.
    if (closed) return;
    if (!command || typeof command !== 'object' || Array.isArray(command) || typeof command.op !== 'string') {
      lastError = { code: 'invalid-command' }; await status(); return;
    }
    lastCommand = command.op + (Object.hasOwn(MODES, command.mode) ? `:${command.mode}` : '');
    lastError = null;
    switch (command.op) {
      case 'open': {
        if (!Object.hasOwn(MODES, command.mode)) { lastError = { code: 'invalid-mode' }; break; }
        if (mode === command.mode) return;
        await ensureHub();
        const opener = page.getByRole('button', { name: `Play ${MODES[command.mode]}`, exact: true });
        await opener.focus();
        await opener.click();
        lastOpenerMode = command.mode;
        lastOpenerFeatured = false;
        await page.locator('#session').waitFor({ state: 'visible', timeout: 5000 });
        const child = page.frames().find(frameObject => frameObject.parentFrame() === page.mainFrame());
        if (child) await child.waitForURL('about:srcdoc', { timeout: 5000 });
        await page.evaluate(modeId => {
          const round = window.__ndwcNativeBridge?.round;
          if (round) Object.assign(round, { status: 'ready', mode: modeId, outcome: null, score: null, assisted: null });
          if (round) delete round.summary;
        }, command.mode);
        mode = command.mode;
        paused = false;
        break;
      }
      case 'hub':
        await ensureHub();
        break;
      case 'move':
      case 'down':
      case 'up':
      case 'click': {
        const { x, y } = command;
        if (!Number.isFinite(x) || !Number.isFinite(y) || x < 0 || x > 1 || y < 0 || y > 1) return;
        const point = { x: Math.round(x * 1199), y: Math.round(y * 719) };
        if (command.op === 'move') await page.mouse.move(point.x, point.y);
        if (command.op === 'down') {
          if (mode === 'hub') await rememberHubOpener(point.x, point.y);
          await page.mouse.move(point.x, point.y).then(() => page.mouse.down());
        }
        if (command.op === 'up') await page.mouse.move(point.x, point.y).then(() => page.mouse.up());
        if (command.op === 'click') {
          if (mode === 'hub') await rememberHubOpener(point.x, point.y);
          await page.mouse.click(point.x, point.y);
        }
        break;
      }
      case 'wheel':
        if (Number.isFinite(command.dy) && Math.abs(command.dy) <= 1200) await page.mouse.wheel(0, command.dy);
        break;
      case 'key': {
        if (!KEY_NAMES.has(command.key) || typeof command.down !== 'boolean') return;
        if (mode === 'hub' && command.down && ['Enter', 'Space'].includes(command.key)) await rememberFocusedHubOpener();
        const actual = keyName.get(command.key) || command.key.slice(3);
        if (command.down) {
          if (!held.has(command.key)) { held.add(command.key); await page.keyboard.down(actual); }
        } else if (held.delete(command.key)) await page.keyboard.up(actual);
        break;
      }
      case 'text':
        if (typeof command.text === 'string' && command.text.length <= 128 && !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(command.text))
          await page.keyboard.insertText(command.text);
        break;
      case 'pause-menu': {
        // A delayed tap on the pause menu must never enter a resumed game.
        const { x, y } = command;
        if (!paused || mode === 'hub' || !Number.isFinite(x) || !Number.isFinite(y)
            || x < 0 || y < 0 || x > 1 || y > 1) return;
        await page.evaluate(({ x, y }) => {
          const overlay = document.getElementById('paused');
          if (!overlay || overlay.hidden || getComputedStyle(overlay).display === 'none') return;
          const button = document.elementFromPoint(Math.round(x * 1199), Math.round(y * 719))?.closest('button');
          if (button && ['resume', 'freeze', 'leave', 'pause-exit'].includes(button.id)) button.click();
        }, { x, y });
        break;
      }
      case 'pause':
        if (typeof command.value !== 'boolean' || mode === 'hub') return;
        if (command.value !== paused) {
          await page.locator(command.value ? '#freeze' : '#resume').click();
          paused = command.value;
        }
        break;
      case 'close':
        await shutdown(true);
        break;
      default:
        lastError = { code: 'unknown-operation' };
        break;
    }
    await status();
  }

  async function rememberHubOpener(x, y) {
    const target = await page.evaluate(({ x, y }) => {
      const button = document.elementFromPoint(x, y)?.closest('button');
      if (!button) return null;
      if (button.id === 'featured') return { featured: true, mode: 'windowball' };
      const modeId = button.closest('article[id]')?.id;
      return modeId ? { featured: false, mode: modeId } : null;
    }, { x, y });
    if (target && Object.hasOwn(MODES, target.mode)) {
      lastOpenerMode = target.mode;
      lastOpenerFeatured = target.featured;
    }
  }

  async function rememberFocusedHubOpener() {
    const target = await page.evaluate(() => {
      const button = document.activeElement?.closest?.('button');
      if (!button) return null;
      if (button.id === 'featured') return { featured: true, mode: 'windowball' };
      const modeId = button.closest('article[id]')?.id;
      return modeId ? { featured: false, mode: modeId } : null;
    });
    if (target && Object.hasOwn(MODES, target.mode)) {
      lastOpenerMode = target.mode;
      lastOpenerFeatured = target.featured;
    }
  }

  function checkpoint() {
    writeTail = writeTail.then(persist).catch(error => {
      if (error.message === 'reset-conflict') {
        saveBlocked = true;
        saveInfo = { state: 'conflict', issue: 'reset-conflict' };
        lastError = { code: 'reset-conflict', op: 'save' };
      } else saveInfo = { state: 'failed', issue: safeFailureCode(error.message) };
      lastCheckpoint = -1;
    });
    return writeTail;
  }

  async function persist() {
    if (!page || page.isClosed()) return;
    if (saveBlocked) throw new Error(saveInfo.issue || 'save-blocked');
    const values = await page.evaluate(({ keys, patterns }) => {
      const match = patterns.map(source => new RegExp(source));
      const out = {};
      for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i);
        if (key && key.length <= 4096 && (keys.includes(key) || match.some(pattern => pattern.test(key))))
          out[key] = localStorage.getItem(key);
      }
      return out;
    }, {keys: ALLOWED_KEYS, patterns: ALLOWED_PATTERNS.map(pattern => pattern.source)});
    const resetChanged = (values['ndwc.c1.reset.v2'] ?? null) !== loadedReset;
    await withSaveLock(async () => {
      const disk = readSave();
      if (!disk.ok) throw new Error(disk.code || 'invalid-save');
      if (resetConflict(disk.storage['ndwc.c1.reset.v2'], loadedReset)) throw new Error('reset-conflict');
      const merged = mergeStorage(disk.storage, values, resetChanged, previousStorage);
      const payload = Buffer.from(JSON.stringify({ version: 1, storage: merged }));
      if (payload.length > MAX_SAVE_BYTES) throw new Error('save-too-large');
      const temp = `${SAVE_PATH}.${process.pid}.${cryptoRandom()}.tmp`;
      try {
        fs.writeFileSync(temp, payload, { mode: 0o600, flag: 'wx' });
        fs.renameSync(temp, SAVE_PATH);
      } catch (error) {
        try { fs.unlinkSync(temp); } catch { /* The atomic rename may already have consumed it. */ }
        throw error;
      }
      previousStorage = values;
      // A competing browser may have reset its profile while this view was
      // open. Never treat a different disk epoch as our own explicit reset.
      loadedReset = values['ndwc.c1.reset.v2'] ?? null;
      saveInfo = { state: 'saved', issue: saveInfo.issue };
    });
  }

  function readSave() {
    let stat;
    try { stat = fs.statSync(SAVE_PATH); }
    catch (error) { return error.code === 'ENOENT' ? { ok: true, code: null, storage: {} } : { ok: false, code: 'save-read-failed', storage: {} }; }
    if (stat.size > MAX_SAVE_BYTES) return { ok: false, code: 'save-too-large', storage: {} };
    try { return parseSave(fs.readFileSync(SAVE_PATH, 'utf8')); }
    catch { return { ok: false, code: 'save-read-failed', storage: {} }; }
  }

  async function withSaveLock(action) {
    fs.mkdirSync(SAVE_DIR, { recursive: true, mode: 0o700 });
    // A caller may supply an existing folder. Only set modes on files we create.
    const lockPath = `${SAVE_PATH}.lock`;
    const start = Date.now();
    let fd;
    while (fd === undefined) {
      try {
        fd = fs.openSync(lockPath, 'wx', 0o600);
        fs.writeFileSync(fd, JSON.stringify({ pid: process.pid, at: Date.now() }));
        fs.fsyncSync(fd);
      } catch (error) {
        if (fd !== undefined) { try { fs.closeSync(fd); } catch { /* already closed */ } fd = undefined; }
        if (error.code !== 'EEXIST') throw error;
        try {
          const stat = fs.statSync(lockPath);
          let lockText = '';
          try { lockText = fs.readFileSync(lockPath, 'utf8'); } catch { /* A stale partial lock is handled by age below. */ }
          let lock = null;
          try { lock = JSON.parse(lockText); } catch { /* An interrupted creator can leave partial JSON. */ }
          let alive = false;
          if (Number.isSafeInteger(lock?.pid) && lock.pid > 0) {
            alive = true;
            try { process.kill(lock.pid, 0); } catch (probeError) { alive = probeError.code !== 'ESRCH'; }
          }
          const decision = staleLockDecision(lockText, Date.now() - stat.mtimeMs, alive);
          if (decision === 'remove') {
            const latest = fs.statSync(lockPath);
            if (latest.ino === stat.ino && latest.mtimeMs === stat.mtimeMs) fs.unlinkSync(lockPath);
            continue;
          }
        } catch (readError) {
          if (readError.code === 'ENOENT') continue;
        }
        if (Date.now() - start > 15000) throw new Error('save-lock-timeout');
        await new Promise(resolve => setTimeout(resolve, 50));
      }
    }
    try { await action(); }
    finally { fs.closeSync(fd); try { fs.unlinkSync(lockPath); } catch { /* Another process may have recovered a stale lock. */ } }
  }

  async function shutdown(fromCommand = false) {
    if (shutdownPromise) return shutdownPromise;
    shutdownPromise = (async () => {
      closed = true;
      process.stdin.pause();
      await bootPromise.catch(() => {});
      timers.forEach(clearInterval);
      for (const name of held) {
        const actual = keyName.get(name) || name.slice(3);
        await page?.keyboard.up(actual).catch(() => {});
      }
      held.clear();
      if (!fromCommand) await dispatchTail.catch(() => {});
      if (screenshotTask) await screenshotTask.catch(() => {});
      await checkpoint();
      await status().catch(() => {});
      if (cdpSession) {
        try { await cdpSession.send('Page.stopScreencast'); } catch { /* The page or pipe may already be closing. */ }
        try { await cdpSession.detach(); } catch { /* Chrome closes the session with its context. */ }
        cdpSession = null;
      }
      await context?.close().catch(() => {});
      await closeOwned(browser).catch(() => { process.exitCode = 1; });
      // All game saves, status acknowledgements and browser teardown have
      // completed. Some host pipe handles outlive the browser on macOS.
      // Allow the final status to drain, then leave this dedicated child.
      const code = process.exitCode ?? 0;
      const exit = () => process.exit(code);
      const deadline = setTimeout(exit, 220);
      if (process.stdout.destroyed || !process.stdout.writable) setImmediate(exit);
      else process.stdout.write('', () => {
        clearTimeout(deadline);
        setImmediate(exit);
      });
    })();
    return shutdownPromise;
  }

  async function boot() {
    const executablePath = pickExecutable();
    if (!executablePath) throw new Error('Set CHROMIUM to an existing Chrome or Chromium executable');
    const loaded = readSave();
    const saved = loaded.storage;
    previousStorage = saved;
    loadedReset = saved['ndwc.c1.reset.v2'] ?? null;
    if (!loaded.ok) { saveBlocked = true; saveInfo = { state: 'load-failed', issue: loaded.code }; }
    else saveInfo = { state: loaded.code ? 'recovered' : (Object.keys(saved).length ? 'loaded' : 'new'), issue: loaded.code };
    browser = await ownedLaunch(chromium, { headless: true, executablePath,
      args: ['--disable-background-networking', '--disable-sync', '--disable-component-update',
        '--no-first-run', '--no-default-browser-check', '--mute-audio'],
    });
    context = await browser.newContext({ viewport: { width: 1200, height: 720 }, serviceWorkers: 'block' });
    await context.setOffline(true);
    await context.addInitScript(({ expectedURL, initial, modeIds, keys, patterns }) => {
      if (location.href !== expectedURL) return;
      try {
        // parseSave has already validated each entry and bounded its size.
        for (const [key, value] of Object.entries(initial)) localStorage.setItem(key, value);
      } catch { /* The product reports storage unavailability through its own UI. */ }
      const round = { status: 'idle', mode: null, outcome: null, score: null, assisted: null };
      const nativeState = { round, storageRevision: 0 };
      Object.defineProperty(window, '__ndwcNativeBridge', { value: nativeState, configurable: false });
      const trackedPatterns = patterns.map(source => new RegExp(source));
      const tracked = key => keys.includes(key) || trackedPatterns.some(pattern => pattern.test(key));
      const setItem = Storage.prototype.setItem;
      const removeItem = Storage.prototype.removeItem;
      const clear = Storage.prototype.clear;
      Storage.prototype.setItem = function(key, value) {
        const own = this === window.localStorage;
        const normalized = String(key);
        const before = own && tracked(normalized) ? this.getItem(normalized) : null;
        const result = setItem.call(this, key, value);
        if (own && tracked(normalized) && before !== this.getItem(normalized)) nativeState.storageRevision++;
        return result;
      };
      Storage.prototype.removeItem = function(key) {
        const own = this === window.localStorage;
        const normalized = String(key);
        const existed = own && tracked(normalized) && this.getItem(normalized) !== null;
        const result = removeItem.call(this, key);
        if (existed) nativeState.storageRevision++;
        return result;
      };
      Storage.prototype.clear = function() {
        const own = this === window.localStorage;
        const hadTracked = own && Array.from({length:this.length}, (_, i) => this.key(i)).some(key => key && tracked(key));
        const result = clear.call(this);
        if (hadTracked) nativeState.storageRevision++;
        return result;
      };
      const modes = new Set(modeIds);
      addEventListener('message', event => {
        const player = document.querySelector('#player');
        if (!player || event.source !== player.contentWindow || !event.data || typeof event.data !== 'object') return;
        const packet = event.data;
        const data = packet.type === 'wc:frame' ? packet.data : packet;
        if (!data || typeof data !== 'object' || !modes.has(data.mode_id)) return;
        if (data.type === 'ndwc:attempt' && data.action === 'begin') {
          round.status = 'playing'; round.mode = data.mode_id; round.outcome = null; round.score = null; round.assisted = null; delete round.summary;
          return;
        }
        if (data.type === 'ndwc:attempt' && data.action === 'abandon') {
          round.status = 'abandoned'; round.mode = data.mode_id; return;
        }
        let result;
        if (data.type === 'ndwc:attempt' && data.action === 'finish') result = data.result;
        else if (data.type === 'ndwc:finish') result = data;
        else return;
        if (!result || !['win', 'loss', 'draw'].includes(result.outcome) || !Array.isArray(result.score)
          || result.score.length !== 2 || !result.score.every(n => Number.isSafeInteger(n) && n >= -2147483648 && n <= 2147483647)
          || (result.assisted !== undefined && typeof result.assisted !== 'boolean')) return;
        round.status = 'complete'; round.mode = data.mode_id; round.outcome = result.outcome;
        round.score = result.score.slice(); round.assisted = result.assisted ?? null;
        const summary = data.summary;
        if (data.mode_id === 'windowball' && summary && Number.isSafeInteger(summary.rally)
          && summary.rally >= 0 && summary.rally <= 2147483647 && typeof summary.bankShot === 'boolean')
          round.summary = { rally: summary.rally, bankShot: summary.bankShot };
        else delete round.summary;
      });
    }, { expectedURL: PRODUCT_URL, initial: saved, modeIds: Object.keys(MODES),
      keys: ALLOWED_KEYS, patterns: ALLOWED_PATTERNS.map(pattern => pattern.source) });
    await context.route('**/*', route => {
      const url = route.request().url();
      if (url === PRODUCT_URL) return route.continue();
      if (url.startsWith('data:') || url.startsWith('blob:') || url === 'about:blank') return route.continue();
      return route.abort('blockedbyclient');
    });
    page = await context.newPage();
    page.on('framenavigated', frameObject => {
      if (frameObject === page.mainFrame() && frameObject.url() !== PRODUCT_URL) void shutdown();
    });
    await page.goto(PRODUCT_URL, { waitUntil: 'domcontentloaded', timeout: 15000 });
    await page.locator('#lobby').waitFor({ state: 'visible', timeout: 15000 });
    await startScreencast();
    await status();
    timers.push(setInterval(() => { void fallbackCapture(); }, 10));
    timers.push(setInterval(() => { void status().catch(() => {}); }, 1000));
    if (process.env.WC_NATIVE_SCENE === '1') timers.push(require('./observer.cjs').watch(page, () => closed ? 'hub' : mode, emit));
  }

  async function startScreencast() {
    if (process.env.WC_CAPTURE === 'snapshot') { captureState = 'snapshot'; return; }
    try {
      cdpSession = await context.newCDPSession(page);
      cdpSession.on('Page.screencastFrame', event => {
        if (closed) return;
        try {
          const jpeg = Buffer.from(event.data, 'base64');
          lastScreencastAt = Date.now();
          captureState = 'screencast';
          if (jpeg.length <= CAPTURE_FRAME_MAX_BYTES && emit('J', jpeg)) frame++;
        } catch { /* A malformed frame is discarded; CDP still receives its acknowledgment. */ }
        void cdpSession?.send('Page.screencastFrameAck', { sessionId: event.sessionId }).catch(() => {
          screencastActive = false;
          captureState = 'snapshot-fallback';
        });
      });
      await cdpSession.send('Page.startScreencast', {
        format: 'jpeg', quality: 88, maxWidth: 1200, maxHeight: 720, everyNthFrame: 1,
      });
      screencastActive = true;
      captureState = 'starting';
    } catch {
      screencastActive = false;
      captureState = 'snapshot-fallback';
      if (cdpSession) { try { await cdpSession.detach(); } catch { /* CDP setup already failed. */ } cdpSession = null; }
    }
  }

  async function fallbackCapture() {
    if (closed || screenshotBusy || !page || page.isClosed() || process.stdout.writableLength > FRAME_QUEUE_LIMIT) return;
    const snapshotMode = process.env.WC_CAPTURE === 'snapshot';
    if (!snapshotMode && screencastActive && Date.now() - lastScreencastAt <= STREAM_IDLE_MS) return;
    if (Date.now() - lastSnapshotAt < FRAME_INTERVAL_MS) return;
    screenshotBusy = true;
    lastSnapshotAt = Date.now();
    if (!snapshotMode) captureState = 'snapshot-fallback';
    screenshotTask = (async () => {
      try {
        const jpeg = await page.screenshot({ type: 'jpeg', quality: snapshotMode ? 72 : 88,
          animations: 'disabled', timeout: 1500 });
        if (!closed && jpeg.length <= CAPTURE_FRAME_MAX_BYTES && emit('J', jpeg)) frame++;
      } catch { /* The next fallback tick retries if this snapshot fails. */ }
      finally { screenshotBusy = false; }
    })();
    try { await screenshotTask; } finally { screenshotTask = null; }
  }

  function enqueue(line) {
    if (line.length > MAX_LINE) { lastError = { code: 'command-too-large' }; void status(); return; }
    if (queuedCommands >= 64) { lastError = { code: 'command-queue-full' }; void status(); return; }
    let command;
    try { command = JSON.parse(line); } catch { lastError = { code: 'invalid-json' }; void status(); return; }
    queuedCommands++;
    dispatchTail = dispatchTail.then(async () => { await bootPromise; return runCommand(command); }).catch(() => {
      lastError = { code: 'command-failed', op: typeof command?.op === 'string' ? command.op : null };
      return status().catch(() => {});
    }).finally(() => { queuedCommands--; });
  }

  (async () => {
    process.stdin.setEncoding('utf8');
    process.stdin.on('data', chunk => {
      inputBuffer += chunk;
      if (inputBuffer.length > MAX_LINE && !inputBuffer.includes('\n')) { inputBuffer = ''; return; }
      let newline;
      while ((newline = inputBuffer.indexOf('\n')) >= 0) {
        const line = inputBuffer.slice(0, newline);
        inputBuffer = inputBuffer.slice(newline + 1);
        enqueue(line);
      }
      if (inputBuffer.length > MAX_LINE) inputBuffer = '';
    });
    process.stdin.on('end', () => { void shutdown(); });
    process.on('SIGINT', () => { void shutdown(); });
    process.on('SIGTERM', () => { void shutdown(); });
    bootPromise = boot();
    await bootPromise;
  })().catch(error => {
    process.stderr.write(`bridge startup failed: ${error.message}\n`);
    process.exitCode = 1;
    void shutdown();
  });
}

function safeFailureCode(message) {
  return /^[a-z0-9-]{1,48}$/.test(message) ? message : 'save-write-failed';
}

if (require.main === module) main();
module.exports = { allowedStorageKey, mergeStorage, parseSave, resetConflict, safeRound, safeTerminal, staleLockDecision };
