(emit) => {
  const s = round;
  if (!s || phase !== 'ready' && phase !== 'live' && phase !== 'end') return null;
  const viewPhase = $('dialog').open && autoResume ? 'paused' :
    phase === 'ready' ? 'ready' : phase === 'end' ? 'finish' : 'play';
  const W = 960, H = 552;
  emit('floor', W / 2, H / 2, W, H, 0, 0, 0);
  for (const p of s.room.props) {
    const [x, y, w, h, kind] = p;
    const shape = kind === 'shelf' ? 'shelf' : kind === 'desk' ? 'desk' : kind === 'cart' ? 'crate' : 'wall';
    emit(shape, x + w / 2, y + h / 2, w, h, 0, 0, 1);
  }
  for (let i = s.index; i < s.goals.length; i++) {
    const p = s.goals[i];
    const last = i === s.goals.length - 1;
    const extent = i === s.index ? 78 : 38;
    emit(last ? 'flag' : 'gate', p.x, p.y, extent, extent, 0,
      i === s.index ? 3 : 7, 1);
  }
  if (!s.guest || s.compositionState) {
    for (let i = 0; i < anchors.length; i++) {
      if (i !== s.anchor) emit('camera', anchors[i].x, anchors[i].y, 34, 34, 0, 4, 1);
    }
  }
  if (s.change <= 0) {
    const a = anchors[s.anchor];
    const shutters = s.compositionState ? shutterView(s).shutters : null;
    const limitFor = (dx, dy) => Math.min(dx > 0 ? (938 - a.x) / dx : (22 - a.x) / dx,
      dy > 0 ? (524 - a.y) / dy : (79 - a.y) / dy);
    for (let band = 0; band < 2; band++) {
      const half = band === 0 ? HALF : CORE;
      const first = band === 0 ? 12 : 6;
      const stroke = band === 0 ? 4 : 5;
      for (let i = 0; i <= first; i++) {
        const theta = s.angle - half + 2 * half * i / first;
        const dx = Math.cos(theta), dy = Math.sin(theta);
        let length = ray(a, dx, dy, s.room.props, 0, limitFor(dx, dy));
        if (shutters) {
          for (let j = 0; j < shutters.length; j++) {
            if (shutters[j].open) continue;
            const [x, y, w, h] = s.compositionState.shutters[j].rect;
            const ax = (x - a.x) / (dx || 1e-10), bx = (x + w - a.x) / (dx || 1e-10);
            const ay = (y - a.y) / (dy || 1e-10), by = (y + h - a.y) / (dy || 1e-10);
            const enter = Math.max(0, Math.min(ax, bx), Math.min(ay, by));
            const leave = Math.min(Math.max(ax, bx), Math.max(ay, by));
            if (enter <= leave && enter < length) length = enter;
          }
        }
        emit('beam', a.x + dx * length / 2, a.y + dy * length / 2, length, stroke,
          theta * 180 / Math.PI, band === 0 ? 4 : s.lock ? 8 : 5, 3);
      }
    }
  }
  if (s.compositionState) {
    for (const shutter of s.compositionState.shutters) {
      const [x, y, w, h] = shutter.rect;
      const closed = !shutter.open;
      emit(closed ? 'wall' : 'gate', x + w / 2, y + h / 2, w, h, 0,
        shutter.warning ? 8 : closed ? 4 : 6, 1);
    }
  }
  emit('owl', anchors[s.anchor].x, anchors[s.anchor].y, 50, 50, 0, 4, 2);
  emit('camera', anchors[s.anchor].x + Math.cos(s.angle) * 20,
    anchors[s.anchor].y + Math.sin(s.angle) * 20, 34, 28,
    s.angle * 180 / Math.PI, 4, 2);
  const lionVisible = s.role !== 'director' || frame(s) !== 'Cover' &&
    clear(anchors[s.anchor], s.runner, s.room, 0, shutterRects(s));
  if (lionVisible) emit('lion', s.runner.x, s.runner.y, 54, 62, 0,
    s.immune > 0 ? 3 : 2, 2);
  return {
    board: world,
    width: W,
    height: H,
    variant: s.guest ? 'window-sprint' : 'classic-chase',
    phase: viewPhase
  };
}
