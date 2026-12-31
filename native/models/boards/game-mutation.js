(emit) => {
  if (typeof game === 'undefined' || !game || !run || !canvas || !['ready', 'play', 'pause', 'confirm', 'options', 'result', 'vote', 'table-vote', 'ballot-confirm', 'locked', 'abstain'].includes(phase)) return null;
  if (index < 0 || index > 3 || !Array.isArray(rules) || !Array.isArray(run.heights)) return null;

  const boardWidth = 800, boardHeight = 500;
  const styleForShape = id => [1, 2, 3, 6][id] ?? 7;
  const box = (kind, x, y, width, height, style = 0, layer = 0) => emit(kind, x, y, width, height, 0, style, layer);
  const line = (kind, x1, y1, x2, y2, style = 0, thickness = 5, layer = 1) => emit(kind, (x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(x2 - x1, y2 - y1), thickness, Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI, style, layer);
  const floorStyle = index === 2 ? 6 : 0;
  box('floor', boardWidth / 2, boardHeight / 2, boardWidth, boardHeight, floorStyle, 0);
  box('wall', 56, 98, 112, 204, 6, 1);
  box('wall', 744, 98, 112, 204, 6, 1);
  box('platform', 400, 176, 230, 36, 5, 1);

  if (index === 0) {
    for (const side of [-1, 1]) {
      line('rail', 400 + side * 210, 208, 400 + side * 348, 400, 6, 7);
      line('rail', 400 + side * 210, 212, 400 + side * 348, 404, 0, 5);
    }
    box('gate', 295, 150.5, 130, 141, styleForShape(0), 1);
    box('gate', 505, 150.5, 130, 141, styleForShape(1), 1);
    for (const x of [157, 643]) {
      box('platform', x, 435, 70, 22, 6, 1);
      box('target', x, 429, 25, 15, 3, 1);
    }
    const u = run.flight ? Math.max(0, Math.min(1, (run.tick - run.flight.born) / run.flight.duration)) : 0;
    const p = shot(u);
    box('parcel', p[0], p[1] + 3.5, 56, 53, styleForShape(targetId()), 2);
    box('owl', 400, 436.8, 95, 114, 1, 2);
  } else if (index === 1) {
    for (let i = 0; i < 5; i++) {
      const x = 120 + i * 140, lit = run.lit[i];
      box('pedestal', x, 202.5, 100, 129, lit ? styleForShape(lamps[i]) : 6, 1);
      box('target', x, 192, 90, 100, lit ? styleForShape(lamps[i]) : 0, 1);
      box('platform', x, 283.5, 100, 33, i === run.at ? 3 : 6, 1);
    }
    box('owl', 120 + 140 * run.at, 429, 100, 108, 1, 2);
    for (let i = 0; i < run.pack.length; i++) box('parcel', 120 + 140 * run.at + (i ? 31 : -15), 347.5, i ? 31 : 45, i ? 30 : 42, styleForShape(run.pack[i]), 2);
  } else if (index === 2) {
    for (let j = 5; j >= 0; j--) {
      const y = 372 - j * 41, width = 171 - j * 10, safe = safeLane(j);
      for (let i = 0; i < 3; i++) {
        const x = 400 + (i - 1) * width;
        box('tile', x, y + 3.5, width * .94, 43, j < run.row ? 6 : i === safe ? (j === run.row ? 3 : 1) : 0, 1);
        if (i === safe) box('star', x, y, 20, 20, 3, 2);
        if (stripe(j) && i === safe) {
          line('rail', x - 34, y + 10, x - 23, y - 11, 0, 4);
          line('rail', x + 23, y + 10, x + 34, y - 11, 0, 4);
        }
      }
    }
    box('owl', 400 + (run.at - 1) * 174, 444, 76, 92, 1, 2);
    for (let i = 0; i < run.count; i++) box('owl', 340 + i * 40, 132, 41, 50, 1, 2);
  } else {
    line('rail', 45, 116, 755, 116, 3, 4);
    for (let i = 0; i < 4; i++) {
      const x = planter(i);
      box('pedestal', x, 410, 140, 42, 1, 1);
      for (let j = 0; j < rules[0]; j++) {
        const y = 349 - 40 * j;
        box('block', x, y + 17, 120, 34, j < run.heights[i] ? styleForShape(i) : 0, 1);
      }
    }
    const moving = run.flight, x = moving ? moving.x : crane();
    const base = moving && moving.pot !== undefined ? 365 - run.heights[moving.pot] * 40 : 460;
    const y = moving ? 172 + (base - 172) * Math.pow((run.tick - moving.born) / moving.duration, 2) : 172;
    box('rail', x, 116, 80, 30, 0, 1);
    line('rail', x, 130, x, 155, 3, 5);
    box('block', x, y, 98, 34, 3, 2);
    box('owl', 47, 428, 67, 81, 1, 2);
  }

  const boardPhase = phase === 'play' ? 'play' : phase === 'pause' ? 'paused' : phase === 'result' ? 'finish' : ['vote', 'table-vote', 'ballot-confirm', 'locked', 'abstain'].includes(phase) ? 'watch' : phase === 'ready' ? 'ready' : 'paused';
  return {board: canvas, width: boardWidth, height: boardHeight, variant: ['parcel-pinball', 'lantern-relay', 'bridge-parade', 'stack-garden'][index], phase: boardPhase};
}
