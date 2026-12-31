/* Small original in-game browser texture. No DOM, network, clock, or shared mutation. */
(() => {
  'use strict';

  const pages = Object.freeze([
    Object.freeze({ id: 'wire', title: 'Circuit Wire' }),
    Object.freeze({ id: 'atlas', title: 'Orbit Atlas' }),
    Object.freeze({ id: 'weather', title: 'Weather Deck' }),
    Object.freeze({ id: 'scores', title: 'Scoreboard' }),
  ]);
  const palette = Object.freeze({
    G01: ['#102b40', '#176d77', '#248f84', '#70f0d2', '#ffcf77'],
    G02: ['#102a3a', '#1d5967', '#327c72', '#74e2c6', '#ffcb7c'],
    G03: ['#251c3d', '#564276', '#8769a5', '#c7a5fa', '#ffc67d'],
    G04: ['#11263d', '#204966', '#397183', '#79ddd0', '#ffd16d'],
    G05: ['#3c263d', '#75414b', '#b6514c', '#ff9b65', '#ffd278'],
    G06: ['#102a3d', '#176975', '#6c5594', '#bb6a59', '#ffcf72'],
    G07: ['#251d42', '#44335f', '#665183', '#b39ade', '#ffe2a0'],
    G08: ['#3b273d', '#6b394d', '#9c4f50', '#ed8a68', '#ffd07c'],
  });
  const routes = Object.freeze([
    Object.freeze({ name: 'Lantern Loop', x: .39, y: .58, code: 'LL' }),
    Object.freeze({ name: 'Glass Current', x: .54, y: .42, code: 'GC' }),
    Object.freeze({ name: 'Moss Relay', x: .68, y: .61, code: 'MR' }),
    Object.freeze({ name: 'Sunken Gate', x: .83, y: .44, code: 'SG' }),
  ]);
  const outlooks = Object.freeze([
    Object.freeze({ name: 'Clear glow', mark: 'SUN', note: 'Bright lanes · easy visibility' }),
    Object.freeze({ name: 'Ribbon mist', mark: 'MIST', note: 'Soft edges · listen for bells' }),
    Object.freeze({ name: 'Pocket shower', mark: 'RAIN', note: 'Wet ramps · steady footing' }),
  ]);
  const headlines = Object.freeze([
    'Gate lamps wake ahead of schedule',
    'A quiet current opens the east lane',
    'Ridge crew paints a fresh shortcut',
  ]);
  const names = new Map(pages.map((p, i) => [p.id, i]));
  const frozen = value => Object.freeze(value);
  const wrap = (index, length) => (index % length + length) % length;
  const num = (value, fallback = 0) => Number.isFinite(Number(value)) ? Number(value) : fallback;
  const short = value => String(value || '').replace(/[\u0000-\u001f]/g, ' ').slice(0, 36);

  function initial() {
    return frozen({ page: pages[0].id, route: 0, pinned: -1, outlook: 0, headline: 0, spotlight: 0, revision: 0 });
  }

  function step(state, action) {
    const current = state && names.has(state.page) ? state : initial();
    const next = { ...current, revision: (current.revision | 0) + 1 };
    const pageIndex = names.get(current.page);
    if (!action || typeof action !== 'object') return frozen(next);
    if (action.type === 'page' && names.has(action.id)) next.page = action.id;
    else if (action.type === 'back') next.page = pages[wrap(pageIndex - 1, pages.length)].id;
    else if (action.type === 'next') next.page = pages[wrap(pageIndex + 1, pages.length)].id;
    else if (action.type === 'key') {
      const key = String(action.key || '').toLowerCase();
      if (key === 'arrowleft' || key === 'left' || key === 'backspace') next.page = pages[wrap(pageIndex - 1, pages.length)].id;
      else if (key === 'arrowright' || key === 'right' || key === 'enter') next.page = pages[wrap(pageIndex + 1, pages.length)].id;
      else if (key === ' ' || key === 'space' || key === ' ') return step(current, { type: 'press', x: .84, y: .94 });
    } else if (action.type === 'press') {
      const x = Math.max(0, Math.min(1, num(action.x)));
      const y = Math.max(0, Math.min(1, num(action.y)));
      if (y < .205) {
        const tabLeft = 172 / 640, tabWidth = 115 / 640;
        const tab = x < tabLeft ? 0 : Math.floor((x - tabLeft) / tabWidth);
        next.page = pages[Math.max(0, Math.min(pages.length - 1, tab))].id;
      } else if (x < .12 && y < .30) next.page = pages[wrap(pageIndex - 1, pages.length)].id;
      else if (x > .88 && y < .30) next.page = pages[wrap(pageIndex + 1, pages.length)].id;
      else if (current.page === 'wire') {
        if (y > .77 && x > .58) next.route = wrap(current.route + 1, routes.length);
        else if (x > .34 && x < .92 && y > .32 && y < .76) next.headline = wrap(current.headline + 1, headlines.length);
      } else if (current.page === 'atlas') {
        if (x > .58 && y > .77) next.pinned = current.route;
        else {
          let nearest = 0, distance = Infinity;
        routes.forEach((route, i) => {
          const d = (x - route.x) ** 2 + (y - route.y) ** 2;
          if (d < distance) { distance = d; nearest = i; }
        });
          next.route = nearest;
          next.pinned = -1;
        }
      } else if (current.page === 'weather') next.outlook = wrap(current.outlook + 1, outlooks.length);
      else if (current.page === 'scores') next.spotlight = 1 - (current.spotlight | 0);
    }
    return frozen(next);
  }

  function text(state) {
    const s = state && names.has(state.page) ? state : initial();
    const page = pages[names.get(s.page)];
    const route = routes[wrap(s.route | 0, routes.length)].name;
    if (s.page === 'atlas') return `${page.title}. ${s.pinned === s.route ? 'Pinned route:' : 'Selected route:'} ${route}. Tap a glowing station to select it, then use the gold button to pin it. Use the top tabs or Left and Right arrows to browse.`;
    if (s.page === 'weather') {
      const outlook = outlooks[wrap(s.outlook | 0, outlooks.length)];
      return `${page.title}. Forecast: ${outlook.name}. ${outlook.note}. Press the forecast card to cycle conditions. Use the top tabs or Left and Right arrows to browse.`;
    }
    if (s.page === 'scores') return `${page.title}. Spotlight is on ${s.spotlight ? 'the visiting crew' : 'the home crew'}. Press the gold spotlight button to switch teams. Use the top tabs or Left and Right arrows to browse.`;
    return `${page.title}. Headline: ${headlines[wrap(s.headline | 0, headlines.length)]}. Tap the story to turn the bulletin. Press the gold route button to choose another route. Use the top tabs or Left and Right arrows to browse.`;
  }

  function paint(ctx, width, height, state, options = {}) {
    if (!ctx || typeof ctx.fillRect !== 'function') return;
    const w = Math.max(1, num(width, 640)), h = Math.max(1, num(height, 360));
    const s = state && names.has(state.page) ? state : initial();
    const pageIndex = names.get(s.page), page = pages[pageIndex];
    const colors = palette[String(options.game || 'G08')] || palette.G08;
    const [dark, middle, ground, light, accent] = colors;
    const t = options.reduced ? 0 : num(options.time) % 100000;
    const route = routes[wrap(s.route | 0, routes.length)];
    const outlook = outlooks[wrap(s.outlook | 0, outlooks.length)];
    const stage = short(options.shot && (options.shot.title || options.shot.name || options.shot.stage || options.shot.label));
    const game = /^G0[1-8]$/.test(String(options.game)) ? String(options.game) : 'G08';
    const sx = w / 640, sy = h / 360;
    ctx.save();
    ctx.setTransform(sx, 0, 0, sy, 0, 0);
    ctx.clearRect(0, 0, 640, 360);

    const bg = ctx.createLinearGradient(0, 0, 640, 360);
    bg.addColorStop(0, dark); bg.addColorStop(.58, middle); bg.addColorStop(1, ground);
    ctx.fillStyle = bg; ctx.fillRect(0, 0, 640, 360);
    ctx.fillStyle = 'rgba(5,12,24,.36)'; ctx.fillRect(0, 0, 640, 360);
    ctx.globalAlpha = .22;
    for (let i = 0; i < 24; i++) {
      const x = (i * 83 + 17) % 640, y = (i * 47 + 13) % 360;
      ctx.fillStyle = i % 3 ? light : accent;
      ctx.beginPath(); ctx.arc(x, y, (i % 3) + 1, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;

    // Browser shell and direct UV tabs.
    ctx.fillStyle = 'rgba(7,15,27,.92)'; ctx.fillRect(0, 0, 640, 62);
    ctx.fillStyle = accent; ctx.fillRect(0, 0, 640, 3);
    ctx.font = '700 11px system-ui, sans-serif'; ctx.textBaseline = 'middle';
    ctx.fillStyle = light; ctx.fillText('◉', 14, 22);
    ctx.fillStyle = '#ffffff'; ctx.font = '700 11px system-ui, sans-serif'; ctx.fillText('WORLDSIDE', 28, 22);
    ctx.fillStyle = 'rgba(230,244,247,.56)'; ctx.font = '10px ui-monospace, monospace'; ctx.fillText('LOCAL CIRCUIT / LIVE', 104, 22);
    const tabLeft = 172, tabWidth = 115;
    pages.forEach((item, i) => {
      const x = tabLeft + i * tabWidth;
      ctx.fillStyle = i === pageIndex ? middle : 'rgba(255,255,255,.035)';
      ctx.fillRect(x, 35, tabWidth - 3, 27);
      if (i === pageIndex) { ctx.fillStyle = accent; ctx.fillRect(x, 35, tabWidth - 3, 2); }
      ctx.fillStyle = i === pageIndex ? '#fff' : 'rgba(237,246,247,.64)';
      ctx.font = `${i === pageIndex ? '700' : '500'} 10px system-ui, sans-serif`;
      ctx.fillText(item.title, x + 8, 49, tabWidth - 18);
    });
    ctx.fillStyle = 'rgba(235,245,250,.55)'; ctx.font = '10px ui-monospace, monospace'; ctx.textAlign = 'right';
    ctx.fillText('ESC / ← →', 625, 20); ctx.textAlign = 'left';

    // Main frame.
    ctx.fillStyle = 'rgba(5,13,24,.42)'; ctx.fillRect(14, 72, 612, 222);
    ctx.strokeStyle = 'rgba(230,245,248,.13)'; ctx.lineWidth = 1; ctx.strokeRect(14.5, 72.5, 611, 221);
    ctx.fillStyle = 'rgba(7,14,25,.74)'; ctx.fillRect(24, 83, 144, 198);
    ctx.fillStyle = accent; ctx.fillRect(24, 83, 3, 198);
    ctx.fillStyle = 'rgba(233,245,247,.52)'; ctx.font = '700 9px ui-monospace, monospace'; ctx.fillText('NOW TUNED TO', 38, 102);
    ctx.fillStyle = '#fff'; ctx.font = '700 21px system-ui, sans-serif'; ctx.fillText(game, 38, 129);
    ctx.fillStyle = 'rgba(238,246,247,.62)'; ctx.font = '10px system-ui, sans-serif';
    ctx.fillText(stage || 'Circuit observatory', 38, 149, 116);
    ctx.fillStyle = 'rgba(255,255,255,.09)'; ctx.fillRect(38, 165, 116, 1);
    ctx.fillStyle = 'rgba(233,245,247,.53)'; ctx.font = '9px ui-monospace, monospace'; ctx.fillText('ROUTE', 38, 184);
    ctx.fillStyle = light; ctx.font = '700 11px system-ui, sans-serif'; ctx.fillText(route.name, 38, 204, 116);
    ctx.fillStyle = 'rgba(233,245,247,.53)'; ctx.font = '9px ui-monospace, monospace'; ctx.fillText('BEACON', 38, 231);
    const blink = options.reduced ? 1 : .55 + .45 * Math.sin(t * 4);
    ctx.globalAlpha = blink; ctx.fillStyle = accent; ctx.beginPath(); ctx.arc(46, 253, 4, 0, Math.PI * 2); ctx.fill(); ctx.globalAlpha = 1;
    ctx.fillStyle = 'rgba(238,246,247,.75)'; ctx.font = '10px ui-monospace, monospace'; ctx.fillText('OPEN / SAFE', 57, 253);

    const x = 180, y = 83, cw = 435, ch = 198;
    ctx.fillStyle = 'rgba(11,22,36,.72)'; ctx.fillRect(x, y, cw, ch);
    ctx.strokeStyle = 'rgba(226,242,248,.12)'; ctx.strokeRect(x + .5, y + .5, cw - 1, ch - 1);
    ctx.fillStyle = accent; ctx.fillRect(x, y, 48, 2);
    ctx.fillStyle = 'rgba(230,242,245,.54)'; ctx.font = '700 9px ui-monospace, monospace'; ctx.fillText(`CHANNEL 0${pageIndex + 1}   /   ${String(options.game || 'G08')}`, x + 16, y + 17);
    ctx.fillStyle = '#fff'; ctx.font = '700 21px system-ui, sans-serif'; ctx.fillText(page.title, x + 16, y + 47);

    if (s.page === 'wire') drawWire(ctx, x, y, cw, ch, s, accent, light, t, options.reduced);
    else if (s.page === 'atlas') drawAtlas(ctx, x, y, cw, ch, route, accent, light, t, options.reduced, s.pinned === s.route);
    else if (s.page === 'weather') drawWeather(ctx, x, y, cw, ch, outlook, accent, light, t, options.reduced);
    else drawScores(ctx, x, y, cw, ch, s, accent, light, t, options.reduced);

    // Footer CTA stays legible and marks the hit region for direct UV input.
    ctx.fillStyle = 'rgba(4,11,20,.93)'; ctx.fillRect(0, 302, 640, 58);
    ctx.fillStyle = 'rgba(238,247,249,.52)'; ctx.font = '700 9px ui-monospace, monospace'; ctx.fillText('YOUR MOVE', 18, 320);
    const cta = s.page === 'wire' ? 'CHOOSE ROUTE' : s.page === 'atlas' ? (s.pinned === s.route ? 'ROUTE PINNED' : `PIN ${route.code}`) : s.page === 'weather' ? 'CYCLE FORECAST' : 'SWITCH SPOTLIGHT';
    ctx.fillStyle = accent; rounded(ctx, 446, 311, 174, 37, 8); ctx.fill();
    ctx.fillStyle = '#101723'; ctx.font = '800 11px system-ui, sans-serif'; ctx.textAlign = 'center'; ctx.fillText(cta, 533, 330); ctx.textAlign = 'left';
    ctx.fillStyle = 'rgba(238,247,249,.75)'; ctx.font = '10px system-ui, sans-serif';
    const instruction = s.page === 'wire' ? 'Tap a story to rotate the desk · tap the gold button to set your route' : s.page === 'atlas' ? 'Tap any glowing station to pin the next leg' : s.page === 'weather' ? 'Tap the forecast to turn the sky' : 'Tap the spotlight to trade the home advantage';
    ctx.fillText(instruction, 18, 345, 410);
    ctx.restore();
  }

  function rounded(ctx, x, y, w, h, r) {
    ctx.beginPath(); ctx.roundRect(x, y, w, h, r);
  }
  function drawWire(ctx, x, y, w, h, s, accent, light, t, reduced) {
    const title = headlines[wrap(s.headline | 0, headlines.length)];
    ctx.fillStyle = 'rgba(235,244,248,.64)'; ctx.font = '10px system-ui, sans-serif'; ctx.fillText('FIELD NOTE   ·   02 MIN READ', x + 17, y + 67);
    ctx.fillStyle = light; ctx.font = '700 15px system-ui, sans-serif'; ctx.fillText(title, x + 17, y + 94, 396);
    ctx.fillStyle = 'rgba(235,244,248,.73)'; ctx.font = '11px system-ui, sans-serif';
    ctx.fillText('Runners report a clean signal across the harbor. Three lantern marks', x + 17, y + 118, 395);
    ctx.fillText('are live; the east lane is open for a careful first crossing.', x + 17, y + 135, 395);
    const p = reduced ? .5 : .5 + .5 * Math.sin(t * 2.2);
    ctx.fillStyle = 'rgba(255,255,255,.09)'; ctx.fillRect(x + 17, y + 157, 394, 7);
    ctx.fillStyle = accent; ctx.fillRect(x + 17, y + 157, 394 * p, 7);
    ctx.fillStyle = 'rgba(238,247,249,.5)'; ctx.font = '9px ui-monospace, monospace'; ctx.fillText('SIGNAL STRENGTH', x + 17, y + 179);
    ctx.fillStyle = '#fff'; ctx.textAlign = 'right'; ctx.fillText(`${Math.round(68 + 29 * p)}%`, x + 411, y + 179); ctx.textAlign = 'left';
  }
  function drawAtlas(ctx, x, y, w, h, selected, accent, light, t, reduced, pinned) {
    ctx.save(); ctx.beginPath(); ctx.rect(x + 10, y + 63, w - 20, h - 72); ctx.clip();
    ctx.strokeStyle = 'rgba(225,238,243,.08)'; ctx.lineWidth = 1;
    for (let gx = x + 18; gx < x + w; gx += 28) { ctx.beginPath(); ctx.moveTo(gx, y + 62); ctx.lineTo(gx, y + h); ctx.stroke(); }
    for (let gy = y + 66; gy < y + h; gy += 24) { ctx.beginPath(); ctx.moveTo(x + 10, gy); ctx.lineTo(x + w - 10, gy); ctx.stroke(); }
    ctx.strokeStyle = 'rgba(220,238,245,.28)'; ctx.lineWidth = 2; ctx.setLineDash([5, 5]);
    ctx.beginPath(); ctx.moveTo(x + 60, y + 130); ctx.bezierCurveTo(x + 120, y + 74, x + 185, y + 153, x + 246, y + 113); ctx.bezierCurveTo(x + 304, y + 78, x + 340, y + 133, x + 390, y + 92); ctx.stroke(); ctx.setLineDash([]);
    const points = routes.map(r => ({ x: x + r.x * 430, y: y + 65 + r.y * 165 }));
    points.forEach((p, i) => {
      const selectedHere = routes[i].name === selected.name;
      ctx.fillStyle = selectedHere ? accent : 'rgba(208,231,240,.62)';
      ctx.beginPath(); ctx.arc(p.x, p.y, selectedHere ? 7 : 4, 0, Math.PI * 2); ctx.fill();
      if (selectedHere) { ctx.strokeStyle = accent; ctx.globalAlpha = reduced ? .55 : .28 + .18 * Math.sin(t * 3); ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(p.x, p.y, 12, 0, Math.PI * 2); ctx.stroke(); ctx.globalAlpha = 1; }
      ctx.fillStyle = light; ctx.font = '700 9px ui-monospace, monospace'; ctx.fillText(routes[i].code, p.x + 9, p.y - 7);
    });
    ctx.fillStyle = 'rgba(235,244,248,.72)'; ctx.font = '10px system-ui, sans-serif'; ctx.fillText(`${pinned ? 'PINNED' : 'SELECTED'} · ${selected.name}`, x + 18, y + 183);
    ctx.restore();
  }
  function drawWeather(ctx, x, y, w, h, outlook, accent, light, t, reduced) {
    ctx.fillStyle = 'rgba(236,245,247,.68)'; ctx.font = '10px system-ui, sans-serif'; ctx.fillText('HARBOR LANE FORECAST', x + 17, y + 69);
    const cx = x + 88, cy = y + 131;
    ctx.strokeStyle = 'rgba(235,246,248,.16)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(cx, cy, 43, 0, Math.PI * 2); ctx.stroke();
    ctx.fillStyle = accent; ctx.globalAlpha = reduced ? .8 : .68 + .23 * Math.sin(t * 2.4); ctx.beginPath(); ctx.arc(cx, cy, 31, 0, Math.PI * 2); ctx.fill(); ctx.globalAlpha = 1;
    ctx.fillStyle = '#101723'; ctx.font = '800 10px ui-monospace, monospace'; ctx.textAlign = 'center'; ctx.fillText(outlook.mark, cx, cy + 3); ctx.textAlign = 'left';
    ctx.fillStyle = '#fff'; ctx.font = '700 16px system-ui, sans-serif'; ctx.fillText(outlook.name, x + 151, y + 111);
    ctx.fillStyle = 'rgba(235,244,248,.75)'; ctx.font = '11px system-ui, sans-serif'; ctx.fillText(outlook.note, x + 151, y + 133, 254);
    ctx.fillStyle = light; ctx.font = '700 10px ui-monospace, monospace'; ctx.fillText('NEXT UPDATE  ·  04:12', x + 151, y + 160);
    for (let i = 0; i < 5; i++) {
      const yy = y + 176 + i * 3, alpha = reduced ? .16 : .1 + .15 * Math.max(0, Math.sin(t * 1.4 + i));
      ctx.fillStyle = `rgba(238,247,249,${alpha})`; ctx.fillRect(x + 151 + i * 48, yy, 34, 2);
    }
  }
  function drawScores(ctx, x, y, w, h, s, accent, light, t, reduced) {
    const names = ['HOME CREW', 'VISITING CREW'], lead = s.spotlight ? 1 : 0, values = lead ? [4, 7] : [7, 4];
    ctx.fillStyle = 'rgba(236,245,247,.65)'; ctx.font = '10px system-ui, sans-serif'; ctx.fillText('HARBOR CUP  ·  ROUND 03', x + 17, y + 68);
    for (let i = 0; i < 2; i++) {
      const yy = y + 84 + i * 43, active = i === lead;
      ctx.fillStyle = active ? 'rgba(255,255,255,.09)' : 'rgba(255,255,255,.025)'; ctx.fillRect(x + 17, yy, 395, 34);
      ctx.fillStyle = active ? accent : 'rgba(237,245,247,.22)'; ctx.fillRect(x + 17, yy, 3, 34);
      ctx.fillStyle = active ? '#fff' : 'rgba(237,245,247,.72)'; ctx.font = '700 11px system-ui, sans-serif'; ctx.fillText(names[i], x + 30, yy + 17);
      ctx.fillStyle = active ? light : 'rgba(237,245,247,.68)'; ctx.font = '700 18px ui-monospace, monospace'; ctx.textAlign = 'right'; ctx.fillText(String(values[i]), x + 400, yy + 18); ctx.textAlign = 'left';
    }
    const wave = reduced ? .5 : .5 + .5 * Math.sin(t * 3);
    ctx.fillStyle = 'rgba(255,255,255,.1)'; ctx.fillRect(x + 17, y + 176, 395, 5);
    ctx.fillStyle = accent; ctx.fillRect(x + 17, y + 176, 395 * (.48 + wave * .18), 5);
    ctx.fillStyle = 'rgba(237,245,247,.58)'; ctx.font = '9px ui-monospace, monospace'; ctx.fillText(`${names[lead]} IN THE SPOTLIGHT`, x + 17, y + 190);
  }

  Object.defineProperty(globalThis, 'WCChannels', {
    value: Object.freeze({ pages, initial, step, paint, text }),
    enumerable: false,
    configurable: false,
    writable: false,
  });
})();
