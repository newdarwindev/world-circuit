import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import test from 'node:test';

const sourceUrl = new URL('../../../src/games/windowball/trail.js', import.meta.url);
const source = readFileSync(fileURLToPath(sourceUrl), 'utf8');
const WCTrail = vm.runInNewContext(source + '\nWCTrail', Object.create(null), { timeout: 1000 });

function fakeContext() {
  const calls = [];
  return {
    calls,
    globalAlpha: 1,
    fillStyle: '',
    strokeStyle: '',
    lineWidth: 1,
    save() { calls.push({ op: 'save' }); },
    restore() { calls.push({ op: 'restore' }); },
    beginPath() { calls.push({ op: 'begin' }); },
    moveTo(x, y) { calls.push({ op: 'move', x, y }); },
    lineTo(x, y) { calls.push({ op: 'line', x, y }); },
    closePath() { calls.push({ op: 'close' }); },
    fill() { calls.push({ op: 'fill', color: this.fillStyle, alpha: this.globalAlpha }); },
    stroke() { calls.push({ op: 'stroke', color: this.strokeStyle, alpha: this.globalAlpha }); }
  };
}

test('trail is opt-in, bounded to nine points, deterministic and resettable', () => {
  const state = WCTrail.create();
  const c = fakeContext();
  assert.deepEqual(JSON.parse(JSON.stringify(state)), { enabled: false, points: [], serial: 0 });
  WCTrail.draw(c, 10, 20, false, state);
  assert.equal(c.calls.length, 0, 'unselected trail is inert');

  state.enabled = true;
  for (let i = 0; i < 40; i++) WCTrail.draw(c, 10 + i * 3, 20 + i, false, state);
  assert.equal(state.points.length, 9);
  assert.equal(state.serial, 1);
  const colors = new Set(c.calls.filter(call => call.op === 'fill').map(call => call.color));
  assert.deepEqual([...colors].sort(), ['#70f9d6', '#c69aff', '#ffe277']);
  const count = state.points.length;
  WCTrail.draw(c, 10 + 39 * 3, 20 + 39, false, state);
  assert.equal(state.points.length, count, 'stationary frame does not duplicate a spark');

  assert.equal(WCTrail.reset(state), state);
  assert.equal(state.enabled, true, 'reset keeps selection state');
  assert.deepEqual(JSON.parse(JSON.stringify(state.points)), []);
  assert.equal(state.serial, 0);
  WCTrail.draw(c, 4, 5, false, state);
  assert.deepEqual(JSON.parse(JSON.stringify(state.points)), [{ x: 4, y: 5, colorIndex: 0 }]);
});

test('reduced motion draws one stable outline and clears moving spark history', () => {
  const state = WCTrail.create();
  state.enabled = true;
  const c = fakeContext();
  WCTrail.draw(c, 321, 87, false, state);
  assert.equal(state.points.length, 1);
  state.points.push({ x: 300, y: 80, colorIndex: 1 });

  WCTrail.draw(c, 321, 87, true, state);
  assert.deepEqual(JSON.parse(JSON.stringify(state.points)), []);
  const first = c.calls.filter(call => call.op === 'stroke').at(-1);
  assert.equal(first.color, '#70f9d6');
  assert.ok(c.calls.some(call => call.op === 'move' && call.x === 321 && call.y === 62));
  assert.equal(c.calls.filter(call => call.op === 'fill').length, 1,
    'only the earlier full-motion frame was filled');

  c.calls.length = 0;
  WCTrail.draw(c, 321, 87, true, state);
  assert.equal(c.calls.filter(call => call.op === 'stroke').length, 1);
  assert.equal(c.calls.filter(call => call.op === 'fill').length, 0);
  assert.equal(state.points.length, 0);
});

test('invalid coordinates and absent state do not touch the render context', () => {
  const c = fakeContext();
  const state = WCTrail.create();state.enabled = true;
  WCTrail.draw(c, NaN, 2, false, state);
  WCTrail.draw(c, 1, 2, false, null);
  assert.equal(c.calls.length, 0);
});
