'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { encodePacket, decodePacket } = require('./workspace-protocol.cjs');
const { validCommand, ENTRY, VIEWPORT } = require('./workspace.cjs');

const ROOT = path.resolve(__dirname, '../..');
const OUT = path.join(ROOT, 'out/workspace');
const sha = data => crypto.createHash('sha256').update(data).digest('hex');
const percentile = (values, p) => {
  if (!values.length) return null;
  const sorted = values.slice().sort((a, b) => a - b);
  return Number(sorted[Math.min(sorted.length - 1, Math.ceil(p * sorted.length) - 1)].toFixed(2));
};
const stats = values => ({ n: values.length, p50_ms: percentile(values, 0.50), p95_ms: percentile(values, 0.95), p99_ms: percentile(values, 0.99) });

function packetRoundTrip() {
  const image = Buffer.from([0, 1, 2, 255]);
  const bytes = encodePacket({ seq: 1, width: 2, height: 2, format: 'png', tag: 'frame', tick: 3.5,
    state: null, ack: 0, event: null, detail: null }, image);
  const decoded = decodePacket(bytes);
  assert.deepEqual(decoded.image, image);
  assert.equal(decoded.metadata.tag, 'frame');
  assert.equal(decoded.next, bytes.length);
  assert.equal(decodePacket(bytes.subarray(0, 10)), null);
}

function inputValidation() {
  assert.equal(validCommand({ op: 'click', u: 0.5, v: 0.5, seq: 1 }), true);
  assert.equal(validCommand({ op: 'action', action: 'launch_fixture', args: {
    fixtureId: 'paper-bay/PB-01', entry: 'workspace', url: 'https://bad.invalid',
  }, seq: 2 }), false);
  assert.equal(validCommand({ op: 'action', action: 'fixture_command', args: { id: 'game/2048' }, seq: 3 }), false);
  assert.equal(validCommand({ op: 'result', data: { schema: 'wc-seat/1', seq: 1, status: 'ready' }, seq: 4 }), true);
  assert.equal(validCommand({ op: 'action', action: 'lock_seek', args: { locked: true }, seq: 5 }), true);
  assert.equal(validCommand({ op: 'action', action: 'lock_seek', args: { locked: 'true' }, seq: 6 }), false);
  assert.equal(validCommand({ op: 'image', frame: 7, depth: 1, part: 0, parts: 2, jpeg: 'AAAA', seq: 7 }), true);
  assert.equal(validCommand({ op: 'image', frame: 7, depth: 1, part: 80, parts: 81, jpeg: 'AAAA', seq: 8 }), false);
  assert.equal(validCommand({ op: 'image', frame: 7, depth: 3, part: 0, parts: 1, jpeg: 'AAAA', seq: 9 }), false);
  const roll = dy => validCommand({op:'wheel', u:.55, v:.47, dy, seq:11});
  assert.equal(roll(210), true);
  assert.equal(roll(-576), true);
  for (const dy of [0, -589, 712, 4.4, null, '-55', NaN, Infinity]) assert.equal(roll(dy), false);
  assert.equal(validCommand({op:'key', key:'PageDown', seq:16}), true);
  assert.equal(validCommand({op:'key', key:'Meta+R', seq:16}), false);
  const cue = nonce => validCommand({op:'action', action:'fixture_command', args:{id:'wave', nonce}, seq:12});
  assert.equal(cue(1), true);
  for (const nonce of [0, -1, '2', 0.01, 2000000001, true, null]) assert.equal(cue(nonce), false);
  assert.equal(path.basename(ENTRY), 'seat.html');
  assert.deepEqual(VIEWPORT, { width: 1024, height: 576 });
}

function runBrowser() {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [path.join(__dirname, 'workspace.cjs')], {
      cwd: ROOT, stdio: ['pipe', 'pipe', 'pipe'], env: { ...process.env },
    });
    let buffer = Buffer.alloc(0);
    let stderr = '';
    let closed = false;
    const packets = [];
    const waiters = [];
    const dispose = () => {
      for (const waiter of waiters) clearTimeout(waiter.timer);
      waiters.length = 0;
      if (!child.stdin.destroyed) child.stdin.end();
      if (!closed) setTimeout(() => { if (!closed) child.kill('SIGTERM'); }, 1300).unref();
    };
    const onPacket = value => {
      packets.push(value);
      for (let i = waiters.length - 1; i >= 0; i--) {
        const waiter = waiters[i];
        if (waiter.predicate(value)) { waiters.splice(i, 1); clearTimeout(waiter.timer); waiter.resolve(value); }
      }
    };
    child.stderr.on('data', data => { stderr = (stderr + data.toString()).slice(-4000); });
    child.stdout.on('data', chunk => {
      buffer = Buffer.concat([buffer, chunk]);
      try {
        while (buffer.length >= 12) {
          const value = decodePacket(buffer);
          if (!value) break;
          buffer = buffer.subarray(value.next);
          onPacket(value);
        }
      } catch (error) { child.kill(); reject(error); }
    });
    child.once('error', reject);
    child.once('close', (code, signal) => {
      closed = true;
      if (code === 0) resolve({ packets, stderr });
      else reject(new Error(`workspace bridge exited (${code ?? signal}) ${stderr}`));
    });
    const waitFor = (predicate, timeout = 7000) => {
      const ready = packets.find(predicate);
      if (ready) return Promise.resolve(ready);
      return new Promise((res, rej) => {
        const waiter = { predicate, resolve: res, timer: setTimeout(() => {
          const index = waiters.indexOf(waiter); if (index >= 0) waiters.splice(index, 1);
          const summary = packets.slice(-12).map(({metadata:m}) => [m.tag, m.ack, m.event, m.state?.paper?.time_seconds]);
          rej(new Error(`workspace packet timeout ${String(predicate).slice(0,125)} ${JSON.stringify(summary)} ${stderr}`));
        }, timeout) };
        waiters.push(waiter);
      });
    };
    const send = value => child.stdin.write(`${JSON.stringify(value)}\n`);
    const ack = async (seq, action, args = {}) => {
      const started = performance.now();
      send({ op: 'action', action, args, seq });
      const receipt = await waitFor(value => value.metadata.ack === seq &&
        ['state','error'].includes(value.metadata.tag) && value.metadata.detail?.action === action);
      assert.equal(receipt.metadata.detail?.result?.accepted, true, action+' wrapper receipt');
      return { receipt, elapsed: performance.now() - started };
    };

    (async () => {
      await waitFor(value => value.metadata.tag === 'ready');
      await waitFor(value => value.metadata.tag === 'frame' && value.image.length > 0);
      const clickSeq = 1;
      const clickStarted = performance.now();
      send({ op: 'click', u: 0.921, v: 0.499, seq: clickSeq });
      const clickReceipt = await waitFor(value => value.metadata.ack === clickSeq && value.metadata.tag === 'state');
      await waitFor(value => value.metadata.event === 'fixture.command' && value.metadata.detail?.id === 'wave');
      const inputGestureMs = performance.now() - clickStarted;
      let inputSeq = 2;

      // The selected fixture is the pinned real Paper Bay page inside seat.html.
      const selected = await ack(inputSeq++, 'select_fixture', { fixtureId: 'paper-bay/PB-01' });
      assert.equal(selected.receipt.metadata.detail?.result?.accepted, true);
      const before = (await waitFor(value => value.metadata.state?.paper && value.metadata.state.paper.time_seconds !== undefined)).metadata.state.paper.time_seconds;
      const paper = async (action, expected, revision, args={}) => {
        const sent = await ack(inputSeq++, 'paper_action', {action, args, expected_revision:revision});
        const id = sent.receipt.metadata.detail?.result?.requestId;
        assert.ok(id, 'missing submission receipt for '+action);
        const response = await waitFor(p => p.metadata.event === 'paper.result' && p.metadata.detail?.requestId === id);
        assert.equal(response.metadata.detail.result.accepted, expected, action+' in original PB-01');
        return response;
      };
      // The embedded player's own Next is disabled in Ready. Confirm the
      // rejection, then use Play and Pause before demanding a real step.
      const denied = await paper('next_cue', false);
      assert.equal(denied.metadata.detail.result.reason, 'control_unavailable');
      await paper('play_pause', true);
      await waitFor(p => p.metadata.state?.paper?.mode === 'Playing');
      await paper('play_pause', true);
      await waitFor(p => p.metadata.state?.paper?.mode === 'Paused');
      const observed = packets.slice().reverse().find(p => p.metadata.state?.paper?.mode === 'Paused');
      const base = observed.metadata.state.paper.view_revision;
      assert.ok(Number.isInteger(base) && base > 0);
      const beforeFrames = new Set(packets.filter(p => p.metadata.tag === 'frame').map(p => sha(p.image)));
      const advanceStarted = performance.now();
      await paper('next_cue', true, base);
      await waitFor(value => value.metadata.event === 'paper.state' &&
        Number(value.metadata.state?.paper?.time_seconds) > Number(before), 7000);
      const sourceAdvanceMs = performance.now() - advanceStarted;
      await waitFor(value => value.metadata.tag === 'frame' && !beforeFrames.has(sha(value.image)), 5000);

      const stale = await paper('advance_to', false, base, {time_seconds:150});
      assert.equal(stale.metadata.detail.result.reason, 'stale_revision');
      assert.ok(stale.metadata.detail.view_revision > base);
      assert.equal(stale.metadata.state.paper.time_seconds, 5);
      const commandLatency = async label => {
        const startAt = performance.now();
        const firstPacket = packets.length;
        const measurements = [];
        for (let i = 0; i < 24; i++) {
          const result = await ack(inputSeq++, 'set_layout', { mode: i % 2 ? 'focus' : 'full' });
          measurements.push(result.elapsed);
        }
        const currentFrames = packets.slice(firstPacket).filter(p => p.metadata.tag === 'frame');
        const durationSeconds = Math.max(0.001, (performance.now() - startAt) / 1000);
        return { name: label, receipt: stats(measurements), frameCount: currentFrames.length,
          frameHz: Number((currentFrames.length / durationSeconds).toFixed(2)),
          visibleFrameHashes: new Set(currentFrames.map(p => sha(p.image))).size };
      };
      const push = await commandLatency('cdp-screencast');
      const modePoll = await ack(inputSeq++, 'set_layout', { mode: 'focus' });
      void modePoll;
      send({ op: 'mode', mode: 'poll', seq: inputSeq++ });
      const modeSeq = inputSeq - 1;
      const modeReceipt = await waitFor(value => value.metadata.tag === 'state' && value.metadata.ack === modeSeq);
      await waitFor(value => value.metadata.tag === 'frame' && value.metadata.seq > modeReceipt.metadata.seq);
      const poll = await commandLatency('screenshot-poll');
      const playShift = await ack(inputSeq++, 'launch_fixture', { fixtureId: 'world-circuit/play-shift', entry: 'task' });
      assert.equal(playShift.receipt.metadata.tag, 'state');
      await waitFor(p => p.metadata.event === 'fixture.launch' && p.metadata.detail?.fixtureId === 'world-circuit/play-shift');

      const report = {
        schema: 'wc-workspace-benchmark/1', viewport: VIEWPORT, renderer: 'Playwright Chromium headless, GPU enabled, offline file allowlist',
        entry: 'native/partners/seat/seat.html', liveFixture: 'native/partners/stean/working-copy.html',
        sourceAdvance: { paperBayNextCueMs: Number(sourceAdvanceMs.toFixed(2)), visibleFrameChanged: true, readyNextRejected: true, playPauseObserved: true, staleEditRejected: true },
        inputGesture: { effect: 'fixture.command:wave', accepted: clickReceipt.metadata.ack === clickSeq, commandToReceiptMs: Number(inputGestureMs.toFixed(2)) },
        modes: [push, poll],
        bridgeRoundTripMs: { cdp: push.receipt, poll: poll.receipt },
        commandToReceiptP50P95P99: { cdp: push.receipt, poll: poll.receipt },
        validation: { fixtureLaunchAccepted: true, fixtureEventObserved: true, allFramesHaveImages: packets.filter(p => p.metadata.tag === 'frame').every(p => p.image.length > 0) },
      };
      fs.mkdirSync(OUT, { recursive: true, mode: 0o700 });
      fs.writeFileSync(path.join(OUT, 'benchmark.json'), `${JSON.stringify(report, null, 2)}\n`, { mode: 0o600 });
      send({ op: 'stop', seq: inputSeq++ });
      setTimeout(() => { if (!closed) child.kill('SIGTERM'); }, 3000).unref();
      await waitFor(() => false, 150).catch(() => {});
    })().catch(error => { dispose(); reject(error); });
  });
}

async function main() {
  packetRoundTrip();
  inputValidation();
  const result = await runBrowser();
  const ready = result.packets.find(p => p.metadata.tag === 'ready');
  assert.ok(ready, `bridge became ready: packets=${JSON.stringify(result.packets.slice(0, 6).map(p => p.metadata))} stderr=${result.stderr}`);
  assert.ok(result.packets.some(p => p.metadata.event === 'paper.state'), 'real Paper Bay state advanced');
  assert.ok(result.packets.some(p => p.metadata.event === 'fixture.launch'), 'seat fixture event was delivered');
  const report = JSON.parse(fs.readFileSync(path.join(OUT, 'benchmark.json'), 'utf8'));
  process.stdout.write(`${JSON.stringify({ status: 'PASS', report: path.relative(ROOT, path.join(OUT, 'benchmark.json')),
    bridgeRoundTripMs: report.bridgeRoundTripMs, sourceAdvance: report.sourceAdvance, modes: report.modes }, null, 2)}\n`);
}

if (require.main === module) main().catch(error => { process.stderr.write(`${error.stack || error}\n`); process.exitCode = 1; });
module.exports = { stats, percentile, packetRoundTrip, inputValidation };
