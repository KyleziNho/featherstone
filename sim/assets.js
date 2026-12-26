// Free models and textures for the sim. Licences and sources: vendor/CREDITS.md
//
//   import { loadAssets } from './assets.js';
//   const A = await loadAssets({ anisotropy: 8 });      // never rejects; anything that fails to load is null
//
// Units are metres, y is up, origin is on the ground at the centre. FORWARD IS -z (same as carGeo() and traffic.js); +x is the car's right.
//
// A.vehicles.hatchback | saloon | suv | van | bus | lorry   -> { body, trim, material, length, width, height, colours, lamps }
//   body, trim  BufferGeometry for two InstancedMeshes. body is plain white paint: colour it with setColorAt(). trim has vertex colours.
//   material    { body, trim } ready-made MeshLambertMaterials.
//   lamps       { rear: [[x, y], [x, y], z], front: [[x, y], [x, y], z] } (left first) to place brake lights and indicators.
//   width includes the door mirrors. lorry is an articulated lorry in one rigid piece: keep it on wide roads.
// A.trees.bareLarge | bareSmall | conifer | evergreen       -> { geometry, material, height }
// A.hedge  -> { geometry, material, length: 2, width: 1.1, height: 1.5 }  2 m section running along z; put them end to end.
// A.lamp   -> { geometry, material, height: 8 }  arm points to +x, as lampGeo() does. Drawn in code, not downloaded.
// A.textures.asphalt | grass | brickRed | brickBrown | roofGrey | roofClay | hedgeLeaves | wallRed | wallBrown | wallRender
//   Each is a tiling THREE.Texture; userData = { metres: [w, h] covered by one repeat, mean: '#rrggbb' }.
//   wall* are house fronts with one window per 3.2 x 2.7 m tile. UVs from 0 to .1 show plain wall.
//   tint(texture, 0x55575b) gives a material colour that makes the texture average out at that colour.
// A.sky    -> { cube, fog }  scene.background = cube; fog is the horizon colour as a hex number.
import * as THREE from './three.js';
import { GLTFLoader } from '../vendor/addons/GLTFLoader.js';

const url = f => new URL('../vendor/assets/' + f, import.meta.url).href;
const V3 = THREE.Vector3;
const soft = (name, p) => Promise.resolve(p).catch(e => { console.warn('asset not loaded, using fallback:', name, e?.message || e); return null; });

export const CAR_COLOURS = [0xc9ced3, 0x2d3136, 0x8a1f24, 0x24518c, 0xf0f0ee, 0x6d7479, 0x1b2a41, 0xa9a08c];
const VEHICLES = {
  hatchback: { length: 4.1, width: 2, height: 1.48, colours: CAR_COLOURS, lamps: { rear: [[-.59, .8], [.59, .8], 2.03], front: [[-.55, .75], [.55, .75], -1.98] } },
  saloon: { length: 4.65, width: 2.02, height: 1.45, colours: CAR_COLOURS, lamps: { rear: [[-.6, .78], [.6, .78], 2.28], front: [[-.57, .78], [.57, .78], -2.23] } },
  suv: { length: 4.45, width: 2.08, height: 1.68, colours: CAR_COLOURS, lamps: { rear: [[-.62, .93], [.62, .93], 2.2], front: [[-.58, .88], [.58, .88], -2.16] } },
  van: { length: 5.3, width: 2.3, height: 2.3, colours: [0xf0f0ee, 0xf0f0ee, 0xc9ced3, 0x2d3136, 0x24518c], lamps: { rear: [[-.68, 1.11], [.68, 1.11], 2.63], front: [[-.63, .9], [.63, .9], -2.58] } },
  bus: { length: 11, width: 2.95, height: 3.05, colours: [0xb3262b, 0xe9e7e0, 0x24518c], lamps: { rear: [[-1.13, 1.19], [1.13, 1.19], 5.45], front: [[-.84, .94], [.84, .94], -5.21] } },
  lorry: { length: 15.2, width: 2.95, height: 3.95, colours: [0xe4e6e6, 0x24518c, 0x8a1f24], lamps: { rear: [[-.85, .56], [.85, .56], 7.56], front: [[-.95, .69], [.95, .69], -7.51] } },
};
const TEXTURES = {
  asphalt: ['asphalt.webp', 2.1, 2.1], grass: ['grass.webp', 2, 2], brickRed: ['brick_red.webp', 1.4, 1.4], brickBrown: ['brick_brown.webp', 1.9, 1.9],
  roofGrey: ['roof_grey.webp', 1.5, 1.5], roofClay: ['roof_clay.webp', 4, 4], hedgeLeaves: ['hedge_leaves.webp', 2, 1.4, true],
  wallRed: ['wall_red.webp', 3.2, 2.7], wallBrown: ['wall_brown.webp', 3.2, 2.7], wallRender: ['wall_render.webp', 3.2, 2.7],
};

async function image(f) { const i = new Image(); i.src = url(f); await i.decode(); return i; }
function pixels(img, w = img.width, h = img.height) { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(img, 0, 0, w, h); return g.getImageData(0, 0, w, h).data; }

async function tiling([f, w, h, mirror], anisotropy) {
  const img = await image(f), t = new THREE.Texture(img), d = pixels(img, 32, 32), m = [0, 0, 0], c = new THREE.Color();
  for (let i = 0; i < d.length; i += 4) { c.setRGB(d[i] / 255, d[i + 1] / 255, d[i + 2] / 255, THREE.SRGBColorSpace); m[0] += c.r; m[1] += c.g; m[2] += c.b; }
  t.wrapS = THREE.RepeatWrapping; t.wrapT = mirror ? THREE.MirroredRepeatWrapping : THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = anisotropy; t.needsUpdate = true;
  t.userData = { metres: [w, h], mean: '#' + c.setRGB(m[0] / 1024, m[1] / 1024, m[2] / 1024).getHexString() }; return t;
}
export function tint(texture, hex) { const a = new THREE.Color(hex), m = new THREE.Color(texture.userData.mean); return a.setRGB(a.r / Math.max(m.r, .01), a.g / Math.max(m.g, .01), a.b / Math.max(m.b, .01)); }

// Cut-out texture whose smaller mip levels keep the same share of solid pixels, so thin twigs do not vanish in the distance.
async function cutout(f, cut, anisotropy) {
  const img = await image(f); let w = img.width, h = img.height, src = pixels(img), d = new Uint8Array(src.length), m = [0, 0, 0], n = 0;
  for (let i = 0; i < src.length; i += 4) if (src[i + 3] > 200) { m[0] += src[i]; m[1] += src[i + 1]; m[2] += src[i + 2]; n++; }
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const a = (y * w + x) * 4, b = ((h - 1 - y) * w + x) * 4, solid = src[a + 3] > 40; for (let k = 0; k < 3; k++) d[b + k] = solid ? src[a + k] : m[k] / n; d[b + 3] = src[a + 3]; }
  const share = (q, s) => { let c = 0; for (let i = 3; i < q.length; i += 4) if (q[i] * s > cut * 255) c++; return c / (q.length / 4); }, want = share(d, 1), mips = [{ data: d, width: w, height: h }]; let raw = d;
  while (w > 1 || h > 1) {
    const W = Math.max(1, w >> 1), H = Math.max(1, h >> 1), q = new Uint8Array(W * H * 4);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) for (let k = 0; k < 4; k++) { const X = Math.min(w - 1, x * 2 + 1), Y = Math.min(h - 1, y * 2 + 1); q[(y * W + x) * 4 + k] = (raw[(y * 2 * w + x * 2) * 4 + k] + raw[(y * 2 * w + X) * 4 + k] + raw[(Y * w + x * 2) * 4 + k] + raw[(Y * w + X) * 4 + k] + 2) >> 2; }
    let lo = 1, hi = 8; for (let i = 0; i < 8; i++) { const s = (lo + hi) / 2; share(q, s) < want ? lo = s : hi = s; }
    const o = q.slice(); for (let i = 3; i < o.length; i += 4) o[i] = Math.min(255, o[i] * hi); mips.push({ data: o, width: W, height: H }); raw = q; w = W; h = H;
  }
  const t = new THREE.DataTexture(d, img.width, img.height); t.mipmaps = mips; t.generateMipmaps = false; t.minFilter = THREE.LinearMipmapLinearFilter; t.magFilter = THREE.LinearFilter; t.wrapS = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = anisotropy; t.needsUpdate = true; return t;
}
// Two-sided cut-out leaves, lit from their stored normal on both sides so the back of a card is not black.
function leafMaterial(map, alphaTest, color = 0xffffff) {
  const m = new THREE.MeshLambertMaterial({ map, alphaTest, color, side: THREE.DoubleSide });
  m.onBeforeCompile = s => { s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', 'float faceDirection = 1.0; vec3 normal = normalize( vNormal ); vec3 nonPerturbedNormal = normal;'); };
  m.customProgramCacheKey = () => 'fs-leaf'; return m;
}

class Geo { // small helper for hand-made geometry
  constructor() { this.p = []; this.n = []; this.u = []; this.c = []; this.i = []; }
  quad(P, N, U, col) { const b = this.p.length / 3; P.forEach((v, k) => { this.p.push(...v); this.n.push(...(Array.isArray(N[0]) ? N[k] : N)); if (U) this.u.push(...U[k]); if (col) this.c.push(col.r, col.g, col.b); }); this.i.push(b, b + 1, b + 2, b, b + 2, b + 3); }
  tube(r0, r1, y0, y1, sides, uv, col, cx = 0, cz = 0) { for (let k = 0; k < sides; k++) { const a = k / sides * 6.28319, b = (k + 1) / sides * 6.28319, A = [Math.sin(a), Math.cos(a)], B = [Math.sin(b), Math.cos(b)]; this.quad([[cx + A[0] * r0, y0, cz + A[1] * r0], [cx + B[0] * r0, y0, cz + B[1] * r0], [cx + B[0] * r1, y1, cz + B[1] * r1], [cx + A[0] * r1, y1, cz + A[1] * r1]], [[A[0], 0, A[1]], [B[0], 0, B[1]], [B[0], 0, B[1]], [A[0], 0, A[1]]], uv, col); } }
  box(x0, x1, y0, y1, z0, z1, col) { const q = (P, N) => this.quad(P, N, null, col); q([[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], [0, 0, 1]); q([[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], [0, 0, -1]); q([[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], [1, 0, 0]); q([[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], [-1, 0, 0]); q([[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], [0, 1, 0]); q([[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], [0, -1, 0]); }
  done() { const g = new THREE.BufferGeometry(), f = (k, a, s) => a.length && g.setAttribute(k, new THREE.Float32BufferAttribute(a, s)); f('position', this.p, 3); f('normal', this.n, 3); f('uv', this.u, 2); f('color', this.c, 3); g.setIndex(this.i); g.computeBoundingSphere(); return g; }
}
// Leafless tree from one cut-out: crossed full-height cards, leaning branch cards, and a real round trunk for stereo depth.
// a = atlas offset (0 or .5), tu = trunk centre in u, foot = v of the trunk base, tw = trunk half-width in u
function bareTree(H, a, tu, foot, tw) {
  const g = new Geo(), W = H * .65 / .4844 * .5, u0 = a + .004, u1 = a + .496, X = u => (u - tu) / .5 * W, Y = v => (v - foot) * H / (1 - foot), n = new V3();
  const card = (ang, lean, lift, v0, s) => { const M = new THREE.Matrix4().makeRotationY(ang).multiply(new THREE.Matrix4().makeTranslation(0, lift, 0)).multiply(new THREE.Matrix4().makeRotationX(lean)).multiply(new THREE.Matrix4().makeScale(s, s, s)), y0 = Y(v0), P = [[X(u0), 0], [X(u1), 0], [X(u1), Y(1) - y0], [X(u0), Y(1) - y0]].map(([x, y]) => new V3(x, y, 0).applyMatrix4(M)); g.quad(P.map(v => v.toArray()), P.map(v => n.set(v.x / W, .8, v.z / W).normalize().toArray()), [[u0, v0], [u1, v0], [u1, 1], [u0, 1]]); };
  for (let k = 0; k < 4; k++) card(k * Math.PI / 4 + .2, 0, 0, foot, 1);
  for (let k = 0; k < 5; k++) card(k * 1.257 + .5, .75, H * (.33 + k * .035), .42, .62);
  const r = tw / .5 * W; g.tube(r * 1.15, r * .8, -.1, H * .3, 7, [[tu - tw * .6, foot + .02], [tu + tw * .6, foot + .02], [tu + tw * .5, foot + .12], [tu - tw * .5, foot + .12]]); return g.done();
}
function hedgeGeo() { // atlas: top half leaves, bottom half one sprig
  const g = new Geo(), w = .5, t = .42, h = 1.42, v0 = .505, v1 = .995;
  g.quad([[w, 0, 1], [w, 0, -1], [t, h, -1], [t, h, 1]], [.97, .25, 0], [[0, v0], [1, v0], [1, v1], [0, v1]]); g.quad([[-w, 0, -1], [-w, 0, 1], [-t, h, 1], [-t, h, -1]], [-.97, .25, 0], [[0, v0], [1, v0], [1, v1], [0, v1]]);
  g.quad([[t, h, 1], [t, h, -1], [-t, h, -1], [-t, h, 1]], [0, 1, 0], [[0, v0], [1, v0], [1, v0 + .3], [0, v0 + .3]]);
  for (const s of [1, -1]) g.quad([[-w * s, 0, s], [w * s, 0, s], [t * s, h, s], [-t * s, h, s]], [0, 0, s], [[.01, v0], [.34, v0], [.34, v1], [.01, v1]]);
  let k = 0; const sprig = (x, y, z, ang, tilt, s) => { const e = new THREE.Euler(tilt, ang, 0, 'YXZ'), P = [[-s, -.04], [s, -.04], [s, s * .92], [-s, s * .92]].map(([X, Y]) => new V3(X, Y, 0).applyEuler(e).add(new V3(x, y, z)).toArray()); g.quad(P, [x * .8, .9, 0], [[.01, .01], [.99, .01], [.99, .485], [.01, .485]]); };
  for (let i = 0; i < 9; i++) { const z = -.9 + i * .225; sprig((i % 3 - 1) * .3, h - .03, z, i * 2.4, .25, .19 + (i % 2) * .05); for (const s of [1, -1]) sprig(s * (.44 + (i % 2) * .03), .25 + ((i * 7 + (s > 0 ? 3 : 0)) % 9) * .13, z, s * 1.57 + (i % 3 - 1) * .5, .7, .17 + (k++ % 3) * .03); }
  return g.done();
}
function lampGeo() { // plain modern galvanised column with an LED head
  const g = new Geo(), c = x => new THREE.Color(x), steel = c(0x8d9194); g.tube(.085, .085, 0, 1.3, 8, null, steel); g.tube(.06, .04, 1.3, 8, 8, null, steel); g.box(0, .75, 7.93, 8, -.03, .03, steel); g.box(.7, 1.35, 7.9, 8, -.13, .13, c(0x5d6266)); g.box(.78, 1.28, 7.88, 7.899, -.1, .1, c(0xf1efe2)); return g.done();
}

export async function loadAssets({ anisotropy = 8 } = {}) {
  const gltf = new GLTFLoader(), meshes = f => gltf.loadAsync(url(f)).then(o => { const m = {}; o.scene.traverse(q => { if (q.isMesh) m[q.name] = q.geometry; }); return m; });
  const tex = {}, jobs = Object.entries(TEXTURES).map(async ([k, d]) => { tex[k] = await soft(k, tiling(d, anisotropy)); });
  const sky = soft('sky', Promise.all(['px', 'nx', 'py', 'ny', 'pz', 'nz'].map(f => image('sky_' + f + '.webp'))).then(im => { const cube = new THREE.CubeTexture(im); cube.colorSpace = THREE.SRGBColorSpace; cube.needsUpdate = true; return { cube, fog: 0x9194a0 }; }));
  const [cars, trees, bare, con, eve, hed, skyBox] = await Promise.all([soft('vehicles', meshes('vehicles.glb')), soft('trees', meshes('trees.glb')), soft('bare trees', cutout('tree_bare.webp', .3, anisotropy)), soft('conifer', cutout('tree_conifer.webp', .4, anisotropy)), soft('evergreen', cutout('tree_evergreen.webp', .4, anisotropy)), soft('hedge', cutout('hedge_atlas.webp', .4, anisotropy)), sky, ...jobs]);
  const material = { body: new THREE.MeshLambertMaterial(), trim: new THREE.MeshLambertMaterial({ vertexColors: true }) }, vehicles = {};
  for (const [k, d] of Object.entries(VEHICLES)) vehicles[k] = cars?.[k + '_body'] && cars[k + '_trim'] ? { body: cars[k + '_body'], trim: cars[k + '_trim'], material, ...d } : null;
  const bm = bare && leafMaterial(bare, .3), tree = (t, k, height, col) => t && trees?.[k] ? { geometry: trees[k], material: leafMaterial(t, .4, col), height } : null;
  return {
    vehicles, textures: tex, sky: skyBox,
    trees: { bareLarge: bm && { geometry: bareTree(11, 0, .2898, .022, .0122), material: bm, height: 11 }, bareSmall: bm && { geometry: bareTree(6.5, .5, .7106, .015, .0127), material: bm, height: 6.5 }, conifer: tree(con, 'conifer', 9, 0xa6c4b4), evergreen: tree(eve, 'evergreen', 7, 0xcfc4a6) },
    hedge: hed && { geometry: hedgeGeo(), material: leafMaterial(hed, .4, 0xffeccb), length: 2, width: 1.1, height: 1.5 },
    lamp: { geometry: lampGeo(), material: material.trim, height: 8 },
  };
}
