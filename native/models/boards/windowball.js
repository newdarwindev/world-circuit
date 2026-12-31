(emit) => {
  if (!court || phase !== 'ready' && phase !== 'play' && phase !== 'paused' && phase !== 'end') return null;
  const circuit = isCircuit();
  const boardPhase = phase === 'end' ? 'finish' : phase;
  emit('floor', 600, 210, 1200, 420, 0, 0, 0);
  if (circuit) {
    const north = 400, south = 800;
    const northOpen = circuitState?.venue === 'canopy' && circuitState.block === 'blink' &&
      circuitState.tick <= circuitState.blinkUntil ? 100 : 62;
    const radius = northOpen;
    emit('wall', (north - radius) / 2, 7.5, north - radius, 15, 0, 0, 1);
    emit('wall', (north + radius + 1200) / 2, 7.5, 1200 - north - radius, 15, 0, 0, 1);
    const southRadius = 62;
    emit('wall', (south - southRadius) / 2, 412.5, south - southRadius, 15, 0, 0, 1);
    emit('wall', (south + southRadius + 1200) / 2, 412.5,
      1200 - south - southRadius, 15, 0, 0, 1);
    emit('portal', north, 15, radius * 2, 24, 0, circuitState?.focus === 0 ? 3 : 6, 1);
    emit('portal', south, 405, 124, 24, 0, circuitState?.focus === 1 ? 3 : 6, 1);
  } else {
    for (const x of [400, 800]) emit('rail', x, 210, 3, 420, 0, 7, 1);
  }
  emit('goal', 5, 210, 10, 420, 0, 2, 1);
  emit('goal', 1195, 210, 10, 420, 0, 2, 1);
  for (let i = 0; i < 2; i++) {
    const player = players[i];
    const direction = i ? -1 : 1;
    const teamStyle = i ? 2 : 1;
    const x = circuit ? i ? 1108 : 92 : player.x;
    emit('paddle', x, player.y, 24, circuit ? 96 : 106, 0, teamStyle, 2);
    emit(i ? 'owl' : 'cat', x - direction * 35, player.y - 3.16, 61.62, 58.46, 0,
      teamStyle, 2);
  }
  const radius = circuit ? 19 : phase === 'ready' ? 28 : 15;
  emit('ball', b.x, b.y, radius * 2, radius * 2, b.spin * 180 / Math.PI,
    b.goalArmed ? 3 : 7, 3);
  return {
    board: court,
    width: 1200,
    height: 420,
    variant: circuit ? 'circuit' : solo() ? 'classic-cpu' : 'classic-two',
    phase: boardPhase
  };
}
