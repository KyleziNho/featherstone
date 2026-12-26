// Right-hand-drive interior, live dials, three real mirrors.
import * as THREE from './three.js';
import { merge, at } from './world.js';
import { clamp } from './geo.js';
export const INTERIOR = 3, EXTERIOR = 4;
const B = (x, y, z) => new THREE.BoxGeometry(x, y, z), Cy = (a, b, h, n = 10) => new THREE.CylinderGeometry(a, b, h, n);
const EYE = new THREE.Vector3(.37, 1.2, .02);
const between = (a, b, r, col) => { const A = new THREE.Vector3(...a), Z = new THREE.Vector3(...b), d = Z.clone().sub(A), m = new THREE.Matrix4().compose(A.clone().add(Z).multiplyScalar(.5), new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.clone().normalize()), new THREE.Vector3(1, 1, 1)); return [Cy(r, r, d.length(), 8), col, m]; };

function dial(max, step, minor, label, red) {
  const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'); g.fillStyle = '#0b0d10'; g.beginPath(); g.arc(128, 128, 127, 0, 7); g.fill(); g.strokeStyle = '#5b636b'; g.lineWidth = 4; g.stroke();
  for (let v = 0; v <= max + .01; v += minor) { const a = (-225 + 270 * v / max) * Math.PI / 180, big = Math.abs(v / step - Math.round(v / step)) < .01; g.strokeStyle = red && v >= red ? '#ff4a3a' : '#fff'; g.lineWidth = big ? 5 : 2; g.beginPath(); g.moveTo(128 + 118 * Math.cos(a), 128 + 118 * Math.sin(a)); g.lineTo(128 + (big ? 100 : 108) * Math.cos(a), 128 + (big ? 100 : 108) * Math.sin(a)); g.stroke(); if (big) { g.fillStyle = '#fff'; g.font = '700 25px Arial'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(Math.round(v), 128 + 80 * Math.cos(a), 128 + 80 * Math.sin(a)); } }
  g.fillStyle = '#aab2ba'; g.font = '600 18px Arial'; g.textAlign = 'center'; g.fillText(label, 128, 178); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t;
}

export class Cockpit {
  constructor(renderer) {
    this.r = renderer; const root = this.root = new THREE.Group(), body = this.body = new THREE.Group(); body.position.z = -1.25; root.add(body); this.head = new THREE.Group(); this.head.position.copy(EYE); body.add(this.head);
    const D = 0x24272b, D2 = 0x2f3338, D3 = 0x15171a, PAINT = 0x2b5d8f, parts = [
      [B(1.46, .2, .42), D, at(0, .84, -.82, .06)], [B(1.46, .34, .2), D2, at(0, .66, -.72)], [B(.42, .03, .2), D3, at(.37, 1.05, -.72, -.06)], [B(.025, .15, .16), D3, at(.17, .975, -.7)], [B(.025, .15, .16), D3, at(.57, .975, -.7)], // dash, binnacle hood
      [B(.4, .17, .02), D3, at(.37, .96, -.65, -.18)], [B(.3, .16, .02), D3, at(0, .87, -.605, -.1)], [B(.26, .5, .3), D2, at(0, .5, -.6)], [B(.24, .2, .9), D2, at(0, .4, .05)], // dials panel, centre screen, console
      [B(.06, .5, 1.5), D2, at(.74, .6, -.1)], [B(.06, .5, 1.5), D2, at(-.74, .6, -.1)], [B(.05, .5, 1), D2, at(.74, .6, 1.1)], [B(.05, .5, 1), D2, at(-.74, .6, 1.1)], [B(.1, .05, 1.4), D3, at(.71, .86, -.1)], [B(.1, .05, 1.4), D3, at(-.71, .86, -.1)], // doors
      [B(1.2, .05, 1.7), 0x8f8d88, at(0, 1.5, .5)], [B(1.16, .05, .1), D2, at(0, 1.475, -.34)], [B(1.5, .05, 2.6), D3, at(0, .28, .3)],
      between([.72, .86, -.98], [.59, 1.49, -.36], .035, D2), between([-.72, .86, -.98], [-.59, 1.49, -.36], .035, D2), between([.72, .84, .42], [.6, 1.5, .4], .045, D2), between([-.72, .84, .42], [-.6, 1.5, .4], .045, D2), between([.7, .84, 1.65], [.57, 1.49, 1.2], .07, D2), between([-.7, .84, 1.65], [-.57, 1.49, 1.2], .07, D2), between([.59, 1.49, -.36], [.57, 1.49, 1.25], .03, D2), between([-.59, 1.49, -.36], [-.57, 1.49, 1.25], .03, D2),
      [B(1.4, .1, .35), D2, at(0, .84, 1.6)], [B(.5, .62, .16), 0x3a3f46, at(-.37, .72, .5, .2)], [B(.5, .14, .5), 0x3a3f46, at(-.37, .42, .2)], [B(.26, .2, .1), 0x3a3f46, at(-.37, 1.16, .6, .15)], [B(1.3, .55, .16), 0x3a3f46, at(0, .72, 1.3, .2)], [B(.24, .16, .09), 0x3a3f46, at(.35, 1.07, 1.4)], [B(.24, .16, .09), 0x3a3f46, at(-.35, 1.07, 1.4)],
      [B(1.5, .04, 1), PAINT, at(0, .83, -1.5, -.07)], [B(.3, .02, .9), 0x27557f, at(.45, .857, -1.5, -.07)], [B(.3, .02, .9), 0x27557f, at(-.45, .857, -1.5, -.07)], // bonnet
      between([.1, .9, -1.02], [.62, .9, -1.02], .008, 0x0a0a0a), between([-.55, .9, -1.02], [-.02, .9, -1.02], .008, 0x0a0a0a)];
    const mat = new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }); const shell = new THREE.Mesh(merge(parts), mat); body.add(shell);
    // steering wheel
    const wh = this.wheel = new THREE.Group(); const tilt = new THREE.Group(); this.wheelTilt = tilt; tilt.position.set(.37, .775, -.45); tilt.rotation.x = -.42; body.add(tilt); tilt.add(wh); wh.add(new THREE.Mesh(merge([[new THREE.TorusGeometry(.182, .015, 10, 40), 0x121315], [B(.33, .034, .018), 0x1f2226, at(0, 0, -.01)], [B(.034, .17, .018), 0x1f2226, at(0, -.09, -.01)], [Cy(.052, .06, .03, 20), 0x24282c, at(0, 0, 0, Math.PI / 2)], [B(.02, .03, .034), 0xd8dde2, at(0, .182, 0)]]), mat));
    // dials
    const face = (t, x) => { const m = new THREE.Mesh(new THREE.CircleGeometry(.074, 40), new THREE.MeshBasicMaterial({ map: t })); m.position.set(x, .965, -.625); m.rotation.x = -.18; body.add(m); const n = new THREE.Mesh(merge([[B(.004, .058, .002), 0xff5a36, at(0, .026, 0)], [Cy(.008, .008, .004, 12), 0x111111, at(0, 0, 0, Math.PI / 2)]]), new THREE.MeshBasicMaterial({ vertexColors: true })); n.position.z = .004; m.add(n); return n; };
    this.nRev = face(dial(7, 1, .5, 'x1000 rpm', 6), .27); this.nSpd = face(dial(100, 10, 5, 'mph'), .47);
    const c = this.info = document.createElement('canvas'); c.width = 128; c.height = 128; this.infoT = new THREE.CanvasTexture(c); this.infoT.colorSpace = THREE.SRGBColorSpace; const im = new THREE.Mesh(new THREE.PlaneGeometry(.05, .05), new THREE.MeshBasicMaterial({ map: this.infoT })); im.position.set(.37, .985, -.624); im.rotation.x = -.18; body.add(im);
    // gear lever, handbrake
    this.lever = new THREE.Group(); this.lever.position.set(.02, .5, -.2); this.lever.add(new THREE.Mesh(merge([[Cy(.012, .02, .2), 0x222222, at(0, .1, 0)], [new THREE.SphereGeometry(.028, 12, 10), 0x111111, at(0, .21, 0)]]), mat)); body.add(this.lever);
    this.hb = new THREE.Group(); this.hb.position.set(0, .5, .25); this.hb.add(new THREE.Mesh(merge([[B(.035, .035, .26), 0x1b1d20, at(0, 0, -.12)]]), mat)); body.add(this.hb);
    // mirrors: reversed picture rendered from a rear-facing camera
    this.mirrors = {}; const mk = (id, x, y, z, w, h, camPos, yaw, pitch, hf, rw, rh) => {
      const rt = new THREE.WebGLRenderTarget(rw, rh, { samples: 2 }), g = new THREE.PlaneGeometry(w, h), u = g.attributes.uv; for (let i = 0; i < u.count; i++) u.setX(i, 1 - u.getX(i));
      const m = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ map: rt.texture })); m.position.set(x, y, z); m.lookAt(EYE.x, EYE.y, EYE.z); const h2 = new THREE.Mesh(merge([[B(w + .022, h + .022, .03), 0x111214, at(0, 0, -.018)]]), mat); m.add(h2); body.add(m);
      const vf = 2 * Math.atan(Math.tan(hf * Math.PI / 360) * h / w) * 180 / Math.PI, cam = new THREE.PerspectiveCamera(vf, w / h, .3, 450); cam.position.set(...camPos); cam.rotation.set(pitch, Math.PI + yaw, 0, 'YXZ'); cam.layers.enable(EXTERIOR); body.add(cam); this.mirrors[id] = { m, rt, cam, dir: new THREE.Vector3(x, y, z).sub(EYE).normalize() };
    };
    mk('M', .05, 1.37, -.46, .25, .07, [0, 1.3, 1.75], 0, -.03, 46, 512, 160); mk('L', -.9, .98, -.6, .19, .125, [-.95, 1, -.6], -.13, -.05, 36, 384, 256); mk('R', .9, .98, -.6, .19, .125, [.95, 1, -.6], .13, -.05, 36, 384, 256);
    root.traverse(o => { if (o.isMesh) o.layers.set(INTERIOR); });
    this.ext = new THREE.Mesh(carGeo(), new THREE.MeshLambertMaterial({ vertexColors: true, color: PAINT })); this.ext.layers.set(EXTERIOR); const g = new THREE.Mesh(carTrim(), new THREE.MeshLambertMaterial({ vertexColors: true })); g.layers.set(EXTERIOR); body.add(this.ext, g); this.turn = 0; this.order = ['M', 'L', 'M', 'R']; this.lastInfo = '';
  }
  pose(car) { const r = this.root; r.position.set(car.x, car.h + car.bump, -car.y); r.rotation.set(Math.atan(car.slope) * 1 + 0, -car.dir, 0, 'YXZ'); this.body.rotation.set(car.pitch * .6, 0, -car.roll * .5); this.wheel.rotation.z = -car.steer * 7.4; }
  dials(car, dt) {
    const set = (n, f) => { n.rotation.z = -(-135 + 270 * clamp(f, 0, 1)) * Math.PI / 180; }; set(this.nRev, car.rpm / 7000); set(this.nSpd, car.mph / 100);
    const G = { 0: [0, 0], 1: [-1, -1], 2: [-1, 1], 3: [0, -1], 4: [0, 1], 5: [1, -1], '-1': [1, 1] }[car.gear], L = this.lever.rotation; L.z += (-G[0] * .22 - L.z) * Math.min(1, dt * 12); L.x += (G[1] * .25 - L.x) * Math.min(1, dt * 12); this.hb.rotation.x = car.handbrake ? .55 : .05;
    this.blink = ((this.blink || 0) + dt) % .72; const bl = car.ind && this.blink < .4 ? car.ind : 0, key = [car.gear, bl, car.on, car.handbrake].join(); if (key !== this.lastInfo) { this.lastInfo = key; const g = this.info.getContext('2d'); g.fillStyle = '#0b0d10'; g.fillRect(0, 0, 128, 128); g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#fff'; g.font = '700 64px Arial'; g.fillText(car.gear === 0 ? 'N' : car.gear < 0 ? 'R' : car.gear, 64, 72); g.fillStyle = '#25e07a'; for (const s of [-1, 1]) if (bl === s) { g.beginPath(); g.moveTo(64 + s * 60, 18); g.lineTo(64 + s * 30, 2); g.lineTo(64 + s * 30, 34); g.fill(); } g.font = '700 22px Arial'; if (car.handbrake) { g.fillStyle = '#ff4a3a'; g.fillText('BRAKE', 64, 116); } else if (!car.on) { g.fillStyle = '#ffb02a'; g.fillText('STALL', 64, 116); } this.infoT.needsUpdate = true; } return bl;
  }
  renderMirror(scene, all) { // one mirror per frame keeps the cost low
    const r = this.r, xr = r.xr.enabled, t = r.getRenderTarget(); r.xr.enabled = false; for (const id of all ? ['M', 'L', 'R'] : [this.order[this.turn++ % 4]]) { const m = this.mirrors[id]; m.cam.updateWorldMatrix(true, false); r.setRenderTarget(m.rt); r.render(scene, m.cam); } r.setRenderTarget(t); r.xr.enabled = xr;
  }
}
// A small hatchback built from its side profile. Faces -z, centred.
export function carGeo() {
  const P = [[-2, .35], [-2.02, .62], [-1.9, .78], [-1.05, .93], [-.35, 1.43], [.95, 1.47], [1.6, 1.38], [1.93, .95], [1.98, .5], [1.92, .33]], s = new THREE.Shape(); P.forEach(([z, y], i) => s[i ? 'lineTo' : 'moveTo'](z, y));
  const g = new THREE.ExtrudeGeometry(s, { depth: 1.56, bevelEnabled: true, bevelSize: .07, bevelThickness: .09, bevelSegments: 2 }); g.translate(0, 0, -.78); const m = new THREE.Matrix4().makeRotationY(-Math.PI / 2); return merge([[g, 0xffffff, m]]);
}
export function carTrim() {
  const W = [], side = new THREE.Shape(); [[-.95, .95], [-.33, 1.36], [.95, 1.4], [1.45, 1.3], [1.6, .98]].forEach(([z, y], i) => side[i ? 'lineTo' : 'moveTo'](z, y)); const sg = new THREE.ShapeGeometry(side);
  const m = new THREE.Matrix4().makeRotationY(-Math.PI / 2); for (const x of [.881, -.881]) { const g = sg.clone(); if (x > 0) { const i = g.index.array; for (let k = 0; k < i.length; k += 3) [i[k], i[k + 1]] = [i[k + 1], i[k]]; } W.push([g, 0x1b2228, new THREE.Matrix4().makeTranslation(x, 0, 0).multiply(m)]); }
  W.push([B(1.42, .02, .8), 0x1b2228, at(0, 1.245, -.745, .62)], [B(1.36, .02, .5), 0x1b2228, at(0, 1.2, 1.83, -1.0)]);
  for (const x of [-.78, .78]) for (const z of [-1.25, 1.25]) W.push([Cy(.31, .31, .2, 16), 0x17181a, at(x, .31, z, 0, 0, Math.PI / 2)], [Cy(.17, .17, .215, 12), 0xa9aeb3, at(x, .31, z, 0, 0, Math.PI / 2)]);
  for (const x of [-.62, .62]) W.push([B(.34, .12, .05), 0xf7f7ea, at(x, .68, -2.07)], [B(.22, .2, .05), 0x8d1414, at(x, .8, 2.04)]); W.push([B(.5, .11, .03), 0xf2f2ee, at(0, .48, -2.1)], [B(.5, .11, .03), 0xf0c92e, at(0, .55, 2.08)], [B(1.7, .16, .06), 0x222222, at(0, .4, -2.05)], [B(1.7, .16, .06), 0x222222, at(0, .4, 2.05)]);
  return merge(W);
}
