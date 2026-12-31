(emit) => {
  if (typeof s === 'undefined' || !s || !cv || !Array.isArray(s.level) || !['ready', 'run', 'cleared', 'won', 'lost'].includes(s.mode)) return null;
  if (typeof document !== 'undefined' && document.getElementById('quarry-dialog')?.open) return null;

  const boardWidth = W, boardHeight = H, roomSlugs = ['archive-perch', 'lantern-ruins', 'glacier-workshop', 'floating-garden'];
  const box = (kind, x, y, width, height, style = 0, layer = 0) => emit(kind, x, y, width, height, 0, style, layer);
  const line = (kind, x1, y1, x2, y2, style = 0, thickness = 4, layer = 1) => emit(kind, (x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(x2 - x1, y2 - y1), thickness, Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI, style, layer);

  box('floor', boardWidth / 2, boardHeight / 2, boardWidth, boardHeight, 0, 0);
  for (const p of s.level) {
    const x = p.x - cam, y = p.y;
    if (x + p.w + 230 < 0 || x > boardWidth) continue;
    box('platform', x + p.w / 2 + 6.5, y + 39.5, p.w + 13, 103, p.mark ? 3 : 1, 1);
    if (p.shard) {
      const sy = y - 89 + Math.sin(clock * .06 + p.i) * 4;
      box('gem', x + p.w / 2, sy, 24, 32, 3, 2);
    }
    if (p.enemy) {
      const m = mob(s, p);
      box('enemy', m[0] - cam, m[1] - 8, 34, 32, 2, 2);
    }
    if (p.flag) box('flag', x + 34, y - 37, 40, 74, p.heart ? 3 : 1, 2);
    if (p.span) {
      const next = s.level[p.i + 1];
      if (next) {
        const length = next.x - p.end, endY = y + (next.y - p.y);
        line('bridge', x + p.w, y + 6, x + p.w + length, endY + 6, 3, 14, 1);
      }
    }
    if (p.i === 23) box('gate', x + 164, y - 57, 96, 114, 3, 2);
  }

  const surface = 464 - surgeRise(s);
  box('lava', boardWidth / 2, (surface + boardHeight) / 2, boardWidth, boardHeight - surface, 8, 0);
  const px = s.x - cam, py = s.y;
  box('shadow', px + 1, py - 3, 32, 4, 0, 1);
  box('runner', px, py - 24, 68, 48, 1, 2);
  if (s.dash) line('trail', px - s.dir * 27, py - 20, px - s.dir * 68, py - 20, 4, 9, 3);

  const phase = s.mode === 'ready' ? 'ready' : s.mode === 'run' ? (menu?.open ? 'paused' : 'play') : 'finish';
  return {board: cv, width: boardWidth, height: boardHeight, variant: 'floor-is-lava-' + (roomSlugs[s.index] || 'archive-perch'), phase};
}
