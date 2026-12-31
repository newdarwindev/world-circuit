(emit) => {
  try {
    if (!['play', 'paused', 'end'].includes(phase) || !mode) return null;
    const board = $('arena');
    if (!board || !board.isConnected || board.hidden) return null;
    const bounds = board.getBoundingClientRect();
    const width = bounds.width;
    const height = bounds.height;
    if (width <= 0 || height <= 0) return null;
    const sceneReady = mode.id === 'pipeline' ? !!board.querySelector('#floor #runner')
      : mode.id === 'raid' ? board.querySelectorAll('.station').length === 2
      : mode.id === 'signal' ? !!board.querySelector('.radio, .receiver')
      : mode.id === 'duel' ? !!board.querySelector('.race .track') && !!board.querySelector('#belt')
      : false;
    if (!sceneReady || typeof mode.observe !== 'function') return null;
    let activity;
    try {
      activity = mode.observe();
    } catch {
      return null;
    }
    if (!activity) return null;
    const phaseName = phase === 'paused' ? 'paused' : phase === 'end' ? 'finish' : 'play';
    const item = (element, kind, style = 0, layer = 1) => {
      if (!element || !element.isConnected) return;
      const r = element.getBoundingClientRect();
      if (r.width <= 0 || r.height <= 0) return;
      emit(kind, r.left - bounds.left + r.width / 2, r.top - bounds.top + r.height / 2, r.width, r.height, 0, style, layer);
    };
    const lineBetween = (a, b, kind, style, thickness = 4, layer = 1) => {
      if (!a || !b) return;
      const ra = a.getBoundingClientRect();
      const rb = b.getBoundingClientRect();
      if (ra.width <= 0 || ra.height <= 0 || rb.width <= 0 || rb.height <= 0) return;
      const x1 = ra.left - bounds.left + ra.width / 2;
      const y1 = ra.top - bounds.top + ra.height / 2;
      const x2 = rb.left - bounds.left + rb.width / 2;
      const y2 = rb.top - bounds.top + rb.height / 2;
      const dx = x2 - x1;
      const dy = y2 - y1;
      emit(kind, (x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(dx, dy), thickness, Math.atan2(dy, dx) * 180 / Math.PI, style, layer);
    };
    item(board.querySelector('#floor'), 'floor', 0, 0);
    if (mode.id === 'pipeline') {
      const roomStyle = [0, 1, 2, 3];
      for (let i = 0; i < 4; i++) {
        const room = board.querySelector('#room' + i);
        if (!room) continue;
        item(room, 'building', room.classList.contains('pick') ? 3 : room.classList.contains('drop') ? 4 : roomStyle[i], 1);
        item(room.querySelector('svg'), 'desk', roomStyle[i], 2);
      }
      const midway = board.querySelector('#midway');
      if (midway && !midway.hidden) item(midway, 'platform', 3, 1);
      const runner = board.querySelector('#runner');
      const seat = Number.isInteger(activity.seat) ? activity.seat : 0;
      item(runner, ['owl', 'bear', 'fox'][seat] || 'runner', [1, 3, 2][seat] ?? 1, 2);
      item(runner && runner.querySelector('b'), 'parcel', 3, 2);
      const destination = activity.destination;
      if (Number.isInteger(destination) && destination >= 0 && destination < 4) lineBetween(runner, board.querySelector('#room' + destination), 'arrow', 3, 3, 2);
      if (destination === 4 && midway && !midway.hidden) lineBetween(runner, midway, 'arrow', 3, 3, 2);
    } else if (mode.id === 'raid') {
      const shared = board.querySelector('.raid-shared');
      if (shared) {
        item(shared, 'platform', 0, 0);
        const sharedPart = activity.sharedPart;
        if (sharedPart && sharedPart.onShelf) item(shared.querySelector('button[data-act="c0"]'), 'crate', 1, 1);
        if (sharedPart && (sharedPart.holder >= 0 || sharedPart.pending >= 0)) item(shared.querySelector('button[data-act="c1"]'), 'crate', 3, 1);
        if (sharedPart && sharedPart.onFloor) item(shared.querySelector('#shared'), 'token', 3, 2);
      }
      const steps = activity.steps || [];
      const complete = activity.complete || [];
      const lists = activity.lists || [];
      for (let i = 0; i < 2; i++) {
        const station = board.querySelectorAll('.station')[i];
        if (!station) continue;
        item(station, 'building', i ? 3 : 1, 0);
        item(station.querySelector('h3 svg'), i ? 'bear' : 'owl', i ? 3 : 1, 2);
        const pads = station.querySelectorAll('.pads button');
        const next = lists[i] && Number.isInteger(steps[i]) ? lists[i][steps[i]] : -1;
        for (let j = 0; j < pads.length; j++) item(pads[j], 'crate', complete[i] ? 9 : j === next ? 3 : i ? 3 : 1, 1);
        item(station.querySelector('.fit'), 'pedestal', complete[i] ? 9 : 7, 1);
      }
      const lock = board.querySelector('#lock');
      if (lock && lock.textContent && lock.textContent.includes('Latch closes')) item(lock, 'gate', 3, 1);
    } else if (mode.id === 'signal') {
      const radioView = board.querySelector('.radio');
      const receiverView = board.querySelector('.receiver');
      if (radioView) {
        item(radioView, 'platform', 0, 0);
        item(radioView.querySelector('h3 svg'), 'fox', 2, 2);
        const symbols = radioView.querySelectorAll('.code > div');
        for (let i = 0; i < symbols.length; i++) item(symbols[i], 'target', 3, 1);
      }
      if (receiverView) {
        item(receiverView, 'platform', 0, 0);
        item(receiverView.querySelector('h3 svg'), 'owl', 1, 2);
        const choices = receiverView.querySelectorAll('.choices button');
        for (let i = 0; i < choices.length; i++) item(choices[i], 'room', i, 1);
        item(receiverView.querySelector('.local-symbol'), 'token', 3, 2);
      }
    } else if (mode.id === 'duel') {
      const race = board.querySelector('.race');
      item(race, 'floor', 0, 0);
      const tracks = race ? race.querySelectorAll('.track') : [];
      for (let i = 0; i < tracks.length; i++) {
        const track = tracks[i];
        const fill = track.querySelector('div');
        item(track, 'track', 0, 1);
        item(fill, 'bridge', i ? 3 : 1, 2);
        if (fill) {
          const r = fill.getBoundingClientRect();
          if (r.width > 0 && r.height > 0) emit(i ? 'bear' : 'fox', r.right - bounds.left, r.top - bounds.top + r.height / 2, 26, 26, 0, i ? 3 : 1, 2);
        }
      }
      item(board.querySelector('#belt'), 'platform', 0, 0);
      item(board.querySelector('#zone'), 'gate', 3, 1);
      item(board.querySelector('#zone2'), 'gate', 8, 1);
      item(board.querySelector('#cursor'), 'parcel', 1, 2);
      item(board.querySelector('#cursor2'), 'parcel', 3, 2);
      const choices = board.querySelectorAll('#choices1 button, #choices2 button');
      for (let i = 0; i < choices.length; i++) item(choices[i], 'desk', i % 4, 1);
    } else {
      return null;
    }
    return {board, width, height, variant: mode.id + '-main', phase: phaseName};
  } catch (error) {
    if (error instanceof ReferenceError) return null;
    throw error;
  }
}
