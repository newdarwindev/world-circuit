'use strict';

const { randomUUID } = require('node:crypto');
const diagnostics = require('node:diagnostics_channel');
const { realpathSync } = require('node:fs');
const { tmpdir } = require('node:os');
const path = require('node:path');
const isolated = new WeakMap();
const markerPrefix = '--wc-owned-browser=';

function matchesLaunch(child, options, marker) {
  if (!Number.isSafeInteger(child.pid) || child.pid <= 1 || child.pid === process.pid) return false;
  if (!child.spawnfile || !path.isAbsolute(child.spawnfile)) return false;
  if (options.executablePath) {
    if (child.spawnfile !== options.executablePath) return false;
  } else if (options.channel !== 'chrome' || !['Google Chrome', 'chrome'].includes(path.basename(child.spawnfile))) {
    return false;
  }
  const args = child.spawnargs;
  if (!Array.isArray(args) || !args.includes(marker) || !args.includes('--remote-debugging-pipe') ||
      !args.some(arg => arg === '--headless' || arg === '--headless=new')) return false;
  const profiles = args.filter(arg => arg.startsWith('--user-data-dir='));
  if (profiles.length !== 1) return false;
  const profile = profiles[0].slice('--user-data-dir='.length);
  if (!path.isAbsolute(profile) || !/^playwright_[\w-]+$/.test(path.basename(profile))) return false;
  // macOS can spell the same temporary directory with or without /private.
  try { return realpathSync(path.dirname(profile)) === realpathSync(tmpdir()); }
  catch { return false; }
}

async function ownedLaunch(chromium, options) {
  const args = options.args || [];
  if (process.platform !== 'darwin' || options.headless !== true ||
      args.some(arg => arg.startsWith('--user-data-dir') || arg.startsWith(markerPrefix))) {
    return chromium.launch(options);
  }
  // Spawn diagnostics are process-wide. Bind this launch to one exact child,
  // even when another launch of the same browser overlaps it.
  const marker = markerPrefix + randomUUID();
  const started = [];
  const channel = 'tracing:child_process.spawn:start';
  const track = ({ process: handle, options: spawn }) => {
    if (handle && spawn?.detached === true) started.push(handle);
  };
  diagnostics.subscribe(channel, track);
  let browser;
  try {
    browser = await chromium.launch({ ...options, args: [...args, marker] });
  } finally {
    diagnostics.unsubscribe(channel, track);
  }
  const candidates = started.filter(child => matchesLaunch(child, options, marker));
  if (candidates.length === 1) {
    const [child] = candidates;
    isolated.set(browser, { child, pid: child.pid });
  }
  return browser;
}

async function closeOwned(browser) {
  if (!browser) return 'unused';
  const owner = isolated.get(browser);
  isolated.delete(browser);
  if (!owner) {
    await browser.close();
    return 'normal';
  }
  const { child, pid } = owner;
  let result = 'normal';
  // Inherited pipes can delay 'close' after the group leader exits. Once
  // ownership ends, never use the numeric process group again.
  let ended = false;
  const markEnded = () => { ended = true; };
  child.once('exit', markEnded);
  child.once('close', markEnded);
  const exited = () => ended || child.exitCode !== null || child.signalCode !== null;
  const terminate = signal => {
    if (exited() || child.pid !== pid || process.platform !== 'darwin') return;
    try {
      if (process.kill(-pid, signal)) result = signal;
    } catch (error) {
      if (error.code === 'ESRCH') markEnded();
    }
  };
  // The context and any checkpoint have already closed.
  const soft = setTimeout(() => terminate('SIGTERM'), 750);
  const hard = setTimeout(() => terminate('SIGKILL'), 1400);
  let deadline;
  try {
    await Promise.race([
      browser.close(),
      new Promise((resolve, reject) => {
        deadline = setTimeout(() => {
          if (exited()) resolve();
          else reject(new Error('Game browser did not exit'));
        }, 1800);
      }),
    ]);
  } finally {
    clearTimeout(soft);
    clearTimeout(hard);
    clearTimeout(deadline);
    child.off('exit', markEnded);
    child.off('close', markEnded);
  }
  return result;
}

module.exports = { ownedLaunch, closeOwned };
