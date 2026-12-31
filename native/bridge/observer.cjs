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

function watch(page, modeNow, emit) {
  let pending = false;
  let latest = '';
  let frame = null;
  let lastSent = 0;
  let previous = '';
  return setInterval(async () => {
    const mode = modeNow();
    if (!ORDER.includes(mode)) {
      latest = '';
      frame = null;
      previous = '';
      return;
    }
    if (pending || page.isClosed()) return;
    pending = true;
    try {
      if (frame?.isDetached() || !frame || mode !== previous) {
        const element = await page.$('iframe#player');
        if (!element) return;
        try { frame = await element.contentFrame(); } finally { await element.dispose(); }
        previous = mode;
      }
      if (!frame || frame.url() !== 'about:srcdoc' || frame.parentFrame() !== page.mainFrame()) return;
      const shot = await frame.evaluate(() => {
        const v = window.WCGame?.scene?.({ width: 1200, height: 720, split: false, reduced: false });
        if (!v) return null;
        const { stage, game, tick, frame, seed, pose, emotion, caption, playPoint, readout } = v;
        return { v: v.v, stage, game, tick, frame, seed, pose, emotion, caption, playPoint, readout };
      });
      const packet = clean(mode, shot);
      if (!packet || mode !== modeNow()) return;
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
  }, 34);
}

module.exports = { watch, clean };
