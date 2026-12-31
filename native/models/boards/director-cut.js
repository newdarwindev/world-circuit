(emit) => {
  const stage = $('stage');
  const svg = stage?.querySelector('svg');
  if (!svg || phase === 'idle' || studioActive || step) return null;

  const mode = paused ? 'paused'
    : phase === 'ready' ? 'ready'
    : phase === 'watch' || phase === 'film' ? 'watch'
    : phase === 'live' ? 'play'
    : phase === 'next' || phase === 'miss' || phase === 'done' ? 'finish'
    : null;
  if (!mode) return null;

  const longCut = isLongCut();
  const large = monster || !closeup;
  const left = monster ? 2 : (scene === 1 ? 1 : 0);
  const right = monster ? turn - 1 : 1 - left;
  const focus = longCut && phase === 'live' ? longChecks[index]?.actor ?? lead : lead;
  const xLeft = large ? 210 : focus === left ? 312 : 590;
  const xRight = large ? 510 : focus === right ? 408 : 130;
  const scaleLeft = large ? 1 : focus === left ? 1.1 : 0.67;
  const scaleRight = large ? 1 : focus === right ? 1.1 : 0.67;
  const who = phase === 'watch' ? 2
    : phase === 'film' ? (playing[index]?.who ?? lead)
    : longCut && phase === 'live' ? longChecks[index]?.actor ?? lead
    : phase === 'live' ? actingWho
    : -1;
  const action = phase === 'watch' ? seq[index]
    : phase === 'film' ? (playing[index]?.attachedTake
      ? playing[index].attachedTake[playing[index]._takeFrame]?.a
      : playing[index]?.a)
    : phase === 'live' ? records[index]?.a ?? -1
    : -1;

  emit('floor', 360, 326, 656, 108, 0, 0, 0);
  emit('target', 364, 151, 170, 170, 0, arena === 2 ? 3 : 6, 1);
  if (arena === 0) {
    emit('tree', 99, 257, 112, 150, 0, 1, 1);
    emit('shrub', 371, 278, 56, 38, 0, 7, 1);
    emit('light', 526, 245, 44, 74, 0, 3, 1);
  } else if (arena === 1) {
    emit('platform', 219, 297, 104, 34, 0, 4, 1);
    emit('platform', 502, 297, 114, 36, 0, 4, 1);
    emit('ring', 360, 244, 24, 24, 0, 3, 1);
  } else {
    emit('gate', 122, 204, 84, 196, 0, 6, 1);
    emit('gate', 598, 204, 84, 196, 0, 6, 1);
    emit('portal', 360, 231, 124, 166, -16, 7, 1);
  }

  const actorKind = id => id === 2 ? 'beetle' : id === 1 ? 'cat' : 'fox';
  const leftWidth = (left === 2 ? 210 : left === 0 ? 206 : 156) * scaleLeft;
  const rightWidth = (right === 2 ? 210 : right === 0 ? 206 : 156) * scaleRight;
  emit(actorKind(left), xLeft, 217.5 - (who === left && action === 1 ? 47 : 0), leftWidth, 224 * scaleLeft, 0, left === 2 ? 4 : 1, 2);
  emit(actorKind(right), xRight, 217.5 - (who === right && action === 1 ? 47 : 0), rightWidth, 224 * scaleRight, 0, right === 2 ? 4 : 2, 2);
  // Preserve the actual source's actor, action, framing and timing. Never
  // reveal an unplayed action from the sequence or infer a score.
  const span = Math.round(duration());
  const cue = {arena, actors: [actorKind(left),actorKind(right)], lead: lead === left ? 0 : 1,
    actor: who === left ? 0 : who === right ? 1 : -1, action: Number.isInteger(action) ? action : -1,
    ms: Math.max(0, Math.min(Math.round(time), span)), span, index, scene,
    tight: !large, mimic: !!monster, reduced: !!$('reduce')?.checked, phase};
  return {board: svg, width:720, height:400, variant: (monster ? 'monster-mimic-' : 'director-cut-') + arena,
    phase:mode, cue};
}
