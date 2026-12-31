'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { readTitles, watch } = require('./observer.cjs');

test('readTitles keeps a fixed bounded shape and cleans control text', () => {
  const result = readTitles({
    prompt: ' Cue\n  one\u0000\u202e two ' + 'x'.repeat(90),
    status: 'S\t1\u007f  next', clock: '12\n:30', note: 'Ready\r\nnow',
    timing: 1, actions: true, extra: 'discard me',
  });
  assert.deepEqual(Object.keys(result), ['prompt', 'status', 'clock', 'note', 'timing', 'actions']);
  assert.equal(result.prompt, ('Cue one two ' + 'x'.repeat(90)).slice(0, 78));
  assert.equal(result.prompt.length, 78);
  assert.equal(result.status, 'S 1 next');
  assert.equal(result.clock, '12 :30');
  assert.equal(result.note, 'Ready now');
  assert.equal(result.timing, false);
  assert.equal(result.actions, true);
  const bounded = readTitles({ prompt: 'p'.repeat(100), status: 's'.repeat(100),
    clock: 'c'.repeat(100), note: 'n'.repeat(100) });
  assert.equal(bounded.prompt.length, 78);
  assert.equal(bounded.status.length, 42);
  assert.equal(bounded.clock.length, 16);
  assert.equal(bounded.note.length, 52);
  assert.equal(readTitles(null), null);
  assert.equal(readTitles('bad'), null);
});

test('watch omits a hidden Monster Mimic prompt and reports visible title changes', async () => {
  const main = {};
  let model = {
    tick: 21, phase: 'watch', prompt: '', promptVisible: false,
    status: 'Round 1', note: 'Watch the creature', actions: false,
  };
  const node = (read, visible = true, disabled = false) => ({
    get innerText() { return read(); },
    disabled,
    getClientRects: () => (typeof visible === 'function' ? visible() : visible) ? [{}] : [],
    closest: () => (typeof visible === 'function' ? visible() : visible) ? null : {},
  });
  const elements = {
    cue: node(() => model.prompt, () => model.promptVisible),
    score: node(() => model.status),
    notes: node(() => model.note),
    meter: node(() => '', () => model.phase === 'play'),
  };
  const host = {
    dispose: async () => {},
    contentFrame: async () => frame,
    boundingBox: async () => ({ x: 5, y: 7, width: 1200, height: 720 }),
  };
  const page = {
    isClosed: () => false,
    mainFrame: () => main,
    $: async selector => selector === 'iframe#player' ? host : null,
  };
  const frame = {
    isDetached: () => false,
    url: () => 'about:srcdoc',
    parentFrame: () => main,
    evaluate: async callback => {
      const previous = { window: global.window, document: global.document, getComputedStyle: global.getComputedStyle };
      global.window = {
        WCGame: { scene: () => ({ v: 1, stage: 'director-cut', game: 'G08', tick: model.tick,
          frame: 1, seed: 94, pose: 'mimic', emotion: 'focused', caption: 'action',
          playPoint: null, readout: 'Monster Mimic' }) },
        WCBoardRead: () => ({ mode: 'director-cut', v: 1, rejected: 0, variant: 'monster-mimic-0',
          phase: model.phase, size: [720, 400], frame: [1200, 720], local: [0, 0, 720, 400],
          items: [['fox', 1, 2, 20, 30, 0, 1, 2]] }),
      };
      global.document = {
        getElementById: id => elements[id] ?? null,
        querySelectorAll: selector => selector === '#pads button'
          ? [node(() => 'Mimic', () => model.actions, !model.actions)] : [],
      };
      global.getComputedStyle = element => ({ visibility: element.getClientRects().length ? 'visible' : 'hidden' });
      try { return callback(); }
      finally {
        global.window = previous.window;
        global.document = previous.document;
        global.getComputedStyle = previous.getComputedStyle;
      }
    },
  };

  const oldArgv = process.argv;
  process.argv = [...oldArgv, '--studio'];
  const packets = [];
  let timer;
  try {
    timer = watch(page, () => 'director-cut', (tag, json) => packets.push({ tag, value: JSON.parse(json) }));
    const until = async predicate => {
      const deadline = Date.now() + 1000;
      while (!predicate() && Date.now() < deadline) await new Promise(resolve => setTimeout(resolve, 5));
      assert.ok(predicate(), 'observer did not emit expected title state');
    };
    await until(() => packets.length > 0);
    const hidden = packets[0].value.board.info;
    assert.equal(hidden.prompt, '');
    assert.equal(hidden.status, 'Round 1');
    assert.equal(hidden.actions, false);

    model = { tick: 22, phase: 'play', prompt: 'Echo the shown gesture', promptVisible: true,
      status: 'Echo accepted', note: 'Round 2', actions: true };
    await until(() => packets.length > 1);
    const shown = packets.at(-1).value.board.info;
    assert.equal(shown.prompt, 'Echo the shown gesture');
    assert.equal(shown.status, 'Echo accepted');
    assert.equal(shown.note, 'Round 2');
    assert.equal(shown.timing, true);
    assert.equal(shown.actions, true);
    assert.equal(packets.at(-1).value.tick, 22);
  } finally {
    if (timer) clearInterval(timer);
    process.argv = oldArgv;
  }
});
