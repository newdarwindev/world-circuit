'use strict';

// Observer of the existing single local game child. A presentation packet
// cannot send actions back into the simulation or modify a saved result.
const ORDER = [
  'portal-arcade', 'zoo-shift', 'game-mutation', 'camera-tag',
  'world-anarchy', 'windowball', 'perspective-break', 'director-cut',
];
const MOODS = ['curious', 'focused', 'concerned', 'delighted', 'happy'];
const POSES = ['idle', 'wave', 'reach', 'present', 'celebrate', 'think', 'mimic'];
const CAPTIONS = ['ready', 'action', 'progress', 'success', 'miss', 'waiting', 'paused', 'complete'];
const uint = n => Number.isInteger(n) && n >= 0 && n <= 0xffffffff;

function clean(mode, input) {
  const index = ORDER.indexOf(mode);
  if (index < 0 || input?.v !== 1 || input.stage !== mode || input.game !== 'G0' + (index + 1) ||
      !uint(input.tick) || !uint(input.frame) || !uint(input.seed) ||
      !MOODS.includes(input.emotion) || !POSES.includes(input.pose) || !CAPTIONS.includes(input.caption)) return null;
  const point = input.playPoint;
  const valid = (index === 3 || index === 5) && Array.isArray(point) && point.length === 2 &&
    point.every(value => Number.isFinite(value) && value >= 0 && value <= 1);
  const readout = typeof input.readout === 'string' && /^[a-zA-Z0-9 .:·–/+!%-]{1,67}$/.test(input.readout)
    ? input.readout : '';
  return {
    version: 1, mode, tick: input.tick, visit: input.frame, seed: input.seed,
    mood: input.emotion, pose: input.pose, caption: input.caption,
    point: valid ? [point[0], point[1]] : null, readout,
  };
}

// Read only the current visible captions of the fixed, offline game.
// In particular, a hidden Monster Mimic sequence stays hidden.
function readTitles(value) {
  const text = (field, max) => typeof field === 'string'
    ? field.replace(/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max) : '';
  if (!value || typeof value !== 'object') return null;
  return { prompt: text(value.prompt, 78), status: text(value.status, 42),
    clock: text(value.clock, 16), note: text(value.note, 52),
    timing: value.timing === true, actions: value.actions === true };
}

function watch(page, modeNow, emit) {
  let pending = false;
  let latest = '';
  let frame = null;
  let host = null;
  let lastSent = 0;
  let previous = '';
  return setInterval(async () => {
    const mode = modeNow();
    if (!ORDER.includes(mode)) {
      latest = '';
      frame = null;
      if (host) { await host.dispose().catch(()=>{}); host=null; }
      previous = '';
      return;
    }
    if (pending || page.isClosed()) return;
    pending = true;
    try {
      if (frame?.isDetached() || !frame || mode !== previous) {
        const element = await page.$('iframe#player');
        if (!element) return;
        if (host) await host.dispose().catch(()=>{});
        host = element;
        frame = await host.contentFrame();
        previous = mode;
      }
      if (!frame || frame.url() !== 'about:srcdoc' || frame.parentFrame() !== page.mainFrame()) return;
      const [shot, bounds] = await Promise.all([frame.evaluate(() => {
        const v = window.WCGame?.scene?.({ width: 1200, height: 720, split: false, reduced: false });
        if (!v) return null;
        const { stage, game, tick, frame, seed, pose, emotion, caption, playPoint, readout } = v;
        let board = null;
        try { board = window.WCBoardRead?.() || null; } catch { /* Optional display, leave the game live. */ }
        const shown = node => !!node?.getClientRects().length && !node.closest('[hidden]') &&
          getComputedStyle(node).visibility === 'visible';
        const title = id => {
          const node = document.getElementById(id);
          return shown(node) ? node.innerText.slice(0, 96) : '';
        };
        let titles = null;
        if (board && stage === 'director-cut') {
          titles = { prompt: title('cue'), status: title('score'), note: title('notes'),
            timing: shown(document.getElementById('meter')),
            actions: board.phase === 'play' && Array.from(document.querySelectorAll('#pads button'))
              .some(node => shown(node) && !node.disabled) };
        }
        if (board && stage === 'zoo-shift') {
          titles = { prompt: title('objective'), status: [title('done'), title('score')].filter(Boolean).join('   /   '),
            note: title('notice'), clock: title('time') };
        }
        return { v: v.v, stage, game, tick, frame, seed, pose, emotion, caption, playPoint, readout, board, titles };
      }), process.argv.includes('--studio') ? host.boundingBox() : Promise.resolve(null)]);
      const packet = clean(mode, shot);
      if (!packet || mode !== modeNow()) return;
      const b = shot.board;
      if (b?.mode === mode && b.v === 1 && bounds && b.rejected === 0 &&
          Array.isArray(b.items) && b.items.length > 0 && b.items.length <= 150 &&
          b.frame[0]>0 && b.frame[1]>0 && b.size[0]>0 && b.size[1]>0) {
        const sx=bounds.width/b.frame[0], sy=bounds.height/b.frame[1];
        const viewport=[bounds.x+b.local[0]*sx,bounds.y+b.local[1]*sy,b.local[2]*sx,b.local[3]*sy];
        if(viewport.every(Number.isFinite) && viewport[2]>1 && viewport[3]>1){
          packet.board = {v:1,variant:b.variant,phase:b.phase,size:b.size,viewport,items:b.items};
          if (mode === 'director-cut' && b.cue) packet.board.cue=b.cue;
          if ((mode === 'director-cut' || mode === 'zoo-shift') && shot.titles)
            packet.board.info = readTitles(shot.titles);
        }
      }
      const data = JSON.stringify(packet);
      const now = performance.now();
      if (latest === data && now - lastSent < 300) return;
      emit('V', data);
      latest = data;
      lastSent = now;
    } catch {
      // A different game replaced the managed frame during the read.
      frame = null;
    } finally {
      pending = false;
    }
  }, process.argv.includes('--studio') ? 21 : 34);
}

module.exports = { watch, clean, readTitles };
