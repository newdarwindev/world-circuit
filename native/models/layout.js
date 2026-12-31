// A hidden iframe may first report zero width. Notify the game's own
// resize handler once the board is laid out, including after a hub visit.
// Neither the read-only observer nor the presenter updates gameplay state.
(() => {
  const surface = document.getElementById('arena');
  if (!surface || typeof ResizeObserver === 'undefined') return;
  let width = 0;
  const resize = new ResizeObserver(() => {
    const measured = surface.clientWidth;
    if (measured === width || measured < 4) return;
    width = measured;
    window.dispatchEvent(new Event('resize'));
  });
  resize.observe(surface);
  window.addEventListener('pagehide', () => resize.disconnect(), {once: true});
})();
