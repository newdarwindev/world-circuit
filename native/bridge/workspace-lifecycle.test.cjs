'use strict';

// Offline only. No browser, child process, real pipe or project data.
const assert = require('node:assert/strict');
const { test } = require('node:test');
const { EventEmitter } = require('node:events');
const { readFileSync } = require('node:fs');
const vm = require('node:vm');
const source = readFileSync(require.resolve('./workspace.cjs'), 'utf8');
const turn = () => new Promise(resolve => setImmediate(resolve));

function deferred() {
  let resolve;
  let reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}

function fixture() {
  const launch = deferred();
  const session = deferred();
  const events = [];
  const packets = [];
  const context = {
    async close() { events.push('context closed'); },
    async route() { events.push('routed'); },
  };
  const browser = {
    newContext() { events.push('context requested'); return session.promise; },
  };
  const stdin = Object.assign(new EventEmitter(), { pause() {}, setEncoding() {} });
  const stdout = Object.assign(new EventEmitter(), { write(packet) { packets.push(packet); return true; } });
  const process = Object.assign(new EventEmitter(), {
    stdin, stdout, env: {}, umask() {}, exit(code) { events.push('exit ' + code); },
  });
  const modules = new Map([
    ['node:path', require('node:path')],
    ['node:url', require('node:url')],
    ['node:fs', { existsSync: () => true, lstatSync: () => ({ isSymbolicLink: () => false }), realpathSync: p => p }],
    ['playwright-core', { chromium: {} }],
    ['./workspace-protocol.cjs', { encodePacket: data => data }],
    ['./owned-browser.cjs', {
      ownedLaunch() { events.push('launch'); return launch.promise; },
      async closeOwned(owner) {
        events.push(owner === browser ? 'browser closed' : owner === undefined ? 'no browser' : 'wrong browser');
      },
    }],
  ]);
  const module = {};
  let deadline;
  vm.runInNewContext(source, {
    module, __dirname, Buffer, performance, process, setImmediate,
    setInterval() { events.push('timer started'); return 1; },
    clearInterval() { events.push('timer cleared'); },
    setTimeout(callback) { deadline = callback; return 1; },
    clearTimeout() { deadline = null; },
    require(name) { assert.ok(modules.has(name), name); return modules.get(name); },
  });
  const run = module.exports.createRuntime().run();
  return { run, expire: () => deadline(), events, packets, launch, browser, session, context, process, stdin, stdout };
}

test('EOF during launch waits for the owned browser, then closes once', async () => {
  const f = fixture();
  f.stdin.emit('end');
  f.stdin.emit('close');
  await turn();
  assert.deepEqual(f.events, ['launch']);
  f.launch.resolve(f.browser);
  await f.run;
  await turn();
  assert.deepEqual(f.events, ['launch', 'browser closed', 'exit 0']);
  assert.deepEqual(f.packets, []);
});

test('stop and overlapping disconnect during context creation skip page setup', async () => {
  const f = fixture();
  f.launch.resolve(f.browser);
  await turn();
  f.stdin.emit('data', '{"op":"stop","seq":1}\n{"op":"key","seq":2,"key":"Enter"}\n');
  await turn();
  assert.deepEqual(f.packets.map(p => [p.ack, p.detail]), [[1, 'stopping']]);
  f.stdout.emit('error', new Error('closed pipe'));
  f.stdin.emit('end');
  f.process.emit('SIGTERM');
  assert.deepEqual(f.events, ['launch', 'context requested']);
  f.session.resolve(f.context);
  await f.run;
  await turn();
  assert.deepEqual(f.events, ['launch', 'context requested', 'context closed', 'browser closed', 'exit 0']);
  assert.equal(f.packets.length, 1);
});

test('setup failure after launch closes the acquired browser and reports failure', async () => {
  const f = fixture();
  f.launch.resolve(f.browser);
  await turn();
  f.session.reject(new Error('synthetic context failure'));
  await f.run;
  await turn();
  assert.deepEqual(f.events, ['launch', 'context requested', 'browser closed', 'exit 1']);
  assert.deepEqual(f.packets.map(p => p.tag), ['error']);
});

test('broken output during page setup closes the context without waiting on the page', async () => {
  const f = fixture();
  const page = deferred();
  f.context.newPage = () => page.promise;
  f.launch.resolve(f.browser);
  f.session.resolve(f.context);
  await turn();
  f.stdout.emit('error', new Error('closed pipe'));
  await turn();
  await turn();
  assert.deepEqual(f.events, ['launch', 'context requested', 'routed', 'context closed', 'browser closed', 'exit 0']);
  page.reject(new Error('page interrupted by shutdown'));
  await f.run;
  assert.deepEqual(f.packets, []);
});

test('stalled context creation does not block closing an owned browser', async () => {
  const f = fixture();
  f.launch.resolve(f.browser);
  await turn();
  f.stdin.emit('end');
  await turn();
  f.expire();
  await turn();
  await turn();
  assert.deepEqual(f.events, ['launch', 'context requested', 'browser closed', 'exit 0']);
  f.session.reject(new Error('context interrupted'));
  await f.run;
  assert.deepEqual(f.packets, []);
});

test('a running session stops streaming and closes only once on repeated requests', async () => {
  const f = fixture();
  const noop = async () => {};
  f.context.newPage = async () => ({
    addInitScript: noop, exposeFunction: noop, goto: noop, waitForFunction: noop,
    isClosed: () => false, evaluate: async () => 1, screenshot: async () => Buffer.alloc(8),
  });
  f.context.newCDPSession = async () => ({
    on() {}, async send(command) { f.events.push(command); },
  });
  f.launch.resolve(f.browser);
  f.session.resolve(f.context);
  await f.run;
  assert.deepEqual(f.packets.map(packet => packet.tag), ['state', 'ready', 'frame']);
  f.stdin.emit('data', '{"op":"stop","seq":1}\n{"op":"stop","seq":2}\n');
  await turn();
  f.stdin.emit('close');
  await turn();
  assert.deepEqual(f.events, [
    'launch', 'context requested', 'routed', 'Page.enable', 'Page.startScreencast',
    'timer started', 'timer cleared', 'Page.stopScreencast', 'context closed', 'browser closed', 'exit 0',
  ]);
  assert.equal(f.packets.at(-1).ack, 1);
});
