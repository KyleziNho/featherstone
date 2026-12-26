/* Featherstone test trainer. Data comes from data/*.js, see CONTRACT.md. */
const RB = window.FS_ROUNDABOUTS || [], RT = window.FS_ROUTES || [], META = window.FS_ROUTES_META || {}, CO = window.FS_COACH || {};
const $ = s => document.querySelector(s), app = $('#app');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const url = u => /^https?:\/\//.test(u || '') ? esc(u) : '';
const src = (u, t = 'Source') => url(u) ? `<a href="${url(u)}" target="_blank" rel="noopener">${esc(t)}</a>` : '';
const shuffle = a => { a = [...a]; for (let i = a.length - 1; i > 0; i--) { const j = Math.random() * (i + 1) | 0;[a[i], a[j]] = [a[j], a[i]]; } return a; };
const cap = s => s ? s[0].toUpperCase() + s.slice(1) : s;

const USE = {}; RB.forEach(r => { USE[r.id] = RT.filter(t => t.steps.some(s => s.rb === r.id)).length; });
const byUse = () => [...RB].sort((a, b) => USE[b.id] - USE[a.id] || a.priority - b.priority || a.km - b.km);
const used = r => USE[r.id] ? `On ${USE[r.id]} of ${RT.length} practice routes` : 'Not on these routes';
/* ---------- memory ---------- */
const KEY = 'fs-app';
let S = { cards: {}, done: {}, voice: false };
try { S = { ...S, ...JSON.parse(localStorage.getItem(KEY) || '{}') }; } catch { }
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(S)); } catch { } };
const simRuns = () => { try { return JSON.parse(localStorage.getItem('fs-sim') || '[]'); } catch { return []; } };
const dayKey = (d = new Date()) => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
const TEST = new Date(2027, 0, 6);
const daysLeft = () => { const n = new Date(); return Math.round((TEST - new Date(n.getFullYear(), n.getMonth(), n.getDate())) / 864e5); };
// Boxes: wrong answers return in the same session or soon; right ones wait longer. Gaps are short because the test is close.
const WAIT = [0, 10 * 60e3, 20 * 36e5, 2 * 864e5, 4 * 864e5];
function mark(id, ok) {
  const c = S.cards[id] || { box: 0, n: 0, y: 0 };
  c.n++; if (ok) c.y++; c.box = ok ? Math.min(4, c.box + 1) : 0; c.due = Date.now() + WAIT[c.box]; S.cards[id] = c; save();
}
const tick = m => { (S.done[dayKey()] ||= {})[m] = 1; save(); };
const isDone = m => !!S.done[dayKey()]?.[m];

/* ---------- voice ---------- */
const speak = t => { if (!S.voice || !window.speechSynthesis) return; speechSynthesis.cancel(); const u = new SpeechSynthesisUtterance(t); u.lang = 'en-GB'; speechSynthesis.speak(u); };
const vb = $('#voice'), vbDraw = () => { vb.textContent = S.voice ? 'Voice on' : 'Voice off'; vb.setAttribute('aria-pressed', S.voice); };
vb.onclick = () => { S.voice = !S.voice; save(); vbDraw(); speak('At the roundabout, take the second exit.'); }; vbDraw();

/* ---------- aerial photo with overlay ---------- */
const my = lat => Math.log(Math.tan(Math.PI / 4 + lat * Math.PI / 360));
const xy = (rb, p) => { const b = rb.imgBox; return [(p[1] - b.w) / (b.e - b.w) * 1000, (my(b.n) - my(p[0])) / (my(b.n) - my(b.s)) * 1000]; };
const arm = (rb, id) => rb.arms.find(a => a.id === id);
const svview = (p, h) => `https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=${p[0]},${p[1]}&heading=${Math.round(h)}`;
const ordinal = n => ['', '1st', '2nd', '3rd'][n] || n + 'th';

function photo(rb, from) {
  // Turned so that the road you arrive on is always at the bottom, like the view through the windscreen.
  const a = from && arm(rb, from), rot = a ? 180 - a.bearing : 0;
  const el = document.createElement('div'); el.className = 'disc';
  el.innerHTML = `<div class="turn" style="transform:rotate(${rot}deg)"><img alt="Aerial photo of ${esc(rb.name)}" src="${esc(rb.img)}"><svg viewBox="0 0 1000 1000"><polyline id="trk" fill="none" stroke="#ffd400" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><g id="exs"></g><g id="car" visibility="hidden"><rect x="-19" y="-10" width="38" height="20" rx="6" fill="#d4141c" stroke="#fff" stroke-width="3"/><circle id="sl" cx="13" cy="-11" r="7" fill="#ff9d00"/><circle id="sr" cx="13" cy="11" r="7" fill="#ff9d00"/></g></svg></div>`;
  el.rot = rot; return el;
}
// Markers sit on the exit road itself: the furthest point of a real path out by that road that is inside the round photo.
function pinAt(rb, a) {
  const m = rb.moves.find(m => m.to === a.id && m.path?.length > 1), at = xy(rb, a.exit || a.entry); if (!m) return at;
  const pts = m.path.map(p => xy(rb, p)); let best = at;
  let k = 0, d = 1e9; pts.forEach((p, i) => { const e = Math.hypot(p[0] - at[0], p[1] - at[1]); if (e < d) { d = e; k = i; } });
  for (const p of pts.slice(k)) if (Math.hypot(p[0] - 500, p[1] - 500) < 425) best = p;
  return best;
}
function pins(el, rb, label, onTap) {
  const g = el.querySelector('#exs'); g.innerHTML = '';
  rb.arms.forEach((a, i) => {
    const [x, y] = pinAt(rb, a); const t = label(a, i); if (!t) return;
    const n = document.createElementNS('http://www.w3.org/2000/svg', 'g'); n.setAttribute('class', 'ex'); n.dataset.arm = a.id;
    n.innerHTML = `<circle cx="${x}" cy="${y}" r="33" fill="#fff" stroke="#111" stroke-width="4"/><text x="${x}" y="${y}" fill="#111" transform="rotate(${-el.rot} ${x} ${y})">${esc(t)}</text>`;
    if (onTap) { n.setAttribute('tabindex', 0); n.setAttribute('role', 'button'); n.setAttribute('aria-label', 'Exit ' + t); n.onclick = () => onTap(a.id); n.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); onTap(a.id); } }; }
    g.append(n);
  });
}
const flash = (el, id, cls) => { const c = el.querySelector(`.ex[data-arm="${CSS.escape(id)}"] circle`); if (c) c.setAttribute('fill', cls === 'ok' ? '#5fd39a' : '#ff8a86'); };
let playId = 0;
function play(el, rb, mv, cap$) {
  const me = ++playId, pts = mv.path.map(p => xy(rb, p)), L = [0];
  for (let i = 1; i < pts.length; i++) L[i] = L[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
  const T = L[L.length - 1], near = (q) => { let b = 0, d = 1e9; pts.forEach((p, i) => { const e = Math.hypot(p[0] - q[0], p[1] - q[1]); if (e < d) { d = e; b = i; } }); return L[b]; };
  const i0 = rb.arms.findIndex(a => a.id === mv.from), n = rb.arms.length, enter = near(xy(rb, arm(rb, mv.from).entry));
  // Exit signal goes on after passing the last road you could leave by before yours.
  let off = enter;
  if (mv.exitNo > 1) { let j = rb.arms.findIndex(a => a.id === mv.to); for (let k = 1; k < n; k++) { const p = rb.arms[(j - k + n * 2) % n]; if (p.id === mv.from) break; if (p.oneWay !== 'in' && p.exit) { off = Math.max(enter, near(xy(rb, p.exit))); break; } } }
  const car = el.querySelector('#car'), sl = el.querySelector('#sl'), sr = el.querySelector('#sr'), trk = el.querySelector('#trk');
  car.setAttribute('visibility', 'visible'); let t0; const dur = Math.max(5000, T * 6.5); let last = '';
  const step = t => {
    if (me !== playId || !el.isConnected) return; t0 ??= t; const s = Math.min(1, (t - t0) / dur) * T;
    let i = 1; while (i < L.length - 1 && L[i] < s) i++; const f = (s - L[i - 1]) / ((L[i] - L[i - 1]) || 1), a = pts[i - 1], b = pts[i], x = a[0] + (b[0] - a[0]) * f, y = a[1] + (b[1] - a[1]) * f;
    car.setAttribute('transform', `translate(${x} ${y}) rotate(${Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI})`);
    trk.setAttribute('points', pts.slice(0, i).concat([[x, y]]).map(p => p.join()).join(' '));
    const sig = s >= off ? mv.signalOff || 'left' : mv.signalOn, on = (t / 330 | 0) % 2;
    sl.setAttribute('visibility', sig === 'left' && on ? 'visible' : 'hidden'); sr.setAttribute('visibility', sig === 'right' && on ? 'visible' : 'hidden');
    const c = s < enter ? `Approach: ${mv.signalOn === 'none' ? 'no signal' : 'signal ' + mv.signalOn}. Mirrors, slow, look right.` : s < off ? 'Keep your lane. Watch for the exit before yours.' : 'Mirrors, signal left, leave.';
    if (cap$ && c !== last) { cap$.textContent = last = c; speak(c); }
    if (s < T) requestAnimationFrame(step);
  }; requestAnimationFrame(step);
}

/* ---------- cards. each: draw(box, finish) ---------- */
// The one place that decides if a quiz may ask for the lane: only when the arrows were seen. game/tools/check-lanes.mjs tests this line.
const laneAsked = (a, m) => a.lanesIn > 1 && !!m.lane && /seen/.test(m.laneSource || '');
const laneNote = (a, m) => !m.lane ? '<p class="lane unsure"><b>Lane not known here.</b> Follow the signs and arrows.</p>' : a.lanesIn < 2 ? '<p class="lane">One lane in.</p>' : /seen/.test(m.laneSource || '') ? `<p class="lane"><b>${cap(esc(m.lane))} lane.</b> Confirmed from arrows in the 2025 photo.</p>` : a.painted ? `<p class="lane unsure"><b>Road names are painted in the lanes here. Follow your road name.</b> General rule: ${esc(m.lane)} lane, not confirmed.</p>` : `<p class="lane unsure">General rule: ${esc(m.lane)} lane, not confirmed.</p>`;
const askable = rb => rb.moves.filter(m => m.path?.length > 1 && arm(rb, m.from) && arm(rb, m.to) && m.from !== m.to);
function rbCard(rb, mv, id = `rb:${rb.id}:${mv.from}:${mv.to}`) {
  return {
    id, skill: 'Roundabouts', draw(box, finish) {
      const from = arm(rb, mv.from), to = arm(rb, mv.to); let miss = 0;
      box.innerHTML = `<div class="split"><div id="pic"></div><div><h2>${esc(rb.name)}</h2><p>You arrive at the bottom, on ${esc(from.name)}. The examiner says:</p><p class="say"><b>“At the roundabout, take the ${ordinal(mv.exitNo)} exit.”</b></p><div id="q"></div></div></div>`;
      speak(`At the roundabout, take the ${ordinal(mv.exitNo)} exit.`);
      const pic = photo(rb, mv.from), q = box.querySelector('#q'), L = 'ABCDEFGHJK'; box.querySelector('#pic').append(pic);
      const lanes = [...new Set(['left', ...(from.lanesIn > 2 ? ['middle'] : []), 'right'])], laneOK = String(mv.lane || '').toLowerCase();
      const steps = [
        { ask: 'Tap that exit on the photo.', tap: 1 },
        laneAsked(from, mv) && { ask: 'Which lane? (Arrows seen in the photo)', o: lanes, ok: o => laneOK.split(/[|\/, ]+/).includes(o), tell: laneOK },
        { ask: 'Signal as you approach?', o: ['left', 'none', 'right'], ok: o => o === mv.signalOn, tell: mv.signalOn }].filter(Boolean);
      const next = () => {
        const s = steps.shift(); if (!s) return end();
        q.innerHTML = `<h3 style="margin-top:18px">${s.ask}</h3>` + (s.o ? `<div class="opts row">${s.o.map(o => `<button data-o="${o}">${cap(o)}</button>`).join('')}</div>` : '');
        pins(pic, rb, (a, i) => a.oneWay === 'in' || !a.exit || a.id === mv.from ? '' : L[i], s.tap ? id2 => {
          const ok = id2 === mv.to; if (!ok) miss++; flash(pic, mv.to, 'ok'); if (!ok) flash(pic, id2, 'no'); q.innerHTML = `<p class="say"><b class="${ok ? 'y' : 'n'}">${ok ? 'Yes.' : 'Not that one.'}</b> Count clockwise from where you join: your exit is ${ordinal(mv.exitNo)}, ${esc(to.name)}.</p>`; setTimeout(next, ok ? 900 : 2600);
        } : null);
        if (!s.tap) flash(pic, mv.to, 'ok');
        q.querySelectorAll('button').forEach(b => b.onclick = () => { const ok = s.ok(b.dataset.o); if (!ok) miss++; q.querySelectorAll('button').forEach(z => { z.disabled = true; if (s.ok(z.dataset.o)) z.classList.add('right'); }); if (!ok) b.classList.add('wrong'); setTimeout(next, ok ? 600 : 1900); });
      };
      const end = () => {
        q.innerHTML = `<p class="say"><b id="cap" class="${miss ? 'n' : 'y'}"></b></p>${mv.note ? `<p style="margin-top:14px">${esc(mv.note)}</p>` : ''}${rb.gotcha ? `<p style="margin-top:14px"><b>Watch for:</b> ${esc(rb.gotcha)}</p>` : ''}${laneNote(from, mv)}<div class="opts row"><button id="ag">Play again</button><button class="go" id="nx">Next</button></div><p class="mute" style="margin-top:14px"><a target="_blank" rel="noopener" href="${esc(svview(from.entry, from.bearing + 180))}">See it from the driver's seat (Street View)</a></p>`;
        const c = q.querySelector('#cap'); play(pic, rb, mv, c); q.querySelector('#ag').onclick = () => play(pic, rb, mv, c); q.querySelector('#nx').onclick = () => finish(!miss); q.querySelector('#nx').focus();
      }; next();
    }
  };
}
// Real trouble spots from data/hotspots.json. Spots nobody else has backed up are left out.
let SPOTS = [];
const spotCard = s => ({
  id: 'sp:' + s.id, skill: 'Trouble spots', draw(box, finish) {
    const other = shuffle(SPOTS.filter(o => o.fault !== s.fault && o.what !== s.what)), wrong = []; for (const o of other) if (wrong.length < 2 && !wrong.some(w => w.fault === o.fault)) wrong.push(o);
    box.innerHTML = `<div class="split"><div><div class="disc"><div class="turn" id="spm" style="transform:rotate(${-s.heading}deg)"></div><svg viewBox="0 0 1000 1000" style="pointer-events:none;z-index:900"><path d="M500 560l46 92h-30v120h-32V652h-30z" fill="#ffd400" stroke="#111" stroke-width="8" stroke-linejoin="round"/></svg></div><p class="mute" style="text-align:center;margin-top:8px">You arrive along the arrow. Imagery: Esri, Maxar, Earthstar Geographics</p></div><div><h2>${esc(s.name)}</h2><p class="mute">${s.routes.includes('rio-10') ? 'On your VR route. ' : ''}On ${s.routes.length} of ${RT.length} practice routes</p><div id="q"><h3 style="margin-top:18px">What goes wrong here?</h3><div class="opts">${shuffle([s, ...wrong]).map(o => `<button data-id="${esc(o.id)}">${esc(o.what)}</button>`).join('')}</div></div></div></div>`;
    const m = L.map(box.querySelector('#spm'), { zoomControl: false, attributionControl: false, dragging: false, scrollWheelZoom: false, doubleClickZoom: false, touchZoom: false, keyboard: false, boxZoom: false }).setView([s.lat, s.lon], 18); L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}', { maxZoom: 19 }).addTo(m);
    const q = box.querySelector('#q'); q.querySelectorAll('button').forEach(b => b.onclick = () => {
      const ok = b.dataset.id === s.id; q.innerHTML = `<p class="say"><b class="${ok ? 'y' : 'n'}">${ok ? 'Yes.' : 'Not here.'}</b> ${esc(s.what)}</p><h3 style="margin-top:18px">Do this</h3><ol>${s.do.map(d => `<li>${esc(d)}</li>`).join('')}</ol>${(s.conflicts || []).length && !s.resolved ? '<p class="lane unsure">Not everything here is confirmed. Ask your instructor about this one.</p>' : ''}<div class="opts row"><button class="go" id="nx">Next</button></div><p class="mute" style="margin-top:14px"><a target="_blank" rel="noopener" href="${esc(svview([s.lat, s.lon], s.heading))}">See it from the driver's seat (Street View)</a></p>`;
      speak(s.say); const n = q.querySelector('#nx'); n.onclick = () => { m.remove(); finish(ok); }; n.focus();
    });
  }
});
const spots = async () => { if (!SPOTS.length) { app.innerHTML = '<section><p>Loading the spots.</p></section>'; try { SPOTS = (await (await fetch('data/hotspots.json')).json()).spots.filter(s => s.confidence !== 'learner-only'); } catch { } } if (location.hash === '#spots') session(rank(SPOTS.map(spotCard)).slice(0, 6), null, '#drills'); };
const sceneCard = g => ({
  id: 'gw:' + g.id, skill: 'Go or hold', draw(box, finish) {
    box.innerHTML = `<h1 style="max-width:24ch">${esc(g.scene)}</h1><div class="opts" style="max-width:640px">${g.options.map((o, i) => `<button data-i="${i}">${esc(o)}</button>`).join('')}</div><div id="r"></div>`; speak(g.scene);
    box.querySelectorAll('[data-i]').forEach(b => b.onclick = () => { const ok = +b.dataset.i === g.answer; box.querySelectorAll('[data-i]').forEach(z => { z.disabled = true; if (+z.dataset.i === g.answer) z.classList.add('right'); }); if (!ok) b.classList.add('wrong'); after(box.querySelector('#r'), ok, (ok ? '' : g.kind === 'go' ? 'This was a carry-on moment. ' : g.kind === 'slow' ? 'This was a slow-down moment. ' : '') + g.why, g.rule, g.sourceUrl, finish); });
  }
});
function after(r, ok, why, rule, u, finish) {
  r.innerHTML = `<div class="say" style="max-width:640px"><b class="${ok ? 'y' : 'n'}">${ok ? 'Yes.' : 'Not this time.'}</b> ${esc(why)}<p class="mute">${esc(rule)} ${src(u)}</p></div><p style="margin-top:16px"><button class="go">Next</button></p>`;
  const b = r.querySelector('button'); b.onclick = () => finish(ok); b.focus();
}
const clashCard = (c, i) => ({
  id: 'cl:' + i, skill: 'Clashing advice', draw(box, finish) {
    box.innerHTML = `<h2>You've heard both. Say out loud how they fit together.</h2><div class="clash"><p>“${esc(c.heard1)}”</p><p>“${esc(c.heard2)}”</p></div><div id="r"><button class="go">Show me</button></div>`;
    box.querySelector('.go').onclick = () => { const r = box.querySelector('#r'); r.innerHTML = `<div class="say"><h3>${esc(c.truth)}</h3><p class="mute">${esc(c.rule)} ${src(c.sourceUrl)}</p></div><div class="opts row" style="max-width:480px"><button data-k="1" class="go">I had it</button><button data-k="">Still fuzzy</button></div>`; speak(c.truth); r.querySelectorAll('button').forEach(b => b.onclick = () => finish(!!b.dataset.k)); };
  }
});
const orderCard = (id, name, steps, foot, skill) => ({
  id: 'or:' + id, skill, draw(box, finish) {
    let at = 0, miss = 0; const mix = shuffle(steps.map((s, i) => ({ s, i })));
    box.innerHTML = `<h2>${esc(name)}: tap the steps in order</h2><div class="split" style="margin-top:12px"><div class="opts">${mix.map(m => `<button data-i="${m.i}">${esc(m.s.do)}</button>`).join('')}</div><div id="r" class="say">What comes first?</div></div>`;
    const r = box.querySelector('#r');
    box.querySelectorAll('[data-i]').forEach(b => b.onclick = () => {
      const s = steps[+b.dataset.i];
      if (s.do !== steps[at].do) { miss++; b.classList.add('wrong'); setTimeout(() => b.classList.remove('wrong'), 700); r.textContent = 'Not yet. Something comes before that.'; return; }
      b.disabled = true; b.classList.add('right'); b.prepend(`${++at}. `); r.innerHTML = `<b>${esc(s.look ? 'Look: ' + s.look : s.feel ? 'Feel: ' + s.feel : 'Good')}</b>`;
      if (at === steps.length) { r.innerHTML += `${foot ? `<p style="margin-top:12px">${esc(foot)}</p>` : ''}<p style="margin-top:14px"><button class="go">Next</button></p>`; r.querySelector('.go').onclick = () => finish(miss < 2); }
    });
  }
});
const tellCard = (c, i) => ({ id: 'st:' + i, skill: 'Car checks', draw(box, finish) { box.innerHTML = `<h1 style="max-width:26ch">${esc(c.q)}</h1><div id="r" style="margin-top:20px"><button class="go">Say it, then check</button></div>`; box.querySelector('.go').onclick = () => { const r = box.querySelector('#r'); r.innerHTML = `<div class="say">${esc(c.a)}</div><div class="opts row" style="max-width:480px"><button data-k="1" class="go">I had it</button><button data-k="">Missed some</button></div>`; r.querySelectorAll('button').forEach(b => b.onclick = () => finish(!!b.dataset.k)); }; } });

const parkSteps = p => p.steps.filter((s, i, a) => a.findIndex(z => z.do === s.do) === i);
const DECK = {
  rb: () => RB.filter(r => r.priority <= 2 && r.trueRoundabout !== false).flatMap(r => askable(r).map(m => rbCard(r, m))),
  gw: () => (CO.giveway || []).map(sceneCard), cl: () => (CO.contradictions || []).map(clashCard),
  pk: () => (CO.parking || []).map(p => orderCard(p.id, p.name, parkSteps(p), [p.failsTestIf && 'Serious fault if: ' + p.failsTestIf, p.note].filter(Boolean).join(' '), 'Parking')),
  st: () => [['flat', 'Moving off on the flat'], ['uphill', 'Moving off uphill'], ['roundabout', 'Pulling out at a roundabout']].map(([k, n]) => [k, n, (CO.stall || []).filter(s => s.start === k)]).filter(x => x[2].length).map(([k, n, a]) => orderCard('stall-' + k, n, a, '', 'Stalling')),
  bd: () => CO.bends?.length ? [orderCard('bends', 'Taking a bend', CO.bends.slice(0, 5).concat(CO.bends.slice(6, 7)), CO.bends[7] && `The one test of speed: ${CO.bends[7].do}`, 'Bends')] : [], tell: () => (CO.showTell || []).map(tellCard)
};
const rank = cards => { const now = Date.now(); return shuffle(cards).map(c => { const s = S.cards[c.id]; return { c, k: !s ? 1 : s.due <= now ? (s.box < 2 ? 0 : 1.5) : 3 }; }).sort((a, b) => a.k - b.k).map(x => x.c); };
const take = (k, n) => rank(DECK[k]()).slice(0, n);

/* ---------- sessions ---------- */
function session(cards, doneKey, back = '#today') {
  if (!cards.length) { app.innerHTML = '<section><h2>Nothing to practise here yet.</h2><p>The data for this drill did not load.</p></section>'; return; }
  let q = [...cards], res = [], redo = new Set();
  const draw = () => {
    playId++; if (!q.length) return end(); const c = q[0];
    app.innerHTML = `<section><div class="prog" aria-label="${res.length} of ${res.length + q.length} done">${res.map(r => `<i class="${r.ok ? 'y' : 'n'}"></i>`).join('')}${q.map((_, i) => `<i class="${i ? '' : 'c'}"></i>`).join('')}</div><div id="card"></div></section>`; scrollTo(0, 0);
    let fin = false; c.draw($('#card'), ok => { if (fin) return; fin = true; mark(c.id, ok); res.push({ c, ok }); q.shift(); if (!ok && !redo.has(c.id)) { redo.add(c.id); q.splice(Math.min(2, q.length), 0, c); } draw(); });
  };
  const end = () => {
    if (doneKey) tick(doneKey); const y = res.filter(r => r.ok).length, bad = [...new Set(res.filter(r => !r.ok).map(r => r.c.skill))];
    app.innerHTML = `<section><div class="sign"><div><h1>${y} of ${res.length} right</h1><p>${bad.length ? `Shakiest: ${esc(bad[0].toLowerCase())}. Those cards will come back first.` : 'Clean run. These will come back in a day or two.'}</p><a class="btn go" href="${back}">Done</a></div></div></section>`;
  }; draw();
}

/* ---------- views ---------- */
const simUrl = m => 'sim/index.html?mode=' + m;
function today() {
  const d = daysLeft(), r = RT.length ? RT[Math.abs(d) % RT.length] : null;
  const jobs = d <= 0 ? [['mix', '#warm', 'Three-card warm-up, then stop', '2 min']] : [['mix', '#mix', 'Mixed drill: eight quick cards', '6 min'], ['gap', '#gaps', 'Gap game: six good calls', '3 min'], ...(d > 1 && r ? [['route', '#route-' + r.id, 'Preview ' + r.name, '5 min']] : [])];
  const nx = jobs.find(j => !isDone(j[0])), sk = {};
  Object.entries(S.cards).forEach(([id, c]) => { const n = { rb: 'Roundabouts', gw: 'Go or hold', cl: 'Clashing advice', or: id.startsWith('or:stall') ? 'Stalling' : id === 'or:bends' ? 'Bends' : 'Parking', st: 'Car checks', gap: 'Gaps' }[id.split(':')[0]]; if (!n) return; const s = sk[n] ||= [0, 0]; s[0] += c.y; s[1] += c.n; });
  const runs = simRuns(), sim = {}; runs.forEach(x => (sim[x.mode] ||= []).push(+x.score || 0));
  const bars = [...Object.entries(sk).map(([n, [y, t]]) => [n, y / t * 100, `${y} of ${t}`]), ...Object.entries(sim).map(([m, a]) => { const l = a.slice(-3), v = l.reduce((p, c) => p + c, 0) / l.length; return ['Sim: ' + m, v, Math.round(v) + '/100']; })].sort((a, b) => a[1] - b[1]);
  app.innerHTML = `<section><div class="sign"><div><h1>${nx ? 'One thing next' : 'Done for today'}</h1><p>${nx ? esc(nx[2]) + '. About ' + nx[3] + '.' : 'Stop here if you like. Little and often beats one long slog.'}</p>${nx ? `<a class="btn go" data-job="${nx[0]}" href="${esc(nx[1])}">Start</a>` : `<a class="btn go" href="#gaps">Play the gap game</a>`}</div><div class="days">${d > 0 ? d : 0}<small>${d === 1 ? 'day' : 'days'} to 6 January</small></div></div>
  <ul class="todo">${jobs.map(j => `<li><a class="${isDone(j[0]) ? 'done' : ''}" data-job="${j[0]}" href="${esc(j[1])}"><i></i><span>${esc(j[2])}</span><small>${j[3]}</small></a></li>`).join('')}</ul>
  ${RB.length ? `<h2 style="margin-top:32px">Roundabouts to learn first</h2><div class="list near">${byUse().slice(0, 4).map(r => `<button data-id="${esc(r.id)}"><span class="ph" style="background-image:url('${esc(r.img)}')"></span><b>${esc(r.name)}</b></button>`).join('')}</div>` : ''}
  ${bars.length ? `<div class="skills"><h2>Weakest first</h2>${bars.map(([n, v, t]) => `<div><span>${esc(n)}</span><span class="bar"><b style="width:${v}%"></b></span><span class="mute">${esc(t)}</span></div>`).join('')}</div>` : ''}
  ${(META.roadworks || []).length ? `<details style="margin-top:28px"><summary>Roadworks: check again on 5 January</summary>${META.roadworks.map(w => `<p class="say"><b>${esc(w.title)}.</b> ${esc(w.detail)} ${src(w.sourceUrl)}</p>`).join('')}</details>` : ''}</section>`;
  app.querySelectorAll('[data-id]').forEach(b => b.onclick = () => location.hash = 'rb-' + b.dataset.id);
  
}
function rbList() {
  app.innerHTML = `<section><h1>Roundabouts near the test centre</h1><p style="margin-top:12px">Most used first. Your approach road is always at the bottom of the photo.</p><p class="pick"><button class="go" id="all">Quiz me on six</button></p><div class="list">${byUse().map(r => `<button data-id="${esc(r.id)}"><span class="ph" style="background-image:url('${esc(r.img)}')"></span><b>${esc(r.name)}</b><br><span class="mute">${used(r)}${r.signals ? '. Traffic lights' : ''}</span></button>`).join('')}</div></section>`;
  $('#all').onclick = () => session(take('rb', 6), null, '#roundabouts'); app.querySelectorAll('[data-id]').forEach(b => b.onclick = () => location.hash = 'rb-' + b.dataset.id);
}
function rbOne(id) {
  const rb = RB.find(r => r.id === id); if (!rb) return rbList(); const mv = askable(rb); let from = mv[0]?.from;
  app.innerHTML = `<section><div class="split"><div id="pic"></div><div><h1>${esc(rb.name)}</h1><p style="margin-top:10px">${esc(rb.gotcha)}</p><h3 style="margin-top:20px">I'm coming from</h3><div class="pick" id="fr"></div><h3>Tap an exit to drive it</h3><div id="info"></div><p class="pick"><button class="go" id="quiz">Quiz me on this one</button></p><p class="mute"><a id="sv" target="_blank" rel="noopener">Street View from this approach</a><br>Photo: ${esc(rb.imgCredit)}. Roads: © OpenStreetMap contributors. Confidence: ${esc(rb.confidence)}.</p></div></div></section>`;
  const draw = () => {
    playId++; const a = arm(rb, from), pic = photo(rb, from), M = mv.filter(m => m.from === from); $('#pic').replaceChildren(pic);
    $('#fr').innerHTML = rb.arms.filter(z => mv.some(m => m.from === z.id)).map(z => `<button data-f="${esc(z.id)}" aria-pressed="${z.id === from}">${esc(z.name)}</button>`).join(''); $('#fr').querySelectorAll('button').forEach(b => b.onclick = () => { from = b.dataset.f; draw(); });
    $('#info').innerHTML = '<p class="say">The numbers are the exit order, counted clockwise.' + (rb.arms.some(z => z.motorway) ? ' M is a motorway slip road: count it, but you will not take it on your test.' : '') + '</p>'; $('#sv').href = svview(a.entry, a.bearing + 180);
    pins(pic, rb, z => { const m = M.find(m => m.to === z.id); return m ? m.exitNo : z.motorway && z.oneWay !== 'in' ? 'M' : ''; }, to => {
      const m = M.find(m => m.to === to); if (!m) { $('#info').innerHTML = '<p class="say">Motorway slip road. It counts as an exit, but you will not take it on your test.</p>'; return; } $('#info').innerHTML = `<div class="say"><b id="cap"></b><p>${ordinal(m.exitNo)} exit, ${esc(arm(rb, to).name)}. </p>${laneNote(a, m)}${m.note ? `<p>${esc(m.note)}</p>` : ''}</div>`; play(pic, rb, m, $('#cap'));
     
    });
  }; $('#quiz').onclick = () => session(rank(mv.map(m => rbCard(rb, m))).slice(0, 5), null, '#rb-' + rb.id); if (from) draw();
}
const dist = (a, b) => Math.hypot((a[0] - b[0]) * 111320, (a[1] - b[1]) * 111320 * Math.cos(a[0] * Math.PI / 180));
function routeMove(rt, st) {
  const rb = RB.find(r => r.id === st.rb) || (st.kind === 'roundabout' && RB.find(r => dist(r.center, st.rbAt || st.at) < 130)); if (!rb || rb.trueRoundabout === false) return null;
  if (st.from && st.to) { const mv = askable(rb).find(m => m.from === st.from && m.to === st.to); return mv ? { rb, mv } : null; }
  let i = 0, d = 1e9; rt.path.forEach((p, k) => { const e = dist(p, st.at); if (e < d) { d = e; i = k; } });
  // Densify the nearby path, then find which arms it uses in and out.
  const pts = []; for (let k = Math.max(0, i - 25); k < Math.min(rt.path.length - 1, i + 40); k++) { const a = rt.path[k], b = rt.path[k + 1], n = Math.max(1, dist(a, b) / 6 | 0); for (let j = 0; j < n; j++) pts.push([a[0] + (b[0] - a[0]) * j / n, a[1] + (b[1] - a[1]) * j / n]); }
  let best = null; for (const m of askable(rb)) { const A = arm(rb, m.from), B = arm(rb, m.to); if (!A.entry || !B.exit) continue; let x = 1e9, xi = 0, y = 1e9; pts.forEach((p, k) => { const e = dist(p, A.entry); if (e < x) { x = e; xi = k; } }); pts.slice(xi).forEach(p => { y = Math.min(y, dist(p, B.exit)); }); if (x < 25 && y < 25 && (!best || x + y < best.s)) best = { s: x + y, m }; }
  return best && { rb, mv: best.m };
}
let map;
function routes(id) {
  const rt = RT.find(r => r.id === id) || RT[0]; if (!rt) { app.innerHTML = '<section><h2>Routes did not load.</h2></section>'; return; } let k = -1;
  app.innerHTML = `<section><h1>${esc(rt.name)}</h1><p class="pick"><label for="rsel">Route</label> <select id="rsel">${RT.map(r => `<option value="${esc(r.id)}"${r === rt ? ' selected' : ''}>${esc(r.name)} (${Math.round(r.minutes)} min, ${esc(r.confidence)} confidence)</option>`).join('')}</select></p><div class="split"><div id="map"></div><div><p class="mute">${(+rt.km).toFixed(1)} km, about ${Math.round(rt.minutes)} min. Unofficial route from ${src(rt.sourceUrl, rt.source)}, confidence ${esc(rt.confidence)}. Your examiner may go another way.</p><div id="stp"></div></div></div>${(META.notes || []).length ? `<details style="margin-top:20px"><summary>Where these routes come from</summary><ul class="mute">${META.notes.map(n => `<li>${esc(n)}</li>`).join('')}</ul></details>` : ''}</section>`;
  $('#rsel').onchange = e => location.hash = 'route-' + e.target.value;
  map = L.map('map', { zoomSnap: .5 }); const E = 'https://server.arcgisonline.com/ArcGIS/rest/services/';
  L.tileLayer(E + 'World_Imagery/MapServer/tile/{z}/{y}/{x}', { maxZoom: 19, attribution: 'Imagery: Esri, Maxar, Earthstar Geographics. Roads © OpenStreetMap contributors' }).addTo(map); L.tileLayer(E + 'Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}', { maxZoom: 19 }).addTo(map);
  L.polyline(rt.path, { color: '#111', weight: 9 }).addTo(map); const line = L.polyline(rt.path, { color: '#ffd400', weight: 5 }).addTo(map); map.fitBounds(line.getBounds(), { padding: [20, 20] });
  const dot = L.circleMarker(rt.path[0], { radius: 11, color: '#fff', weight: 4, fillColor: '#d4141c', fillOpacity: 1 }).addTo(map);
  const box = $('#stp'), draw = () => {
    playId++; if (k < 0) { box.innerHTML = `<div class="say"><h2>Drive it in your head</h2><p style="margin-top:8px">At each step, say your plan out loud. Then check it.</p></div><p style="margin-top:16px"><button class="go" id="n">Start the route</button></p>`; box.querySelector('#n').onclick = () => { k = 0; draw(); }; return; }
    if (k >= rt.steps.length) { tick('route'); box.innerHTML = `<div class="say"><h2>Route finished</h2></div><p style="margin-top:16px"><a class="btn go" href="#today">Done</a></p>`; return; }
    const s = rt.steps[k], hit = routeMove(rt, s); dot.setLatLng(s.at); map.setView(s.at, 17, { animate: !matchMedia('(prefers-reduced-motion:reduce)').matches }); speak(s.say);
    box.innerHTML = `<p class="mute">${k + 1} of ${rt.steps.length}</p><h2>“${esc(s.say)}”</h2><p class="mute">${esc(s.road)}</p><div id="tip"><p style="margin-top:16px"><button class="go" id="t">${hit ? 'Quiz this roundabout' : 'I said my plan'}</button></p></div><div class="opts row"><button id="b">Back</button><button id="n">Skip on</button></div><p class="mute" style="margin-top:12px"><a target="_blank" rel="noopener" href="${esc(svview(s.at, 0))}">Street View here</a></p>`;
    box.querySelector('#b').onclick = () => { k--; draw(); }; box.querySelector('#n').onclick = () => { k++; draw(); };
    box.querySelector('#t').onclick = () => {
      if (hit) { const d = document.createElement('section'), old = [...app.children]; old.forEach(o => o.hidden = true); app.append(d); const c = rbCard(hit.rb, hit.mv); c.draw(d, ok => { mark(c.id, ok); d.remove(); old.forEach(o => o.hidden = false); map.invalidateSize(); k++; draw(); }); scrollTo(0, 0); }
      else { $('#tip').innerHTML = `<div class="say">${esc(s.tip || 'Mirrors, signal, then act.')}</div>`; box.querySelector('#n').textContent = 'Next'; box.querySelector('#n').classList.add('go'); }
    };
  }; draw();
}
function drills() {
  app.innerHTML = `<section><h1>Pick a two-minute drill</h1><div class="tiles">${[['#spots', 'Trouble spots', 'Where people fail near Featherstone, and what to do'], ['#gaps', 'Gap game', 'Pull out at the right moment'], ['#hold', 'Go or hold?', 'Keep your speed, or let them through'], ['#clash', 'Clashing advice', 'Two things you were told, one rule that fits both'], ['parking.html', 'Parking, step by step', 'From above and in the mirror, with arrows'], ['#park', 'Parking order', 'Steps in the right order'], ['#stall', 'Stop stalling', 'Clutch sequence, by feel'], ['#bend', 'Bends', 'What to do, and when to do it'], ['#checks', 'Show me, tell me', 'The car safety questions'], ['#roundabouts', 'Roundabout photos', 'Exit and signal on the real thing']].map(t => `<a href="${t[0]}"><b>${t[1]}</b><span>${t[2]}</span></a>`).join('')}</div>${(CO.stallFix || []).length ? `<div class="say" style="margin-top:28px"><h2>If you stall</h2><ol>${CO.stallFix.map(s => `<li>${esc(typeof s === 'string' ? s : s.do || s.step)}</li>`).join('')}</ol></div>` : ''}${(CO.failReasons?.items || []).length ? `<h2 style="margin-top:32px">Top 5 reasons people fail</h2><ol>${CO.failReasons.items.slice(0, 5).map(f => `<li><b>${esc(f.reason)}.</b> ${esc(f.fix)}</li>`).join('')}</ol><p class="mute">${src(CO.failReasons.sourceUrl, 'DVSA, 2024 to 2025')}</p>` : ''}${(CO.test?.facts || []).length ? `<h2 style="margin-top:32px">What the test actually is</h2><ul>${CO.test.facts.map(f => `<li>${esc(f.fact)} <span class="mute">${src(f.sourceUrl)}</span></li>`).join('')}</ul>` : ''}</section>`;
}
function simView() {
  app.innerHTML = `<section><h1>The VR driving game is being built</h1><p style="margin-top:12px;max-width:60ch">It is automatic: steer, go and brake. It will run on your PC with the headset. Until then, the gap game is the best roundabout practice here.</p><p class="pick"><a class="btn go" href="#gaps">Play the gap game</a><a class="btn" href="#roundabouts">Roundabout photos</a></p></section>`;
}

/* ---------- gap game ---------- */
function gaps() {
  const NEED = 3.5, ROUNDS = 6;
  app.innerHTML = `<section><div class="split"><canvas id="gap" width="900" height="900"></canvas><div><h1>Gap game</h1><p style="margin-top:12px">You're the red car. Traffic comes from your right. Go when the gap is safe, but don't waste a good one.</p><p style="margin-top:12px">A car flashing left before you is leaving: that's your chance.</p><p style="margin:20px 0"><button class="go" id="g">Go (space)</button></p><div class="say" id="m" aria-live="polite">Watch one car go past first.</div><p class="mute" style="margin-top:12px" id="sc"></p><p class="mute" style="margin-top:12px">The game counts ${NEED} seconds as safe. On the road it depends on their speed and how briskly you pull away.</p></div></div></section>`;
  const cv = $('#gap'), x = cv.getContext('2d'), C = 450, R = 215, W = .42, H = Math.PI / 2; let cars = [], next = 0, ego = null, n = 0, good = 0, last = performance.now(), tm = 0, win = 0, over = false;
  const msg = (t, ok) => { $('#m').innerHTML = `<b class="${ok ? 'y' : 'n'}">${esc(t)}</b>`; };
  const eta = () => { let m = 99; cars.forEach(c => { if (!c.leave) { const t = (H - c.a) / W; if (t > -.7) m = Math.min(m, t); } }); return m; };
  const score = () => { $('#sc').textContent = `Round ${Math.min(n + 1, ROUNDS)} of ${ROUNDS}. Good calls: ${good}.`; }; score();
  const judge = (ok, t) => { n++; if (ok) good++; mark('gap:join', ok); msg(t, ok); score(); if (n >= ROUNDS) { over = true; tick('gap'); $('#g').textContent = 'Play again'; msg(`${good} of ${ROUNDS} good calls. ${t}`, good >= 5); } };
  const go = () => { if (over) return gaps(); if (ego) return; const t = eta(); ego = { p: 0 }; win = 0; if (t < NEED) judge(false, t < 1 ? 'Too tight. That car was right on you.' : `Too tight: ${t.toFixed(1)} s. They would have to brake.`); else judge(true, t > 20 ? 'Good. Nothing coming.' : `Good gap: ${t.toFixed(1)} s.`); };
  $('#g').onclick = go; const key = e => { if (!cv.isConnected) return removeEventListener('keydown', key); if (e.code === 'Space') { e.preventDefault(); if (!e.repeat) go(); } }; addEventListener('keydown', key);
  const car = (px, py, h, col, sig) => { x.save(); x.translate(px, py); x.rotate(h); x.fillStyle = col; x.beginPath(); x.roundRect(-34, -17, 68, 34, 9); x.fill(); x.fillStyle = '#1d2a33'; x.fillRect(4, -13, 14, 26); x.fillRect(-24, -12, 9, 24); if (sig && (tm * 3 | 0) % 2) { x.fillStyle = '#ffae00'; x.beginPath(); x.arc(28, -17, 8, 0, 7); x.arc(-28, -17, 8, 0, 7); x.fill(); } x.restore(); };
  const frame = t => {
    if (!cv.isConnected) return; const dt = Math.min(.05, (t - last) / 1000); last = t; tm += dt; next -= dt;
    if (next <= 0 && !over) { cars.push({ a: -H - .5, leave: Math.random() < .3, col: ['#2f6fd0', '#e9e9e4', '#3b3f45', '#7aa4b8'][Math.random() * 4 | 0] }); next = 1.6 + Math.random() * Math.random() * 7; }
    cars.forEach(c => { c.a += W * dt; if (c.leave && c.a > 0) c.out = (c.out || 0) + 110 * dt; }); cars = cars.filter(c => c.a < Math.PI * 1.02 && (c.out || 0) < 330);
    if (ego) { ego.p += dt; if (ego.p > 3.2) ego = null; } else if (!over) { const e = eta(); if (e >= 5) win += dt; else { if (win > 1.6) msg('You let a good gap go. Holding back too long is a fault as well.', false); win = 0; } }
    x.fillStyle = '#5f8f4e'; x.fillRect(0, 0, 900, 900); x.fillStyle = '#4a4d50'; x.fillRect(C - 78, 0, 156, 900); x.fillRect(0, C - 78, 900, 156); x.beginPath(); x.arc(C, C, R + 65, 0, 7); x.fill();
    x.fillStyle = '#6fa35b'; x.beginPath(); x.arc(C, C, R - 65, 0, 7); x.fill(); x.lineWidth = 7; x.strokeStyle = '#f4f4ef'; x.stroke();
    x.lineWidth = 6; x.setLineDash([26, 16]); [[C - 74, C + R + 72, C - 2, C + R + 72], [C + 2, C - R - 72, C + 74, C - R - 72], [C + R + 72, C + 2, C + R + 72, C + 74], [C - R - 72, C - 74, C - R - 72, C - 2]].forEach(l => { x.beginPath(); x.moveTo(l[0], l[1]); x.lineTo(l[2], l[3]); x.stroke(); }); x.setLineDash([]);
    x.fillStyle = '#f4f4ef'; [[C - 3, 0, 6, 160], [C - 3, 740, 6, 160], [0, C - 3, 160, 6], [740, C - 3, 160, 6]].forEach(r => x.fillRect(...r));
    cars.forEach(c => { if (c.out) car(C + R + c.out, C - 38, 0, c.col, 1); else car(C + R * Math.cos(c.a), C + R * Math.sin(c.a), c.a + H, c.col, c.leave && c.a > -H + .3); });
    if (ego) { const p = Math.min(1, ego.p / 1.1), a = H + Math.max(0, ego.p - .9) * W * 1.15; ego.p < 1.1 ? car(C - 38, C + R + 118 - 118 * p, -H - p * .9, '#d4141c') : car(C + R * Math.cos(a + .17), C + R * Math.sin(a + .17), a + H + .17, '#d4141c'); } else car(C - 38, C + R + 118, -H, '#d4141c');
    requestAnimationFrame(frame);
  }; requestAnimationFrame(frame);
}

/* ---------- router ---------- */
const NAV = [['today', 'Today'], ['roundabouts', 'Roundabouts'], ['routes', 'Routes'], ['drills', 'Drills'], ['sim', 'VR game']];
const mix = () => shuffle([...take('rb', 2), ...take('gw', 2), ...take('cl', 1), ...take(Math.random() < .5 ? 'st' : 'bd', 1), ...take('pk', 1), ...take('tell', 1)]);
const V = { today, roundabouts: rbList, routes, drills, sim: simView, spots, gaps, mix: () => session(mix(), 'mix'), warm: () => session([...take('rb', 1), ...take('gw', 2)], 'mix'), hold: () => session(take('gw', 8), null, '#drills'), clash: () => session(take('cl', 5), null, '#drills'), park: () => session(take('pk', 2), null, '#drills'), stall: () => session(take('st', 3), null, '#drills'), bend: () => session(take('bd', 1), null, '#drills'), checks: () => session(take('tell', 7), null, '#drills') };
function go() {
  playId++; window.speechSynthesis?.cancel(); if (map) { map.remove(); map = null; } const h = location.hash.slice(1) || 'today', tab = h.startsWith('rb-') ? 'roundabouts' : h.startsWith('route-') ? 'routes' : NAV.some(n => n[0] === h) ? h : ['mix', 'warm'].includes(h) ? 'today' : 'drills';
  $('#nav').innerHTML = NAV.map(n => `<a href="#${n[0]}"${n[0] === tab ? ' aria-current="page"' : ''}>${n[1]}</a>`).join('');
  h.startsWith('rb-') ? rbOne(h.slice(3)) : h.startsWith('route-') ? routes(h.slice(6)) : (V[h] || today)(); scrollTo(0, 0);
}
addEventListener('hashchange', go); go();
