// WebXR: headset view, wheel grab, pedals on triggers and thumbstick, comfort vignette, recentre.
import * as THREE from './three.js';
import { clamp } from './geo.js';
import { INTERIOR } from './cockpit.js';
export class VR {
  constructor(app) {
    this.app = app; this.ctl = { gas: 0, brake: 0, steer: 0, clutch: 0 }; this.active = false; this.live = false; this.held = {}; const r = app.renderer, b = document.getElementById('bvr'); r.xr.enabled = true; r.xr.setReferenceSpaceType('local');
    if (navigator.xr) navigator.xr.isSessionSupported('immersive-vr').then(ok => { b.hidden = !ok; }).catch(() => { }); b.onclick = () => r.xr.isPresenting ? r.xr.getSession().end() : this.enter();
    this.grips = [0, 1].map(i => { const g = r.xr.getControllerGrip(i), m = new THREE.Mesh(new THREE.CapsuleGeometry(.024, .07, 4, 10), new THREE.MeshLambertMaterial({ color: 0xc9a58a })); m.rotation.x = -1.2; m.layers.set(INTERIOR); g.add(m); app.cockpit.head.add(g); return g; });
    this.vig = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ transparent: true, depthTest: false, depthWrite: false, uniforms: { k: { value: 0 } }, vertexShader: 'varying vec2 p;void main(){p=uv*2.-1.;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: 'varying vec2 p;uniform float k;void main(){float r=length(p);gl_FragColor=vec4(.03,.04,.05,smoothstep(1.-k*.72,1.12-k*.5,r)*step(.01,k));}' })); this.vig.position.z = -.45; this.vig.renderOrder = 99; this.vig.layers.set(INTERIOR); this.vig.visible = false; app.camera.add(this.vig);
    r.xr.addEventListener('sessionstart', () => { this.active = true; this.need = 3; this.base = null; b.textContent = 'Leave VR'; app.ui.panel.visible = !document.getElementById('card').hidden; }); r.xr.addEventListener('sessionend', () => { this.active = this.live = false; b.textContent = 'Enter VR'; app.ui.panel.visible = this.vig.visible = false; app.camera.position.set(0, 0, 0); app.size(); }); this.prev = {}; this.lastA = [null, null]; this.angle = 0; this.kv = 0;
  }
  async enter() { try { const s = await navigator.xr.requestSession('immersive-vr', { optionalFeatures: ['local-floor'] }); this.app.sound.init(); await this.app.renderer.xr.setSession(s); } catch (e) { this.app.ui.say('VR did not start', String(e.message || e).slice(0, 80), 8, false); } }
  recentre() { this.need = 1; }
  update(dt, frame) {
    if (!this.active || !frame) return; const app = this.app, r = app.renderer, ref = r.xr.getReferenceSpace(); if (!ref) return; this.base ||= ref;
    if (this.need) { const p = frame.getViewerPose(this.base); if (p && --this.need === 0) { const o = p.transform.orientation, y = Math.atan2(2 * (o.w * o.y + o.x * o.z), 1 - 2 * (o.y * o.y + o.x * o.x)), t = p.transform.position; r.xr.setReferenceSpace(this.base.getOffsetReferenceSpace(new XRRigidTransform({ x: t.x, y: t.y, z: t.z }, { x: 0, y: Math.sin(y / 2), z: 0, w: Math.cos(y / 2) }))); } }
    const H = {}; r.xr.getSession().inputSources.forEach((s, i) => { if (s.gamepad && s.handedness !== 'none') H[s.handedness] = { g: s.gamepad, grip: this.grips[i] }; });
    const ed = (k, v, f) => { if (v && !this.prev[k]) f(); this.prev[k] = v; }, btn = (h, i) => !!H[h]?.g.buttons[i]?.pressed, val = (h, i) => H[h]?.g.buttons[i]?.value || 0, ax = (h, i) => H[h]?.g.axes[i] || 0, F = a => app.input.fire(a);
    ed('A', btn('right', 4), () => app.state === 'run' ? F('ignite') : app.retry()); ed('B', btn('right', 5), () => app.state === 'done' ? app.nextUp() : F('hand')); ed('X', btn('left', 4), () => F('ghost')); ed('Y', btn('left', 5), () => this.recentre()); ed('T', val('right', 0) > .7, () => app.state === 'ready' && app.go());
    ed('gu', ax('left', 3) < -.7, () => F('up')); ed('gd', ax('left', 3) > .7, () => F('down')); ed('sl', ax('left', 2) < -.7, () => F('indL')); ed('sr', ax('left', 2) > .7, () => F('indR'));
    this.ctl.gas = val('right', 0); this.ctl.brake = clamp((ax('right', 3) - .12) / .85, 0, 1); this.ctl.clutch = val('left', 0);
    // grab the rim: hand angle about the hub turns the wheel
    let n = 0, d = 0; const tilt = app.cockpit.wheelTilt, v = this._v ||= new THREE.Vector3(); ['left', 'right'].forEach((h, k) => { const o = H[h]; if (!o || !btn(h, 1)) { this.lastA[k] = null; return; } o.grip.getWorldPosition(v); tilt.worldToLocal(v); const R = Math.hypot(v.x, v.y); if (R < .05 || this.lastA[k] === null && (R > .36 || Math.abs(v.z) > .3)) return; const a = Math.atan2(v.y, v.x); if (this.lastA[k] !== null) { let q = a - this.lastA[k]; if (q > Math.PI) q -= 2 * Math.PI; if (q < -Math.PI) q += 2 * Math.PI; d += q; n++; } this.lastA[k] = a; });
    if (n) this.angle = clamp(this.angle - d / n, -7.4, 7.4); else if (this.lastA[0] === null && this.lastA[1] === null) this.angle -= this.angle * Math.min(1, dt * Math.min(3, app.car.mph * .22)); this.ctl.steer = this.angle / 7.4; this.live = !!(H.left || H.right) && !app.input.usingPad;
    const turn = Math.abs(app.car.latG) * 1.6 + Math.abs(app.car.longA) * .05; this.kv += ((app.vignette && app.state === 'run' ? clamp(turn, 0, .85) : 0) - this.kv) * Math.min(1, dt * 4); this.vig.visible = this.kv > .02; this.vig.material.uniforms.k.value = this.kv;
  }
}
