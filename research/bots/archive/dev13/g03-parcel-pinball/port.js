'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const SOURCE_PATH = path.resolve(__dirname, '../../../dist/dev13/source/src/games/game-mutation/index.html');
const SOURCE_SHA256 = 'c42470891007681327c6e797800ad118d0121682b0b00f641b0b3c639fcc7aa8';
const RULES = 'parcel-pinball-source-derived-v1';
const HZ = 60;

function loadNative() {
  const source = fs.readFileSync(SOURCE_PATH, 'utf8');
  const digest = crypto.createHash('sha256').update(source).digest('hex');
  if (digest !== SOURCE_SHA256) throw new Error(`Parcel Pinball source pin changed: ${digest}`);
  const gameStart = source.indexOf('const games=[');
  const gameEnd = source.indexOf('games.forEach((g,i)=>{', gameStart);
  const pureStart = source.indexOf('const targetId=()=>', gameEnd);
  const pureEnd = source.indexOf('// Patch validation is atomic:', pureStart);
  if ([gameStart, gameEnd, pureStart, pureEnd].some(i => i < 0)) throw new Error('could not locate native Parcel source segment');
  const games = new Function(`${source.slice(gameStart, gameEnd)}\nreturn games;`)();
  const pureSource = source.slice(pureStart, pureEnd);
  return { source, digest, game: games[0], createKernel: new Function('context', `
    const { run, rules, say, finish, setText, $, shapes, hz } = context;
    const index = 0, game = context.game, seed = 1729;
    let phase = context.phase;
    let fx = [];
    let until = 0;
    const practice = null, hud = () => {};
    const clamp=(x,lo,hi)=>Math.max(lo,Math.min(hi,x));
    const wrap=(x,n)=>((x%n)+n)%n;
    ${pureSource}
    return { targetId, aim, move, act, arrive, tick, hint, setPhase(value) { phase = value; } };
  `) };
}

const NATIVE = loadNative();
function clone(value) { return JSON.parse(JSON.stringify(value)); }
function deepFreeze(value) {
  if (value && typeof value === 'object' && !Object.isFrozen(value)) {
    Object.freeze(value); for (const child of Object.values(value)) deepFreeze(child);
  }
  return value;
}

class ParcelEpisode {
  constructor({ seed = 1729, rules = RULES, ruleTuple = undefined } = {}) {
    if (seed !== 1729) throw new Error('this source mode pins seed 1729');
    if (rules !== RULES) throw new Error(`unsupported rules ${rules}`);
    const legal=[NATIVE.game.base,...NATIVE.game.cards.map(card=>{
      const next=NATIVE.game.base.slice();next[card[2]]=card[3];return next;
    })];
    const requested=ruleTuple===undefined?NATIVE.game.base:ruleTuple;
    if(!Array.isArray(requested)||!legal.some(row=>JSON.stringify(row)===JSON.stringify(requested)))
      throw new Error('ruleTuple must match a source-authored baseline or card');
    this.rules = rules; this.seed = seed; this.nativeRules = requested.slice();
    this.phase = 'ready'; this.finishCount = 0; this.terminalResult = null;
    this.events = [];
    this.run = { duration: this.nativeRules[2], tick: 0, score: 0, count: 0, at: 0,
      busy: 0, flight: null, pack: [], lit: [0, 0, 0, 0, 0], row: 0, steps: 0,
      turn: 0, heights: [0, 0, 0, 0], shift: 0 };
    const noop = () => {};
    this.kernel = NATIVE.createKernel({ run: this.run, rules: this.nativeRules,
      say: noop, finish: () => this.finish(), phase:this.phase,
      setText: noop, $: () => ({ style: {} }), shapes: ['Diamond','Circle','Star','Square'], hz: HZ,
      game: NATIVE.game });
  }

  observe() {
    const visibleHint = this.kernel.hint();
    const targetName = visibleHint.split(' parcel')[0];
    const targetShape = ['Diamond','Circle','Star','Square'].indexOf(targetName);
    const state = { phase: this.phase, tick: this.run.tick, duration: this.run.duration, visibleRules:this.nativeRules.slice(),
      score: this.run.score, delivered: this.run.count, aim: this.run.at,
      flight: clone(this.run.flight), targetShape, visibleHint,
      legalActions: this.phase === 'ready' ? ['start'] : this.phase === 'play' ? ['wait','move_left','move_right','launch'] : [] };
    return deepFreeze({ modeId:'G03', rulesVersion:this.rules, state,
      actionMask:state.legalActions, terminal:this.phase==='result',
      terminalResult:this.phase==='result'?clone(this.terminalResult):null });
  }

  finish() {
    if (this.phase === 'result') return;
    this.phase = 'result'; this.finishCount++;
    this.terminalResult = { outcome:this.run.count >= NATIVE.game.target ? 'win' : 'loss',
      score:this.run.score, delivered:this.run.count, elapsedTicks:this.run.tick };
  }

  step(action) {
    const before = this.observe();
    if (!before.actionMask.includes(action)) return deepFreeze({ accepted:false, reason:'action_not_legal',
      observation:before, reward:0, terminal:before.terminal, events:[] });
    const scoreBefore = this.run.score, deliveredBefore = this.run.count;
    if (action === 'start') this.phase = 'play';
    else if (action === 'move_left') this.kernel.move(-1);
    else if (action === 'move_right') this.kernel.move(1);
    else if (action === 'launch') this.kernel.act();
    this.kernel.setPhase(this.phase);
    if (this.phase === 'play') this.kernel.tick();
    const observation = this.observe();
    const events = [];
    if (action === 'start') events.push({ type:'match_started', tick:this.run.tick });
    if (this.run.count > deliveredBefore) events.push({ type:'parcel_delivered', count:this.run.count, tick:this.run.tick });
    if (this.run.score !== scoreBefore) events.push({ type:'score', delta:this.run.score-scoreBefore, tick:this.run.tick });
    if (observation.terminal && !before.terminal) events.push({ type:'finished', ...clone(this.terminalResult) });
    this.events.push(...events.map(event => ({ action, ...event })));
    return deepFreeze({ accepted:true, observation, reward:this.run.score-scoreBefore,
      rewardComponents:{scoreDelta:this.run.score-scoreBefore,deliveryDelta:this.run.count-deliveredBefore},
      terminal:observation.terminal, events });
  }

  replayDigest() {
    return crypto.createHash('sha256').update(JSON.stringify({ rules:this.rules, seed:this.seed,
      nativeRules:this.nativeRules, events:this.events, terminal:this.terminalResult })).digest('hex');
  }
}

module.exports = { SOURCE_PATH, SOURCE_SHA256, RULES, HZ, NATIVE, ParcelEpisode };
