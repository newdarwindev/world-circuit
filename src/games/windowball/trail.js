/* Optional visual-only court trail. The host owns its earned/selected gate. */
(() => {
  'use strict';
  const COLORS = ['#70f9d6', '#ffe277', '#c69aff'];
  const LIMIT = 9;
  const spark = (c, x, y, r, color, outline = false) => {
    c.beginPath();
    c.moveTo(x, y - r);
    c.lineTo(x + r * .24, y - r * .24);
    c.lineTo(x + r, y);
    c.lineTo(x + r * .24, y + r * .24);
    c.lineTo(x, y + r);
    c.lineTo(x - r * .24, y + r * .24);
    c.lineTo(x - r, y);
    c.lineTo(x - r * .24, y - r * .24);
    c.closePath();
    if (outline) {
      c.strokeStyle = color;
      c.stroke();
    } else {
      c.fillStyle = color;
      c.fill();
    }
  };
  const api = {
    create() {
      return { enabled: false, points: [], serial: 0 };
    },
    reset(state) {
      if (state && Array.isArray(state.points)) {
        state.points.length = 0;
        state.serial = 0;
      }
      return state;
    },
    draw(context, x, y, reducedMotion, state) {
      if (!context || !state || !state.enabled || !Number.isFinite(x) || !Number.isFinite(y)) return;
      context.save();
      if (reducedMotion) {
        state.points.length = 0;
        context.lineWidth = 2;
        spark(context, x, y, 25, COLORS[0], true);
        context.restore();
        return;
      }
      const points = state.points;
      const last = points[points.length - 1];
      if (!last || Math.hypot(x - last.x, y - last.y) >= 1.2) {
        points.push({ x, y, colorIndex: state.serial % COLORS.length });
        state.serial = (state.serial + 1) % COLORS.length;
        if (points.length > LIMIT) points.splice(0, points.length - LIMIT);
      }
      for (let i = 0; i < points.length; i++) {
        const point = points[i];
        const age = points.length - 1 - i;
        context.globalAlpha = .18 + .62 * (1 - age / Math.max(1, LIMIT));
        context.fillStyle = COLORS[point.colorIndex];
        spark(context, point.x, point.y, 3 + (LIMIT - age) * .48, context.fillStyle);
      }
      context.globalAlpha = 1;
      context.restore();
    }
  };
  globalThis.WCTrail = Object.freeze(api);
})();
