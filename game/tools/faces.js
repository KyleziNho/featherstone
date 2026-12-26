// UK sign faces drawn on canvas. Used by export.mjs inside headless Chrome to make each scene's sign atlas.
const RED = '#c8102e', BLUE = '#00539f', GREEN = '#00703c', YEL = '#ffd100', INK = '#111';
const FONT = '"Arial Narrow",Arial,sans-serif';

const disc = (g, w, fill, ring) => { g.fillStyle = ring || fill; g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 1, 0, 7); g.fill(); if (ring) { g.fillStyle = fill; g.beginPath(); g.arc(w / 2, w / 2, w * .385, 0, 7); g.fill(); } };
const tri = (g, w, h, up) => {
  const p = m => { g.beginPath(); const t = [[w / 2, m * 1.7], [w - m * 1.5, h - m], [m * 1.5, h - m]]; t.forEach(([x, y], i) => g[i ? 'lineTo' : 'moveTo'](x, up ? y : h - y)); g.closePath(); };
  g.lineJoin = 'round'; g.fillStyle = g.strokeStyle = RED; g.lineWidth = w * .07; p(w * .05); g.fill(); g.stroke(); g.fillStyle = '#fff'; p(w * .145); g.fill();
};
const text = (g, s, x, y, size, col, max, align = 'center', weight = 700) => { g.fillStyle = col; g.textAlign = align; g.textBaseline = 'middle'; g.font = `${weight} ${size}px ${FONT}`; g.fillText(s, x, y, max); };
const arrowHead = (g, x, y, a, s) => { g.save(); g.translate(x, y); g.rotate(a); g.beginPath(); g.moveTo(s, 0); g.lineTo(-s * .5, -s * .75); g.lineTo(-s * .5, s * .75); g.closePath(); g.fill(); g.restore(); };
const spin = (g, x, y, r, lw, s) => { g.lineWidth = lw; for (let i = 0; i < 3; i++) { const a = -Math.PI / 2 + i * 2.094; g.beginPath(); g.arc(x, y, r, a + .35, a + 1.6); g.stroke(); arrowHead(g, x + r * Math.cos(a + 1.75), y + r * Math.sin(a + 1.75), a + 1.75 + Math.PI / 2, s); } };

const FACES = {
  limit: n => [`l${n}`, 128, 128, (g, w) => { if (n >= 60) { disc(g, w, '#fff', '#999'); g.fillStyle = '#fff'; g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 4, 0, 7); g.fill(); g.save(); g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 4, 0, 7); g.clip(); g.strokeStyle = INK; g.lineWidth = w * .16; g.beginPath(); g.moveTo(w * .08, w * .92); g.lineTo(w * .92, w * .08); g.stroke(); g.restore(); } else { disc(g, w, '#fff', RED); text(g, n, w / 2, w * .54, w * .46, INK); } }],
  giveway: () => ['gw', 160, 140, (g, w, h) => { tri(g, w, h, false); text(g, 'GIVE', w / 2, h * .27, h * .19, INK); text(g, 'WAY', w / 2, h * .46, h * .19, INK); }],
  roundabout: () => ['ra', 160, 140, (g, w, h) => { tri(g, w, h, true); g.strokeStyle = g.fillStyle = INK; spin(g, w / 2, h * .64, 22, 8, 10); }],
  bend: left => ['b' + left, 160, 140, (g, w, h) => { tri(g, w, h, true); g.save(); if (!left) { g.translate(w, 0); g.scale(-1, 1); } g.strokeStyle = g.fillStyle = INK; g.lineWidth = 12; g.beginPath(); g.moveTo(w * .56, h * .86); g.lineTo(w * .56, h * .66); g.quadraticCurveTo(w * .56, h * .52, w * .46, h * .46); g.stroke(); arrowHead(g, w * .43, h * .42, -2.5, 15); g.restore(); }],
  signals: () => ['sg', 160, 140, (g, w, h) => { tri(g, w, h, true); g.fillStyle = INK; g.fillRect(w * .42, h * .36, w * .16, h * .5); ['#d22', '#fa0', '#1a4'].forEach((c, i) => { g.fillStyle = c; g.beginPath(); g.arc(w / 2, h * (.45 + i * .155), 8.5, 0, 7); g.fill(); }); }],
  mini: () => ['mini', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; spin(g, w / 2, w / 2, 34, 11, 15); }],
  keepleft: () => ['kl', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; g.lineWidth = 16; g.beginPath(); g.moveTo(w * .7, w * .3); g.lineTo(w * .42, w * .58); g.stroke(); arrowHead(g, w * .34, w * .66, Math.PI * .75, 24); }],
  turnleft: () => ['tl', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; g.lineWidth = 16; g.beginPath(); g.moveTo(w * .8, w * .5); g.lineTo(w * .4, w * .5); g.stroke(); arrowHead(g, w * .3, w * .5, Math.PI, 24); }],
  chevron: left => ['cv' + left, 320, 96, (g, w, h) => { g.fillStyle = INK; g.fillRect(0, 0, w, h); g.save(); if (!left) { g.translate(w, 0); g.scale(-1, 1); } g.fillStyle = '#fff'; for (let i = 0; i < 4; i++) { const x = 8 + i * 78; g.beginPath(); g.moveTo(x, h / 2); g.lineTo(x + 34, 6); g.lineTo(x + 66, 6); g.lineTo(x + 32, h / 2); g.lineTo(x + 66, h - 6); g.lineTo(x + 34, h - 6); g.fill(); } g.restore(); }],
  // Height limit at a low bridge: metres over feet and inches, as on the UK sign
  height: (m, ft) => ['ht' + m, 160, 160, (g, w) => { disc(g, w, '#fff', RED); g.fillStyle = INK; for (const u of [1, -1]) { g.beginPath(); g.moveTo(w / 2, w / 2 - u * w * .22); g.lineTo(w / 2 - 13, w / 2 - u * w * .34); g.lineTo(w / 2 + 13, w / 2 - u * w * .34); g.fill(); } text(g, m + 'm', w / 2, w * .41, 38, INK, 112); text(g, ft, w / 2, w * .62, 34, INK, 104); }],
  street: name => ['st' + name, 384, 64, (g, w, h) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, h); g.strokeStyle = INK; g.lineWidth = 5; g.strokeRect(4, 4, w - 8, h - 8); text(g, name.toUpperCase(), w / 2, h * .54, 36, INK, w - 30); }],
  // Map-type direction sign. arms: [{rel: radians clockwise from straight on, label, isRef, kind:'mway'|'trunk'|'other'}]
  // Drawn in a 640 x 533 space. Names sit past the arrow tips, wrapped on two lines, and never touch an arrow, the ring or another name.
  ads: (key, primary, arms, mini) => ['ads' + key, 480, 400, (g, w0) => {
    const w = 640, h = 533, bg = primary ? GREEN : '#fff', fg = primary ? '#fff' : INK; g.save(); g.scale(w0 / w, w0 / w);
    g.fillStyle = fg; rr(g, 0, 0, w, h, 24); g.fill(); g.fillStyle = bg; rr(g, 8, 8, w - 16, h - 16, 17); g.fill();
    const cx = w / 2, cy = h * .54, R = mini ? 24 : 48, T = 22, solid = []; g.strokeStyle = g.fillStyle = fg;
    const seg = (x0, y0, x1, y1, r) => { const n = Math.ceil(Math.hypot(x1 - x0, y1 - y0) / 6); for (let i = 0; i <= n; i++) solid.push([x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, r]); };
    g.lineWidth = 30; g.beginPath(); g.moveTo(cx, h - 28); g.lineTo(cx, cy + R); g.stroke(); seg(cx, h - 28, cx, cy + R, 15); solid.push([cx, cy, R + T / 2]);
    const pts = arms.filter(a => Math.abs(a.rel) < 2.9).map(a => { const s = Math.sin(a.rel), c = -Math.cos(a.rel), len = Math.min(Math.abs(s) > .01 ? 100 / Math.abs(s) : 1e9, Math.abs(c) > .01 ? 118 / Math.abs(c) : 1e9); return { a, x: cx + s * len, y: cy + c * len, s, c }; });
    for (const p of pts) { g.lineWidth = p.a.kind === 'other' ? 17 : 25; g.beginPath(); g.moveTo(cx + p.s * R, cy + p.c * R); g.lineTo(p.x, p.y); g.stroke(); arrowHead(g, p.x, p.y, Math.atan2(p.c, p.s), 22); seg(cx, cy, p.x, p.y, 12); seg(p.x - p.s * 11, p.y - p.c * 11, p.x + p.s * 22, p.y + p.c * 22, 15); }
    g.lineWidth = T; g.beginPath(); g.arc(cx, cy, R, 0, 7); g.stroke(); g.fillStyle = bg; g.beginPath(); g.arc(cx, cy, R - T / 2, 0, 7); g.fill();
    const used = [], wide = (t, z) => { g.font = `700 ${z}px ${FONT}`; return g.measureText(t).width; };
    const wrap = t => { const q = t.split(' '); let best = [t]; if (q.length > 1) { let m = 1e9; for (let i = 1; i < q.length; i++) { const two = [q.slice(0, i).join(' '), q.slice(i).join(' ')], z = Math.max(...two.map(u => wide(u, 34))); if (z < m) { m = z; best = two; } } } return best; };
    const miss = b => { let n = 0; for (const u of used) n += Math.max(0, Math.min(b[0] + b[2], u[0] + u[2]) - Math.max(b[0], u[0]) + 6) * Math.max(0, Math.min(b[1] + b[3], u[1] + u[3]) - Math.max(b[1], u[1]) + 6); for (const [x, y, r] of solid) { const d = r + 5 - Math.hypot(x - Math.max(b[0], Math.min(b[0] + b[2], x)), y - Math.max(b[1], Math.min(b[1] + b[3], y))); if (d > 0) n += d * 10; } return n; };
    for (const p of pts) {
      if (!p.a.label) continue;
      const rows = p.a.isRef ? [...(p.a.dest ? [[p.a.dest, 34, 0]] : []), [p.a.label, p.a.dest ? 42 : 52, 1]] : wrap(p.a.label).map(t => [t, 34, 0]);
      let best = null; for (const k of [1, .92, .84, .76]) { const bw = Math.min(200, Math.max(...rows.map(r => wide(r[0], r[1] * k)))) + 18, bh = rows.reduce((n, r) => n + r[1] * k * 1.02, 0) + 12; const x0 = p.x + p.s * 34 + (p.s * .5 - .5) * bw, y0 = p.y + p.c * 34 + (p.c * .5 - .5) * bh;
        for (let dx = -150; dx <= 150; dx += 6) for (let dy = -150; dy <= 150; dy += 6) { const x = x0 + dx, y = y0 + dy; if (x < 16 || y < 16 || x + bw > w - 16 || y + bh > h - 16) continue; const cost = Math.hypot(dx, dy) + (1 - k) * 260; if (best && cost >= best.cost && !best.hit) continue; const hit = miss([x, y, bw, bh]); if (!best || hit < best.hit || hit === best.hit && cost < best.cost) best = { x, y, bw, bh, k, cost, hit }; } }
      const { x, y, bw, bh, k } = best; used.push([x, y, bw, bh]); if (best.hit && typeof window !== 'undefined') (window.signHits ||= []).push(`${key}: ${p.a.label}`);
      const box = p.a.kind === 'mway' ? BLUE : primary && p.a.kind === 'other' ? '#fff' : !primary && p.a.kind === 'trunk' ? GREEN : null; if (box) { g.fillStyle = box; rr(g, x, y, bw, bh, 9); g.fill(); }
      const ink = p.a.kind === 'mway' || p.a.kind === 'trunk' ? '#fff' : INK; let ty = y + 6; for (const [t, z, ref] of rows) { ty += z * k * .51; text(g, t, x + bw / 2, ty + 2, z * k, ref && p.a.kind === 'trunk' ? YEL : ink, bw - 12); ty += z * k * .51; }
    }
    g.restore();
  }],
};
function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
