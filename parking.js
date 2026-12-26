import * as THREE from './sim/three.js';
import { loadAssets } from './sim/assets.js';
const { CAR, D, K, step, at, corners, gap, run, lessons } = window.PG, $ = s => document.querySelector(s), V = (x, y, z = 0) => new THREE.Vector3(x, z, -y);

/* One entry per path segment. aim = the point the arrow marks, in both views. mirror = which one to watch. */
const T = {
  'reverse-bay': { name: 'Reverse into a bay (45°)', cam: [0.6, 0.6, 13.5], steps: [
    { do: 'Drive past your bay, about a metre from the lines', look: 'Stop when the bay is just behind your shoulder.', mirror: 'L', aims: [[[1.25, 0], 'your bay starts here']] },
    { do: 'Full lock right, creep forward to 45°', look: 'Stop when the near corner of your bay shows in the left mirror.', mirror: 'L', aims: [[[-1.25, 0], 'near corner']] },
    { do: 'Wheels straight. Look all round, then reverse', look: 'Keep the car heading at the bay. The corner comes closer in the mirror.', mirror: 'L', aims: [[[-1.25, 0], 'near corner']] },
    { do: 'Full lock left, reverse slowly', look: 'Your back swings in round that corner. Stop when you are parallel with the lines.', mirror: 'L', aims: [[[-1.25, 0], 'keep a gap here'], [[-1.25, -2.6], 'now parallel with this line']] },
    { do: 'Wheels straight, reverse in', look: 'You want the same gap to the line in both mirrors.', mirror: 'L', aims: [[[-1.25, -4], 'even gap to this line']] }] },
  parallel: { name: 'Parallel park (45°)', cam: [4.2, 2.6, 12], steps: [
    { do: 'Pull up level with the parked car, a metre away', look: 'Stop when the two cars are side by side.', mirror: 'L', aims: [[[2.05, 2.02], 'its back corner']] },
    { do: 'Look all round. Full lock left, reverse to 45°', look: 'Your front swings out to the right, so check for traffic.', mirror: 'L', aims: [[{ line: 0 }, 'kerb']] },
    { do: 'Wheels straight, reverse a little', look: 'Head for the kerb. Stop once your front is clear of the parked car.', mirror: 'L', aims: [[{ line: 0 }, 'kerb']] },
    { do: 'Full lock right, reverse until parallel', look: 'Your front swings in behind the parked car. Watch its back corner.', mirror: 'L', aims: [[{ line: 0 }, 'kerb runs level with you']] }] },
  'forward-bay': { name: 'Drive into a bay', cam: [1.4, 0.4, 13], steps: [
    { do: 'Stay wide and drive towards the bay', look: 'Pick a bay with space either side. You need more room than when reversing.', mirror: 'L', aims: [[[1.25, 0], 'near corner']], out: 'look ahead for this one' },
    { do: 'Full lock left, creep round', look: 'Watch the near corner. Your back wheels cut in closer than the front ones.', mirror: 'L', aims: [[[1.25, 0], 'back wheels must clear this']], out: 'look left for it, then in here' },
    { do: 'Wheels straight, roll in', look: 'Even gaps in both mirrors. Stop inside the lines.', mirror: 'L', aims: [[[1.25, -1], 'even gap to this line']] }] },
  'pull-up-right': { name: 'Pull up on the right', cam: [0.5, 3.4, 17], steps: [
    { do: 'Mirrors, right blind spot, signal if it helps', look: 'Only cross when nobody has to slow down.', mirror: 'R', aims: [[[20, 3.65], 'anyone behind?']] },
    { do: 'Steer gently right', look: 'Look well ahead for oncoming cars.', mirror: 'R', aims: [[{ line: 7.3 }, 'right kerb']], out: 'look ahead now, not in here' },
    { do: 'Straight across', look: 'Aim for a spot well up the kerb, not the kerb beside you.', mirror: 'R', aims: [[{ line: 7.3 }, 'right kerb']] },
    { do: 'Gently left to straighten up', look: 'Finish parallel, close to the kerb without touching it.', mirror: 'R', aims: [[{ line: 7.3 }, 'right kerb']] },
    { do: 'Roll forward and stop', look: 'The kerb should run level with the side of the car.', mirror: 'R', aims: [[{ line: 7.3 }, 'even gap to the kerb']] },
    { do: 'Look all round, reverse two car lengths', look: 'Mainly look out of the back window. Glance in the mirror to keep the gap even.', mirror: 'R', aims: [[{ line: 7.3 }, 'keep this gap even']] }] }
};
const ids = Object.keys(T), steerOf = s => !s.k ? 'straight' : s.k > 0 ? 'left' : 'right';

/* ---------- scene ---------- */
const R = new THREE.WebGLRenderer({ antialias: true }); R.outputColorSpace = THREE.SRGBColorSpace; R.shadowMap.enabled = true;
const S = new THREE.Scene(); S.background = new THREE.Color('#b9cede'); S.add(new THREE.HemisphereLight('#ffffff', '#7a7f78', 2.2));
const sun = new THREE.DirectionalLight('#fff3dd', 2.4); sun.position.set(-9, 18, 8); sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048); Object.assign(sun.shadow.camera, { left: -20, right: 20, top: 20, bottom: -20 }); S.add(sun);
const top = new THREE.PerspectiveCamera(38, 1.5, .1, 200), mir = new THREE.PerspectiveCamera(46, 1, .12, 200), world = new THREE.Group(); S.add(world);
const mat = c => new THREE.MeshLambertMaterial({ color: c }), white = mat('#f3f3ee');
const slab = (x0, y0, x1, y1, h, z, m) => { const o = new THREE.Mesh(new THREE.BoxGeometry(x1 - x0, h, y1 - y0), m); o.position.copy(V((x0 + x1) / 2, (y0 + y1) / 2, z + h / 2)); o.receiveShadow = true; world.add(o); };
let A = null; const carMesh = (colour, kind = 'hatchback') => {
  const g = new THREE.Group(), v = A?.vehicles?.[kind];
  if (v) { const m = v.material.body.clone(); m.color.set(colour); g.add(new THREE.Mesh(v.body, m), new THREE.Mesh(v.trim, v.material.trim)); }
  else { const b = new THREE.Mesh(new THREE.BoxGeometry(1.77, .75, 4.1), mat(colour)), c = new THREE.Mesh(new THREE.BoxGeometry(1.5, .55, 2.1), mat('#20272c')); b.position.y = .65; c.position.set(0, 1.25, .2); g.add(b, c); }
  g.traverse(o => { o.castShadow = true; }); return g;
};
const place = (g, p) => { const c = at(p, 1.3, 0); g.position.copy(V(...c)); g.rotation.y = p.h - Math.PI / 2; };
let me, trail;

function build(id) {
  world.clear(); const tar = mat('#54585b'), kerb = mat('#a9a79f'), grass = mat('#6d8a50');
  slab(-60, -60, 60, 60, .1, -.12, id.includes('bay') ? tar : grass);
  if (id.includes('bay')) { for (let i = -5; i <= 5; i++) { const x = i * 2.5 - 1.25; slab(x - .05, -5, x + .05, 0, .012, -.015, white); } slab(-13.8, -5.05, 11.3, -4.95, .012, -.015, white); slab(-30, -6.4, 30, -5.6, .12, -.02, kerb); slab(-30, 7, 30, 7.8, .12, -.02, kerb); slab(-30, -40, 30, -6.4, .1, -.01, grass); slab(-30, 7.8, 30, 40, .1, -.01, grass); }
  else { slab(-60, 0, 60, 7.3, .1, -.11, tar); slab(-60, -.15, 60, 0, .23, -.1, kerb); slab(-60, 7.3, 60, 7.45, .23, -.1, kerb); slab(-60, -2.2, 60, -.15, .11, 0, mat('#8d8c86')); slab(-60, 7.45, 60, 9.5, .11, 0, mat('#8d8c86')); for (let x = -58; x < 58; x += 6) slab(x, 3.6, x + 2, 3.7, .012, -.01, white); }
  lessons[id].cars.forEach((p, i) => { const g = carMesh(['#e9e9e4', '#23486f', '#7a1f24'][i % 3]); place(g, p); world.add(g); });
  me = carMesh('#d4141c'); world.add(me); trail = new THREE.Group(); world.add(trail);
}
function drawTrail(from, seg) { // where the back wheels will go in this step
  trail.clear(); if (!seg) return; for (const l of [-.75, .75]) { const n = 24, P = []; for (let i = 0; i <= n; i++) P.push(at(step(from, seg.d * i / n, seg.k), 0, l)); for (let i = 1; i <= n; i += 2) { const a = P[i - 1], b = P[i], o = new THREE.Mesh(new THREE.BoxGeometry(.11, .02, Math.hypot(a[0] - b[0], a[1] - b[1])), new THREE.MeshBasicMaterial({ color: '#ffd400' })); o.position.copy(V((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, .03)); o.lookAt(V(b[0], b[1], .03)); trail.add(o); } }
}

/* ---------- drawing both views ---------- */
let id = ids.includes(location.hash.slice(1)) ? location.hash.slice(1) : 'reverse-bay', mode = 'show', k = 0, pose, steer = 0, busy = false, raf = 0, score = [0, 0];
const mirrorPos = (p, side) => at(p, 1.72, side === 'L' ? 1.04 : -1.04);
function aimCams(p, st) {
  const [cx, cy, h] = T[id].cam; const c = $('#top'), as = c.clientWidth / c.clientHeight; top.aspect = as; top.position.copy(V(cx, cy - h * .55, h * Math.max(1, 1.45 / as))); top.up.set(0, 1, 0); top.lookAt(V(cx, cy, 0)); top.updateProjectionMatrix();
  // Looking backwards from the door mirror, turned a little outwards and down, then flipped left to right as a mirror does.
  const m = mirrorPos(p, st.mirror), out = (st.mirror === 'L' ? 1 : -1) * -12 * D, a = p.h + Math.PI + out, q = [m[0] + Math.cos(a), m[1] + Math.sin(a)]; mir.aspect = $('#mir').clientWidth / $('#mir').clientHeight; mir.position.copy(V(m[0], m[1], .98)); mir.up.set(0, 1, 0); mir.lookAt(V(q[0], q[1], .98 - Math.tan(13 * D))); mir.updateProjectionMatrix();
}
function paint(canvas, cam, flip) {
  const w = canvas.clientWidth, h = canvas.clientHeight, r = Math.min(2, devicePixelRatio); if (!w) return; if (canvas.width !== (w * r | 0) || canvas.height !== (h * r | 0)) { canvas.width = w * r; canvas.height = h * r; }
  R.setPixelRatio(1); R.setSize(canvas.width, canvas.height, false); R.render(S, cam); const g = canvas.getContext('2d'); g.setTransform(flip ? -1 : 1, 0, 0, 1, flip ? canvas.width : 0, 0); g.drawImage(R.domElement, 0, 0);
}
const project = (cam, el, p, flip) => { cam.updateMatrixWorld(); const v = p.clone().applyMatrix4(cam.matrixWorldInverse), n = p.clone().project(cam), x = (flip ? -n.x : n.x); return { x: (x + 1) / 2 * el.clientWidth, y: (1 - n.y) / 2 * el.clientHeight, seen: v.z < 0 && Math.abs(n.x) < .97 && Math.abs(n.y) < .97 }; };
const label = (x, y, t, w) => { const L = t.length * 8.2 + 18, X = Math.max(4, Math.min(w - L - 4, x - L / 2)); return `<rect x="${X}" y="${y - 13}" width="${L}" height="26" rx="6" fill="#111"/><text x="${X + L / 2}" y="${y + 1}" fill="#fff" font-size="15" font-weight="600" text-anchor="middle" dominant-baseline="middle" font-family="Overpass,Arial">${t}</text>`; };
let seenAim = false;
// The first thing on the step's list that is really visible in the mirror now, else the first on the list.
function pickAim(st) {
  const el = $('#mir'), see = p => project(mir, el, V(p[0], p[1], .02), true), m = mirrorPos(pose, st.mirror); let first;
  for (const [a, tag] of st.aims) {
    const pts = a.line === undefined ? [a] : Array.from({ length: 60 }, (_, i) => [m[0] - 10 + i / 2, a.line]); let best = null, bd = 1e9;
    for (const p of pts) { const q = see(p); if (q.seen) { const d = Math.hypot(q.x - el.clientWidth / 2, q.y - el.clientHeight * .6); if (d < bd) { bd = d; best = { p, tag, q }; } } }
    if (best) return best; first ??= { p: a.line === undefined ? a : [m[0] - 5, a.line], tag };
  }
  return first;
}
function render() {
  const st = T[id].steps[Math.min(k, T[id].steps.length - 1)]; place(me, pose); aimCams(pose, st);
  trail.visible = true; paint($('#top'), top, false); trail.visible = false; me.visible = true; paint($('#mir'), mir, true); trail.visible = true;
  const pick = pickAim(st), aim = pick.p, c = $('#top'), m = mirrorPos(pose, st.mirror), a = project(top, c, V(m[0], m[1], .98)), b = project(top, c, V(aim[0], aim[1], .02)), an = Math.atan2(b.y - a.y, b.x - a.x), hx = b.x - Math.cos(an) * 22, hy = b.y - Math.sin(an) * 22, show = mode !== 'drive';
  $('#topo').innerHTML = show ? `<line x1="${a.x}" y1="${a.y}" x2="${hx}" y2="${hy}" stroke="#111" stroke-width="10"/><line x1="${a.x}" y1="${a.y}" x2="${hx}" y2="${hy}" stroke="#ffd400" stroke-width="6"/><path d="M0 0L-26 -13L-26 13Z" transform="translate(${b.x} ${b.y}) rotate(${an / D})" fill="#ffd400" stroke="#111" stroke-width="2"/>${label(b.x, b.y + 30, pick.tag, c.clientWidth)}` : '';
  const q = pick.q || { seen: false }; seenAim = q.seen;
  $('#miro').innerHTML = !show ? '' : q.seen ? `<path d="M0 0L-19 -24H-8V-56H8V-24H19Z" transform="translate(${q.x} ${q.y})" fill="#ffd400" stroke="#111" stroke-width="2.5"/>${label(q.x, Math.max(56, q.y - 72), pick.tag, $('#mir').clientWidth)}` : label($('#mir').clientWidth / 2, $('#mir').clientHeight - 24, st.out || 'not in the mirror yet', $('#mir').clientWidth);
  $('#mcap').textContent = (st.mirror === 'L' ? 'Left' : 'Right') + ' door mirror';
}
const wheel = v => { steer = v; $('#wheel').style.transform = `rotate(${-v * 450}deg)`; };

/* ---------- lesson ---------- */
const act = $('#act'), btns = h => { act.innerHTML = `<div class="opts row" style="max-width:640px">${h}</div>`; };
function showStep() {
  cancelAnimationFrame(raf); busy = false; const l = lessons[id], st = T[id].steps, seg = l.segs[k];
  if (k >= st.length) { trail.clear(); $('#count').textContent = 'Parked'; $('#do').textContent = mode === 'quiz' ? `${score[0]} of ${score[1]} right first time` : 'That is the whole thing'; $('#look').textContent = id === 'pull-up-right' ? 'To finish on a test: check all round, signal left if it helps, and move back over when it is clear.' : 'Not straight? On your test you can pull out a little and correct it, with checks all round first.'; wheel(0); render(); btns(`<button id="again">Again</button>${mode === 'show' ? '<button class="go" id="q">Now test me</button>' : '<button class="go" id="d">Now drive it</button>'}`); $('#again').onclick = () => start(); if ($('#q')) $('#q').onclick = () => start('quiz'); if ($('#d')) $('#d').onclick = () => start('drive'); return; }
  pose = run(l.start, l.segs)[k]; drawTrail(pose, mode === 'show' ? seg : null); const s = st[k], dir = seg.d < 0 ? 'Reverse' : 'Forward';
  $('#count').textContent = `Step ${k + 1} of ${st.length}. ${dir}`;
  if (mode === 'show') { $('#do').textContent = s.do; $('#look').textContent = s.look; wheel(seg.k ? Math.sign(seg.k) * (Math.abs(seg.k) / K) : 0); btns(`<button id="bk"${k ? '' : ' disabled'}>Back</button><button class="go" id="go">Do it</button>`); $('#bk').onclick = () => { k--; showStep(); }; $('#go').onclick = move; $('#go').focus({ preventScroll: true }); }
  else { $('#do').textContent = seg.d < 0 ? 'Next you reverse. Where does the wheel go?' : 'Next you go forward. Where does the wheel go?'; $('#look').textContent = 'Look at both views first.'; wheel(0); btns(['left', 'straight', 'right'].map(o => `<button data-o="${o}">${o === 'straight' ? 'Straight' : 'Steer ' + o}</button>`).join('')); let tried = false; act.querySelectorAll('button').forEach(b => b.onclick = () => { const ok = b.dataset.o === steerOf(seg); if (!tried) { tried = true; score[1]++; if (ok) score[0]++; } if (!ok) { b.classList.add('wrong'); b.disabled = true; $('#look').textContent = seg.d < 0 && seg.k ? 'Not that one. In reverse, the back of the car goes the way you steer.' : 'Not that one. Try again.'; return; } b.classList.add('right'); $('#do').textContent = s.do; $('#look').textContent = s.look; wheel(seg.k ? Math.sign(seg.k) * (Math.abs(seg.k) / K) : 0); drawTrail(pose, seg); setTimeout(move, 700); }); }
  render();
}
function move() {
  if (busy) return; busy = true; act.querySelectorAll('button').forEach(b => b.disabled = true); const l = lessons[id], seg = l.segs[k], from = pose, dur = matchMedia('(prefers-reduced-motion:reduce)').matches ? 1 : Math.max(1600, Math.abs(seg.d) * 950); let t0;
  const f = t => { t0 ??= t; const u = Math.min(1, (t - t0) / dur), e = u * u * (3 - 2 * u); pose = step(from, seg.d * e, seg.k); render(); if (u < 1) raf = requestAnimationFrame(f); else { busy = false; $('#count').textContent = 'Stop here. Look at where the arrow is in the mirror'; btns('<button id="rp">Watch that again</button><button class="go" id="nx">Next step</button>'); $('#rp').onclick = () => { pose = from; busy = false; move(); }; $('#nx').onclick = () => { k++; showStep(); }; $('#nx').focus({ preventScroll: true }); } }; raf = requestAnimationFrame(f);
}

/* ---------- have a go ---------- */
const held = {}; const KEYS = { KeyA: 'l', ArrowLeft: 'l', KeyD: 'r', ArrowRight: 'r', KeyW: 'f', ArrowUp: 'f', KeyS: 'b', ArrowDown: 'b' };
addEventListener('keydown', e => { if (mode === 'drive' && KEYS[e.code]) { held[KEYS[e.code]] = 1; e.preventDefault(); } }); addEventListener('keyup', e => { if (KEYS[e.code]) held[KEYS[e.code]] = 0; }); addEventListener('blur', () => { for (const h in held) held[h] = 0; });
function verdict() {
  const c = corners(pose), l = lessons[id];
  if (id.includes('bay')) { const inn = c.every(p => p[1] < .05 && p[1] > -5.05), n = Math.round((c[0][0] + c[1][0] + c[2][0] + c[3][0]) / 4 / 2.5) * 2.5, ok = c.every(p => Math.abs(p[0] - n) < 1.25); return inn && ok ? n === 0 ? 'Parked. Inside the lines.' : 'Inside the lines, but not the bay you started for. Any bay is fine if the examiner says so.' : 'Not inside the lines yet. Pull out a little and correct it.'; }
  const kerbY = id === 'parallel' ? 0 : 7.3, d = Math.min(...c.map(p => Math.abs(p[1] - kerbY))), tilt = Math.abs(Math.sin(pose.h)) / D * 1; return d > .6 ? `You are ${d.toFixed(1)} m from the kerb. Get closer.` : tilt > 5 ? 'Close to the kerb, but not straight.' : id === 'parallel' && Math.min(...c.map(p => p[0])) > 2.05 + 8.2 ? 'Neat, but too far back. Finish within about two car lengths.' : `Good. Straight, and ${Math.round(d * 100)} cm from the kerb.`;
}
function drive() {
  cancelAnimationFrame(raf); trail.clear(); k = lessons[id].segs.findIndex(s => s.d < 0); if (k < 0 || id === 'forward-bay') k = 0; pose = { ...(id === 'forward-bay' || id === 'pull-up-right' ? lessons[id].start : run(lessons[id].start, lessons[id].segs)[id === 'reverse-bay' ? 0 : 1]) }; if (id === 'pull-up-right') k = 4; wheel(0); let last, hit = false;
  $('#count').textContent = 'Your turn. Slow is fine'; $('#do').textContent = T[id].name; $('#look').textContent = 'Hold the buttons, or use W A S D. The wheel stays where you leave it.';
  act.innerHTML = '<div class="hold"><button data-h="l">Left</button><button data-h="f">Forward</button><button data-h="b">Reverse</button><button data-h="r">Right</button></div><div class="opts row" style="max-width:640px"><button id="rs">Start again</button><button id="ct">Straighten wheel</button><button class="go" id="ck">Am I parked?</button></div>';
  act.querySelectorAll('[data-h]').forEach(b => { b.onpointerdown = e => { b.setPointerCapture(e.pointerId); held[b.dataset.h] = 1; }; b.onpointerup = b.onpointercancel = b.onlostpointercapture = () => { held[b.dataset.h] = 0; }; b.oncontextmenu = e => e.preventDefault(); });
  $('#rs').onclick = drive; $('#ct').onclick = () => wheel(0); $('#ck').onclick = () => { $('#look').textContent = verdict(); };
  const obs = lessons[id].cars.map(corners), bad = p => { const c = corners(p); return obs.some(o => gap(c, o) < .02) ? 'You touched the other car.' : !id.includes('bay') && c.some(q => q[1] < 0 || q[1] > 7.3) ? 'You hit the kerb.' : ''; };
  const f = t => { if (mode !== 'drive') return; const dt = Math.min(.05, (t - (last ?? t)) / 1000); last = t; const s = (held.l ? 1 : 0) - (held.r ? 1 : 0), v = (held.f ? 1 : 0) - (held.b ? 1 : 0); if (s) { $('#wheel').style.transition = 'none'; wheel(Math.max(-1, Math.min(1, steer + s * dt * .9))); } else $('#wheel').style.transition = '';
    if (v) { const n = step(pose, v * 1.1 * dt, Math.abs(steer) < .02 ? 0 : steer * K), b = bad(n); if (b) { if (!hit) { hit = true; $('#look').textContent = b + ' Go back the other way, or start again.'; } } else { pose = n; if (hit) { hit = false; } } } render(); raf = requestAnimationFrame(f); }; raf = requestAnimationFrame(f);
}
function start(m = mode) { mode = m; k = 0; score = [0, 0]; for (const h in held) held[h] = 0; $('#wheel').style.transition = ''; menus(); mode === 'drive' ? drive() : showStep(); }
function menus() {
  $('#which').innerHTML = ids.map(i => `<button data-i="${i}" aria-pressed="${i === id}">${T[i].name}</button>`).join(''); $('#modes').innerHTML = [['show', 'Show me'], ['quiz', 'Test me'], ['drive', 'Have a go']].map(([m, n]) => `<button data-m="${m}" aria-pressed="${m === mode}">${n}</button>`).join('');
  $('#which').querySelectorAll('button').forEach(b => b.onclick = () => { id = b.dataset.i; history.replaceState(null, '', '#' + id); build(id); start('show'); }); $('#modes').querySelectorAll('button').forEach(b => b.onclick = () => start(b.dataset.m));
}
build(id); start(); new ResizeObserver(() => render()).observe($('#top'));
loadAssets({ anisotropy: 4 }).then(a => { A = a; build(id); if (mode === 'drive') drive(); else if (!busy) showStep(); });
// For the automatic checks only.
window.__pk = { ids, T, lessons, go(i, m) { id = i; build(id); start(m || 'show'); }, end(n) { k = n; pose = run(lessons[id].start, lessons[id].segs)[n + 1]; const r = []; render(); return { seen: seenAim }; }, get pose() { return pose; }, held, verdict, wheel };
