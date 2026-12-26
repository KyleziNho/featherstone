// UK sign faces. Used by export.mjs inside headless Chrome to make each scene's sign atlas.
// Official: the gov.uk pictures in signs/ (PICS) and the official Transport alphabet (TRANSPORT). Numbers below are TSRGD diagram numbers.
// Direction signs have no ready picture. They follow Traffic Signs Manual Chapter 7; every length there is in stroke widths (sw).
// Crown copyright, Open Government Licence v3.0. The wording on direction signs comes from the map, not from the real signs.
const BLUE = '#0079c1', GREEN = '#00703c', YEL = '#ffd200', INK = '#000';
const PIC = n => (g, w, h) => { const i = PICS[n], k = Math.min(w / i.width, h / i.height) * .985; g.imageSmoothingQuality = 'high'; g.drawImage(i, (w - i.width * k) / 2, (h - i.height * k) / 2, i.width * k, i.height * k); };
// ---------- the Transport alphabet: 'm' medium for light letters, 'h' heavy for black ones ----------
const PULL = { m: { T: .44, V: .68, Y: .48 }, h: { T: .48, V: .52, Y: .4 } }, WIDE = { m: 7.56, h: 8 };
const tiles = (s, f) => { const o = []; let x = 0; [...s.replace(/'/g, '’')].forEach((c, i, L) => { const t = TRANSPORT[f][c], n = L[i + 1] || ''; if (!t) { x += 2.5; return; } if (/\d/.test(c) && /[A-Z]/.test(L[i - 1] || '')) x += 1; o.push([t, x]); x += c === 'W' && /[TVXYZ]/.test(n) ? WIDE[f] : t[0]; if (/[aegoru]/.test(n)) x -= PULL[f][c] || 0; }); return { o, w: x }; };
const wide = (s, f) => tiles(s, f).w;
const word = (g, s, x, y, sw, f, col) => { const t = tiles(s, f); g.fillStyle = col; g.beginPath(); for (const [[, P], dx] of t.o) for (const p of P) { for (let i = 0; i < p.length; i += 2) g[i ? 'lineTo' : 'moveTo'](x + (dx + p[i]) * sw, y + p[i + 1] * sw); g.closePath(); } g.fill('evenodd'); return t.w * sw; };

const FACES = {
  limit: n => [`l${n}`, 128, 128, (g, w, h) => { if (n >= 60) return PIC('671')(g, w, h); if (PICS['670V' + n]) return PIC('670V' + n)(g, w, h); PIC('670')(g, w, h); const sw = w * .0675; word(g, String(n), w / 2 - wide(String(n), 'h') * sw / 2, h / 2 - 3.2 * sw, sw, 'h', INK); }],
  giveway: () => ['gw', 160, 140, PIC('602')],
  roundabout: () => ['ra', 160, 140, PIC('510')],
  bend: left => ['b' + left, 160, 140, PIC(left ? '512L' : '512')],
  signals: () => ['sg', 160, 140, PIC('543')],
  mini: () => ['mini', 128, 128, PIC('611.1')],
  keepleft: () => ['kl', 128, 128, PIC('610')],
  turnleft: () => ['tl', 128, 128, PIC('606')],
  // 515: three modules, each 1.485 times as long as the board is high. The cell is taller than that, so the bottom stays clear and shows the posts.
  chevron: left => ['cv' + left, 320, 96, (g, w, h) => { const H = w / 4.455, y = 0; g.save(); if (!left) { g.translate(w, 0); g.scale(-1, 1); } g.fillStyle = INK; g.fillRect(0, y, w, H); g.fillStyle = '#fff'; for (let i = 0; i < 3; i++) { const x = i * 1.485 * H; g.beginPath(); [[0, .5], [.5, 0], [.9933, 0], [.4967, .5], [.9933, 1], [.5, 1]].forEach(([a, b], j) => g[j ? 'lineTo' : 'moveTo'](x + a * H, y + b * H)); g.fill(); } g.restore(); }],
  // 629.2A: the plate is official, the number is ours, in the official alphabet and places
  height: (m, ft) => ['ht' + m, 160, 160, (g, w, h) => { PIC('629.2A')(g, w, h); const [a, b] = m.split('.'), big = w * .0325, sw = w * .0263; const W1 = wide(a, 'h') * big + wide('.' + b, 'h') * sw + (1.2 + wide('m', 'h')) * sw; let x = w * .505 - W1 / 2; const base = h * .452; x += word(g, a, x, base - 6 * big, big, 'h', INK); x += word(g, '.' + b, x, base - 6 * sw, sw, 'h', INK) + 1.2 * sw; word(g, 'm', x, base - 6 * sw, sw, 'h', INK);
    const [f, i] = ft.split(/['"]/), t = [f, '′', i, '″'], sq = [0, 0, 0, 0], W2 = t.reduce((n, c, k) => n + wide(c, 'h') + sq[k], 0); x = w * .505 - W2 * sw / 2; t.forEach((c, k) => { x += sq[k] * sw; x += word(g, c, x, h * .718 - 6 * sw, sw, 'h', INK); }); }],
  // Street name plates are the council's, not a TSRGD sign: there is no official picture. A plain plate.
  street: name => ['st' + name, 384, 64, (g, w, h) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, h); g.strokeStyle = INK; g.lineWidth = 5; g.strokeRect(4, 4, w - 8, h - 8); const s = name.toUpperCase(), n = wide(s, 'h'), sw = Math.min(6.2, (w - 34) / n); word(g, s, w / 2 - n * sw / 2, h / 2 - 3.2 * sw, sw, 'h', INK); }],
  // Map-type direction sign. arms: [{rel: radians clockwise from straight on, label, isRef, dest, kind:'mway'|'trunk'|'other'}]
  ads: (key, primary, arms, mini) => ['ads' + key, 480, 400, (g, W, H) => { const L = adsLayout(primary, arms, mini, W, H); if (L.hits.length && typeof window !== 'undefined') (window.signHits ||= []).push(...L.hits.map(t => `${key}: ${t}`)); adsDraw(g, L, primary, W, H); }],
};
// Chapter 7: ring 12 outside and 7 inside with a cut-out (mini: 5.5/2.5 or 4.5/2, no cut-out), arms 6 wide for motorway or primary and 4 for others,
// exits at least 12 long, approach at least 8.5 and 1.5 above the border. Names stay 2.5 clear of the ring, 4 of the approach, 2.5 of arms, 1.5 of tips.
// The largest lettering that fits is used, so signs with long names get smaller letters, as our plate has a fixed size.
function adsLayout(primary, arms, mini, W, H) {
  const list = arms.filter(a => Math.abs(a.rel) < 2.9), wa = a => a.kind === 'other' ? 4 : 6, app = primary ? 6 : 4, big = primary || list.some(a => wa(a) === 6), R = mini ? big ? 5.5 : 4.5 : 12, r = mini ? big ? 2.5 : 2 : 7; let fall = null;
  const lines = a => { const q = (a.label || '').split(' '), o = []; if (a.isRef) { const d = a.dest ? wrap2(a.dest) : [[]]; if (a.dest) o.push([[a.dest, 0], [a.label, 1]]); for (const x of a.dest ? d : []) o.push([...x.map(t => [t, 0]), [a.label, 1]]); if (!a.dest) o.push([[a.label, 1]]); } else { for (const x of wrap2(a.label)) o.push([...(a.dest ? [[a.dest, 0]] : []), ...x.map(t => [t, 0])]); } return o; };
  for (let u = 5.6; u >= 2; u -= .2) { let pick = null; for (const fx of [.5, .42, .58, .34, .66]) for (const lift of [0, .3, .6, .9]) for (const turn of [1, -1]) {
    const w = W / u, h = H / u, cx = w * fx, low = h - 3 - 8.5 - R, high = 4 + R + 12; if (high > low || cx < R + 16 || w - cx < R + 16) continue; const cy = low + (high - low) * lift;
    const A = list.map(a => { const s = Math.sin(a.rel), c = -Math.cos(a.rel); let len = a.label ? (u < 3.6 ? 18 : 12) : wa(a); if (a.label && Math.abs(s) > .75) len = Math.max(12, Math.min(26, (s > 0 ? w - cx : cx) * .62 / Math.abs(s) - R)); return { a, s, c, w: wa(a), tip: [cx + s * (R + len), cy + c * (R + len)] }; });
    if (A.some(q => q.tip[0] < 3.5 || q.tip[0] > w - 3.5 || q.tip[1] < 3.5 || q.tip[1] > h - 3.5)) continue;
    const done = [], hits = []; let cost = 0; const caps = [[cx, cy, cx, cy, R + 2.5], [cx, cy, cx, h - 3, app / 2 + 4], ...A.map(q => [cx, cy, q.tip[0] - q.s * q.w / 2, q.tip[1] - q.c * q.w / 2, q.w / 2 + 2])];
    for (const q of [...A].filter(q => q.a.label).sort((x, y) => turn * (Math.abs(y.a.rel) - Math.abs(x.a.rel)))) { let best = null; const col = q.a.kind === 'mway' ? BLUE : primary && q.a.kind === 'other' ? '#fff' : !primary && q.a.kind === 'trunk' ? GREEN : null, f = (col || (primary ? GREEN : '#fff')) === '#fff' ? 'h' : 'm', px = col ? 2 : 0;
      for (const rows of lines(q.a)) { const tw = Math.max(...rows.map(t => wide(t[0], f))), bw = tw + 2 * px, bh = rows.length * 8 + (col ? 2.8 : 0); if (bw > w - 8) continue; const T = q.tip, flat = Math.abs(q.s) > .93, ix = flat ? (q.s < 0 ? T[0] - bw / 3 : T[0] - bw * 2 / 3) : T[0] + (q.s * .5 - .5) * bw + q.s * 2, iy = flat ? T[1] + q.w / 2 + 2.5 : T[1] + (q.c * .5 - .5) * bh + q.c * 2;
        for (let i = 0; i <= 24; i++) for (let j = 0; j <= 16; j++) { const x = T[0] - bw - 6 + (bw + 12) * i / 24, y = T[1] - bh - 6 + (bh + 12) * j / 16; if (x < 4 || y < 4 || x + bw > w - 4 || y + bh > h - 4) continue;
          const own = reach(x, y, bw, bh, q.tip), z = own + Math.hypot(x - ix, y - iy) * .5 + rows.length * .3; if (own > (u < 3.6 ? 11 : 8) || best && z >= best.z) continue;
          if (done.some(d => x < d.x + d.bw + 4 && d.x < x + bw + 4 && y < d.y + d.bh + 2.5 && d.y < y + bh + 2.5) || A.some(o => o !== q && reach(x, y, bw, bh, o.tip) < own + (u < 3.6 ? .5 : 2)) || caps.some(k => near(x, y, bw, bh, k) < k[4])) continue;
          best = { z, x, y, bw, bh, rows, col, f, px }; } }
      if (best) { done.push(best); cost += best.z; } else { hits.push(q.a.label); if (fall && hits.length >= fall.hits.length) break; } }
    if (hits.length && fall && hits.length >= fall.hits.length) continue; const out = { u, w, h, cx, cy, R, r, app, A, done, hits, cost, mini }; if (!hits.length) { const ys = [3, ...done.flatMap(b => [b.y, b.y + b.bh]), ...A.map(q => q.tip[1])], xs = [...done.flatMap(b => [b.x, b.x + b.bw]), ...A.map(q => q.tip[0]), cx]; out.cost += Math.abs(Math.min(...ys.slice(1)) - 5) * .35 + Math.abs(Math.min(...xs) - (w - Math.max(...xs))) * .25; if (!pick || out.cost < pick.cost) pick = out; } if (!fall || hits.length < fall.hits.length) fall = out;
  } if (pick) return pick; }
  return fall;
}
const wrap2 = t => { const q = t.split(' '), o = [[t]]; for (let i = 1; i < q.length; i++) o.push([q.slice(0, i).join(' '), q.slice(i).join(' ')]); return o; };
const reach = (x, y, w, h, p) => Math.hypot(p[0] - Math.max(x, Math.min(x + w, p[0])), p[1] - Math.max(y, Math.min(y + h, p[1])));
const near = (x, y, w, h, k) => { let m = 1e9; for (let i = 0; i <= 10; i++) m = Math.min(m, reach(x, y, w, h, [k[0] + (k[2] - k[0]) * i / 10, k[1] + (k[3] - k[1]) * i / 10])); return m; };
function adsDraw(g, L, primary, W, H) {
  const { u, w, h, cx, cy, R, r, app, A, done, mini } = L, bg = primary ? GREEN : '#fff', fg = primary ? '#fff' : INK; g.save(); g.scale(u, u);
  g.fillStyle = fg; rr(g, 0, 0, w, h, 3); g.fill(); g.fillStyle = bg; rr(g, 1.5, 1.5, w - 3, h - 3, 1.5); g.fill(); g.fillStyle = fg;
  g.fillRect(cx - app / 2, cy + (R + r) / 2, app, h - 3 - cy - (R + r) / 2);
  for (const q of A) { const l = Math.hypot(q.tip[0] - cx, q.tip[1] - cy), k = q.w / 2; g.save(); g.translate(cx, cy); g.rotate(q.a.rel); g.beginPath(); g.moveTo(-k, -(R + r) / 2); g.lineTo(-k, -l + (q.a.label ? k : 0)); if (q.a.label) g.lineTo(0, -l); g.lineTo(k, -l + (q.a.label ? k : 0)); g.lineTo(k, -(R + r) / 2); g.fill(); g.restore(); }
  g.beginPath(); g.arc(cx, cy, R, 0, 2 * Math.PI); g.closePath(); g.moveTo(cx + r, cy); g.arc(cx, cy, r, 2 * Math.PI, 0, true); g.fill('evenodd'); g.fillStyle = bg; g.beginPath(); g.arc(cx, cy, r, 0, 7); g.fill();
  // The cut-out: 30 degrees wide, half way between the approach and the last exit before it (25 when that exit is low).
  if (!mini) { const last = Math.min(...A.map(q => Math.PI - q.a.rel).filter(v => v > 0 && v < Math.PI), Math.PI / 2), wd = last < 1.3 ? .436 : .524, a = Math.PI / 2 - last / 2; if (last > .75) { g.beginPath(); g.moveTo(cx, cy); g.arc(cx, cy, R + .6, a - wd / 2, a + wd / 2); g.fill(); } }
  for (const b of done) { if (b.col) { const edge = b.col === BLUE && primary || b.col === GREEN ? '#fff' : null; g.fillStyle = b.col; rr(g, b.x, b.y, b.bw, b.bh, 1.5); g.fill(); if (edge && b.col === BLUE) { g.strokeStyle = '#fff'; g.lineWidth = .5; rr(g, b.x + .25, b.y + .25, b.bw - .5, b.bh - .5, 1.3); g.stroke(); } }
    let y = b.y + (b.col ? 2.2 : 0); for (const [t, ref] of b.rows) { word(g, t, b.x + b.px, y, 1, b.f, ref && (b.col || bg) === GREEN ? YEL : b.f === 'h' ? INK : '#fff'); y += 8; } }
  g.restore();
}
function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
