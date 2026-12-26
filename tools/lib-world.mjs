// Loads the sim's own modules in node with a fake canvas, and records every solid thing the world builder makes.
import fs from 'node:fs';
import path from 'node:path';
const ROOT = path.join(import.meta.dirname, '..');
const g2d = new Proxy({}, { get: (t, k) => k === 'measureText' ? s => ({ width: String(s).length * 14 }) : k === 'createImageData' ? (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }) : k in t ? t[k] : () => ({ addColorStop() {} }), set: (t, k, v) => (t[k] = v, true) });
const canvas = () => ({ width: 1, height: 1, style: {}, getContext: () => g2d, addEventListener() {} });
globalThis.document ||= { createElement: canvas, createElementNS: canvas };
globalThis.window ||= globalThis;
for (const f of ['roundabouts', 'routes']) new Function('window', fs.readFileSync(`${ROOT}/data/${f}.js`, 'utf8'))(globalThis);
export const RB = globalThis.FS_ROUNDABOUTS, ROUTES = globalThis.FS_ROUTES;
const js = f => JSON.parse(fs.readFileSync(`${ROOT}/data/${f}`, 'utf8')).elements;
export const loadOsm = () => ({ roads: js('osm-roads.json'), extra: js('osm-signs.json') });
export const geo = await import('../sim/geo.js');
let W;
export async function worldMod() {
  if (W) return W; W = { ...await import('../sim/world.js') }; W.signs = await import('../sim/signs.js');
  const B = W.Builder.prototype, w = W.World.prototype, poly = B.poly; const tag = [];
  B.poly = function (P, ...a) { (this.rec ||= []).push({ P, tag: tag.join('/') }); return poly.call(this, P, ...a); };
  for (const m of ['roads', 'markings', 'islands', 'furniture', 'buildings', 'vegetation', 'kerbLine', 'zebra', 'giveWay', 'bend']) { const f = w[m]; if (!f) { console.error('world has no method', m); continue; } w[m] = function (...a) { tag.push(m); try { return f.apply(this, a); } finally { tag.pop(); } }; }
  const post = w.post; w.post = function (key, x, y, face, size, poleH, z) { const n = this.layers.sign.rec?.length || 0; tag.push('sign:' + key[0]); try { post.call(this, key, x, y, face, size, poleH, z); } finally { tag.pop(); } const r = this.layers.sign.rec; if ((r?.length || 0) > n) (this.posts ||= []).push({ id: key[0], key, x, y, face, size, z: z || 0, quad: r[r.length - 1].P }); else (this.lostPosts ||= []).push(key[0]); };
  return W;
}
export async function buildWorld(map) { const m = await worldMod(); return new m.World(map, { atlas: new m.signs.SignAtlas(4) }); }
// Solid footprints with height range: [{a,b,lo,hi,tag}] in a 10 m hash
export function solids(world, THREE) {
  const H = new Map(), add = (a, b, lo, hi, tag) => { for (let x = Math.floor((Math.min(a[0], b[0]) - 2) / 10); x <= Math.floor((Math.max(a[0], b[0]) + 2) / 10); x++) for (let y = Math.floor((Math.min(a[1], b[1]) - 2) / 10); y <= Math.floor((Math.max(a[1], b[1]) + 2) / 10); y++) { const k = x + ',' + y; (H.get(k) || H.set(k, []).get(k)).push({ a, b, lo, hi, tag }); } };
  for (const k of ['solid', 'wall', 'sign']) for (const { P, tag } of world.layers[k].rec || []) { const hs = P.map(p => p[2] || 0), lo = Math.min(...hs), hi = Math.max(...hs); P.forEach((p, i) => add(p, P[(i + 1) % P.length], lo, hi, tag)); }
  for (const p of world.lampList || []) add([p.x, p.y], [p.x + .01, p.y], p.h, p.h + 3.4, 'signal-post');
  world.group.traverse(o => { if (!o.isInstancedMesh || o === world.lampMesh) return; const n = o.geometry.attributes.position.count, tag = n > 200 ? 'tree' : 'lamp-post', a = o.instanceMatrix.array; for (let i = 0; i < o.count; i++) { const x = a[i * 16 + 12], y = -a[i * 16 + 14], r = tag === 'tree' ? .22 : .1; add([x - r, y], [x + r, y], 0, 6, tag); } });
  return { near: (x, y) => H.get(Math.floor(x / 10) + ',' + Math.floor(y / 10)) || [] };
}
// Only the rounded junction corners, for maps too large to build in full
export async function filletsOnly(map) { const m = await worldMod(), w = Object.create(m.World.prototype); Object.assign(w, { map, fillets: new Map(), filletList: [], pads: [], hill: () => 0, layers: Object.fromEntries(['road', 'pave'].map(k => [k, new m.Builder(w)])) }); w.makeFillets(); return w; }
