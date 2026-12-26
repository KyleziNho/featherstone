// Fetches real ground heights once and packs them into tools/heights.bin.gz.   node game/tools/get-heights.mjs
// Source: Environment Agency LIDAR Composite DTM 1 m (bare ground: buildings, trees and most bridge decks are removed), read at 5 m.
// Licence: Open Government Licence v3. (c) Environment Agency copyright and/or database right.
import fs from 'node:fs'; import path from 'node:path'; import { gzipSync, inflateSync } from 'node:zlib';
const E0 = 388000, N0 = 297000, NX = 1800, NY = 2000, STEP = 5, TILE = 2000, UNIT = .05;
const U = 'https://environment.data.gov.uk/spatialdata/lidar-composite-digital-terrain-model-dtm-1m/wcs?service=WCS&version=2.0.1&request=GetCoverage&coverageId=13787b9a-26a4-4775-8523-806d13af58fc__Lidar_Composite_Elevation_DTM_1m&format=image/tiff&scaleFactor=0.2';
function tiff(b) {
  const le = b[0] === 0x49, u16 = o => le ? b.readUInt16LE(o) : b.readUInt16BE(o), u32 = o => le ? b.readUInt32LE(o) : b.readUInt32BE(o), f32 = (q, o) => le ? q.readFloatLE(o) : q.readFloatBE(o), T = {}, d = u32(4);
  for (let i = 0; i < u16(d); i++) { const p = d + 2 + i * 12, ty = u16(p + 2), n = u32(p + 4), sz = { 3: 2, 4: 4 }[ty]; if (!sz) continue; const o = n * sz > 4 ? u32(p + 8) : p + 8; T[u16(p)] = Array.from({ length: n }, (_, k) => sz === 2 ? u16(o + k * 2) : u32(o + k * 4)); }
  const W = T[256][0], H = T[257][0], c = T[259]?.[0] || 1; if (T[258][0] !== 32 || ![1, 8, 32946].includes(c) || (T[317]?.[0] || 1) !== 1) throw new Error('unexpected tiff ' + JSON.stringify({ bits: T[258], c, pred: T[317] }));
  const out = new Float32Array(W * H), tiled = !!T[322], tw = tiled ? T[322][0] : W, th = tiled ? T[323][0] : T[278]?.[0] || H, off = T[324] || T[273], len = T[325] || T[279], per = Math.ceil(W / tw);
  off.forEach((o, k) => { let q = b.subarray(o, o + len[k]); if (c !== 1) q = inflateSync(q); const x0 = k % per * tw, y0 = Math.floor(k / per) * th; for (let y = 0; y < th && y0 + y < H; y++) for (let x = 0; x < tw && x0 + x < W; x++) out[(y0 + y) * W + x0 + x] = f32(q, (y * tw + x) * 4); });
  return { W, H, out };
}
const A = new Float32Array(NX * NY).fill(NaN), jobs = []; for (let e = E0; e < E0 + NX * STEP; e += TILE) for (let n = N0; n < N0 + NY * STEP; n += TILE) jobs.push([e, n]);
await Promise.all(Array.from({ length: 4 }, async () => { for (let j; (j = jobs.pop());) { const [e, n] = j, e1 = Math.min(e + TILE, E0 + NX * STEP), n1 = Math.min(n + TILE, N0 + NY * STEP); let t; for (let k = 0; ; k++) try { const r = await fetch(`${U}&subset=E(${e},${e1})&subset=N(${n},${n1})`, { signal: AbortSignal.timeout(60000) }); if (!r.ok) throw new Error('HTTP ' + r.status); t = tiff(Buffer.from(await r.arrayBuffer())); break; } catch (x) { if (k > 2) throw x; }
  for (let y = 0; y < t.H; y++) for (let x = 0; x < t.W; x++) { const v = t.out[y * t.W + x], i = (e - E0) / STEP + x, q = (n1 - N0) / STEP - 1 - y; if (i < NX && q >= 0 && v > -50 && v < 1000) A[q * NX + i] = v; } } }));
let gaps = 0, last = 130; const D = new Int16Array(NX * NY); for (let y = 0, p = 0; y < NY; y++) for (let x = 0; x < NX; x++) { let v = A[y * NX + x]; if (Number.isNaN(v)) { gaps++; v = last; } last = v; const q = Math.round(v / UNIT); D[y * NX + x] = q - (x ? p : 0); p = q; }
const head = Buffer.from(JSON.stringify({ E0, N0, NX, NY, STEP, UNIT, made: new Date().toISOString().slice(0, 10), source: 'Environment Agency LIDAR Composite DTM 1 m, OGL v3' }) + '\n'); fs.writeFileSync(path.join(import.meta.dirname, 'heights.bin.gz'), gzipSync(Buffer.concat([head, Buffer.from(D.buffer)]), { level: 9 })); console.log('saved, cells with no reading:', gaps);
