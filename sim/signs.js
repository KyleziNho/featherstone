// UK sign faces, drawn on canvas into one atlas. Shapes and colours follow the Traffic Signs Manual; layout is simplified.
import * as THREE from './three.js';
const RED = '#c8102e', BLUE = '#00539f', GREEN = '#00703c', YEL = '#ffd100', INK = '#111';
const FONT = '"Arial Narrow",Arial,sans-serif';

export class SignAtlas {
  constructor(aniso) {
    this.W = 2048; this.H = 4096; this.c = document.createElement('canvas'); this.c.width = this.W; this.c.height = this.H;
    this.g = this.c.getContext('2d'); this.map = new Map(); this.x = this.y = this.row = 0;
    this.tex = new THREE.CanvasTexture(this.c); this.tex.colorSpace = THREE.SRGBColorSpace; this.tex.anisotropy = aniso || 8;
    this.mat = new THREE.MeshBasicMaterial({ map: this.tex, alphaTest: .5, color: 0xe4e4e4, fog: true });
  }
  get(key, w, h, draw) {
    let r = this.map.get(key); if (r) return r;
    if (this.x + w + 4 > this.W) { this.x = 0; this.y += this.row + 4; this.row = 0; }
    if (this.y + h > this.H) return null;
    const g = this.g; g.save(); g.translate(this.x, this.y); g.beginPath(); g.rect(0, 0, w, h); g.clip(); draw(g, w, h); g.restore();
    r = { u0: this.x / this.W, u1: (this.x + w) / this.W, v0: 1 - (this.y + h) / this.H, v1: 1 - this.y / this.H, a: w / h };
    this.x += w + 4; this.row = Math.max(this.row, h); this.map.set(key, r); this.tex.needsUpdate = true; return r;
  }
}
const disc = (g, w, fill, ring) => { g.fillStyle = ring || fill; g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 1, 0, 7); g.fill(); if (ring) { g.fillStyle = fill; g.beginPath(); g.arc(w / 2, w / 2, w * .385, 0, 7); g.fill(); } };
const tri = (g, w, h, up) => {
  const p = m => { g.beginPath(); const t = [[w / 2, m * 1.7], [w - m * 1.5, h - m], [m * 1.5, h - m]]; t.forEach(([x, y], i) => g[i ? 'lineTo' : 'moveTo'](x, up ? y : h - y)); g.closePath(); };
  g.lineJoin = 'round'; g.fillStyle = g.strokeStyle = RED; g.lineWidth = w * .07; p(w * .05); g.fill(); g.stroke(); g.fillStyle = '#fff'; p(w * .145); g.fill();
};
export const text = (g, s, x, y, size, col, max, align = 'center', weight = 700) => { g.fillStyle = col; g.textAlign = align; g.textBaseline = 'middle'; g.font = `${weight} ${size}px ${FONT}`; g.fillText(s, x, y, max); };
const arrowHead = (g, x, y, a, s) => { g.save(); g.translate(x, y); g.rotate(a); g.beginPath(); g.moveTo(s, 0); g.lineTo(-s * .5, -s * .75); g.lineTo(-s * .5, s * .75); g.closePath(); g.fill(); g.restore(); };
const spin = (g, x, y, r, lw, s) => { g.lineWidth = lw; for (let i = 0; i < 3; i++) { const a = -Math.PI / 2 + i * 2.094; g.beginPath(); g.arc(x, y, r, a + .35, a + 1.6); g.stroke(); arrowHead(g, x + r * Math.cos(a + 1.75), y + r * Math.sin(a + 1.75), a + 1.75 + Math.PI / 2, s); } };

export const FACES = {
  limit: n => [`l${n}`, 128, 128, (g, w) => { if (n >= 60) { disc(g, w, '#fff', '#999'); g.fillStyle = '#fff'; g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 4, 0, 7); g.fill(); g.save(); g.beginPath(); g.arc(w / 2, w / 2, w / 2 - 4, 0, 7); g.clip(); g.strokeStyle = INK; g.lineWidth = w * .16; g.beginPath(); g.moveTo(w * .08, w * .92); g.lineTo(w * .92, w * .08); g.stroke(); g.restore(); } else { disc(g, w, '#fff', RED); text(g, n, w / 2, w * .54, w * .46, INK); } }],
  giveway: () => ['gw', 160, 140, (g, w, h) => { tri(g, w, h, false); text(g, 'GIVE', w / 2, h * .27, h * .19, INK); text(g, 'WAY', w / 2, h * .46, h * .19, INK); }],
  roundabout: () => ['ra', 160, 140, (g, w, h) => { tri(g, w, h, true); g.strokeStyle = g.fillStyle = INK; spin(g, w / 2, h * .64, 22, 8, 10); }],
  bend: left => ['b' + left, 160, 140, (g, w, h) => { tri(g, w, h, true); g.save(); if (!left) { g.translate(w, 0); g.scale(-1, 1); } g.strokeStyle = g.fillStyle = INK; g.lineWidth = 12; g.beginPath(); g.moveTo(w * .56, h * .86); g.lineTo(w * .56, h * .66); g.quadraticCurveTo(w * .56, h * .52, w * .46, h * .46); g.stroke(); arrowHead(g, w * .43, h * .42, -2.5, 15); g.restore(); }],
  signals: () => ['sg', 160, 140, (g, w, h) => { tri(g, w, h, true); g.fillStyle = INK; g.fillRect(w * .42, h * .36, w * .16, h * .5); ['#d22', '#fa0', '#1a4'].forEach((c, i) => { g.fillStyle = c; g.beginPath(); g.arc(w / 2, h * (.45 + i * .155), 8.5, 0, 7); g.fill(); }); }],
  mini: () => ['mini', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; spin(g, w / 2, w / 2, 34, 11, 15); }],
  keepleft: () => ['kl', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; g.lineWidth = 16; g.beginPath(); g.moveTo(w * .7, w * .3); g.lineTo(w * .42, w * .58); g.stroke(); arrowHead(g, w * .34, w * .66, Math.PI * .75, 24); }],
  turnleft: () => ['tl', 128, 128, (g, w) => { disc(g, w, BLUE); g.strokeStyle = g.fillStyle = '#fff'; g.lineWidth = 16; g.beginPath(); g.moveTo(w * .8, w * .5); g.lineTo(w * .4, w * .5); g.stroke(); arrowHead(g, w * .3, w * .5, Math.PI, 24); }],
  chevron: left => ['cv' + left, 320, 96, (g, w, h) => { g.fillStyle = INK; g.fillRect(0, 0, w, h); g.save(); if (!left) { g.translate(w, 0); g.scale(-1, 1); } g.fillStyle = '#fff'; for (let i = 0; i < 4; i++) { const x = 8 + i * 78; g.beginPath(); g.moveTo(x, h / 2); g.lineTo(x + 34, 6); g.lineTo(x + 66, 6); g.lineTo(x + 32, h / 2); g.lineTo(x + 66, h - 6); g.lineTo(x + 34, h - 6); g.fill(); } g.restore(); }],
  street: name => ['st' + name, 384, 64, (g, w, h) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, h); g.strokeStyle = INK; g.lineWidth = 5; g.strokeRect(4, 4, w - 8, h - 8); text(g, name.toUpperCase(), w / 2, h * .54, 36, INK, w - 30); }],
  // Map-type direction sign. arms: [{rel: radians clockwise from straight on, label, isRef, kind:'mway'|'trunk'|'other'}]
  ads: (key, primary, arms, mini) => ['ads' + key, 480, 400, (g, w, h) => {
    const bg = primary ? GREEN : '#fff', fg = primary ? '#fff' : INK; g.fillStyle = fg; rr(g, 0, 0, w, h, 18); g.fill(); g.fillStyle = bg; rr(g, 6, 6, w - 12, h - 12, 13); g.fill();
    const cx = w / 2, cy = h * .53, R = mini ? 20 : 44, T = 20; g.strokeStyle = fg;
    g.lineWidth = 26; g.beginPath(); g.moveTo(cx, h - 22); g.lineTo(cx, cy + R); g.stroke();
    const pts = arms.filter(a => Math.abs(a.rel) < 2.9).map(a => { const s = Math.sin(a.rel), c = -Math.cos(a.rel), len = Math.min(Math.abs(s) > .01 ? 115 / Math.abs(s) : 1e9, Math.abs(c) > .01 ? (c < 0 ? 100 : 92) / Math.abs(c) : 1e9); return { a, x: cx + s * len, y: cy + c * len, s, c }; });
    g.fillStyle = fg;
    for (const p of pts) { g.lineWidth = p.a.kind === 'other' ? 14 : 22; g.beginPath(); g.moveTo(cx + p.s * R, cy + p.c * R); g.lineTo(p.x, p.y); g.stroke(); arrowHead(g, p.x, p.y, Math.atan2(p.c, p.s), 18); }
    g.lineWidth = T; g.beginPath(); g.arc(cx, cy, R, 0, 7); g.stroke(); g.fillStyle = bg; g.beginPath(); g.arc(cx, cy, R - T / 2, 0, 7); g.fill();
    const used = [];
    for (const p of pts) {
      if (!p.a.label) continue; const size = p.a.isRef ? 42 : 27; g.font = `700 ${size}px ${FONT}`; const tw = Math.min(g.measureText(p.a.label).width, 165), bw = tw + 18, bh = size + 12;
      let x = p.s > .35 ? p.x + 20 : p.s < -.35 ? p.x - 20 - bw : p.x - bw / 2, y = Math.abs(p.s) > .35 ? p.y - bh / 2 : p.c < 0 ? p.y - bh - 18 : p.y; x = Math.max(12, Math.min(w - 12 - bw, x)); y = Math.max(14, Math.min(h - 14 - bh, y));
      for (let k = 0; k < 8 && used.some(u => x < u[0] + u[2] && x + bw > u[0] && y < u[1] + u[3] && y + bh > u[1]); k++) y += p.c < 0 && y > 60 ? -bh * .5 : bh * .5; used.push([x, y, bw, bh]);
      const box = p.a.kind === 'mway' ? BLUE : primary && p.a.kind === 'other' ? '#fff' : !primary && p.a.kind === 'trunk' ? GREEN : null; if (box) { g.fillStyle = box; rr(g, x, y, bw, bh, 7); g.fill(); }
      text(g, p.a.label, x + bw / 2, y + bh / 2 + 2, size, p.a.kind === 'mway' ? '#fff' : p.a.kind === 'trunk' ? (p.a.isRef ? YEL : '#fff') : INK, 165);
    }
  }],
};
function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
