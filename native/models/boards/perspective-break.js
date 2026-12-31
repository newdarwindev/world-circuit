(emit) => {
  if (choosing) return null;
  const board = $('world');
  if (!board) return null;
  const phase = S.pause ? 'paused' : S.won ? 'finish' : 'play';
  const yAt = i => height(i, S.pitch);
  const next = Math.min(S.at + 1, last());
  const ax = station(S.at);
  const bx = station(next);
  const u = (S.step - S.hop * S.stride * direction()) / steps;
  const avatarX = ax + (bx - ax) * u;
  const avatarY = yAt(S.at) + (yAt(next) - yAt(S.at)) * u - 6
    - 18 * Math.sin(S.hop * Math.PI);

  const pane = (left, width, scale, center, cy) => {
    const projectX = x => left + width / 2 + scale * (x - center);
    const projectY = y => 250 + scale * (y - cy);
    for (let i = 0; i <= last(); i++) {
      const x = station(i);
      const y = yAt(i);
      const px = projectX(x);
      const py = projectY(y);
      emit('platform', px, py + scale * 34, 178 * scale, 44 * scale,
        0, i < S.at ? 1 : i === S.at ? 3 : 6, 1);
      if (i === last()) emit('gate', px, py - 54 * scale, 86 * scale, 100 * scale, 0, 3, 1);
      if (i === S.at && !S.won) {
        const d = direction();
        const x1 = projectX(x + 77 * d);
        const y1 = projectY(y);
        const x2 = projectX(station(next) - 77 * d);
        const y2 = projectY(yAt(next));
        emit('bridge', (x1 + x2) / 2, (y1 + y2) / 2, Math.hypot(x2 - x1, y2 - y1),
          S.bridge || S.grace ? 14 * scale : 3 * scale,
          Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI,
          S.grace ? 2 : S.bridge ? 1 : correct() ? 3 : 6, 1);
      }
    }
    if (!S.won) emit('owl', projectX(avatarX), projectY(avatarY) - 42.5 * scale,
      72 * scale, 85 * scale, 0, 4, 2);
  };

  if (S.split) {
    const focus = (ax + bx) / 2;
    const focusY = (yAt(S.at) + yAt(next)) / 2 - 6;
    pane(0, 598, 0.48, 600, 257);
    pane(602, 598, Math.min(1.5, 564 / (Math.abs(bx - ax) + 188)), focus, focusY);
  } else {
    pane(0, 1200, 1, 600, 250);
  }
  return {board, width: 1200, height: 500, variant: 'perspective-break-0', phase};
}
