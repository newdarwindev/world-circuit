'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { Lcg32 } = require('../common/rng');
const SOURCE_PATH = path.resolve(__dirname, '../../../src/games/director-cut/index.html');
const sourceText = fs.readFileSync(SOURCE_PATH, 'utf8');
const actualSourceSha256 = crypto.createHash('sha256').update(sourceText).digest('hex');
const RULES = 'g08-monster-mimic-source-derived-v2';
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
    this._responseRecorded = false;
    this._responseOk = false;
    this._responseElapsedMs = null;
    this._feedback = null;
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
      ? ['continue'] : live && !this._responseRecorded ? ACTIONS.map((_a, i) => i) : [];
    const snapshot = {
      modeId: 'G08', rulesVersion: this.rules,
      phase: this._phase, round: Math.min(this._round + 1, 3),
      cueIndex: this._cueIndex, phraseLength: length,
      // Only a cue currently being demonstrated is visible. During recall the cue is null;
      // policy memory must come from earlier public observations.
      cue: watching ? this._sequence()[this._cueIndex] : null,
      responseDurationMs: duration,
      responseRecorded: this._responseRecorded,
      responseElapsedMs: this._responseElapsedMs,
      feedback: this._feedback,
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
        this._feedback = null;
        if (this._cueIndex + 1 < PHRASE_LENGTHS[this._round]) this._cueIndex++;
        else { this._phase = 'ready'; this._cueIndex = 0; }
      } else if (this._phase === 'ready') {
        this._phase = 'live'; this._cueIndex = 0; this._responseRecorded = false; this._responseElapsedMs = null; this._feedback = null;
      } else if (this._phase === 'next') {
        this._round++;
        this._cueIndex = 0;
        this._roundPoints = 0;
        this._phase = 'watch';
        this._responseRecorded = false; this._responseElapsedMs = null; this._feedback = null;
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
      this._responseRecorded = true;
      this._responseOk = ok;
      this._responseElapsedMs = atMs;
      if (ok) {
        scoreDelta = q >= SPOT_WINDOW[0] && q <= SPOT_WINDOW[1] ? 100 : 70;
        this._roundPoints += scoreDelta;
        this._correct++;
        this._feedback = scoreDelta === 100 ? 'Spot on +100' : 'Good +70';
        events.push({ type: 'correct_move', round: this._round + 1, cueIndex: this._cueIndex,
          move, timingFraction: q, scoreDelta });
      } else {
        const expected=this._sequence()[this._cueIndex];
        this._feedback=!same?`Wanted ${['Bow','Hop','Wave','Gasp','Grin'][expected]}`:q<0.2?'Too early':'Too late';
        events.push({ type: 'wrong_move', round: this._round + 1, cueIndex: this._cueIndex,
          move, timingFraction: q, expected, feedback:this._feedback,
          reason: !within ? 'timing_window' : 'move_mismatch', scoreDelta: 0 });
      }
    }
    this._events.push(...events);
    const after = this.observe();
    return deepFreeze({ accepted: true, observation: after, reward: scoreDelta / 100,
      rewardComponents: { sourceScoreDelta: scoreDelta }, terminal: after.terminal,
      events, replayDigest: this.replayDigest() });
  }

  // Models the source-driven end of a response timer. It is a clock transition, not
  // a player action; native pads remain disabled while a recorded response is pending.
  advanceResponse() {
    if (this._phase !== 'live') throw new Error('response clock can advance only during live phase');
    const expected=this._sequence()[this._cueIndex];
    if (!this._responseRecorded) {
      this._responseRecorded=true;
      this._responseElapsedMs=this.observe().responseDurationMs;
      this._responseOk=false;
      this._moves++;
      this._feedback=`Missed ${['Bow','Hop','Wave','Gasp','Grin'][expected]}`;
      this._events.push({type:'wrong_move',round:this._round+1,cueIndex:this._cueIndex,move:null,
        timingFraction:1,expected,feedback:this._feedback,reason:'timeout',scoreDelta:0});
    }
    const completedCue=this._cueIndex,ok=this._responseOk,completedFeedback=this._feedback;
    const completedDuration=this.observe().responseDurationMs,completedElapsed=this._responseElapsedMs;
    if(!ok){this._phase='miss';this._outcome='loss'}
    else if(this._cueIndex+1<PHRASE_LENGTHS[this._round]){
      this._cueIndex++;
      this._responseRecorded=false;this._responseOk=false;this._responseElapsedMs=null;this._feedback=null;
    }else{
      this._bankedPoints+=this._roundPoints;this._roundPoints=0;this._cueIndex=0;
      if(this._round+1<PHRASE_LENGTHS.length)this._phase='next';
      else{this._phase='done';this._outcome='win'}
      this._responseRecorded=false;this._responseOk=false;this._responseElapsedMs=null;this._feedback=null;
    }
    const event={type:'response_deadline',round:this._round+1,cueIndex:completedCue,
      durationMs:completedDuration,inputElapsedMs:completedElapsed,feedback:completedFeedback};
    this._events.push(event);
    const observation=this.observe();
    return deepFreeze({accepted:true,observation,reward:0,
      rewardComponents:{sourceScoreDelta:0},terminal:true,events:[event],replayDigest:this.replayDigest()});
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
