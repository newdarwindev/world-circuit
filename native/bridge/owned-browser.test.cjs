'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const diagnostics = require('node:diagnostics_channel');
const { tmpdir } = require('node:os');
const path = require('node:path');
const { ownedLaunch, closeOwned } = require('./owned-browser.cjs');

const launch = { executablePath: '/game/test-chrome', headless: true, args: ['--mute-audio'] };
const channel = diagnostics.channel('tracing:child_process.spawn:start');
const profile = '--user-data-dir=' + path.join(tmpdir(), 'playwright_chromiumdev_profile-AbC123');
const darwin = { skip: process.platform !== 'darwin' };

function announce(options, overrides = {}, detached = true) {
  const handle = Object.assign(new EventEmitter(), {
    pid: 990001, spawnfile: launch.executablePath,
    spawnargs: ['--headless', '--remote-debugging-pipe', profile, ...options.args],
    exitCode: null, signalCode: null,
  }, overrides);
  channel.publish({ process: handle, options: { detached } });
  return handle;
}

// No real timers, signals, profiles or browser processes.
function harness(t) {
  const signals = [];
  const timers = new Set();
  t.mock.method(process, 'kill', (pid, signal) => { signals.push([pid, signal]); return true; });
  t.mock.method(global, 'setTimeout', (callback, delay) => {
    const timer = { callback, delay };
    timers.add(timer);
    return timer;
  });
  t.mock.method(global, 'clearTimeout', timer => timers.delete(timer));
  function tick(until) {
    for (const timer of [...timers].sort((a, b) => a.delay - b.delay)) {
      if (timer.delay <= until && timers.delete(timer)) timer.callback();
    }
  }
  return { signals, timers, tick };
}

async function stalled(make = announce, options = launch) {
  let release;
  let child;
  const waiting = new Promise(resolve => { release = resolve; });
  const browser = await ownedLaunch({ launch: async actual => {
    child = make(actual);
    return { close: () => waiting };
  } }, options);
  return { child, release, closing: closeOwned(browser) };
}

test('normal close never signals a process or changes caller arguments', async t => {
  const { signals, timers } = harness(t);
  let closed = false;
  const browser = await ownedLaunch({ launch: async options => {
    announce(options);
    return { close: async () => { closed = true; } };
  } }, launch);
  assert.equal(await closeOwned(browser), 'normal');
  assert.deepEqual(launch.args, ['--mute-audio']);
  assert.ok(closed);
  assert.equal(timers.size, 0);
  assert.deepEqual(signals, []);
  assert.equal(await closeOwned(null), 'unused');
});

test('foreign, ambiguous or shared launches never qualify, even when stalled', async t => {
  const { signals, tick } = harness(t);
  // Each candidate must be tested with its own subscription.
  for (const make of [
    options => announce(options, {}, false),
    options => announce(options, { spawnfile: '/other/chrome' }),
    options => announce(options, { pid: 1 }),
    () => announce(launch), // otherwise identical browser without the launch token
    options => announce(options, { spawnargs: ['--remote-debugging-pipe', profile, ...options.args] }),
    options => announce(options, { spawnargs: ['--headless', profile, ...options.args] }),
    options => announce(options, { spawnargs: ['--headless', '--remote-debugging-pipe',
      '--user-data-dir=/other/playwright_fake/profile', ...options.args] }),
    options => announce(options, { spawnargs: ['--headless', '--remote-debugging-pipe',
      profile, '--user-data-dir=/other/profile', ...options.args] }),
    options => announce(options, { exitCode: 0 }),
    options => { announce(options); announce(options); },
    () => {},
  ]) {
    const { release, closing } = await stalled(make);
    tick(1500);
    release();
    assert.equal(await closing, 'normal');
    assert.deepEqual(signals, []);
  }
});

test('overlapping launches bind only their own detached child', darwin, async t => {
  const { signals, tick } = harness(t);
  let first;
  const browser = ownedLaunch({ launch: async options => {
    first = options;
    await Promise.resolve();
    announce(options);
    return { close: async () => {} };
  } }, launch);
  const other = await stalled(options => {
    assert.notDeepEqual(first.args, options.args);
    return announce(options, { pid: 990002 });
  });
  await closeOwned(await browser);
  tick(1500);
  other.release();
  assert.equal(await other.closing, 'SIGKILL');
  assert.deepEqual(signals, [[-990002, 'SIGTERM'], [-990002, 'SIGKILL']]);
});

test('the Chrome channel also rejects a changed child PID', darwin, async t => {
  const { signals, tick } = harness(t);
  const { child, closing, release } = await stalled(
    options => announce(options, { spawnfile: '/game/Google Chrome' }),
    { headless: true, channel: 'chrome', args: [] },
  );
  tick(800);
  child.pid = 990002;
  tick(1500);
  release();
  assert.equal(await closing, 'SIGTERM');
  assert.deepEqual(signals, [[-990001, 'SIGTERM']]);
});

test('leader exit disables pending signals even with inherited pipes', darwin, async t => {
  const { signals, tick } = harness(t);
  for (const end of [
    child => child.emit('exit', 0),
    child => { child.exitCode = 0; },
    child => { child.signalCode = 'SIGTERM'; },
  ]) {
    const { child, closing } = await stalled();
    end(child);
    tick(2000);
    assert.equal(await closing, 'normal');
    assert.deepEqual(signals, []);
    assert.equal(child.listenerCount('exit'), 0);
    assert.equal(child.listenerCount('close'), 0);
  }
  const { child, closing } = await stalled();
  tick(800);
  child.emit('exit', 0);
  tick(2000);
  assert.equal(await closing, 'SIGTERM');
  assert.deepEqual(signals, [[-990001, 'SIGTERM']]);
});

test('a live browser that never closes reports failure after escalation', darwin, async t => {
  const { signals, tick } = harness(t);
  const { closing } = await stalled();
  tick(2000);
  await assert.rejects(closing, /did not exit/);
  assert.deepEqual(signals, [[-990001, 'SIGTERM'], [-990001, 'SIGKILL']]);
});
