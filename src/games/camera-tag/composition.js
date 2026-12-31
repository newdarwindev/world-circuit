/* Pure optional Shutters composition rules for Camera Tag.
 * The host supplies the active room rectangles and the three stable anchors.
 * This module does not render, score, judge sight or access browser devices.
 */
(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.NDWC_CameraTagComposition = api;
})(typeof globalThis === 'object' ? globalThis : this, function () {
  'use strict';

  const TICKS_PER_SECOND = 60;
  const VERSION = 'shutters-v1';
  const OPEN_TICKS = 120;
  const CLOSED_TICKS = 120;
  const WARNING_TICKS = 30;
  const SNAP_SETTLE_TICKS = 18;
  const DEFAULT_SHUTTERS = Object.freeze([
    Object.freeze({ id: 'midpoint', rect: Object.freeze([500, 218, 18, 150]), phaseTicks: 0 }),
  ]);

  function copyRect(rect) {
    if (!Array.isArray(rect) || rect.length !== 4 || !rect.every(Number.isFinite) ||
        rect[2] <= 0 || rect[3] <= 0) throw new TypeError('shutter rect must be [x,y,width,height]');
    return [rect[0], rect[1], rect[2], rect[3]];
  }

  function create(options) {
    const config = options || {};
    const preset = config.preset || 'guest';
    if (preset !== 'guest' && preset !== 'full') throw new TypeError('preset must be guest or full');
    const anchors = config.anchors || [];
    if (!Array.isArray(anchors) || anchors.length !== 3) throw new TypeError('exactly three anchors are required');
    const shutters = (config.shutters || DEFAULT_SHUTTERS).map((item, index) => {
      if (!item || typeof item.id !== 'string' || !item.id) throw new TypeError('shutter needs a stable id');
      const phaseTicks = Number.isInteger(item.phaseTicks) ? item.phaseTicks : index * 60;
      return Object.freeze({ id: item.id, rect: Object.freeze(copyRect(item.rect)), phaseTicks });
    });
    const state = {
      version: VERSION,
      preset,
      durationTicks: preset === 'guest' ? 45 * TICKS_PER_SECOND : 90 * TICKS_PER_SECOND,
      runnerGateGoal: preset === 'guest' ? 3 : 5,
      directorCaptureGoal: preset === 'guest' ? 2 : 3,
      tick: 0,
      mountIndex: 0,
      settleTicks: 0,
      focusHeld: false,
      snapCount: 0,
      shutters,
      lastEvent: 'ready',
    };
    return state;
  }

  function shutterAt(shutter, tick) {
    const cycle = OPEN_TICKS + CLOSED_TICKS;
    const phase = ((tick + shutter.phaseTicks) % cycle + cycle) % cycle;
    const open = phase < OPEN_TICKS;
    const untilChange = open ? OPEN_TICKS - phase : cycle - phase;
    return {
      id: shutter.id,
      rect: shutter.rect,
      open,
      warning: untilChange <= WARNING_TICKS,
      ticksUntilChange: untilChange,
    };
  }

  function step(state, input) {
    if (!state || !Array.isArray(state.shutters)) throw new TypeError('invalid composition state');
    const action = input || {};
    state.tick = Math.min(state.durationTicks, state.tick + 1);
    state.settleTicks = Math.max(0, state.settleTicks - 1);
    if (action.snapPressed) {
      state.mountIndex = (state.mountIndex + 1) % 3;
      state.settleTicks = SNAP_SETTLE_TICKS;
      state.focusHeld = false;
      state.snapCount += 1;
      state.lastEvent = 'snap';
    } else {
      state.focusHeld = !!action.focusHeld && state.settleTicks === 0;
      state.lastEvent = state.settleTicks ? 'settling' : state.focusHeld ? 'focus-held' : 'waiting-focus';
    }
    const shutters = state.shutters.map(shutter => shutterAt(shutter, state.tick));
    const changed = shutters.filter(shutter => shutter.ticksUntilChange === 1);
    if (changed.length) state.lastEvent = 'shutter-change-next-tick';
    return view(state);
  }

  function view(state) {
    const shutters = state.shutters.map(shutter => shutterAt(shutter, state.tick));
    const warning = shutters.find(shutter => shutter.warning);
    const status = warning
      ? warning.id + (warning.open ? ' closes in ' : ' opens in ') + warning.ticksUntilChange + ' ticks'
      : state.lastEvent === 'snap' || state.lastEvent === 'settling'
        ? 'Mount ' + (state.mountIndex + 1) + ' settling · ' + state.settleTicks + ' ticks'
        : state.lastEvent === 'focus-held' ? 'Focus held'
          : state.lastEvent === 'shutter-change-next-tick' ? 'Shutter changes next tick'
            : 'Hold Focus to build the sight lock';
    return Object.freeze({
      tick: state.tick,
      preset: state.preset,
      version: state.version,
      runnerGateGoal: state.runnerGateGoal,
      directorCaptureGoal: state.directorCaptureGoal,
      remainingTicks: state.durationTicks - state.tick,
      mountIndex: state.mountIndex,
      focusHeld: state.focusHeld && state.settleTicks === 0,
      lockReset: state.settleTicks === SNAP_SETTLE_TICKS,
      settleTicks: state.settleTicks,
      closedOccluders: Object.freeze(shutters.filter(shutter => !shutter.open).map(shutter => shutter.rect)),
      shutters: Object.freeze(shutters.map(shutter => Object.freeze({
        id: shutter.id,
        open: shutter.open,
        warning: shutter.warning,
        ticksUntilChange: shutter.ticksUntilChange,
      }))),
      status,
    });
  }

  function snapshot(state) {
    return {
      version: state.version,
      preset: state.preset,
      durationTicks: state.durationTicks,
      runnerGateGoal: state.runnerGateGoal,
      directorCaptureGoal: state.directorCaptureGoal,
      tick: state.tick,
      mountIndex: state.mountIndex,
      settleTicks: state.settleTicks,
      focusHeld: state.focusHeld,
      snapCount: state.snapCount,
      shutters: state.shutters.map(shutter => ({
        id: shutter.id,
        rect: [...shutter.rect],
        phaseTicks: shutter.phaseTicks,
      })),
      lastEvent: state.lastEvent,
    };
  }

  function restore(saved, anchors) {
    if (!saved || !Array.isArray(saved.shutters)) throw new TypeError('invalid composition snapshot');
    const state = create({ preset: saved.preset, anchors, shutters: saved.shutters });
    if (saved.version !== VERSION || saved.durationTicks !== state.durationTicks || saved.runnerGateGoal !== state.runnerGateGoal ||
        saved.directorCaptureGoal !== state.directorCaptureGoal ||
        !Number.isInteger(saved.tick) || saved.tick < 0 || saved.tick > state.durationTicks ||
        !Number.isInteger(saved.mountIndex) || saved.mountIndex < 0 || saved.mountIndex > 2 ||
        !Number.isInteger(saved.settleTicks) || saved.settleTicks < 0 || saved.settleTicks > SNAP_SETTLE_TICKS ||
        !Number.isInteger(saved.snapCount) || saved.snapCount < 0 || typeof saved.focusHeld !== 'boolean' ||
        typeof saved.lastEvent !== 'string') throw new TypeError('invalid composition snapshot fields');
    state.tick = saved.tick;
    state.mountIndex = saved.mountIndex;
    state.settleTicks = saved.settleTicks;
    state.focusHeld = saved.focusHeld;
    state.snapCount = saved.snapCount;
    state.lastEvent = saved.lastEvent;
    return state;
  }

  function deadlinePolicy(input) {
    const decision = input || {};
    const timedOut = decision.remainingTicks === 0;
    const endpointPriority = timedOut && !!decision.reachedFinalEndpoint;
    const runnerGatePriority = !!decision.reachedWinningGate;
    const qualified = Number(decision.gates) >= Number(decision.requiredGates);
    return Object.freeze({
      endpointPriority,
      runnerGatePriority,
      suppressCapture: endpointPriority || runnerGatePriority,
      runnerQualified: qualified,
      outcome: runnerGatePriority ? 'runner' : !timedOut ? null : endpointPriority ? 'runner' : !qualified ? 'owl' : null,
    });
  }

  function challengeOutcome(input) {
    const state = input || {};
    if (state.terminalOutcome === 'runner' || state.terminalOutcome === 'owl') return state.terminalOutcome;
    if (Number(state.gates) >= Number(state.runnerGateGoal)) return 'runner';
    if (Number(state.captures) >= Number(state.directorCaptureGoal)) return 'owl';
    if (state.remainingTicks === 0) return 'runner';
    return null;
  }

  function roundOutcome(input) {
    const state = input || {};
    if (state.composition) return challengeOutcome(state.composition);
    const gates = Number(state.gates) || 0;
    const required = Number(state.requiredGates) || 0;
    if (state.gatePriority && gates >= required) return 'runner';
    if (state.role !== 'duo' && gates < required) return 'owl';
    const lion = Number(state.lionPercent) || 0;
    const owl = Number(state.owlPercent) || 0;
    return lion === owl ? 'draw' : lion > owl ? 'runner' : 'owl';
  }

  return Object.freeze({
    create,
    step,
    view,
    snapshot,
    restore,
    deadlinePolicy,
    roundOutcome,
    challengeOutcome,
    defaultShutters: DEFAULT_SHUTTERS,
    constants: Object.freeze({ VERSION, TICKS_PER_SECOND, OPEN_TICKS, CLOSED_TICKS, WARNING_TICKS, SNAP_SETTLE_TICKS }),
  });
});
