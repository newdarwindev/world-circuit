'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const SOURCE_PATH = path.resolve(__dirname, '../../../dist/dev13/source/src/games/portal-arcade/index.html');
const SOURCE_SHA256 = 'ee0246f7a6071459585887ad1c112c439796422b90e07460a92f347042281607';
const RULES = 'g01-last-light-source-derived-v1';
const FRAME_DT = 1 / 60;

function loadNative() {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  const digest = crypto.createHash('sha256').update(source).digest('hex');
  if (digest !== SOURCE_SHA256) throw new Error(`Portal Arcade source pin changed: ${digest}`);
  const start = source.indexOf('const names=[');
  const end = source.indexOf('function drawGame(q,s,t)', start);
  if (start < 0 || end < 0) throw new Error('could not locate native Last Light game functions');
  const sourceSegment = source.slice(start, end);
  const native = new Function(`${sourceSegment}\nreturn {names,parse,variant,orders,init,goal,tally,status,inputGame,advance};`)();
  return { ...native, digest, sourceText: source };
}

const NATIVE = loadNative();
function deepFreeze(value) {
  if (value && typeof value === 'object' && !Object.isFrozen(value)) {
    Object.freeze(value);
    for (const child of Object.values(value)) deepFreeze(child);
  }
  return value;
}
function clone(value) { return JSON.parse(JSON.stringify(value)); }

class LastLightEpisode {
  #q;
  #s;
  #frame;
  #phase;
  #outcome;
  #events;
  constructor({ prompt = 'Light three lanterns in the right order.', rules = RULES, frameDt = FRAME_DT } = {}) {
    if (rules !== RULES) throw new Error(`unsupported rules ${rules}`);
    const q = NATIVE.parse(prompt);
    if (q.id !== 1) throw new Error('prompt must select the Last Light toy');
    if (q.slow) throw new Error('slow prompts are excluded from the unassisted study');
    if (q.seconds !== 20) throw new Error('the primary study pins the regular 20-second mode');
    if (!Number.isFinite(frameDt) || frameDt !== FRAME_DT) throw new Error('this port uses the source 60 Hz dt');
    this.rules = rules;
    this.#q = q;
    this.#s = NATIVE.init(q);
    this.#frame = 0;
    this.#phase = 'live';
    this.#outcome = null;
    this.#events = [];
  }

  observe() {
    const terminal = this.#phase === 'end';
    const state = { phase: this.#phase, frame: this.#frame,
      timeRemainingSeconds: this.#s.left,
      score: this.#s.points,
      variant: NATIVE.variant(this.#q),
      // Both strings are visible in the game. Goal shows the full order; status repeats
      // the currently expected lamp in a screen-reader-friendly cue.
      visibleGoal: NATIVE.goal(this.#q, this.#s),
      visibleStatus: NATIVE.status(this.#q, this.#s),
      visibleFeedback: this.#s.note,
      legalActions: terminal ? [] : ['wait', '1', '2', '3'],
      assisted: false, terminal, outcome: this.#outcome };
    return deepFreeze({ modeId: 'G01', rulesVersion: this.rules, state,
      actionMask: state.legalActions, terminal, terminalResult: terminal ? this.result() : null });
  }

  step(action) {
    const before = this.observe();
    if (!before.actionMask.includes(action)) return deepFreeze({ accepted: false, reason: 'action_not_legal',
      observation: before, reward: 0, rewardComponents: { scoreDelta: 0 }, terminal: before.terminal, events: [] });
    const previousPoints = this.#s.points;
    const events = [];
    let sourceResult;
    if (action !== 'wait') {
      sourceResult = NATIVE.inputGame(this.#q, this.#s, action);
      if (sourceResult === 'won') {
        this.#phase = 'end'; this.#outcome = 'win';
        events.push({ type: 'toy_cleared', frame: this.#frame, points: this.#s.points });
      }
    }
    if (this.#phase !== 'end') {
      this.#s.left = Math.max(0, this.#s.left - FRAME_DT);
      if (this.#s.left === 0) {
        this.#phase = 'end'; this.#outcome = 'loss';
        events.push({ type: 'time_expired', frame: this.#frame + 1, points: this.#s.points });
      }
    }
    this.#frame++;
    const scoreDelta = this.#s.points - previousPoints;
    if (action !== 'wait' && scoreDelta !== 0) events.push({ type: 'score_progress', frame: this.#frame, scoreDelta });
    this.#events.push(...events);
    const observation = this.observe();
    return deepFreeze({ accepted: true, observation, reward: scoreDelta,
      rewardComponents: { scoreDelta }, terminal: observation.terminal, events,
      replayDigest: this.replayDigest() });
  }

  result() {
    if (this.#phase !== 'end') return null;
    return deepFreeze({ outcome: this.#outcome, score: [this.#s.points, 0], assisted: false,
      elapsedFrames: this.#frame, elapsedSeconds: this.#frame * FRAME_DT,
      sourceOrderVisible: true, variant: NATIVE.variant(this.#q) });
  }

  replayDigest() {
    return crypto.createHash('sha256').update(JSON.stringify({ rules: this.rules,
      promptSeed: this.#q.seed, events: this.#events })).digest('hex');
  }
}

module.exports = { RULES, SOURCE_PATH, SOURCE_SHA256, FRAME_DT, NATIVE, LastLightEpisode };
