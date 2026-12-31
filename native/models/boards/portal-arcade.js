(emit) => {
  if (!q || q.id < 0 || q.id > 3 || !s || !['preview', 'practice', 'live', 'paused', 'done', 'yardBuild', 'yard'].includes(phase)) return null;
  const board = $('game');
  if (!board || !board.isConnected) return null;
  const width = board.width;
  const height = board.height;
  const livePhase = phase === 'practice' || phase === 'live' || phase === 'yard';
  const resultPhase = phase === 'done';
  const readoutPhase = phase === 'preview' || phase === 'yardBuild' ? 'ready' : phase === 'paused' ? 'paused' : resultPhase ? 'finish' : 'play';
  const style = [1, 3, 6, 2][q.id];
  const emitLine = (kind, x1, y1, x2, y2, thickness, color, layer = 1) => {
    const dx = x2 - x1;
    const dy = y2 - y1;
    emit(kind, (x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(dx, dy), thickness, Math.atan2(dy, dx) * 180 / Math.PI, color, layer);
  };
  if (yard && yard.visible && (phase === 'yardBuild' || phase === 'yard' || phase === 'done')) {
    emit('floor', 240, 101, 480, 202, 0, 0, 0);
    const cell = (i) => [166 + (i % 6) * 29, 31 + Math.floor(i / 6) * 29];
    for (const i of yardRoute) {
      const [x, y] = cell(i);
      emit('tile', x, y, 26, 26, 0, 4, 1);
    }
    for (const i of yard.cells) {
      const [x, y] = cell(i);
      emit(['crate', 'token', 'portal', 'gem'][q.id], x, y, 18, 18, 0, style, 2);
    }
    const [x, y] = cell(yardRoute[yardRoute.length - 1]);
    emit('goal', x, y, 18, 18, 0, 3, 1);
    if (yard.running) {
      const [px, py] = cell(yardRoute[yard.progress]);
      emit(['frog', 'light', 'runner', 'comet'][q.id], px, py, 14, 14, 0, style, 2);
    }
  } else if (q.id === 0) {
    emit('floor', 240, 101, 480, 202, 0, 0, 0);
    for (let i = 0; i < 5; i++) {
      const x = q.alt ? 413 - i * 86 : 56 + i * 86;
      const y = 177 - i * 24;
      emit('platform', x, y + 7, 62, 14, 0, 4, 1);
      const points = [0, 1, 0, 2, 3];
      if (points[i] > s.points) {
        const starY = y - 35 + Math.sin(clock * 2 + i) * 6;
        emit('star', x, starY, 18, 18, 0, 3, 1);
      }
      if (i === 2 && s.wind) emitLine('arrow', x - 14, y - 29, x + 14, y - 29, 3, 4, 2);
    }
    const jump = s.jump;
    const t = jump ? jump.t : 0;
    const index = jump ? jump.from + (jump.to - jump.from) * t : s.pos;
    const x = (q.alt ? 413 : 56) + (q.alt ? -86 : 86) * index;
    const y = 177 - 24 * index - 36 - 140 * t * (1 - t);
    emit('frog', x, y, 32, 32, 0, 1, 2);
  } else if (q.id === 1) {
    emit('floor', 240, 101, 480, 202, 0, 0, 0);
    for (let i = 0; i < 3; i++) {
      const x = 114 + 126 * i;
      const lit = s.order.slice(0, s.points).includes(String(i + 1));
      emit('light', x, 84, 64, 64, 0, lit ? 9 : 3, 2);
      emit('pedestal', x, 160, 50, 26, 0, lit ? 9 : 0, 1);
      emitLine('beam', x, 72, x, 4, 3, lit ? 9 : 0, 1);
    }
  } else if (q.id === 2) {
    emit('floor', 240, 101, 480, 202, 0, 0, 0);
    const active = route(s.board).path;
    const vectors = [[0, -30], [30, 0], [0, 30], [-30, 0]];
    for (let i = 0; i < 9; i++) {
      const x = 180 + (i % 3) * 60;
      const y = 42 + Math.floor(i / 3) * 60;
      emit('tile', x, y, 58, 58, 0, i === s.cursor ? 3 : 6, 1);
      const [ax, ay] = vectors[s.board[i]];
      const [bx, by] = vectors[(s.board[i] + 1) % 4];
      emitLine('beam', x, y, x + ax, y + ay, 10, active.includes(i) ? 4 : 7, 2);
      emitLine('beam', x, y, x + bx, y + by, 10, active.includes(i) ? 4 : 7, 2);
    }
    emitLine('arrow', 107, 108, 145, 108, 4, 4, 1);
    emitLine('arrow', 344, 42, 381, 42, 4, 3, 1);
  } else {
    emit('floor', 240, 101, 480, 202, 0, 0, 0);
    for (let i = 0; i < 2; i++) {
      const y = 74 + 78 * i;
      const x = (k) => 90 + 48 * k;
      emit('track', 235, y, 360, 48, 0, 0, 0);
      for (let j = 0; j <= 6; j++) emit('platform', x(j), y, 3, 8, 0, 7, 1);
      emit('target', x(s.targets[i]), y, 18, 18, 0, i ? 3 : 4, 1);
      emit(s.locked[i] ? 'flag' : 'ring', x(s.rings[i]), y, s.locked[i] ? 18 : 34, s.locked[i] ? 18 : 34, 0, i ? 3 : 4, 2);
      if (i === s.active && !s.locked[i]) emit('arrow', 35, y, 18, 4, 0, i ? 3 : 4, 2);
    }
  }
  const variant = ['frogfall-main', 'last-light-main', 'quiet-circuit-main', 'twin-comets-main'][q.id];
  return {board, width, height, variant, phase: readoutPhase};
}
