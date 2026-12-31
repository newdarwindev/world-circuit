'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { Lcg32 } = require('../common/rng');
const SOURCE_PATH = path.resolve(__dirname, '../../../dist/dev13/source/src/games/director-cut/index.html');
const sourceText = fs.readFileSync(SOURCE_PATH, 'utf8');
const actualSourceSha256 = crypto.createHash('sha256').update(sourceText).digest('hex');
const RULES = 'g08-monster-mimic-source-derived-v1';
const ACTIONS = Object.freeze(['bow', 'hop', 'wave', 'gasp', 'grin']);
const PHRASE_LENGTHS = Object.freeze([3, 4, 5]);
const RESPONSE_SCALE = Object.freeze([1, 0.76, 1.2, 0.8, 1]);
const GREEN_WINDOW = Object.freeze([0.2, 0.8]);
const SPOT_WINDOW = Object.freeze([0.38, 0.62]);
const SOURCE_SHA256 = '5c4c8be34487f8ce3916c538bfe530dadcfa6f7ae5bd1d5fd8cea19894fe85c5';

if (actualSourceSha256 !== SOURCE_SHA256) throw new Error(`Director Cut source pin changed: ${actualSourceSha256}`);

function patternForSeed(seed) {
  const rng = new Lcg32(seed);
  const pattern = [0, 1, 2, 3, 4];
  for (let i = pattern.length - 1; i > 0; i--) {
    const j = rng.int(i + 1);
    [pattern[i], pattern[j]] = [pattern[j], pattern[i]];
  }
  return pattern;
}

function responseDurationMs(index, baseMs = 1600) {
  return baseMs * RESPONSE_SCALE[index % RESPONSE_SCALE.length];
}

function clone(value) { return JSON.parse(JSON.stringify(value)); }
function deepFreeze(value) {
  if (value && typeof value === 'object' && !Object.isFrozen(value)) {
    Object.freeze(value);
    for (const item of Object.values(value)) deepFreeze(item);
  }
  return value;
}

class MimicEpisode {
  #pattern;
  constructor({ seed, rules = RULES, responseBaseMs = 1600 } = {}) {
    if (!Number.isInteger(seed) || seed < 0 || seed > 0xffffffff) throw new Error('seed must be a uint32');
    if (rules !== RULES) throw new Error(`unsupported rules: ${rules}`);
    this.rules = rules;
    this.responseBaseMs = responseBaseMs;
    this.#pattern = patternForSeed(seed);
    this._round = 0;
    this._cueIndex = 0;
    this._phase = 'watch';
    this._roundPoints = 0;
    this._bankedPoints = 0;
    this._moves = 0;
    this._correct = 0;
    this._outcome = null;
    this._events = [];
  }

  _sequence() { return this.#pattern.slice(0, PHRASE_LENGTHS[this._round]); }

  observe() {
    const live = this._phase === 'live';
    const watching = this._phase === 'watch';
    const length = this._round < 3 ? PHRASE_LENGTHS[this._round] : 0;
    const duration = live ? responseDurationMs(this._cueIndex, this.responseBaseMs) : null;
    const legalActions = watching || this._phase === 'ready' || this._phase === 'next'
      ? ['continue'] : live ? ACTIONS.map((_a, i) => i) : [];
    const snapshot = {
      modeId: 'G08', rulesVersion: this.rules,
      phase: this._phase, round: Math.min(this._round + 1, 3),
      cueIndex: this._cueIndex, phraseLength: length,
      // Only a cue currently being demonstrated is visible. During recall the cue is null;
      // policy memory must come from earlier public observations.
      cue: watching ? this._sequence()[this._cueIndex] : null,
      responseDurationMs: duration,
      legalActions,
      score: this._phase === 'done' ? this._bankedPoints : this._bankedPoints + this._roundPoints,
      scoreBanked: this._bankedPoints,
      roundPoints: this._roundPoints,
      movesCorrect: this._correct,
      movesAttempted: this._moves,
      assisted: false,
      terminal: this._phase === 'done' || this._phase === 'miss',
      outcome: this._outcome,
    };
    return deepFreeze(snapshot);
  }

  step(action, { elapsedMs = null } = {}) {
    const before = this.observe();
    if (!before.legalActions.some(a => a === action)) {
      return deepFreeze({ accepted: false, reason: 'action_not_legal', observation: before,
        reward: 0, rewardComponents: { sourceScoreDelta: 0 }, terminal: before.terminal, events: [] });
    }

    const events = [];
    let scoreDelta = 0;
    if (action === 'continue') {
      if (this._phase === 'watch') {
        if (this._cueIndex + 1 < PHRASE_LENGTHS[this._round]) this._cueIndex++;
        else { this._phase = 'ready'; this._cueIndex = 0; }
      } else if (this._phase === 'ready') {
        this._phase = 'live'; this._cueIndex = 0;
      } else if (this._phase === 'next') {
        this._round++;
        this._cueIndex = 0;
        this._roundPoints = 0;
        this._phase = 'watch';
      }
      events.push({ type: 'phase_advance', from: before.phase, to: this._phase });
    } else {
      const move = action;
      const atMs = elapsedMs ?? before.responseDurationMs / 2;
      if (!Number.isInteger(move) || move < 0 || move >= ACTIONS.length || !Number.isFinite(atMs)) {
        return deepFreeze({ accepted: false, reason: 'malformed_move', observation: before,
          reward: 0, rewardComponents: { sourceScoreDelta: 0 }, terminal: false, events: [] });
      }
      const q = atMs / before.responseDurationMs;
      const same = move === this._sequence()[this._cueIndex];
      const within = q >= GREEN_WINDOW[0] && q <= GREEN_WINDOW[1];
      const ok = same && within;
      this._moves++;
      if (ok) {
        scoreDelta = q >= SPOT_WINDOW[0] && q <= SPOT_WINDOW[1] ? 100 : 70;
        this._roundPoints += scoreDelta;
        this._correct++;
        events.push({ type: 'correct_move', round: this._round + 1, cueIndex: this._cueIndex,
          move, timingFraction: q, scoreDelta });
        if (this._cueIndex + 1 < PHRASE_LENGTHS[this._round]) this._cueIndex++;
        else {
          this._bankedPoints += this._roundPoints;
          this._roundPoints = 0;
          if (this._round + 1 < PHRASE_LENGTHS.length) this._phase = 'next';
          else { this._phase = 'done'; this._outcome = 'win'; }
          this._cueIndex = 0;
        }
      } else {
        this._phase = 'miss';
        this._outcome = 'loss';
        events.push({ type: 'wrong_move', round: this._round + 1, cueIndex: this._cueIndex,
          move, timingFraction: q, expected: null, reason: !within ? 'timing_window' : 'move_mismatch', scoreDelta: 0 });
      }
    }
    this._events.push(...events);
    const after = this.observe();
    return deepFreeze({ accepted: true, observation: after, reward: scoreDelta / 100,
      rewardComponents: { sourceScoreDelta: scoreDelta }, terminal: after.terminal,
      events, replayDigest: this.replayDigest() });
  }

  result() {
    if (!this.observe().terminal) return null;
    return deepFreeze({ outcome: this._outcome,
      score: [this._bankedPoints + this._roundPoints, 0], assisted: false,
      movesCorrect: this._correct, movesAttempted: this._moves,
      failedRound: this._phase === 'miss' ? this._round + 1 : null });
  }

  replayDigest() {
    const crypto = require('node:crypto');
    return crypto.createHash('sha256').update(JSON.stringify({ rules: this.rules, events: this._events })).digest('hex');
  }
}

module.exports = { ACTIONS, PHRASE_LENGTHS, RULES, SOURCE_SHA256, Lcg32,
  MimicEpisode, patternForSeed, responseDurationMs };
