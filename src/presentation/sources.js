/* Reusable in-child game canvas / telemetry source textures. */
((root) => {
  'use strict';

  const MODES = Object.freeze({
    G01: { id: 'portal-arcade', title: 'Portal Arcade', canvas: '#game' },
    G02: { id: 'zoo-shift', title: 'Zoo Shift' },
    G03: { id: 'game-mutation', title: 'Game Mutation', canvas: '#scene canvas' },
    G04: { id: 'camera-tag', title: 'Camera Tag', canvas: '#world' },
    G05: { id: 'world-anarchy', title: 'World Anarchy', canvas: '#arena' },
    G06: { id: 'windowball', title: 'Windowball', canvas: '#court' },
    G07: { id: 'perspective-break', title: 'Perspective Break', canvas: '#world' },
    G08: { id: 'director-cut', title: 'Director’s Cut' },
  });
  const LOOKUP = Object.freeze(Object.fromEntries(Object.values(MODES).map(mode => [mode.id, mode])));
  const LOOKUP_CODE = Object.freeze(Object.fromEntries(Object.entries(MODES).map(([code, mode]) => [code, mode])));
  const POSES = new Set(['idle', 'wave', 'reach', 'present', 'celebrate', 'think', 'mimic']);
  const EMOTIONS = new Set(['curious', 'focused', 'concerned', 'delighted', 'happy']);
  const CAPTIONS = Object.freeze({
    ready: 'READY', action: 'ACTION', progress: 'IN PROGRESS', success: 'SUCCESS',
    miss: 'MISSED', waiting: 'WAITING', paused: 'PAUSED', complete: 'COMPLETE',
  });
  const ACTIONS = Object.freeze({
    Space: 'SPACE · ACT', Enter: 'ENTER · CONFIRM', Escape: 'ESC · BACK',
    ArrowUp: 'UP', ArrowDown: 'DOWN', ArrowLeft: 'LEFT', ArrowRight: 'RIGHT',
    KeyW: 'W · UP', KeyA: 'A · LEFT', KeyS: 'S · DOWN', KeyD: 'D · RIGHT',
    KeyI: 'I · UP', KeyJ: 'J · LEFT', KeyK: 'K · SNAP', KeyL: 'L · RIGHT',
    KeyQ: 'Q · ACTION', KeyE: 'E · ACTION', KeyR: 'R · RESTART', KeyF: 'F · FOCUS',
    KeyZ: 'Z · UNDO', KeyX: 'X · ACTION', Digit1: '1', Digit2: '2', Digit3: '3', Digit4: '4',
  });
  const CODES = new Set(Object.keys(ACTIONS));
  const ACTION_TYPES = Object.freeze({ keydown: 'PRESS', keyup: 'RELEASE', move: 'MOVE', down: 'PRESS', up: 'RELEASE',
    click: 'CLICK', choose: 'CHOOSE', vote: 'VOTE', restart: 'RESTART', return: 'RETURN' });
  const clamp = (n, low, high) => Math.max(low, Math.min(high, n));
  const finite = value => typeof value === 'number' && Number.isFinite(value);
  const safeTime = value => finite(value) ? clamp(value, 0, 86400) : 0;
  const rr = (ctx, x, y, width, height, radius) => {
    const r = Math.min(radius, width / 2, height / 2);
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + width, y, x + width, y + height, r);
    ctx.arcTo(x + width, y + height, x, y + height, r);
    ctx.arcTo(x, y + height, x, y, r);
    ctx.arcTo(x, y, x + width, y, r);
    ctx.closePath();
  };

  function modeFor(modeId) {
    if (typeof modeId !== 'string') return null;
    if (Object.hasOwn(LOOKUP, modeId)) return LOOKUP[modeId];
    if (Object.hasOwn(LOOKUP_CODE, modeId)) return LOOKUP_CODE[modeId];
    return null;
  }

  function actionLabel(shot) {
    const action = shot && typeof shot === 'object' ? shot.action : null;
    if (!action || typeof action !== 'object') return 'NO INPUT';
    const code = CODES.has(action.code) ? ACTIONS[action.code] : '';
    const type = typeof action.type === 'string' && Object.hasOwn(ACTION_TYPES, action.type) ? ACTION_TYPES[action.type] : '';
    return code ? (type ? type + ' · ' : '') + code : type || 'INPUT';
  }

  function cleanShot(shot) {
    const input = shot && typeof shot === 'object' ? shot : {};
    const pose = POSES.has(input.pose) ? input.pose : 'idle';
    const emotion = EMOTIONS.has(input.emotion) ? input.emotion : 'curious';
    const caption = typeof input.caption === 'string' && Object.hasOwn(CAPTIONS, input.caption) ? CAPTIONS[input.caption] : 'READY';
    const tick = Number.isSafeInteger(input.tick) && input.tick >= 0 ? Math.min(input.tick, 0xffffffff) : 0;
    const rawPoint = Array.isArray(input.playPoint) && input.playPoint.length === 2 && input.playPoint.every(finite)
      ? [clamp(input.playPoint[0], 0, 1), clamp(input.playPoint[1], 0, 1)] : null;
    return { pose, emotion, caption, tick, point: rawPoint, action: actionLabel(input) };
  }

  function findCanvas(doc, mode) {
    if (!mode || !mode.canvas) return null;
    let node;
    try { node = doc.querySelector(mode.canvas); } catch (_) { return null; }
    if (!node || node.tagName !== 'CANVAS' || !node.isConnected || node.width < 1 || node.height < 1) return null;
    const view = doc.defaultView;
    if (view && view.getComputedStyle) {
      const style = view.getComputedStyle(node);
      if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) === 0) return null;
    }
    const rect = node.getBoundingClientRect();
    if (!rect || rect.width < 1 || rect.height < 1) return null;
    return node;
  }

  function drawBackdrop(ctx) {
    const gradient = ctx.createLinearGradient(0, 0, 640, 360);
    gradient.addColorStop(0, '#11172e');
    gradient.addColorStop(.55, '#171a3c');
    gradient.addColorStop(1, '#10142b');
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, 640, 360);
    ctx.strokeStyle = 'rgba(149,177,222,.055)';
    ctx.lineWidth = 1;
    for (let x = 24; x < 640; x += 32) {
      ctx.beginPath(); ctx.moveTo(x, 34); ctx.lineTo(x, 360); ctx.stroke();
    }
    for (let y = 48; y < 360; y += 32) {
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(640, y); ctx.stroke();
    }
  }

  function drawHeader(ctx, title, marker) {
    rr(ctx, 15, 12, 610, 31, 9);
    ctx.fillStyle = 'rgba(8,12,28,.84)'; ctx.fill();
    ctx.font = '700 12px system-ui, sans-serif';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = '#f4f5ff'; ctx.textAlign = 'left';
    ctx.fillText(title.toUpperCase(), 28, 27.5, 360);
    ctx.textAlign = 'right'; ctx.fillStyle = marker === 'LIVE GAME CANVAS' ? '#70ead1' : '#ffc978';
    ctx.fillText(marker, 612, 27.5, 210);
  }

  function drawFooter(ctx, action, caption, tick) {
    rr(ctx, 15, 325, 610, 23, 7);
    ctx.fillStyle = 'rgba(8,12,28,.88)'; ctx.fill();
    ctx.textBaseline = 'middle'; ctx.textAlign = 'left';
    ctx.font = '600 10px system-ui, sans-serif'; ctx.fillStyle = '#c9d4ed';
    ctx.fillText(caption + '  ·  TICK ' + tick, 27, 336.5, 235);
    ctx.textAlign = 'right'; ctx.fillStyle = '#ffe2a1';
    ctx.fillText(action, 612, 336.5, 340);
  }

  function drawGame(ctx, canvas, title, shot) {
    drawBackdrop(ctx);
    drawHeader(ctx, title, 'LIVE GAME CANVAS');
    rr(ctx, 13, 45, 614, 276, 12);
    ctx.fillStyle = '#090d1d'; ctx.fill();
    const sw = canvas.width, sh = canvas.height;
    const scale = Math.min(606 / sw, 268 / sh);
    const width = Math.max(1, sw * scale), height = Math.max(1, sh * scale);
    const x = (640 - width) / 2, y = 49 + (268 - height) / 2;
    ctx.save();
    rr(ctx, 15, 47, 610, 272, 9); ctx.clip();
    ctx.drawImage(canvas, x, y, width, height);
    ctx.restore();
    ctx.strokeStyle = 'rgba(203,220,255,.28)'; ctx.lineWidth = 1;
    rr(ctx, x, y, width, height, 5); ctx.stroke();
    drawFooter(ctx, shot.action, shot.caption, shot.tick);
  }

  function actorTint(mode, emotion) {
    if (emotion === 'concerned') return ['#ffad9b', '#ff796e'];
    if (emotion === 'delighted' || emotion === 'happy') return ['#fff0b0', '#7ee8c9'];
    const palette = {
      'zoo-shift': ['#f6c477', '#75dac2'],
      'director-cut': ['#a8a2fa', '#fc9d78'],
      'portal-arcade': ['#78e3d2', '#f6cd70'],
    };
    return palette[mode ? mode.id : ''] || ['#9ed8ff', '#a7a3ef'];
  }

  function poseLabel(pose) {
    return ({ idle: 'AT REST', wave: 'WAVE', reach: 'REACH', present: 'PRESENT',
      celebrate: 'CELEBRATE', think: 'THINK', mimic: 'MIMIC' })[pose] || 'AT REST';
  }

  function drawDiagram(ctx, mode, shot, time, reduced, missingSurface) {
    drawBackdrop(ctx);
    drawHeader(ctx, mode ? mode.title : 'World Circuit', 'TELEMETRY COMPANION');
    const phase = reduced ? 0 : (time % 8) / 8;
    const centerX = 320, centerY = 184;
    const [first, second] = actorTint(mode, shot.emotion);
    const pulse = reduced ? 0 : (Math.sin(time * Math.PI * 2 * .7) + 1) / 2;
    const orbit = shot.point ? [(shot.point[0] - .5) * 180, (shot.point[1] - .5) * 68] : [Math.cos(phase * Math.PI * 2) * 105, Math.sin(phase * Math.PI * 2) * 42];
    const progress = clamp((shot.tick % 1200) / 1200, 0, 1);
    rr(ctx, 20, 52, 600, 230, 17);
    const panel = ctx.createLinearGradient(20, 52, 620, 282);
    panel.addColorStop(0, '#20254a'); panel.addColorStop(1, '#11182f');
    ctx.fillStyle = panel; ctx.fill();
    ctx.strokeStyle = 'rgba(148,181,236,.25)'; ctx.lineWidth = 1; ctx.stroke();
    ctx.strokeStyle = 'rgba(141,178,237,.14)';
    for (let i = 0; i < 3; i++) {
      ctx.beginPath(); ctx.ellipse(centerX, centerY, 72 + i * 57, 26 + i * 20, -.08, 0, Math.PI * 2); ctx.stroke();
    }
    const px = centerX + orbit[0], py = centerY + orbit[1];
    const glow = ctx.createRadialGradient(px, py, 2, px, py, 52 + pulse * 9);
    glow.addColorStop(0, first + 'bb'); glow.addColorStop(1, first + '00');
    ctx.fillStyle = glow; ctx.beginPath(); ctx.arc(px, py, 54 + pulse * 9, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = first; ctx.beginPath(); ctx.arc(px, py, 13, 0, Math.PI * 2); ctx.fill();
    ctx.strokeStyle = '#e4f3ff'; ctx.lineWidth = 2; ctx.stroke();
    ctx.fillStyle = second; ctx.beginPath(); ctx.arc(centerX - orbit[0] * .55, centerY - orbit[1] * .65, 7 + pulse * 1.5, 0, Math.PI * 2); ctx.fill();
    ctx.fillStyle = 'rgba(229,237,255,.9)'; ctx.font = '600 10px system-ui, sans-serif';
    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    ctx.fillText(poseLabel(shot.pose), px, py + 20, 110);
    rr(ctx, 39, 246, 562, 6, 3); ctx.fillStyle = 'rgba(208,222,255,.14)'; ctx.fill();
    rr(ctx, 39, 246, 562 * progress, 6, 3); ctx.fillStyle = '#6cdbd0'; ctx.fill();
    ctx.fillStyle = '#c8d5ef'; ctx.font = '600 10px system-ui, sans-serif'; ctx.textAlign = 'left';
    ctx.fillText('PUBLIC SCENE TICK', 39, 258);
    ctx.textAlign = 'right'; ctx.fillText(String(shot.tick), 601, 258);
    drawFooter(ctx, shot.action, missingSurface ? 'SURFACE UNAVAILABLE · DIAGRAM' : shot.caption, shot.tick);
  }

  function mount({ game, modeId } = {}) {
    const mode = modeFor(modeId) || modeFor(game);
    const doc = root && root.document;
    if (!doc || typeof doc.createElement !== 'function') return null;
    const texture = doc.createElement('canvas');
    texture.width = 640; texture.height = 360;
    let context;
    try { context = texture.getContext('2d', { alpha: false }); } catch (_) { context = null; }
    if (!context) return null;
    let version = 0, count = 0, gameCount = 0, diagramCount = 0, missingCount = 0, destroyed = false;
    const api = {
      sample(shot, options = {}) {
        if (destroyed) return null;
        const safe = cleanShot(shot);
        const time = safeTime(options && options.time);
        const reduced = !!(options && options.reduced);
        const canvas = findCanvas(doc, mode);
        let kind = 'diagram';
        if (canvas) {
          try {
            drawGame(context, canvas, mode.title, safe);
            kind = 'game';
          } catch (_) {
            drawDiagram(context, mode, safe, time, reduced, true);
            missingCount++;
          }
        } else {
          drawDiagram(context, mode, safe, time, reduced, !!(mode && mode.canvas));
          missingCount++;
        }
        count++;
        if (kind === 'game') gameCount++; else diagramCount++;
        version = version < Number.MAX_SAFE_INTEGER ? version + 1 : 1;
        return { source: texture, kind, label: (mode ? mode.title : 'World Circuit') + (kind === 'game' ? ' · live canvas' : ' · telemetry'), version };
      },
      stats() {
        return Object.freeze({ samples: count, game: gameCount, diagram: diagramCount,
          unavailableSurface: missingCount, version, destroyed });
      },
      destroy() {
        if (destroyed) return;
        destroyed = true;
        context = null;
        texture.width = 0;
        texture.height = 0;
      },
    };
    return Object.freeze(api);
  }

  Object.defineProperty(root, 'WCSource', { value: Object.freeze({ mount }), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this);
