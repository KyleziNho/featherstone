class_name DriveTraffic
extends Node3D
## Cars that keep the law: limits, lights, give-way lines, zebras, and room for the learner.
## gap() is the ONE test for "is it clear?". Traffic uses it, the hints use it and the marking uses it, so they cannot disagree.

const NOSE := 2.1             ## learner's car, see Feel
const COLOURS := [Color("c9ced3"), Color("2d3136"), Color("8a1f24"), Color("24518c"), Color("f0f0ee"), Color("3d5a45"), Color("6d7278"), Color("111418")]

class Car:
	extends RefCounted
	var id := 0
	var line: DriveLine
	var s := 0.0
	var v := 0.0
	var a := 0.0
	var x := 0.0
	var y := 0.0
	var h := 0.0
	var dir := 0.0
	var node: Node3D
	var ind := 0
	var give := 0             ## index of the next give-way point
	var passed := false       ## has committed to the next give-way point
	var off := 0.0            ## metres right of its line, while going round a stopped learner
	var goal := 0.0
	var waits := 0            ## who it gives way to at a line, -1 = the learner
	var held := 0.0           ## how long it has waited at a line
	var fixed := false        ## stopped behind a line or a red light, so it will not move into us
	var for_player := 0.0     ## braking caused by the learner
	var shy := 0.0
	var hl := 2.04            ## half length and half width of this vehicle
	var hw := 0.88
	var look: Node3D
	var stuck := 0.0          ## stopped nose to nose with someone, not at a line or a light
	var meet := {}            ## what it is doing at a narrow place: {pin, d, hold, by, yield}
	var kind_t := 0.0         ## how long it has been letting someone through who should have waited
	var nice := false         ## the sort of driver who does that early
	var owes := -1            ## narrow place it backed out of, so the other one goes first now
	var back := false         ## reversing out of a standoff
	var ask := -99.0          ## when the car in front last asked it to reverse
	var held_pin := 0.0       ## how long it has waited at a narrow place
	var breaking := ""        ## the rule it breaks right now, see _rules()
	var broke := ""           ## the last one, and when: a conflict just after is still down to that
	var broke_t := -99.0
	var staged := false       ## waits at its line for the learner to come near, then pulls out
	var cheek := ""          ## the light it means to jump
	var kind := "car"         ## "cycle" and "motorbike" are the ones the examiner reads
	var cruise := 99.0        ## fastest it ever goes, m/s
	var passing := 0.0        ## metres right it wants to be to pass a cyclist, 0 = staying behind
	var ride := 0.0           ## where a cyclist rides in the lane: metres right of the middle
	var holds := 0.0          ## cyclist: seconds the learner has been stuck behind them
	var kerb := 0.0           ## cyclist pulling in to let them by: metres right of the lane to stand at, 0 = riding
	var hop: Array = []       ## on the learner's route: where it will leave it, [metres, line, metres along that]
	var agreed := -1.0        ## until then it goes, although somebody who waits for it is near
	var out_at := 0.0         ## its side road, in metres along the learner's route
	var stay := false         ## keeps to this line to its end
	var queue := false        ## waiting behind somebody who has a good reason to wait
	var block := 0            ## the vehicle in front of it or in its way, -1 = the learner
	var room := 1e9           ## clear road ahead, for finding out why it stopped
	var looked := -99         ## tick when it last looked for a gap
	var flow := {}            ## its way through a big roundabout, see islands.gd. Empty: an ordinary car
	var facing := 0           ## 0 nobody, -1 the learner, else id: who it is nose to nose with

var world: Node
var lines: Array[DriveLine] = []
var cars: Array[Car] = []
var want := 14
var bikes := 3                 ## how many of them are riders: two bicycles to one motorbike
var player: Node3D
var route: DriveLine          ## the line the learner should be on
var ps := -1.0                ## learner's place on it (car centre), -1 when off it
var px := 0.0
var py := 0.0
var pdir := 0.0
var pv := 0.0
var conflicts: Array = []     ## new ones since the last drain
var last_entry := {}          ## {t, safe, clear, kind} when the learner last crossed a line
var people: Node
var still := 0.0             ## how long the learner has been stopped
var clock := 0.0
var rule_breakers := true     ## off: everybody keeps the rules
var rule_every := Vector2(50.0, 110.0)   ## seconds between one rule-breaker and the next
var only_rule := ""           ## tests: just this one
var vanished: Array = []      ## tests: cars that ran out of road in view, [learner's s, id, metres away]
var broken: Array = []        ## what happened: {t, id, rule, s, room, v}
var _rule_t := 40.0
var _breaker: Car
var _light := ""
var _lights := {}             ## light -> [state, when it changed, when last looked]
var _rule := ""
var _rule_s := 0.0
var _rule_rng := RandomNumberGenerator.new()   ## its own dice, so switching them off changes nothing else
var _alone := false
var _cells := {}
var _pool: Array = []         ## ready-made cars, so nothing is built while driving
var _tick := 0
var _id := 0
var _rng := RandomNumberGenerator.new()
var _told := {}
var pins: Array = []          ## narrow places: one per parked car, {x, y, dir, s}
var meeting := {}             ## the learner at a narrow place now, see game/coach/INPUTS.md
var meetings: Array = []      ## finished ones since the last drain
var _pin_at := {}             ## pin -> [tick, users]
var _pinned: DriveLine
var _sight := PhysicsRayQueryParameters3D.new()


func setup(w: Node) -> void:
	world = w
	_rng.seed = 7
	for q in OS.get_cmdline_user_args(): # tests only: --seed=3 gives different traffic
		if q.begins_with("--seed="): _rng.seed = int(q.substr(7))
	_rule_rng.seed = _rng.seed + 1000
	_flow_rng.seed = _rng.seed + 2000
	var d: Dictionary = w.data
	if d.get("lines", []).size():
		var all: PackedFloat32Array = w.bin.slice(int(d.linesAt)).to_float32_array()
		for q in d.lines:
			var l := DriveLine.from_floats(all, int(q.at), int(q.n))
			l.gives = q.gives; l.stops = q.stops; l.zebras = q.get("zebras", []); l.winks = q.get("winks", [])
			lines.append(l)
	for q in d.get("traffic", []):
		var l := DriveLine.from_points(q.P, q.v)
		l.gives = [{"s": q.sLine, "kind": "ring", "node": q.sLine}]
		l.stops = q.stops
		l.winks = q.get("winks", [])
		lines.append(l)
	if d.get("lines", []).is_empty(): for l in lines: _lights_on(l, d)
	_side_roads_give_way(d)
	for i in lines.size():
		var l := lines[i]
		if _turns_back(l): l.unused = true; continue
		var s := 12.0
		while s < l.L - 260.0:
			var p := l.at(s)
			var k := Vector2i(floori(p.x / 120.0), floori(p.y / 120.0))
			if not _cells.has(k): _cells[k] = []
			_cells[k].append([i, s])
			s += 30.0
	_parked(d)
	_find_pins(d)
	_find_joins()
	islands = Islands.read(w, lines)
	for isle in islands:
		for q in isle.streams: _pins_on(q.line); _wait_places(q.line); _joins_on(q.line)
		_ways_in(isle, lines)
	if not lines.is_empty():
		for i in want + 2: _pool.append(_make(i))
		_more_for_islands()
		for i in bikes: _pool.append(_make_kind(RIDERS[i % RIDERS.size()], i * 5 + 1))


const RIDERS := ["cyclist_hivis", "motorbike", "cyclist", "cyclist_hivis", "motorbike_large", "cyclist"]


## The small scenes give the other cars no lights, though there are some on their roads: find them, or they drive through red.
func _lights_on(l: DriveLine, d: Dictionary) -> void:
	for q in d.get("signals", []):
		if q.get("ring", -1) >= 0 or l.stops.any(func(g): return str(g.id) == str(q.id)): continue
		var z := l.project(q.x, q.y)
		if z.z > 6.5 or z.x < 5.0 or z.x > l.L - 2.0 or absf(l.at(z.x).z - q.h) > 3.0: continue
		if not q.heads.any(func(h): return absf(angle_difference(l.dir(z.x), h[3])) < 0.6): continue
		l.stops.append({"id": q.id, "s": z.x - (3.2 if q.get("cross", false) else 2.6), "cross": q.get("cross", false)})      # the stop line is that far before it on the big maps
	l.stops.sort_custom(func(a, b): return a.s < b.s)


## Some side roads across the practice route have no give-way line in the export, so cars shot straight over in front
## of a learner who has priority (Redhurst Drive, 5294 m). Where neither side has a line or lights, the side road waits.
func _side_roads_give_way(d: Dictionary) -> void:
	if not d.has("route"): return
	var r := DriveLine.from_points(d.paths[0].P, d.route.v)
	var near := {}
	for k in range(0, int(r.L), 3):
		var p := r.at(k)
		var key := Vector2i(floori(p.x / 20.0), floori(p.y / 20.0))
		if not near.has(key): near[key] = []
		near[key].append(k)
	var rules: Array = d.route.gives + d.route.stops
	for l in lines:
		var u := 30.0
		while u < l.L - 10.0:
			u += 2.0
			var p := l.at(u)
			var at := -1.0
			for k in near.get(Vector2i(floori(p.x / 20.0), floori(p.y / 20.0)), []):
				var q := r.at(k)
				if Vector2(q.x - p.x, q.y - p.y).length() < 2.5 and absf(q.z - p.z) < 2.6 and absf(cos(angle_difference(r.dir(k), l.dir(u)))) < 0.5: at = k
			if at < 0.0: continue
			if (l.gives + l.stops).any(func(g): return g.s > u - 45.0 and g.s < u + 6.0): continue
			if rules.any(func(g): return g.s > at - 45.0 and g.s < at + 6.0): continue
			if d.route.events.any(func(e): return e.kind in ["turn", "roundabout"] and at > float(e.get("sLine", e.s)) - 6.0 and at < float(e.get("sExit", e.s)) + 25.0): continue
			var side := func(z: float) -> float:
				var w := l.at(z)
				return r.project(w.x, w.y, at, 40).y      # right of the route is positive
			var from: float = side.call(u - 16.0)
			var back := u
			var kind := "giveway"
			if from > 2.5 and from < 6.2:                # coming the other way and turning across us
				kind = "oncoming"
				back = u - 16.0
				while back < u and side.call(back) > from - 0.6: back += 0.5
			elif from >= 6.2 or from < -2.8:             # out of the side road: wait at the edge of the main road
				while back > u - 16.0 and absf(side.call(back)) < (6.2 if from > 0.0 else 2.8): back -= 0.5
			else: continue                               # was on our road already, turning off it
			l.gives = l.gives + [{"s": back, "kind": kind, "node": -1}]
			l.gives.sort_custom(func(a, b): return a.s < b.s)
			u += 20.0


## A few exported lines swing round in the road just before a junction. Nobody drives those.
func _turns_back(l: DriveLine) -> bool:
	for u in range(14, int(l.L) - 14, 2):
		var turn := 0.0
		for k in 6: turn += angle_difference(l.dir(u - 6.0 + k * 2.0), l.dir(u - 4.0 + k * 2.0))
		if absf(turn) < 2.2: continue
		var p := l.at(u)
		if not world.road_at(p.x, p.y, p.z).get("ring", false): return true
	return false


func _make(i: int) -> Dictionary:
	return _make_kind(["hatchback", "saloon", "hatchback", "suv", "van", "hatchback", "saloon", "bus"][i % 8], i)


func _make_kind(kind: String, i: int) -> Dictionary:
	var n := _body(kind, COLOURS[i % COLOURS.size()])
	add_child(n)
	n.position = Vector3(0, -60, 0)          # not global: the world is built before it is in the scene
	n.visible = false
	return {"node": n, "kind": kind}


const DENSITY := {"light": [8, 2], "normal": [14, 3], "busy": [22, 5]}     ## vehicles about, and how many of them are riders
var density := "normal"


## "light", "normal" or "busy". Call it while parked or in the menu: going up builds the extra cars (a short pause).
func set_density(to: String) -> void:
	if not DENSITY.has(to): return
	density = to
	want = DENSITY[to][0]; bikes = DENSITY[to][1]
	if lines.is_empty(): return
	var cars_n := cars.filter(func(c): return c.kind == "car").size() + _pool.filter(func(q): return not ArtRider.INFO.has(q.kind)).size()
	var bikes_n := cars.size() + _pool.size() - cars_n
	for i in range(cars_n - _flow_built, want + 2): _pool.append(_make(i))
	_more_for_islands()
	for i in range(bikes_n, bikes): _pool.append(_make_kind(RIDERS[i % RIDERS.size()], i * 5 + 1))


# --- Busy roundabouts ---
# islands.gd makes a line for every lane and way out. Here cars arrive on them, in bunches with gaps between, as on a real main road.

const Islands := preload("res://traffic/islands.gd")
const FLOW_MOST := {"light": 20, "normal": 40, "busy": 50}      ## all vehicles while the learner is near a big roundabout
const FLOW_RATE := {"light": 0.55, "normal": 1.0, "busy": 1.3}  ## how many arrive, against the numbers in islands.gd
const FLOW_KINDS := ["hatchback", "van", "saloon", "suv", "lorry", "hatchback", "saloon", "hatchback", "van", "suv", "saloon", "lorry"]
const FLOW_FROM := 520.0      ## metres from the middle: from here on the learner's traffic includes the roundabout's
var islands: Array = []
var _isle: RefCounted         ## the one the learner is near
var _next_in := {}            ## arm -> when its next car arrives
var _flow_built := 0
var _my_arm := ""
var _plain := 0
var _near_isle := {}          ## line -> [[from, to]] where the roundabout's own traffic drives
var _into := {}               ## line -> [[from, to, roundabout, arm]] where a car on it picks its lane
var _flow_rng := RandomNumberGenerator.new()


func _more_for_islands() -> void:
	if islands.is_empty(): return
	while _flow_built < int(FLOW_MOST[density]) - 6: _pool.append(_make_kind(FLOW_KINDS[_flow_built % FLOW_KINDS.size()], _flow_built * 3 + 1)); _flow_built += 1


## Where the ordinary lines run into this roundabout, and out of it.
func _ways_in(isle: RefCounted, which: Array) -> void:
	for l: DriveLine in which:
		_near_isle.erase(l) if isle == islands[0] else null
		_into.erase(l) if isle == islands[0] else null
		var i := 0
		var s := 0.0
		while s < l.L:
			var p := l.at(s)
			var d: float = Vector2(p.x, p.y).distance_to(isle.c)
			if d > isle.r: s += maxf(1.0, d - isle.r); continue
			var a := s                                        # here it comes onto the ring
			while s < l.L and Vector2(l.at(s).x, l.at(s).y).distance_to(isle.c) < isle.r + 2.0: s += 2.0
			_near_isle.get_or_add(l, []).append([a - 330.0, s + 160.0])
			for arm in isle.arms:
				for q in isle.streams:
					if q.from != arm: continue
					var o := q.line as DriveLine
					var z := o.project(l.at(maxf(0.0, a - 80.0)).x, l.at(maxf(0.0, a - 80.0)).y)
					if a > 90.0 and z.z < 6.0 and z.x < q.ring and absf(angle_difference(o.dir(z.x), l.dir(a - 80.0))) < 0.5: _into.get_or_add(l, []).append([a - 200.0, a - 70.0, isle, arm])
					break
			i += 1


## An ordinary car nears a big roundabout: it chooses where it is going and gets into that lane, early.
func _into_flow(c: Car) -> void:
	for e in _into[c.line]:
		if c.s < e[0] or c.s > e[1] + 45.0: continue
		if c.passing > 0.0 or c.back: return
		var late: bool = c.s > e[1]
		var can: Array = e[2].streams.filter(func(q): return q.from == e[3])
		if c.kind == "cycle": can = can.filter(func(q): return q.lane == e[2].arms[e[3]].lanes.min())
		var q: Dictionary = _pick(can)
		var z: Vector3 = q.line.project(c.x, c.y)
		if late:
			for o in can: var y: Vector3 = o.line.project(c.x, c.y); if y.z < z.z: q = o; z = y
		if z.z > 5.0 or not late and z.z > 1.0 and not _lane_free(c, z.y): return
		_join(c, q.line, z)
		c.off = z.y
		c.flow = q
		return


## Cars a minute on this way. More of the ones the learner has to wait for, fewer of the others, so that there is always a gap to judge.
func _share(q: Dictionary) -> float: return q.rate * (1.0 if _my_arm == "" else 2.4 if q.passes.has(_my_arm) else 1.3 if _beside_me.has(q.line) else 0.4)


## The road the learner comes in on, "" = none.
func _find_arm() -> void:
	_my_arm = ""
	var best := 4.0
	for q in _isle.streams:
		var z: Vector3 = q.line.project(px, py, q.ring * 0.5, int(q.ring * 0.5) + 6)
		if z.z < best and z.x < q.ring + 4.0 and absf(angle_difference(q.line.dir(z.x), pdir)) < 0.7: best = z.z; _my_arm = q.from; _my_line = q.ring - z.x - NOSE


func _pick(can: Array) -> Dictionary:
	var sum := 0.0
	for q in can: sum += _share(q)
	var k := _flow_rng.randf() * sum
	for q in can:
		k -= _share(q)
		if k <= 0.0: return q
	return can[-1]


## On a busy roundabout: in a lane that never meets ours, or well behind us.
func _no_matter(c: Car, o: Car) -> bool:
	if c.flow.clear_of.has(o.line) and absf(c.off) < 0.3 and absf(o.off) < 0.3: return true
	return o.line == c.line and o.s < c.s - 1.0


## Nobody next to us or close behind in the lane this far to our left (above 0: we are right of it).
func _lane_free(c: Car, y: float) -> bool:
	var f := Vector2(sin(c.dir), cos(c.dir))
	for o in cars + [null]:
		if o == c or o == null and player == null: continue
		var r := Vector2(o.x - c.x, o.y - c.y) if o else Vector2(px - c.x, py - c.y)
		if r.length_squared() > 1600.0: continue
		var al := r.dot(f)
		var la := r.x * f.y - r.y * f.x
		var ov: float = o.v if o else pv
		if absf(la + y) < 2.4 and al < 9.0 + maxf(0.0, c.v - ov) * 3.0 and al > -9.0 - maxf(0.0, ov - c.v) * 3.0: return false
	return true


## Seconds to the next car on an arm: over half come in a bunch, then a gap. The average is what islands.gd says.
func _headway(rate: float) -> float:
	var mean := 60.0 / maxf(0.5, rate * float(FLOW_RATE[density]))
	if _flow_rng.randf() < 0.6: return _flow_rng.randf_range(1.5, 2.8)
	return 2.0 - log(maxf(0.02, _flow_rng.randf())) * maxf(1.0, (mean - 0.6 * 2.15) / 0.4 - 2.0)


func _flow() -> void:
	var was := _isle
	_isle = null
	if want > 0 or flow_only:
		for q in islands: if q.c.distance_to(Vector2(px, py)) < FLOW_FROM + (40.0 if q == was else 0.0): _isle = q
	if _isle == null: return
	if _isle != was: _find_arm(); _coming.clear(); _fill(_tick < 60); return
	_find_arm()
	_find_buddy()
	# The learner has waited long at the line: whoever would come next past it hesitates for a moment, as somebody always does. A real gap, never a wall.
	_at_line = _at_line + 15.0 / Engine.physics_ticks_per_second if _my_arm != "" and pv < 0.6 and _my_line < 7.0 else 0.0
	if _at_line > 8.0 and clock > _let_in + 18.0: _let_in = clock
	for arm in _isle.arms:
		if clock < _next_in.get(arm, 0.0): continue
		var q := _pick(_isle.streams.filter(func(z): return z.from == arm))
		if _bring(q, _start_of(q)): _next_in[arm] = clock + _headway(_arm_rate(arm))
		else: _next_in[arm] = clock + 0.8


## The ways that leave next to the learner, in the other lane of the same exit: line -> metres along the learner's line where they leave together.
var _beside_me := {}
var _out_at: Array = []       ## where the learner leaves a big roundabout
var _buddy: Car               ## the one that leaves together with them
var _buddy_for := -1.0
var buddies := 0
func _ways_beside(isle: RefCounted, l: DriveLine) -> void:
	for q in isle.streams:
		var at := -1.0
		var u: float = q.out - 14.0
		while u < q.out + 22.0:
			var p: Vector3 = q.line.at(u)
			var z := l.project(p.x, p.y)
			if z.z < 2.4 or z.z > 5.4 or absf(angle_difference(l.dir(z.x), q.line.dir(u))) > 0.5: at = -1.0; break
			if u <= q.out: at = z.x
			u += 4.0
		if at < 0.0: continue
		_beside_me[q.line] = at
		if not _out_at.has(at): _out_at.append(at)


## Now and then somebody leaves the roundabout right next to the learner, in their own lane. It only means trouble for those who cut across.
func _find_buddy() -> void:
	if _buddy and (not cars.has(_buddy) or _buddy.s > _buddy.flow.get("out", 0.0) + 25.0): _buddy = null
	if _buddy or ps < 0.0 or _beside_me.is_empty(): return
	for at in _out_at:
		var d: float = at - ps
		if d < 12.0 or d > 75.0 or absf(_buddy_for - at) < 30.0 and clock < _buddy_t: continue
		var best := 16.0
		for c in cars:
			if absf(_beside_me.get(c.line, -99.0) - at) > 6.0 or c.flow.is_empty() or c.fixed or c.give < c.line.gives.size() and c.line.gives[c.give].s < c.flow.ring + 1.0 and not c.passed: continue
			var off := absf(c.flow.out - c.s - d)
			if off < best: best = off; _buddy = c
		if _buddy: _buddy_for = at; _buddy_t = clock + (25.0 if _flow_rng.randf() < 0.6 else 90.0); buddies += 1; return


## How fast it goes to come out level with them: a little more or less than it would.
func _keep_level(c: Car, top: float) -> float:
	var d: float = _beside_me.get(c.line, 0.0) - ps - (c.flow.out - c.s)        # above 0: it is nearer the exit than the learner
	return clampf(maxf(pv, 3.0) - d * 0.35, top * 0.6, top * 1.12)


var _buddy_t := -1.0
var _my_line := 99.0          ## metres from the learner's nose to the line, on their way in
var _at_line := 0.0           ## how long they have stood there
var _let_in := -99.0
func _hesitates(c: Car) -> bool: return not c.flow.is_empty() and clock - _let_in < 8.0 and c.flow.passes.has(_my_arm) and c.s < c.flow.ring


func _arm_rate(arm: String) -> float:
	var sum := 0.0
	for q in _isle.streams: if q.from == arm: sum += _share(q)
	return sum


## As near the roundabout as it can appear without being seen, at least 130 m before the line.
func _start_of(q: Dictionary) -> float:
	var s := maxf(0.0, q.ring - 130.0)
	while s > 0.0:
		var p: Vector3 = q.line.at(s)
		if Vector2(p.x - px, p.y - py).length() > 172.0: break
		s = maxf(0.0, s - 10.0)
	return s


var _coming: Array = []       ## still to be put there, one a tick, so that nothing stutters: [way, metres along it]
var flow_only := false        ## tests: only the roundabout's own traffic

## A car arrives at the start of its line, if nobody sees it appear and there is room for it.
func _bring(q: Dictionary, s: float, near := false) -> bool:
	if cars.size() >= int(FLOW_MOST[density]): return false
	var fit := _pool.filter(func(z): return not ArtRider.INFO.has(z.kind) and z.kind != "bus")
	if fit.is_empty(): return false
	var got: Dictionary = fit[_flow_rng.randi() % fit.size()]
	var hl := size_of(got.kind).x
	var hw := size_of(got.kind).y
	s = maxf(s, hl + 1.0)
	var l: DriveLine = q.line
	var p := l.at(s)
	var d := l.dir(s)
	var f := Vector2(sin(d), cos(d))
	var r := Vector2(p.x - px, p.y - py)
	var v := l.speed(s) * 0.92
	if player:
		if near:
			if r.length() < 26.0: return false
		elif r.length() < 170.0 and (r.length() < 90.0 or r.dot(Vector2(sin(pdir), cos(pdir))) > 0.0): return false
	for o in cars:
		var z := Vector2(o.x - p.x, o.y - p.y)
		if absf(z.x) > 45.0 or absf(z.y) > 45.0 or absf(o.h - p.z) > 3.0: continue
		if absf(z.x * f.y - z.y * f.x) > hw + o.hw + 0.5 and cos(angle_difference(o.dir, d)) > 0.9: continue
		if z.length() < hl + o.hl + 5.0 + (maxf(0.0, v - o.v) * 3.0 + v * 0.7 if z.dot(f) > 0.0 else o.v * 0.5): return false
	_pool.erase(got)
	var c := _put(got, l, s, v)
	c.flow = q
	return true


## The learner comes near, or was put here in the dark: the roundabout is busy already. Works back through who would have come by now.
func _fill(near: bool) -> void:
	var all: Array = []
	for arm in _isle.arms:
		var mine: Array = _isle.streams.filter(func(z): return z.from == arm)
		var t := _flow_rng.randf_range(0.5, 5.0)
		_next_in[arm] = clock + t
		while t < 75.0:
			var q := _pick(mine)
			var l: DriveLine = q.line
			var s := 0.0
			var u := t
			while u > 0.0 and s < l.L - 20.0: s += l.speed(s) * 0.5; u -= 0.5
			if s < q.out + 130.0:
				if s > q.ring - 9.0 and s < q.ring + 7.0: s = q.ring - 9.0           # still behind the line
				all.append([q, s])
			t += _headway(_arm_rate(arm))
	# Those the learner will have to wait for come first, then whoever is nearest the ring: there may not be cars for everybody.
	var turn := func(z: Array) -> float: return absf(z[1] - z[0].ring) + (0.0 if z[0].passes.has(_my_arm) else 60.0)
	all.sort_custom(func(y, z): return turn.call(y) < turn.call(z))
	if near: for z in all: _bring(z[0], z[1], true)
	else: all.reverse(); _coming = all


## For the dark between two rounds: after moving the learner's car, know_route() and clear_all(). The picture comes back busy.
func fill_islands() -> void:
	if player == null: player = get_tree().get_first_node_in_group("player_car")
	if player:
		var g := player.global_position
		px = g.x; py = -g.z
		pdir = atan2(-player.global_basis.z.x, player.global_basis.z.z)
	_isle = null
	for q in islands: if q.c.distance_to(Vector2(px, py)) < FLOW_FROM: _isle = q
	if _isle and want > 0: _find_arm(); _fill(true)


func _drop(c: Car) -> void:
	c.node.global_position = Vector3(0, -60, 0)
	c.node.reset_physics_interpolation()
	c.node.visible = false
	_pool.append({"node": c.node, "kind": c.look.kind})


func _parked(d: Dictionary) -> void:
	for q in d.get("parked", []):
		var kind := "hatchback" if _rng.randf() < 0.7 or q.get("role", "") == "manoeuvre" else "saloon"
		var n := _body(kind, COLOURS[_rng.randi() % COLOURS.size()])
		var z := size_of(kind)
		q.hl = z.x; q.hw = z.y
		n.remove_from_group("traffic")
		n.add_to_group("parked")
		add_child(n)
		n.transform = DriveWorld.pose(q.x, q.y, q.h, q.dir)


static func size_of(kind: String) -> Vector2:   ## half length, half width: the same numbers for looks, following, gaps and crashes
	var i: Array = Art.size(kind)
	return Vector2(float(i[0]) * 0.5, float(i[1]) * 0.5)


func _body(kind: String, colour: Color) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 4
	b.collision_mask = 0
	b.add_to_group("traffic")
	var z := size_of(kind)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(z.y * 2.0, float(Art.size(kind)[2]) - 0.25, z.x * 2.0)
	cs.shape = box
	cs.position.y = 0.25 + box.size.y * 0.5
	b.add_child(cs)
	var look: Node3D = Art.vehicle(kind, colour)
	look.name = "Look"
	b.add_child(look)
	return b


func clear_all() -> void:
	for c in cars: _drop(c)
	cars.clear()
	last_entry = {}
	conflicts.clear()
	meeting = {}
	meetings.clear()
	broken.clear()
	_breaker = null; _rule = ""
	_isle = null; _coming.clear(); _buddy = null
	_pin_at.clear()
	_told.clear()


## Fill the roads round the learner. first = also close by, because nobody saw them arrive.
func _spawn(first: bool) -> void:
	var f := Vector2(sin(pdir), cos(pdir))
	var c := Vector2(px, py) + f * (110.0 if first else 150.0)
	var bag: Array = []
	for i in range(-2, 3):
		for j in range(-2, 3): bag.append_array(_cells.get(Vector2i(floori(c.x / 120.0) + i, floori(c.y / 120.0) + j), []))
	if bag.is_empty() or _pool.is_empty(): return
	# Riders only ahead of the learner: behind, a cyclist would never be seen again.
	var riding := 0
	for o in cars: if o.kind != "car": riding += 1
	var spare := _pool.filter(func(q): return ArtRider.INFO.has(q.kind))
	var rider: bool = riding < bikes and clock > _calm and not spare.is_empty() and (not first or cars.size() > 6)
	for tries in 14 if rider else 6:
		var q: Array = bag[_rng.randi() % bag.size()]
		var l: DriveLine = lines[q[0]]
		var p := l.at(q[1])
		var to := Vector2(p.x - px, p.y - py)
		var d := to.length()
		var ahead := to.dot(f) > 0.0
		if d > 370.0 or d < (55.0 if first else 190.0 if ahead else 90.0): continue
		if q[1] > l.leave - 60.0 and _end_seen(l, q[1]): continue      # it would run out of road in front of the learner
		if cars.any(func(o): return absf(o.x - p.x) < 22.0 and absf(o.y - p.y) < 22.0): continue
		if l.gives.any(func(g): return g.s > q[1] - 6.0 and g.s < q[1] + 30.0): continue
		if l.stops.any(func(g): return g.s > q[1] - 6.0 and g.s < q[1] + 45.0): continue
		var pick := _rng.randi() % _pool.size()
		if rider:
			if not ahead: continue
			pick = _pool.find(spare[_rng.randi() % spare.size()])
			if _pool[pick].kind.begins_with("cyclist") and not _quiet(l, q[1]): continue
		elif ArtRider.INFO.has(_pool[pick].kind): continue
		if _pool[pick].kind in ["bus", "lorry"] and not _gentle(l, q[1]): continue   # no bus on a tight little road
		if l.pins.any(func(e): return q[1] > e.a - 12.0 and q[1] < e.b + 6.0): continue
		if _near_isle.get(l, []).any(func(e): return q[1] > e[0] and q[1] < e[1]): continue      # there the roundabout's own traffic drives
		_put(_pool.pop_at(pick), l, q[1], l.speed(q[1]) * 0.9)
		return


## Bring a car from the pool onto a line.
func _put(got: Dictionary, l: DriveLine, s: float, v: float) -> Car:
	var n := Car.new()
	_id += 1
	n.id = _id
	n.line = l
	n.s = s
	n.v = v
	n.shy = _rng.randf_range(0.88, 1.0)
	n.nice = _rng.randf() < 0.25
	if got.kind.begins_with("cyclist"): n.kind = "cycle"; n.cruise = _rng.randf_range(4.6, 6.8); n.v = minf(v, n.cruise)     # 10 to 15 mph
	elif got.kind.begins_with("motorbike"): n.kind = "motorbike"
	n.node = got.node
	n.look = got.node.get_node("Look")
	var z := size_of(got.kind)
	n.hl = z.x; n.hw = z.y
	while n.give < l.gives.size() and l.gives[n.give].s < n.s + n.hl: n.give += 1
	if n.kind == "cycle": n.ride = _ride_side(n); n.goal = n.ride; n.off = n.ride
	n.node.visible = true
	n.node.set_meta("car_id", n.id)
	_pose(n)
	n.node.reset_physics_interpolation()
	cars.append(n)
	return n


## For tests: a vehicle of this kind at this place.
func put(kind: String, l: DriveLine, s: float, v: float) -> Car: return _put(_make_kind(kind, _id), l, s, v)


func _gentle(l: DriveLine, s: float) -> bool:
	for i in range(l.idx(s), l.n, 3):
		if l.v[i] < 4.6: return false
	return true


## Roads where you meet cyclists: nothing over 40 mph for the next 300 m.
func _quiet(l: DriveLine, s: float) -> bool:
	for i in range(l.idx(s), mini(l.n, l.idx(s) + 300), 6): if l.v[i] > 18.0: return false
	return true


func _pose(c: Car) -> void:
	var p := c.line.at(c.s)
	c.x = p.x; c.y = p.y; c.h = p.z
	# Front and rear axles both follow the line, so a long body cuts the corner as it really does.
	var ax := c.hl * 0.62
	var fr := c.line.at(minf(c.line.L, c.s + ax))
	var re := c.line.at(maxf(0.0, c.s - ax))
	c.dir = atan2(fr.x - re.x, fr.y - re.y)
	c.x = (fr.x + re.x) * 0.5; c.y = (fr.y + re.y) * 0.5
	if c.off != 0.0:
		var ld := c.dir
		c.x += cos(ld) * c.off; c.y -= sin(ld) * c.off
		c.dir += atan(clampf((c.goal - c.off) * 0.6, -1.0, 1.0) * 0.16)
	var slope := (c.line.at(minf(c.line.L, c.s + 1.5)).z - c.line.at(maxf(0.0, c.s - 1.5)).z) / 3.0
	c.node.global_transform = Transform3D(Basis(Vector3.UP, -c.dir) * Basis(Vector3.RIGHT, atan(slope)), Vector3(c.x, c.h, -c.y))


## Looks up every crossing and joining line along the learner's route: a second of work, so world.gd asks for it while the town is built.
## Runs off the main thread: no global_*, no get_tree(), no player in anything called from here or from setup().
func know_route(l: DriveLine) -> void:
	route = l
	_pinned = l
	_open_crossings(l)
	_joins_on(l)
	_pins_on(l)
	_wait_places(l)
	_link_once()
	_out_at.clear(); _beside_me.clear(); _buddy = null
	for isle in islands: _ways_in(isle, [l]); _ways_beside(isle, l)
	_side_roads()                 # two seconds of looking: in the dark, not 40 s into the test


func _physics_process(dt: float) -> void:
	if player == null: player = get_tree().get_first_node_in_group("player_car")
	clock += dt
	_tick += 1
	if player:
		var g := player.global_position
		px = g.x; py = -g.z
		var f := -player.global_basis.z
		pdir = atan2(f.x, -f.z)
		pv = player.speed if "speed" in player else 0.0
		still = still + dt if absf(pv) < 0.2 else 0.0
	if route and route != _pinned: know_route(route)
	if lines.is_empty(): return
	if not islands.is_empty() and _tick % 15 == 1: _flow()
	elif not _coming.is_empty(): var q: Array = _coming.pop_back(); _bring(q[0], q[1])
	var most := maxi(want, FLOW_MOST[density]) if _isle and want > 0 else want
	if cars.size() < most and _plain < want and (_tick < 60 or _tick % 20 == 0): _spawn(_tick < 60)
	_plain = 0
	_looks = 0
	if _tick % 3 == 0: _learner_meeting(3.0 / Engine.physics_ticks_per_second)
	if _tick % 6 == 3: _rules()
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if c.flow.is_empty(): _plain += 1
		if (c.id + _tick) % 6 == 0:
			if c.flow.is_empty() and _into.has(c.line): _into_flow(c)
			if c.line == route and c.flow.is_empty() and not c.hop.is_empty() and c.s > c.hop[0]:      # off the learner's road at the first chance, or they gather a convoy
				var z: Vector3 = c.hop[1].project(c.x - cos(c.dir) * c.off, c.y + sin(c.dir) * c.off, c.hop[2] + c.s - c.hop[0], 30)
				if z.z < 1.5: _join(c, c.hop[1], z)
				else: c.hop = []
			if c.s > c.line.leave and c.flow.is_empty() and not c.stay and (c.passing <= 0.0 or c.s > c.line.L - 10.0):      # not in the middle of going past a cyclist
				var on := c.line
				if _end_seen(c.line, c.s): _change_line(c)
				if c.line == on: c.stay = true               # decided once: a line it did not take lies behind it
			_think(c)
		if c.back or c.v < 0.0: c.v = move_toward(c.v, -1.4 if c.back else 0.0, 1.2 * dt)
		else: c.v = maxf(0.0, c.v + c.a * dt)
		c.s = maxf(c.hl, c.s + c.v * dt)
		c.off = move_toward(c.off, c.goal, absf(c.v) * _steer_rate(c) * dt)
		if (c.s > c.line.L - 6.0 and not _carry_on(c)) or (c.kind == "cycle" and _tick % 90 == 0 and _left_behind(c)) or Vector2(c.x - px, c.y - py).length() > (420.0 if c.flow.is_empty() else 900.0) or not c.flow.is_empty() and (c.s > c.flow.out + 60.0 or _isle == null) and _unseen(c) or not c.staged and ((c.stuck > 25.0 and _unseen(c)) or (want > 0 and c.flow.is_empty() and cars.size() > most and _unseen(c))):
			_drop(c)
			if c == _breaker: _breaker = null
			cars.remove_at(i)
			continue
		_pose(c)
		if absf(c.x - px) < 60.0 and absf(c.y - py) < 60.0: c.look.roll(c.v * dt, clampf(atan(2.6 * angle_difference(c.dir, c.line.dir(minf(c.line.L, c.s + 2.6))) / 2.6), -0.6, 0.6))
		if (_tick + c.id) % 6 == 0: _lamps(c)


## Somebody is alongside on our left, or their front is.
func _beside(c: Car) -> bool:
	var f := Vector2(sin(c.dir), cos(c.dir))
	for o in cars:
		if o == c or absf(o.x - c.x) > 12.0 or absf(o.y - c.y) > 12.0 or absf(o.h - c.h) > 2.5: continue
		var r := Vector2(o.x - c.x, o.y - c.y)
		var side := r.x * f.y - r.y * f.x
		if side < 0.0 and side > -c.hw - o.hw - 0.8 and absf(r.dot(f)) < c.hl + o.hl + 0.8: return true
	return false


## Metres sideways per metre forward. Tighter at a crawl, to get back into lane when someone is coming.
func _steer_rate(c: Car) -> float: return 0.1 if c.kind == "cycle" else 0.35 if c.v < 3.0 and c.goal < c.off else 0.16


## Far enough away, or behind, that nobody sees it vanish.
func _unseen(c: Car) -> bool:
	var r := Vector2(c.x - px, c.y - py)
	return r.length() > 170.0 or (r.length() > 90.0 and r.dot(Vector2(sin(pdir), cos(pdir))) < 0.0)


## A cyclist the learner has long passed makes way for a new one further on.
func _left_behind(c: Car) -> bool:
	var r := Vector2(c.x - px, c.y - py)
	return r.length() > 200.0 and r.dot(Vector2(sin(pdir), cos(pdir))) < 0.0 or r.length() > 170.0 and c.line.speed(c.s + 60.0) > 18.0


## At the end of its line a car joins another one that runs through the same place.
func _carry_on(c: Car) -> bool:
	var best: DriveLine
	var at := Vector3(0, 0, 3.0)
	for i in range(-1, 2):
		for j in range(-1, 2):
			for q in _cells.get(Vector2i(floori(c.x / 120.0) + i, floori(c.y / 120.0) + j), []):
				var l: DriveLine = lines[q[0]]
				var near := l.at(q[1])
				if l == c.line or l.leave < q[1] + 60.0 or absf(near.x - c.x) > 32.0 or absf(near.y - c.y) > 32.0: continue
				var p := l.project(c.x, c.y, q[1], 34)
				if p.z < at.z and p.x < l.L - 60.0 and absf(l.at(p.x).z - c.h) < 2.0 and absf(angle_difference(l.dir(p.x), c.dir)) < 0.15 + 0.1 * (3.0 - p.z): best = l; at = p
	if best == null and route and c.line != route and ps >= 0.0:      # the learner's own road goes on
		var p := route.project(c.x, c.y, ps + Vector2(c.x - px, c.y - py).length() * 0.7, 160)
		if p.z < at.z and p.x < route.leave - 60.0 and absf(route.at(p.x).z - c.h) < 2.0 and absf(angle_difference(route.dir(p.x), c.dir)) < 0.2: best = route; at = p
	if best == null:
		if _seen_now(c): vanished.append([int(ps), c.id, roundi(Vector2(c.x - px, c.y - py).length()), int(c.x), int(c.y), roundi(rad_to_deg(c.dir)), "line %d of %d m" % [lines.find(c.line), c.line.L]])
		return false
	c.hop = _first_way_off(at.x) if best == route else []
	c.flow = {}
	c.line = best; c.s = at.x; c.give = 0; c.passed = false
	c.off = at.y                                                # it eases over to the new line from where it is
	while c.give < best.gives.size() and best.gives[c.give].s < c.s + c.hl: c.give += 1
	return true


## Every line stops somewhere. Find the last place on each where another one runs along it and goes on, and change there.
## So no car runs out of road while you watch. A line with no such place is not used at all.
func _link_lines() -> void:
	const CELL := 8.0
	var all: Array = lines.duplicate()
	if route: all.append(route)
	var grid := {}
	for i in all.size():
		var l: DriveLine = all[i]
		for k in range(0, l.n, 6):
			var key := Vector2i(floori(l.x[k] / CELL), floori(l.y[k] / CELL))
			if not grid.has(key): grid[key] = []
			grid[key].append(Vector2i(i, k))
	var ways: Array = []                                         # per line: [from, line, there], the last ones first
	for i in all.size():
		var l: DriveLine = all[i]
		var got: Array = []
		var k := l.n - 16                                        # well before the end, where it would be taken away
		while k > 20:
			var tried := {}
			var d := atan2(l.x[mini(k + 2, l.n - 1)] - l.x[k - 2], l.y[mini(k + 2, l.n - 1)] - l.y[k - 2])
			var key := Vector2i(floori(l.x[k] / CELL), floori(l.y[k] / CELL))
			for a in range(-1, 2):
				for b in range(-1, 2):
					for q: Vector2i in grid.get(key + Vector2i(a, b), []):
						if q.x == i or tried.has(q.x) or absf(all[q.x].h[q.y] - l.h[k]) > 1.5: continue
						tried[q.x] = 1
						var o: DriveLine = all[q.x]
						var z := o.project(l.x[k], l.y[k], o.S[q.y], 16)
						if z.z < 0.7 and absf(angle_difference(o.dir(z.x), d)) < 0.1 and not _line_near(o, z.x): got.append([l.S[k], q.x, z.x, z.y])
			k -= 10
		ways.append(got)
	_off_ways = []
	if route: for q in ways[-1]: _off_ways.append([q[0], all[q[1]], q[2]])
	# Take away the ones that only lead to a line that itself leads nowhere, until nothing changes.
	var hidden: Array = []                                       # ends too far from the learner's road to be seen: any car may stop existing there
	for l: DriveLine in all:
		l.leave = -1.0 if l.unused else l.L
		l.end_at = route.project(l.x[l.n - 1], l.y[l.n - 1]) if route else Vector3.ZERO
		hidden.append(l != route and route != null and l.end_at.z > 170.0)
	for again in 40:
		var same := true
		for i in all.size():
			var l: DriveLine = all[i]
			if l.leave < 0.0: continue
			var at := -1.0
			for q in ways[i]:
				if q[0] <= l.leave and all[q[1]].leave > q[2] + 60.0: at = q[0]; l.next = [all[q[1]], q[2], q[3]]; break
			if hidden[i] and at < 0.0: at = l.L; l.next = []
			if at != l.leave: l.leave = at; same = false
		if same: break


## A give-way line or a light just behind or just ahead of this place: a car that changes to this line here never gets to stop for it.
func _line_near(l: DriveLine, s: float) -> bool:
	for g in l.gives: if g.s > s - 12.0 and g.s < s + 25.0: return true
	for g in l.stops: if g.s > s - 12.0 and g.s < s + 25.0: return true
	return false


## Could the learner be watching when a car here gets to the end of its line? Not if that is behind them, or too far on.
func _end_seen(l: DriveLine, s: float) -> bool:
	if l == route: return not l.next.is_empty()              # it ends in the test centre yard: only the learner goes there
	if route == null or l.end_at.z > 170.0: return false
	var t := (l.L - s) / 5.0 + 15.0                              # it may have to wait on the way
	var e := Vector2(l.x[l.n - 1], l.y[l.n - 1])
	var u := maxf(ps, 0.0)
	while u < minf(route.L, ps + 14.0 * t + 25.0):              # wherever they may be by then: a route can pass the same place twice
		var p := route.at(u)
		var d := route.dir(u)
		var r := e - Vector2(p.x, p.y)
		if r.length_squared() < 170.0 * 170.0 and r.dot(Vector2(sin(d), cos(d))) > -5.0: return true
		u += 25.0
	return false


var _linked := false
func _link_once() -> void:
	if not _linked: _linked = true; _link_lines()


var _off_ways: Array = []         ## places to leave the learner's route: [metres along it, line, metres along that]
func _first_way_off(s: float) -> Array:
	var there := _off_ways.filter(func(q): return q[0] > s + 5.0 and q[0] < s + 400.0 and q[1].leave > q[2] + 100.0)
	return there[_rng.randi() % there.size()] if not there.is_empty() else []


func _change_line(c: Car) -> void:
	if c.line.next.is_empty() or c.line.leave < 0.0: return
	var o: DriveLine = c.line.next[0]
	var z := o.project(c.x - cos(c.dir) * c.off, c.y + sin(c.dir) * c.off, c.line.next[1] + c.s - c.line.leave, 30)
	if z.z > 1.5: return
	_join(c, o, z)


func _join(c: Car, o: DriveLine, z: Vector3) -> void:
	c.hop = _first_way_off(z.x) if o == route else []
	c.line = o; c.s = z.x; c.stay = false
	c.off += z.y
	var was := c.passed
	c.give = 0; c.passed = false
	while c.give < o.gives.size() and o.gives[c.give].s < c.s + c.hl: c.give += 1
	c.passed = was and c.give < o.gives.size() and o.gives[c.give].s < c.s + c.hl + 12.0


## Looking for a gap is the dearest thing a car does. At a busy roundabout: two of them a tick, each ten times a second at most.
var _looks := 0
func _may_look(c: Car) -> bool:
	if c.flow.is_empty(): return true
	if _looks >= 2 or _tick - c.looked < 12: return false
	_looks += 1; c.looked = _tick
	return true


## In front of the learner, near enough to notice.
func _seen_now(c: Car) -> bool:
	return Vector2(c.x - px, c.y - py).length() < 150.0 and Vector2(c.x - px, c.y - py).dot(Vector2(sin(pdir), cos(pdir))) > 0.0 and _sees(c.id)


func _lamps(c: Car) -> void:
	c.ind = 0
	for w in c.line.winks:
		if c.s > w[0] and c.s < w[1]: c.ind = int(w[2])
	if c.kind == "cycle" and c.ind == 0:              # look over the shoulder, then signal, then move
		for w in c.line.winks: if c.s < w[0] and c.s > w[0] - 9.0: c.look.glance(int(w[2]))
		if c.goal > c.off + 0.25: c.look.glance(1)
	if not c.flow.is_empty() and absf(c.off) > 0.7 and c.goal == 0.0 and c.s < c.flow.ring - 30.0: c.ind = 1 if c.off < 0.0 else -1      # changing lane well before the roundabout
	if c.breaking == "no_signal": c.ind = 0
	elif c.breaking == "wrong_signal": c.ind = -c.ind
	c.look.set_indicator(c.ind)
	c.look.set_brake((c.a < -0.7 or c.v < 0.1) and not c.back)
	if c.look.has_method("set_reverse"): c.look.set_reverse(c.back)


func _think(c: Car) -> void:
	var nose := c.s + c.hl
	var top := maxf(1.0, c.line.speed(c.s + c.v * 0.4) * c.shy)
	if c.kind == "cycle":
		var up := (c.line.at(minf(c.line.L, c.s + 6.0)).z - c.line.at(maxf(0.0, c.s - 6.0)).z) / 12.0
		top = minf(top, clampf(c.cruise * (1.0 - up * 7.0), 2.6, 8.5))
		if c.kerb == 0.0:
			_hold_up(c)
			if (_tick / 6 + c.id) % 12 == 0: c.ride = _ride_side(c)
		else:
			c.ride = c.kerb                                        # onto the edge of the pavement and stop, once out of the way
			top = minf(top, 0.05 if c.off < c.kerb + 0.15 else 2.2)
	else: top = minf(top, c.cruise)
	if c == _buddy: top = _keep_level(c, top)
	if c.breaking == "speeding": top *= SPEEDY
	if c.breaking == "pulls_out" and c.s - c.hl < _rule_s + 9.0: top = minf(top, DAWDLE)     # comes out and dawdles across
	if c.breaking == "tailgates": top = maxf(top, minf(pv * 1.25, c.line.speed(c.s + c.v * 0.4) * 1.25))      # else it never catches up
	var room := 1e9        # clear road ahead, bumper to bumper
	var lead := 0.0
	c.fixed = false
	# An array, because a GDScript lambda only gets a copy of a plain local variable.
	var hold := [1e9]
	var stop_at := func(s: float) -> void: hold[0] = minf(hold[0], s - nose + 0.6)
	# lights
	for q in c.line.stops:
		var g: float = q.s - nose
		if g < -1.0 or g > 70.0: continue
		var st: String = world.signal_state(q.id)
		if c.cheek != "" and str(q.id) == c.cheek and (st == "amber" or st == "red" and g < c.v * 1.7): continue
		if st == "green" or (st == "amber" and c.v * c.v / 7.0 > g): continue     # amber means stop, unless it is too late to (3.5 m/s2)
		stop_at.call(q.s)
		c.fixed = g < 25.0
	# zebras
	if people:
		for q in c.line.zebras:
			var g: float = q.s - nose
			if g > -0.5 and g < 45.0 and people.wants(q.node) and c.v * c.v / 7.0 < g + 0.5: stop_at.call(q.s)
	# give-way points
	if c.give < c.line.gives.size():
		var g: Dictionary = c.line.gives[c.give]
		var d: float = g.s - nose
		if d < -1.5:
			c.give += 1; c.passed = false; c.held = 0.0
		else:
			# Slow enough at the line to stop, even when it looks clear.
			var over := 6.5 if g.kind == "ring" else 3.6
			top = minf(top, sqrt(over * over + 2.0 * 1.5 * maxf(0.0, d)))
		if d < -1.5: pass
		elif c.passed and c.breaking != "pulls_out" and clock > c.agreed and d > 0.2 and c.v * c.v / 7.0 < d and not gap(c.line, g.s, c.v, c.id, c.s).safe:
			c.passed = false       # changed its mind while it still can
			stop_at.call(g.s)
			c.fixed = true
		elif d < 40.0 and not c.passed:
			if d < (18.0 if not c.flow.is_empty() else 12.0 if g.kind == "ring" else 7.0) and _may_look(c):
				var ok: Dictionary = gap(c.line, g.s, c.v, c.id, c.s, c.held < 8.5)
				c.waits = 0 if ok.clear else -1 if ok.id == 0 else ok.id
				if c.staged or _hesitates(c): pass
				elif ok.clear or (c.held > 9.0 and ok.safe) or c.held > 4.0 and ok.id > 0 and _after_you(c, ok.id, d): c.passed = true
				else: c.held += 12.0 / Engine.physics_ticks_per_second if not c.flow.is_empty() else 6.0 / Engine.physics_ticks_per_second
			if not c.passed:
				stop_at.call(g.s)
				c.fixed = true
	if hold[0] < room: room = maxf(0.0, hold[0]); lead = 0.0
	var passing := c.passing
	c.goal = _round_learner(c)
	if c.kind == "cycle": c.goal = _cycle_goal(c)
	else:
		c.passing = 0.0 if c.hl > 4.0 else pass_rider(c.line, c.s, c.v, c.hl, c.hw, passing, c.id)
		if c.breaking == "passes_close" and c.passing > 0.0: c.passing = maxf(0.05, c.passing - 0.9)
		c.goal = maxf(c.goal, c.passing)
		if c.breaking == "over_line": c.goal = maxf(c.goal, 1.0)
		elif c.breaking == "cuts_in": c.goal = -0.9
		if c.goal < c.off - 0.1 and c.off > 0.0 and _beside(c): c.goal = c.off      # look before going back in
	var to_side := c.off if c.kind == "cycle" and c.goal <= 0.0 else maxf(c.goal, c.off)
	# everyone in the way
	var reach := 9.0 + c.v * 3.6
	var player_room := 1e9
	c.block = 0
	var front := 0         # who we are nose to nose with
	for o in cars:
		if o == c or absf(o.x - c.x) > reach or absf(o.y - c.y) > reach or absf(o.h - c.h) > 2.5 + reach * 0.13: continue   # room for hills
		if not c.flow.is_empty() and _no_matter(c, o): continue
		var r: float
		# Behind a cyclist until there is 1.5 m of room beside them (rule 163), wherever they ride in the lane.
		if o.kind == "cycle" and c.kind != "cycle" and cos(angle_difference(o.dir, c.dir)) > 0.6: r = _ahead(c, o.x, o.y, o.h, o.dir, reach, o.hl, o.hw + (0.4 if _on_pavement(o) else 0.2 if clock < c.agreed and o.v < 0.3 else 1.45 if c.breaking != "passes_close" else 0.55), 1.0, minf(c.off, c.goal))
		else: r = _ahead(c, o.x, o.y, o.h, o.dir, reach, o.hl, o.hw + (0.35 if c.kind == "cycle" or o.kind != "car" else 0.0), 1.0, to_side, _steer_rate(c) if c.goal <= 0.0 and c.off > 0.0 else 0.0)
		if r < room:
			room = r; lead = o.v * cos(angle_difference(o.dir, c.dir)); c.block = o.id
			front = o.id if r < 9.0 and absf(o.v) < 0.3 and cos(angle_difference(o.dir, c.dir)) < -0.3 else 0
	if player and absf(px - c.x) < reach and absf(py - c.y) < reach:
		player_room = _ahead_box(c, px, py, player.global_position.y, pdir, reach)
		# Someone coming at us: look where they will be in a moment, not only where they are.
		if pv > 1.0 and cos(angle_difference(pdir, c.dir)) < -0.3:
			var t2 := minf(0.9, Vector2(px - c.x, py - c.y).length() / (pv + c.v + 1.0))
			var soon := Vector2(px + sin(pdir) * pv * t2, py + cos(pdir) * pv * t2)
			var way := pdir
			if route and ps >= 0.0:             # they follow the bend, not a straight line into our side
				var lat := (px - route.at(ps).x) * cos(route.dir(ps)) - (py - route.at(ps).y) * sin(route.dir(ps))
				var q := route.at(ps + pv * t2)
				way = route.dir(ps + pv * t2)
				soon = Vector2(q.x + cos(way) * lat, q.y - sin(way) * lat)
			player_room = minf(player_room, _ahead_box(c, soon.x, soon.y, player.global_position.y, way, reach))
		if player_room < room:
			c.block = -1
			room = player_room; lead = pv * cos(angle_difference(pdir, c.dir))
			front = -1 if player_room < 9.0 and absf(pv) < 0.3 and cos(angle_difference(pdir, c.dir)) < -0.3 else 0
	c.meet = _at_pin(c.line, c.s, c.v, c.hl, c.id, c)
	if c.meet.get("hold", 1e9) < room: room = c.meet.hold; lead = 0.0; front = 0
	# Both waiting for each other at a line: they are in our way, and we are in theirs.
	if front == 0 and c.fixed and c.held > 9.0 and still > 6.0 and absf(px - c.x) < 9.0 and absf(py - c.y) < 9.0 and cos(angle_difference(pdir, c.dir)) < -0.7: front = -1
	# Waiting for a car that waits for us: whoever has less far to go back makes room.
	if front == 0 and c.fixed and c.held > 9.0 and c.waits > 0:
		for o in cars: if o.id == c.waits and absf(o.v) < 0.3 and c.id in o.meet.get("by", []) and o.meet.hold < 9.0:
			if _to_back(o) <= _to_back(c): o.ask = clock
			else: front = o.id
	var give_up := _cross_learner(c) if c.breaking != "pulls_out" else 1e9
	if give_up < room: room = give_up; lead = 0.0
	var clash := _clash(c, room)
	if clash < room: room = clash; lead = 0.0; front = 0
	c.facing = front
	c.room = room
	c.held_pin = c.held_pin + 6.0 / Engine.physics_ticks_per_second if c.meet.get("hold", 1e9) < 9.0 and c.v < 0.4 else 0.0
	_unjam(c)
	# In a queue behind somebody who waits at a line, a light or a parked car: that is not being stuck.
	c.queue = false
	if c.block > 0 and c.v < 0.1:
		for o in cars: if o.id == c.block and cos(angle_difference(o.dir, c.dir)) > 0.5 and (o.fixed or o.queue or o.meet.get("hold", 1e9) < 9.0): c.queue = true
	c.stuck = c.stuck + 6.0 / Engine.physics_ticks_per_second if c.v < 0.1 and (not c.fixed or front != 0) and not c.queue and room < 5.0 and c.meet.get("hold", 1e9) > 5.0 else maxf(0.0, c.stuck - 0.02)
	# Intelligent Driver Model, comfortable values
	var free := 1.0 - pow(c.v / top, 4.0)
	var pull := 0.8 if c.kind == "cycle" else 1.6
	var a := pull * free
	if room < 1e8:
		var close := c.breaking == "tailgates" and room == player_room
		var gap_want := (3.0 if close else 2.0) + maxf(0.0, c.v * (0.45 if close else 1.3) + c.v * (c.v - lead) / (2.0 * sqrt(1.6 * 2.0)))
		a = pull * (free - pow(gap_want / maxf(room, 0.3), 2.0))
		if room < 0.8: a = minf(a, -3.0)
		# In dense traffic the model brakes far harder than needed for a short gap at equal speed. What it takes, and a bit more, is enough.
		if not c.flow.is_empty() and c.block != -1 and room > 1.5: a = maxf(a, -maxf(2.2, 1.4 * maxf(0.0, c.v - maxf(0.0, lead)) ** 2 / (2.0 * (room - 1.0)) + 0.6))
	c.a = clampf(a, -8.0, 1.8)
	if c.breaking == "stops_suddenly": c.a = minf(c.a, -3.5)
	if c.v > top: c.a = maxf(c.a, -2.2) if room > 60.0 else c.a
	if c.kerb != 0.0: c.a = -1.2 if c.off < c.kerb + 0.15 and c.v < 0.4 else maxf(c.a, -1.4) if room > 3.0 else c.a
	# What they really had to do because of the learner, not the cautious value the model uses.
	var must := (maxf(0.0, c.v - maxf(0.0, lead)) ** 2) / (2.0 * maxf(player_room - 1.0, 0.2)) if player_room <= room and player_room < 1e8 else 0.0
	c.for_player = must if c.a < -0.4 else 0.0
	if c.for_player > (2.6 if c.kind != "cycle" else 2.0): _blame(c, player_room)


## How far right to move to go round a learner who has pulled up at the kerb. 0 = stay in lane and wait or follow.
## Only when they are stopped, there is a proper gap, no junction or lights near, and nothing is coming the other way.
func _round_learner(c: Car) -> float:
	if player == null: return 0.0
	var dx := px - c.x
	var dy := py - c.y
	var along := dx * sin(c.dir) + dy * cos(c.dir)
	if absf(dx) > 60.0 or absf(dy) > 60.0 or along < -(c.hl + Feel.HALF_LENGTH + 2.5) or along > 38.0: return 0.0
	if absf(angle_difference(pdir, c.dir)) > 0.6: return 0.0
	var beside := along < c.hl + Feel.HALF_LENGTH + 1.0
	if beside and c.goal > 0.0: return c.goal                 # already alongside: carry on past
	if still < 1.5: return 0.0
	var at := c.line.at(c.s + along)
	var ld := c.line.dir(c.s + along)
	var lat := (px - at.x) * cos(ld) - (py - at.y) * sin(ld)   # learner's place across the lane, right positive
	if lat > -0.35: return 0.0                                 # sitting in the lane, not at the kerb
	var need := c.hw + Feel.HALF_WIDTH + 0.8 + lat
	if need <= 0.05: return 0.0
	if need > 2.4: return 0.0
	for g in c.line.gives:
		if g.s > c.s and g.s < c.s + along + 22.0: return 0.0
	for g in c.line.stops:
		if g.s > c.s and g.s < c.s + along + 22.0: return 0.0
	var far := along + 45.0 + c.v * 4.0
	for o in cars:
		if o == c or absf(o.h - c.h) > 9.0: continue
		var ox := o.x - c.x
		var oy := o.y - c.y
		var oa := ox * sin(c.dir) + oy * cos(c.dir)
		var ol := ox * cos(c.dir) - oy * sin(c.dir)
		if oa > -4.0 and oa < far and ol > 0.8 and ol < 6.5 and cos(angle_difference(o.dir, c.dir)) < 0.5: return 0.0
	return need


# --- Drivers who break a rule ---
# One at a time, rare, and only when the learner sees it, has 2.5 s, and can then stop gently (2 m/s2) whatever happens next.
# Pulling out allows 3 m/s2, but only if the car then stopped dead in front of them: it drives on, so easing off is enough.
# Never a fault for them: only how they respond counts (game/coach/INPUTS.md).

const SPEEDY := 1.3
const RULES := ["pulls_out", "runs_red", "over_line", "cuts_in", "speeding", "tailgates", "no_signal", "wrong_signal", "passes_close", "stops_suddenly"]


## The learner can stop comfortably within this many metres, after 2.5 s to notice.
func _time_enough(d: float) -> bool: return d > pv * 2.5 + pv * pv / 4.0 + 3.0


func _rules() -> void:
	if _breaker:
		var c := _breaker
		if c.breaking: c.broke = c.breaking; c.broke_t = clock
		if not _rule_over(c): return
		if c.broke_t < _rule_t - 1.0 or c.broke == "":          # it did not come to it: wait for another chance
			c.cheek = ""; _breaker = null
			return
		c.breaking = ""; c.cheek = ""; _rule = ""
		_breaker = null
		_rule_t = clock + _rule_rng.randf_range(rule_every.x, rule_every.y)
		return
	if not rule_breakers or clock < _rule_t or route == null or ps < 0.0 or cars.is_empty(): return
	# Pick a rule, then wait for a car in the right place for it. After 25 s without one, try another.
	# Side roads to pull out of are few, about one every 800 m: that rule waits for the next one, if it is not too far.
	if _rule == "" or clock - _rule_t > (110.0 if _rule == "pulls_out" else 25.0):
		_rule = only_rule if only_rule else _next_rule(); _rule_t = clock
		for c in cars: c.staged = false
	if _rule == "pulls_out":
		if _tick % 30 == 3 and not cars.any(func(o): return o.staged): _stage()
	for c in cars:
		if c.staged and c.out_at < ps + 25.0: c.staged = false        # missed it: an ordinary driver again
	for c in cars:
		if absf(c.x - px) > 200.0 or absf(c.y - py) > 200.0 or c.back or c.meet.get("hold", 1e9) < 1e8: continue
		if not _may_break(c, _rule) or _rule != "tailgates" and not _sees(c.id): continue
		_breaker = c
		_rule_t = clock
		_rule_s = c.s
		if _rule == "runs_red": c.cheek = _light
		else: _break(c, _rule)           # that one counts once it really crosses on red
		return


## The rules that have come up least go first, in random order, so a drive shows as many different ones as it can.
var _tried: Array = []
func _next_rule() -> String:
	var can := Array(RULES).filter(func(q): return q != "pulls_out" or _side_roads().any(func(z): return z.at > ps + 120.0 and z.at < ps + 800.0))
	var fresh := can.filter(func(q): return not _tried.has(q))
	if fresh.is_empty(): _tried.clear(); fresh = can
	var count := func(q: String) -> int: return broken.filter(func(z): return z.rule == q).size()
	var least: int = fresh.map(count).min()
	fresh = fresh.filter(func(q): return count.call(q) == least)
	var got: String = fresh[_rule_rng.randi() % fresh.size()]
	_tried.append(got)
	return got


## Side roads where a car can come out in front of the learner and drive on, and the learner has priority: [{at, line, give}]
var _outs: Array = []
var _outs_of: DriveLine
const DAWDLE := 2.6           ## m/s: a car that pulls out on the learner takes its time, or it would be gone before they get there
func _side_roads() -> Array:
	if _outs_of == route: return _outs
	_outs_of = route; _outs = []
	for l in lines:
		if l.unused: continue
		for g in l.gives:
			if g.kind != "giveway" or g.s < 20.0 or l.L < g.s + 80.0: continue
			var z := Vector3(0, 0, 99)                              # where it gets into the learner's lane; some only join the other side
			for k in range(2, 26, 2):
				var on := l.at(g.s + k)
				var y := route.project(on.x, on.y)
				if y.z < 1.3 and absf(route.at(y.x).z - on.z) < 2.0: z = y; break
			if z.z > 1.3: continue
			if (route.gives + route.stops).any(func(e): return e.s > z.x - 85.0 and e.s < z.x + 15.0): continue
			_outs.append({"at": z.x, "line": l, "give": float(g.s)})
	return _outs


## Puts a car at a side road further on, out of sight, for the learner to meet there.
func _stage() -> void:
	var at := _pool.find_custom(func(q): return not ArtRider.INFO.has(q.kind) and q.kind != "bus")
	if at < 0 or pv < 5.0: return
	for q in _side_roads():
		if q.at < ps + 100.0 or q.at > ps + 270.0: continue
		var s: float = q.give - 7.0
		var b: Vector3 = q.line.at(s)
		# Somebody already first in line there will do.
		var first := cars.filter(func(o): return o.line == q.line and o.kind == "car" and o.give < o.line.gives.size() and o.line.gives[o.give].s == q.give and q.give - o.s - o.hl < 14.0 and not o.passed)
		first.sort_custom(func(a, z): return a.s > z.s)
		if not first.is_empty(): first[0].staged = true; first[0].out_at = q.at; return
		if cars.any(func(o): return Vector2(o.x - b.x, o.y - b.y).length() < (20.0 if cos(angle_difference(o.dir, q.line.dir(s))) > 0.5 else 8.0)): continue
		var c := _put(_pool.pop_at(at), q.line, s, 2.0)
		if _sees(c.id): _drop(c); cars.erase(c); return
		c.staged = true; c.out_at = q.at
		return


func _break(c: Car, rule: String) -> void:
	c.breaking = rule
	if rule == "pulls_out": c.passed = true; c.staged = false
	broken.append({"t": snappedf(clock, 0.1), "id": c.id, "rule": rule, "s": int(ps), "room": snappedf(Vector2(c.x - px, c.y - py).length(), 0.1), "v": snappedf(pv, 0.1)})


func _may_break(c: Car, rule: String) -> bool:
	var r := Vector2(c.x - px, c.y - py)
	var al := r.x * sin(pdir) + r.y * cos(pdir)
	var la := r.x * cos(pdir) - r.y * sin(pdir)
	var same := cos(angle_difference(c.dir, pdir))
	var car := c.kind == "car"
	match rule:
		"no_signal", "wrong_signal":
			if not car or al < 0.0 or r.length() > 70.0: return false
			return c.line.winks.any(func(w): return w[0] - c.s > 0.0 and w[0] - c.s < 15.0)
		"speeding":
			# Not while the learner is judging a gap or has just gone.
			if c.kind == "cycle" or c.v < 8.0 or same > 0.5 and al < 0.0 or c.passing > 0.0 or _busy_road(c.line, c.s, c.s + 60.0): return false
			return not route.gives.any(func(g): return absf(g.s - ps) < 50.0) and c.meet.is_empty()
		"tailgates": return car and pv > 6.0 and same > 0.9 and al < -9.0 and al > -40.0 and absf(la) < 1.5 and not cars.any(func(o): return o != c and absf(o.x - (c.x + px) * 0.5) + absf(o.y - (c.y + py) * 0.5) < 6.0)
		"stops_suddenly":
			var room := al - c.hl - Feel.HALF_LENGTH
			if not car or c.v < 6.0 or pv < 6.0 or same < 0.95 or absf(la) > 1.5 or room < pv * 2.5 or c.passing > 0.0: return false
			return room + c.v * c.v / 7.0 > pv * 1.5 + pv * pv / 4.0 + 3.0 and room < 60.0 and not _busy_road(c.line, c.s, c.s + 45.0)
		"over_line":
			var d := r.length()
			if not car or same > -0.9 or al < 0.0 or absf(la) > 8.0 or d < (pv + c.v) * 5.0 or d > 180.0 or c.v < 6.0: return false
			if _busy_road(c.line, c.s, c.s + 60.0) or absf(angle_difference(c.line.dir(c.s), c.line.dir(c.s + 60.0))) > 0.25: return false
			return not cars.any(func(o): return o != c and absf(o.x - c.x) < 80.0 and absf(o.y - c.y) < 80.0 and cos(angle_difference(o.dir, c.dir)) < 0.0)
		"cuts_in":
			if not car or c.give == 0 or c.line.gives[c.give - 1].kind != "ring" or r.length() < 12.0 or r.length() > 50.0: return false
			var on: float = c.s - float(c.line.gives[c.give - 1].s)
			if on < 4.0 or on > 14.0 or cars.any(func(o): return o != c and absf(o.x - c.x) < 11.0 and absf(o.y - c.y) < 11.0): return false
			var road: Dictionary = world.road_at(c.x, c.y, c.h)
			return road.get("ring", false) and int(road.lanes) >= 2 and float(road.over) < -c.hw - 1.0
		"passes_close": return car and c.passing > 1.0 and c.off < 0.4 and al > 0.0 and r.length() < 90.0
		"pulls_out":
			if not car or not c.fixed or c.waits != -1 and not c.staged or c.give >= c.line.gives.size() or pv < 5.0: return false
			var g: Dictionary = c.line.gives[c.give]
			if g.kind != "giveway" or g.s - c.s - c.hl > 2.0 or c.line.L < g.s + 80.0: return false      # must have road to drive on along
			var z := Vector3(0, 0, 99)
			if c.staged: z = Vector3(c.out_at, 0, 0)
			else:
				var p := c.line.at(g.s + 4.0)
				z = route.project(p.x, p.y, ps + r.length(), 90)
			var soon := maxf(pv, minf(pv + 3.0, route.speed(ps + 25.0)))            # they may be speeding up out of a bend
			if z.z > 7.0 or z.x - 4.5 - ps - NOSE < soon * 2.5 + soon * soon / 6.0 + 3.0 or z.x - ps > pv * 9.0: return false
			_alone = true
			var others: Dictionary = gap(c.line, g.s, c.v, c.id, c.s)
			_alone = false
			if not others.clear: return false
			var now := pv
			var brisk := c.cruise
			pv = soon; c.cruise = DAWDLE
			var need: float = gap(c.line, g.s, c.v, c.id, c.s).need
			pv = now; c.cruise = brisk
			return need > 0.6     # else it is a fair gap, not a mistake
		"runs_red":
			# Crossing up to a second and a half after it turned red.
			for q in c.line.stops:
				var g: float = q.s - c.s - c.hl
				if g < 0.0 or g > 80.0: continue
				var id := str(q.id)
				var st: String = world.signal_state(q.id)
				var was: Array = _lights.get(id, ["", -99.0, -99.0])
				if was[0] != st: was = [st, clock if clock - was[2] < 0.3 else -99.0, clock]
				else: was = [st, was[1], clock]
				_lights[id] = was
				if st != "amber" or was[1] < 0.0 or c.v < 4.0: continue
				var late: float = g / c.v - (float(world.data.signalCycle.amber[1]) - float(world.data.signalCycle.amber[0]) - (clock - was[1]))
				if late < 0.2 or late > 1.6: continue
				# The learner is standing, far enough away, or simply behind it.
				if pv < 0.5 or _time_enough(r.length() - 22.0) or same > 0.7 and al > 0.0: _light = id; return true
	return false


## The danger has passed.
func _rule_over(c: Car) -> bool:
	var t := clock - _rule_t
	var d := Vector2(c.x - px, c.y - py).length()
	if c.cheek != "" and c.breaking == "":
		for q in c.line.stops:
			if str(q.id) != c.cheek: continue
			var g: float = q.s - c.s - c.hl
			if absf(g) > 80.0: continue                        # a long line can pass the same lights twice
			if g < 1.0 and g > -3.0 and world.signal_state(q.id) == "red": _break(c, "runs_red"); return false
			return g < -3.0 or t > 9.0 or c.v < 1.0
		return true
	match c.breaking:
		"no_signal", "wrong_signal": return t > 25.0 or not c.line.winks.any(func(w): return c.s < w[1] and w[0] - c.s < 16.0)
		"speeding": return t > 12.0 or route.gives.any(func(g): return g.s > ps - 10.0 and g.s - ps < 35.0)
		"tailgates": return t > 22.0 or pv < 2.0
		"stops_suddenly": return t > 7.0
		"over_line": return t > 9.0 or d < (pv + c.v) * 3.5
		"cuts_in": return c.s - _rule_s > 28.0 or d < 10.0
		"passes_close": return t > 2.0 and c.passing == 0.0 or t > 15.0
		"pulls_out": return t > 9.0
		"runs_red": return c.s - _rule_s > 60.0 or t > 9.0
	return true


# --- Cyclists and motorbikes ---
# Highway Code, gov.uk, 26 December 2026. 72: middle of the lane near junctions and where the road narrows, else at least 0.5 m
# from the kerb. 163: 1.5 m of room up to 30 mph, more above; wait behind if you cannot. 167: no overtaking near a junction.
# 186: not on a roundabout. 213: motorcyclists ride mid-lane. The map has no solid lines or bike boxes, so 129 and 178 have nothing to act on.

## Where every other road joins or crosses, on every line.
func _find_joins() -> void:
	for l in lines:
		for g in l.gives + l.stops:
			var p := l.at(g.s + 5.0)
			for i in range(-1, 2):
				for j in range(-1, 2):
					for q in _cells.get(Vector2i(floori(p.x / 120.0) + i, floori(p.y / 120.0) + j), []):
						var o: DriveLine = lines[q[0]]
						var near := o.at(q[1])
						if absf(near.x - p.x) > 24.0 or absf(near.y - p.y) > 24.0: continue
						var z := o.project(p.x, p.y, q[1], 26)
						if z.z < 7.0 and absf(o.at(z.x).z - p.z) < 3.0 and not o.joins.any(func(e): return absf(e - z.x) < 6.0): o.joins.append(z.x)


func _joins_on(l: DriveLine) -> void:
	for o in lines:
		for g in o.gives + o.stops:
			var p := o.at(g.s + 5.0)
			var z := l.project(p.x, p.y)
			if z.z < 7.0 and absf(l.at(z.x).z - p.z) < 3.0 and not l.joins.any(func(e): return absf(e - z.x) < 6.0): l.joins.append(z.x)


## Anything between a and b on this line that makes passing a cyclist there wrong.
func _busy_road(l: DriveLine, a: float, b: float) -> bool:
	for g in l.gives: if g.s > a - 12.0 and g.s < b: return true
	for g in l.stops: if g.s > a - 12.0 and g.s < b: return true
	for g in l.zebras: if g.s > a and g.s < b + 10.0: return true
	for g in l.joins: if g > a - 5.0 and g < b: return true
	for g in l.pins: if g.b > a and g.a - 10.0 < b: return true
	return false


const HOLD := 32.0            ## the learner waits this long behind one cyclist, then the cyclist lets them by
var _calm := -999.0           ## no new cyclist before this time, after a long hold-up

## Is the learner stuck behind this cyclist? Then, after HOLD seconds, the cyclist pulls in at the next quiet, straight bit of kerb.
func _hold_up(c: Car) -> void:
	if route == null or ps < 0.0: return
	var f := Vector2(sin(pdir), cos(pdir))
	var r := Vector2(c.x - px, c.y - py)
	var al := r.dot(f)
	var stuck_behind := al > 0.0 and al < 140.0 and c.v > 1.0 and pv < maxf(c.v + 2.0, route.speed(ps) * 0.6)
	if stuck_behind:
		var z := route.project(c.x, c.y, ps, 160)
		stuck_behind = z.z < 4.5 and cos(angle_difference(c.dir, route.dir(z.x))) > 0.6
	# Further on it only counts at the head of a slow queue that we are in.
	if stuck_behind and al > 60.0: stuck_behind = cars.any(func(o):
		var q := Vector2(o.x - px, o.y - py)
		return o != c and q.dot(f) > 0.0 and q.length() < 40.0 and cos(angle_difference(o.dir, pdir)) > 0.6 and o.v < c.v + 2.5)
	c.holds = c.holds + 6.0 / Engine.physics_ticks_per_second if stuck_behind else maxf(0.0, c.holds - 0.02)
	if c.holds > HOLD and stuck_behind and (_tick / 6 + c.id) % 4 == 0:
		c.kerb = _kerb_spot(c)
		if c.kerb != 0.0: _calm = clock + 60.0


## Pulled in and standing off the road: nobody needs to give them the room of a moving cyclist.
func _on_pavement(c: Car) -> bool: return c.kerb != 0.0 and c.v < 0.3 and c.off < maxf(c.kerb + 0.2, -2.3)


## Room to stand on the pavement 10 to 25 m on: how far right of the lane (so below 0), 0 = not here.
func _kerb_spot(c: Car) -> float:
	if not c.stay and c.s + 45.0 > c.line.leave: return 0.0    # about to change to a line that may have a junction just there
	if _busy_road(c.line, c.s - 4.0, c.s + 40.0) or absf(angle_difference(c.line.dir(c.s), c.line.dir(c.s + 30.0))) > 0.2: return 0.0
	if cars.any(func(o): return o != c and o.kerb != 0.0 and absf(o.x - c.x) < 45.0 and absf(o.y - c.y) < 45.0): return 0.0      # somebody stands there already
	var to := 0.0
	for k in [6.0, 14.0, 22.0]:
		var p := c.line.at(c.s + k)
		var d := c.line.dir(c.s + k)
		var here: Dictionary = world.road_at(p.x, p.y, p.z)
		if here.is_empty() or here.ring: return 0.0
		var off: float = minf(here.over - 0.6, -2.95)              # clear of the kerb, and 1.5 m from a car in the lane
		if off < here.over - 2.2 or off < -4.5: return 0.0
		var q: Dictionary = world.road_at(p.x + cos(d) * off, p.y - sin(d) * off, p.z)
		if q.is_empty() or q.over < 0.5: return 0.0                # a side road or a drive there, or the kerb is not on our left
		to = minf(to, off)
	return to


## A cyclist looks behind before moving out, and stays put while somebody is passing or about to (72, 74).
func _cycle_goal(c: Car) -> float:
	var to := c.goal if c.goal > 0.0 else c.ride
	if to <= c.off + 0.1: return to
	var f := Vector2(sin(c.dir), cos(c.dir))
	var all: Array = cars.map(func(o): return [o.x, o.y, o.dir, o.v, o.hl] if o != c else [1e6, 0.0, 0.0, 0.0, 0.0])
	if player: all.append([px, py, pdir, pv, Feel.HALF_LENGTH])
	for o in all:
		var r := Vector2(o[0] - c.x, o[1] - c.y)
		if absf(r.x) > 50.0 or absf(r.y) > 50.0 or cos(angle_difference(o[2], c.dir)) < 0.6 or absf(r.x * f.y - r.y * f.x) > 4.0: continue
		var back: float = -r.dot(f) - c.hl - o[4]
		if back > -2.0 * (c.hl + o[4]) - 2.0 and back < 3.0 + maxf(0.0, o[3] - c.v) * 4.0: return c.off
	return to


## Metres right of the middle of the lane for a cyclist.
func _ride_side(c: Car) -> float:
	if _busy_road(c.line, c.s - 4.0, c.s + 28.0): return 0.0
	var p := c.line.at(c.s + 4.0)
	var d := c.line.dir(c.s + 4.0)
	var here: Dictionary = world.road_at(p.x, p.y, p.z)
	var left: Dictionary = world.road_at(p.x - cos(d), p.y + sin(d), p.z)
	if here.is_empty() or left.is_empty() or left.over < here.over + 0.3 or here.over > -0.8: return 0.0      # the kerb is not on our left
	return clampf(here.over + 0.8, -1.6, 0.0)


## How far right to be to pass a cyclist, 0 = stay behind. Traffic and the stand-in learner both use it. goal = the answer last time.
func pass_rider(l: DriveLine, s: float, v: float, hl: float, hw: float, goal: float, id: int) -> float:
	var o: Car = null
	var at := Vector3.ZERO
	var me := l.at(s)
	for q in cars:
		if q.kind != "cycle" or q.id == id or _on_pavement(q) or absf(q.x - me.x) > 45.0 or absf(q.y - me.y) > 45.0 or absf(q.h - me.z) > 6.0: continue
		if cos(angle_difference(q.dir, l.dir(s))) < 0.7: continue
		var z := l.project(q.x, q.y, s, 48)
		if z.z > 4.5 or z.x < s - hl - q.hl - 5.0 or z.x > s + 42.0: continue
		if o == null or z.x < at.x: o = q; at = z
	if o == null: return 0.0
	var need := at.y + o.hw + hw + (1.65 if v < 13.0 else 2.1)
	if need <= 0.05: return 0.0                                   # room already
	var along := at.x - s
	# Beside them, or too close to drop back gently: carry on past.
	if goal > 0.0 and along < hl + o.hl + 0.4 + maxf(0.0, v - o.v) ** 2 / 4.0: return maxf(goal, minf(need, 3.9))
	if need > (3.2 if goal <= 0.0 else 3.9) or o.ind != 0 or o.goal > o.off + 0.15: return 0.0
	var top := minf(l.speed(at.x + 15.0), maxf(v, o.v) + 5.0)
	if top - o.v < 2.0: return 0.0
	var rel := maxf(0.0, along) + hl + o.hl + 5.0                 # to be back in, 5 m ahead of them
	var t := maxf(0.0, need) / (0.16 * maxf(v, 4.0)) * 0.6 + rel / maxf(1.5, (maxf(v, o.v) + top) * 0.5 - o.v)
	var far := (v + top) * 0.5 * t + 6.0
	if far > 170.0 or t > 14.0 or s + far > l.L - 5.0: return 0.0
	var more := 15.0 if goal <= 0.0 else 0.0                      # a bit less fussy once it has begun
	if _busy_road(l, s, s + far + more): return 0.0
	var d := l.dir(s)
	for k in 5: if absf(angle_difference(d, l.dir(s + far * (k + 1) / 5.0))) > 0.3: return 0.0      # must see that far
	# Nobody coming, nobody passing us, and room to go back in.
	var other: Array = cars.filter(func(q): return q != o and q.id != id).map(func(q): return [q.x, q.y, q.h, q.dir, q.v, q.hl])
	if id != 0 and player: other.append([px, py, player.global_position.y, pdir, pv, Feel.HALF_LENGTH])
	var see := far + maxf(8.0, l.speed(s + far)) * 1.1 * t + more
	for q in other:
		if absf(q[0] - me.x) > see or absf(q[1] - me.y) > see or absf(q[2] - me.z) > 12.0: continue
		var same := cos(angle_difference(q[3], d))
		var z := l.project(q[0], q[1], s, int(see) + 10)
		if z.z > 6.5: continue
		var a := z.x - s
		if same < 0.5:
			if a > -4.0 and a < see and (z.y > 0.8 or same > -0.5): return 0.0
		elif z.y > 0.9 and a > -30.0 and a < far: return 0.0
		elif absf(z.y) <= 0.9 and a > along and a < along + 12.0 + 2.0 * hl + q[5] + maxf(0.0, top - q[4]) * t: return 0.0
	# Road under our right-hand wheels all the way until we are back in: a central reservation may start further on.
	var u := maxf(0.0, along - 8.0) if goal <= 0.0 else 0.0
	while u < far:
		var p := l.at(s + u)
		var e := l.dir(s + u)
		var out: float = need * clampf((far - u) / 12.0, 0.0, 1.0) + hw + 0.25
		var road: Dictionary = world.road_at(p.x + cos(e) * out, p.y - sin(e) * out, p.z)
		if road.is_empty() or road.over > -0.1: return 0.0
		u += 4.0
	return need


## Two traffic cars whose paths meet in the next 3 s, where no line or light sorts it out: joining, turning across, tight bends.
## The one that would run into the other holds back. Metres it may still go, 1e9 = no clash.
func _clash(c: Car, room: float) -> float:
	if c.back or not c.flow.is_empty() and c.v < 0.2 and room < 0.7: return 1e9
	var go := maxf(c.v, 2.0)                                   # standing: may I set off?
	var mine: Array = []
	var best := 1e9
	for o in cars:
		if o == c or o.back or absf(o.h - c.h) > 2.5: continue
		var far := (go + o.v) * 3.0 + c.hl + o.hl + (18.0 if (c.kind == "cycle") != (o.kind == "cycle") else 0.0)
		if absf(o.x - c.x) > far or absf(o.y - c.y) > far: continue
		if not c.flow.is_empty() and _no_matter(c, o): continue
		var same := cos(angle_difference(o.dir, c.dir))
		var rider := (c.kind == "cycle") != (o.kind == "cycle") and same > 0.0 and not _on_pavement(o if o.kind == "cycle" else c)
		if same > 0.9 and not c.flow.is_empty() and not o.flow.is_empty() and o.flow.from == c.flow.from and c.s < c.flow.ring and o.s < o.flow.ring and absf((o.x - c.x) * sin(c.dir) + (o.y - c.y) * cos(c.dir)) > c.hl + o.hl + 0.5: continue      # one road that opens into lanes: only following
		if same > 0.9 and (o.line == c.line or c.kind == "cycle" and o.kind == "cycle"): continue       # following and passing have their own rules
		if rider:
			var by := o if c.kind == "cycle" else c
			if by.passing > 0.0 or by.off > 0.3: rider = false            # going round them with room: pass_rider() sees to it
			if by.breaking == "passes_close": rider = false
			if not rider and same > 0.9: continue
		var pace := maxf(o.v, 3.5) if rider and o.kind == "cycle" and o.room > 6.0 else o.v      # just setting off: they will be faster
		for k in range(1, 21 if rider else 13):              # room beside a cyclist needs planning: 5 s ahead
			var t := 0.25 * k
			if mine.size() < k:
				var dc := minf(go * t, maxf(room, 0.0))
				mine.append([_box_at(c, c.s + dc), dc])
			var a: Vector3 = mine[k - 1][0]
			var at := minf(pace * t, maxf(o.room, 0.0))
			var b := _box_at(o, o.s + at)
			var r := Vector2(b.x - a.x, b.y - a.y)
			if r.length() > c.hl + o.hl + 3.0: continue
			var side := apart(Vector2.ZERO, a.z, c.hl, c.hw, r, b.z, o.hl, o.hw)
			if side > (BESIDE if rider else 0.2): continue
			if rider and cos(b.z - a.z) > 0.5:
				if _beside_rider(c, o, a, b, side):
					var stop := maxf(0.0, float(mine[k - 1][1]) - 0.8)
					if stop < minf(best, room): best = stop; c.block = o.id
				break
			if side > 0.2: continue
			if k == 1 and c.v < 0.3 and o.v < 0.3: break       # already nose to nose: _unjam() deals with it
			var ahead := r.x * sin(a.z) + r.y * cos(a.z)        # how far they are in front of us, and we of them
			var me := -(r.x * sin(b.z) + r.y * cos(b.z))
			var yields := ahead > me if absf(ahead - me) > 1.0 else _joining(c) if _joining(c) != _joining(o) else c.id > o.id
			if o.v < 0.3 and at < 0.1: yields = ahead > 0.0     # they are standing there
			var till := maxf(0.0, float(mine[k - 1][1]) - 0.8)
			if yields and till < minf(best, room): best = till; c.block = o.id
			break
	return best


const BESIDE := 1.55          ## metres a car keeps from a cyclist beside it (rule 163: at least 1.5)

## Their lanes run together, and a car and a cyclist would be side by side there. True if c is the one to hold back: the car, unless
## it is so far ahead that the cyclist comes in behind it.
func _beside_rider(c: Car, o: Car, a: Vector3, b: Vector3, side: float) -> bool:
	var car := c if c.kind != "cycle" else o
	var at := a if car == c else b
	var it := b if car == c else a
	var ahead := (it.x - at.x) * sin(at.z) + (it.y - at.y) * cos(at.z)      # the cyclist, seen from the car
	# Both standing there: the one in front goes, the other waits.
	if clock > car.agreed and c.v < 0.2 and o.v < 0.2 and side < BESIDE:
		var rider := o if car == c else c
		if (car.x - rider.x) * sin(rider.dir) + (car.y - rider.y) * cos(rider.dir) > 0.5: car.agreed = clock + 6.0
	var front := (at.x - it.x) * sin(it.z) + (at.y - it.y) * cos(it.z)      # the car, seen from the cyclist: still turning in, but well ahead
	var car_first := ahead < -(car.hl + 0.9) or front > car.hl + 2.0 or clock < car.agreed
	# A cyclist who has just come over a line, next to a car that was there already and is in front: the cyclist waits.
	var late := front > 0.0 and _joining(o if car == c else c) and (not _joining(car) or front > car.hl)
	if late: car_first = true
	if car == c: return not car_first
	return car_first and (side < 0.6 or late or clock < car.agreed) or car.v < 0.3 and side < 0.4      # nor squeeze past one that stands in the way


## Came over a give-way line just now.
func _joining(c: Car) -> bool: return c.passed or c.give > 0 and c.give <= c.line.gives.size() and c.s - float(c.line.gives[c.give - 1].s) < 20.0


## Where its body will be further on: map x, y and direction, as in _pose().
func _box_at(c: Car, s: float) -> Vector3:
	var ax := c.hl * 0.62
	var f := c.line.at(minf(c.line.L, s + ax))
	var r := c.line.at(maxf(0.0, s - ax))
	var d := atan2(f.x - r.x, f.y - r.y)
	var off := c.off if c.goal == c.off else move_toward(c.off, c.goal, (s - c.s) * _steer_rate(c))
	return Vector3((f.x + r.x) * 0.5 + cos(d) * off, (f.y + r.y) * 0.5 - sin(d) * off, d)


## Distance to a car body lying across our path (1e9 = not in the way).
func _ahead(c: Car, ox: float, oy: float, oh: float, od: float, reach: float, ohl: float, ohw: float, squeeze := 1.0, off := 0.0, back := 0.0) -> float:
	var n := maxi(2, ceili(ohl / 0.7))
	var near := ((c.hw + ohw + 0.06) * squeeze) ** 2
	var step := (ohl - ohw * 0.8) * 2.0 / (n - 1)
	var sx := sin(od) * step
	var sy := cos(od) * step
	var mid := (n - 1) * 0.5
	var far := ohl + 3.0
	var s := c.s + 1.6
	while s < c.s + reach and s < c.line.L:
		var i := c.line.idx(s)
		var x := c.line.x[i] - ox
		var y := c.line.y[i] - oy
		if off != 0.0:
			var ld := c.line.dir(s)
			var o := maxf(0.0, off - back * (s - c.s - 1.6)) if back > 0.0 else off      # on its way back into its lane
			x += cos(ld) * o; y -= sin(ld) * o
		if absf(x) < far and absf(y) < far and absf(c.line.h[i] - oh) < 2.5:
			for k in n:
				var dx := x - sx * (k - mid)
				var dy := y - sy * (k - mid)
				if dx * dx + dy * dy < near: return maxf(0.0, s - c.s - c.hl - 0.75)
		s += 1.6
	return 1e9


## The same for the learner's car, with both bodies as true boxes, because a turning car's corners swing wide of its line.
func _ahead_box(c: Car, ox: float, oy: float, oh: float, od: float, reach: float) -> float:
	var off := c.off if c.kind == "cycle" and c.goal <= 0.0 else maxf(c.goal, c.off)
	var ax := c.hl * 0.62
	var near := c.hl + Feel.HALF_LENGTH + 0.8
	var side := 0.45 if meeting.get("in", false) and cos(angle_difference(od, c.dir)) < -0.5 else 0.15    # facing them in a narrow place: leave them room to move
	var last := 99.0
	var s := c.s
	while s < c.s + reach and s < c.line.L - ax:
		var i := c.line.idx(s)
		var far := maxf(absf(c.line.x[i] - ox), absf(c.line.y[i] - oy)) - near - absf(off)
		if far > 0.0 or absf(c.line.h[i] - oh) > 2.5:
			last = 99.0
			s += maxf(0.7, far)
			continue
		var fr := c.line.at(s + ax)
		var re := c.line.at(maxf(0.0, s - ax))
		var d := atan2(fr.x - re.x, fr.y - re.y)
		var z := apart(Vector2((fr.x + re.x) * 0.5 + cos(d) * off, (fr.y + re.y) * 0.5 - sin(d) * off), d, c.hl, c.hw, Vector2(ox, oy), od, Feel.HALF_LENGTH, Feel.HALF_WIDTH)
		if s > c.s and z < side and z < last - 0.001: return maxf(0.0, s - c.s - 0.4)     # getting closer, not drawing away
		last = z
		s += 0.7
	return 1e9


## Clear distance between two bodies seen from above (0 or less = touching). Exact at any angle.
static func apart(p: Vector2, pd: float, pl: float, pw: float, q: Vector2, qd: float, ql: float, qw: float) -> float:
	var best := -99.0
	var r := q - p
	for k in 4:
		var d := pd if k < 2 else qd
		if k % 2 == 1: d += PI * 0.5
		var a := Vector2(sin(d), cos(d))
		var reach := absf(cos(pd - d)) * pl + absf(sin(pd - d)) * pw + absf(cos(qd - d)) * ql + absf(sin(qd - d)) * qw
		best = maxf(best, absf(r.dot(a)) - reach)
	return best


## Crossroads where the map gives nobody a line. Highway Code rule 146: nobody has priority, so take care.
## Cars crossing the learner's road there hold back; elsewhere one of the two roads does.
func _open_crossings(main: DriveLine) -> void:
	var grid := {}
	var all: Array = lines.duplicate()
	all.append(main)
	for i in all.size():
		var l: DriveLine = all[i]
		if l == null: continue
		var s := 6.0
		while s < l.L:
			var p := l.at(s)
			var k := Vector2i(floori(p.x / 9.0), floori(p.y / 9.0))
			if not grid.has(k): grid[k] = []
			grid[k].append([i, s, l.dir(s)])
			s += 6.0
	var added := 0
	for k in grid:
		var g: Array = grid[k]
		for a in g.size():
			for b in range(a + 1, g.size()):
				if g[a][0] == g[b][0] or absf(sin(g[a][2] - g[b][2])) < 0.6: continue
				var i: DriveLine = all[g[a][0]]
				var j: DriveLine = all[g[b][0]]
				var si: float = g[a][1]
				var sj: float = g[b][1]
				var far := 9.0
				for n in 4:
					var p := j.at(sj)
					si = i.project(p.x, p.y, si, 14).x
					var q := i.at(si)
					var z := j.project(q.x, q.y, sj, 14)
					sj = z.x; far = z.z
				if far > 0.8 or absf(i.at(si).z - j.at(sj).z) > 2.0 or absf(sin(i.dir(si) - j.dir(sj))) < 0.6: continue
				if _has_line(i, si) or _has_line(j, sj): continue
				var i_goes := i == main
				if i != main and j != main:
					var u := main.project(i.at(si).x, i.at(si).y) if main else Vector3(0, 0, 99)
					if u.z < 9.0: i_goes = absf(sin(main.dir(u.x) - i.dir(si))) < 0.5
					elif absf(i.speed(si - 30.0) - j.speed(sj - 30.0)) > 1.0: i_goes = i.speed(si - 30.0) > j.speed(sj - 30.0)
					else: i_goes = fposmod(i.dir(si), PI) < PI * 0.5
				var l := j if i_goes else i
				var at := (sj if i_goes else si) - 4.6
				if at < 8.0: continue
				l.gives.append({"s": at, "kind": "giveway", "node": at, "open": true})
				i.joins.append(si); j.joins.append(sj)
				l.gives.sort_custom(func(x, y): return x.s < y.s)
				added += 1
	if added and OS.is_debug_build() and OS.get_cmdline_user_args().has("--trace"): print("crossroads without lines: ", added)


func _has_line(l: DriveLine, s: float) -> bool:
	for q in l.gives: if q.s > s - 35.0 and q.s < s + 3.0: return true
	for q in l.stops: if q.s > s - 45.0 and q.s < s + 3.0: return true
	return false


## Joining or crossing the learner's road where the map has no give-way line: ordinary drivers hold back for the learner.
## Metres to where to stop, 1e9 = no clash. Where there is a line or a light, gap() and the lights decide instead.
func _cross_learner(c: Car) -> float:
	if route == null or ps < 0.0 or player == null or c.fixed or pv < 1.0 or absf(px - c.x) > 60.0 or absf(py - c.y) > 60.0 or absf(player.global_position.y - c.h) > 4.0: return 1e9
	if c.line == route or cos(angle_difference(pdir, c.dir)) > 0.98 and absf((px - c.x) * cos(c.dir) - (py - c.y) * sin(c.dir)) < 1.5: return 1e9
	if route.project(c.x, c.y, ps + Vector2(px - c.x, py - c.y).length(), 45).z < c.hw + Feel.HALF_WIDTH: return 1e9    # already in: they can see us and follow
	var stop := 1e9                 # the learner's own line: they will wait there
	for g in route.gives: if g.s > ps + NOSE - 0.5: stop = g.s - NOSE; break
	for q in route.stops: if q.s > ps + NOSE - 0.5 and q.s < stop + NOSE and world.signal_state(q.id) != "green": stop = q.s - NOSE; break
	var mine := 1e9
	for g in c.line.gives: if g.s > c.s + c.hl - 0.5: mine = g.s - c.hl; break
	var s := c.s
	var v := c.v
	var u := ps
	var hit := -1.0
	for k in 16:
		s += v * 0.35
		v = minf(v + 0.35, maxf(3.0, c.line.speed(s)))
		u = minf(stop, u + minf(pv, route.speed(u) + 2.0) * 0.35)
		if s > mine or s > c.line.L - 2.0 or u > route.L - 2.0: return 1e9
		var p := route.at(u)
		var q := c.line.at(s)
		if absf(p.x - q.x) < 8.0 and absf(p.y - q.y) < 8.0 and absf(p.z - q.z) < 2.5 and apart(Vector2(p.x, p.y), route.dir(u), Feel.HALF_LENGTH + 0.8, Feel.HALF_WIDTH, Vector2(q.x, q.y), c.line.dir(s), c.hl + 0.4, c.hw) < 0.3: hit = s; break
	if hit < 0.0: return 1e9
	# Back along our line to the last place clear of the learner's path.
	while hit > c.s:
		var q := c.line.at(hit + c.hl)
		if route.project(q.x, q.y, u, 30).z > c.hw + Feel.HALF_WIDTH + 0.5: break
		hit -= 0.8
	return maxf(0.0, hit - c.s) if hit > c.s and c.v * c.v / 8.0 < hit - c.s else 1e9


# --- Meeting at a narrow place ---------------------------------------------
# Highway Code rule 163: give way to oncoming vehicles before passing parked vehicles or other obstructions on your side.
# One rule for everybody: traffic, the robot learner, the hints and the marking all ask _at_pin().

const PIN_BEFORE := 25.0      ## from here until PIN_AFTER past a parked car, two lines are too close together to pass (measured)
const PIN_AFTER := 24.0
const KIND_AFTER := 9.0       ## s a driver waits before a kind one lets them through. Everybody does after twice this


func _find_pins(d: Dictionary) -> void:
	for q in d.get("parked", []): pins.append({"x": float(q.x), "y": float(q.y), "dir": float(q.dir), "s": float(q.get("s", -1.0))})
	for l in lines: _pins_on(l)
	for l in lines: _wait_places(l)


func _pins_on(l: DriveLine) -> void:
	l.pins = []
	for k in pins.size():
		var p: Dictionary = pins[k]
		var last := -99.0
		var i := 0
		while i < l.n:
			var far := maxf(absf(l.x[i] - p.x), absf(l.y[i] - p.y))
			if far > 14.0:
				i += maxi(6, int(far * 0.7) - 8)
				continue
			var q := l.project(p.x, p.y, l.S[i], 24)
			var c := cos(angle_difference(l.dir(q.x), p.dir))
			if q.z < 6.0 and absf(c) > 0.75 and q.x > last + 60.0:
				l.pins.append({"pin": k, "at": q.x, "a": q.x - (PIN_BEFORE if c > 0.0 else PIN_AFTER), "b": q.x + (PIN_AFTER if c > 0.0 else PIN_BEFORE), "own": c > 0.0, "back": 0.0})
				last = q.x
			i += 40
	l.pins.sort_custom(func(a, b): return a.a < b.a)


## Where to wait: not across the mouth of a junction. Moves the waiting place back until nobody's path crosses it.
func _wait_places(l: DriveLine) -> void:
	for e in l.pins:
		var p: Dictionary = pins[e.pin]
		var near := PackedVector2Array()
		for o in lines:
			if o == l: continue
			var i := 0
			while i < o.n:
				var far := maxf(absf(o.x[i] - p.x), absf(o.y[i] - p.y))
				if far > 75.0: i += int((far - 75.0) * 0.8) + 1; continue
				var q := l.project(o.x[i], o.y[i], e.a - 15.0, 40)
				if q.z < 2.0 and absf(sin(angle_difference(o.dir(o.S[i]), l.dir(q.x)))) > 0.12: near.append(Vector2(q.x, 0))
				i += 2
		var back := 0.0
		while back < 34.0 and e.a - back > 12.0:
			var nose: float = e.a - 1.0 - back
			var busy := false
			for q in near: if q.x < nose + 1.2 and q.x > nose - 9.0: busy = true
			if not busy: break
			back += 1.0
		e.back = back if back < 34.0 else 0.0
		for g in l.gives:      # just after a junction or mini roundabout: wait at its line instead of on it
			if g.s < e.a - e.back and g.s > e.a - e.back - (45.0 if e.back > 0.0 else 13.0): e.back = e.a - g.s; break


## For a stand-in learner: metres its nose may still go before the next narrow place. 1e9 = go.
func meet_room(l: DriveLine, s: float, v: float) -> float: return _at_pin(l, s, v, NOSE, 0).get("hold", 1e9) if l == _pinned else 1e9


## Everyone near a narrow place: [id, own side, metres from nose to the start, metres from tail to the end, speed, letting others go]
func _users(k: int) -> Array:
	var was: Array = _pin_at.get(k, [-1, []])
	if was[0] == _tick: return was[1]
	var out: Array = []
	var p: Dictionary = pins[k]
	for c in cars:
		if absf(c.x - p.x) > 230.0 or absf(c.y - p.y) > 230.0: continue
		for e in c.line.pins:
			if e.pin == k and c.s - c.hl < e.b and c.s + c.hl > e.a - 220.0: out.append([c.id, e.own, e.a - c.s - c.hl, e.b - c.s + c.hl, c.v, c.owes == k or c.meet.get("yield", false) and c.meet.get("pin", -1) == k, c.fixed, _held_inside(c, e), minf(12.0, c.cruise), c.waits if c.fixed and not c.passed and c.v < 0.3 else 0])
	if route and ps >= 0.0:
		for e in route.pins:
			if e.pin == k and ps - NOSE < e.b and ps + NOSE > e.a - 220.0:
				var d: float = e.a - ps - NOSE
				# In their own lane they are not in the way yet, even close behind the parked car.
				if d < 0.5 and e.own and not _learner_out(e): d = 0.5
				out.append([0, e.own, d, e.b - ps + NOSE, pv, false, false, false, 12.0, 0])
	_pin_at[k] = [_tick, out]
	return out


## It must stop at a give-way line or a light with its tail still in the narrow part, so do not count on it leaving.
func _held_inside(c: Car, e: Dictionary) -> bool:
	if c.give < c.line.gives.size() and not c.passed and c.line.gives[c.give].s - 2.0 * c.hl < e.b + 2.0: return true
	for q in c.line.stops: if q.s > c.s + c.hl and q.s - 2.0 * c.hl < e.b + 2.0 and world.signal_state(q.id) != "green": return true
	return false


## The learner is, or is about to be, in the part where nobody can pass.
func _learner_out(e: Dictionary) -> bool:
	var rear: float = e.at - 5.0 - ps - NOSE                    # from their nose to just behind the parked car
	return rear < 0.0 or _in_their_path(e) or pv * pv / 7.0 > rear


## The learner's front is in the path of cars coming the other way: measured to the line those cars really drive on.
func _in_their_path(e: Dictionary) -> bool:
	var nose: float = e.at - ps - NOSE
	if nose > PIN_BEFORE + 1.0 or nose < -PIN_AFTER: return false
	var p: Dictionary = pins[e.pin]
	if not p.has("line"):
		p.line = null
		for l in lines:
			for q in l.pins: if q.pin == e.pin and q.own != e.own: p.line = l; p.at = q.at
	if p.line == null: return world.track != null and world.track.wrong_side > 0.3
	var x := px + sin(pdir) * Feel.HALF_LENGTH + cos(pdir) * Feel.HALF_WIDTH
	var y := py + cos(pdir) * Feel.HALF_LENGTH - sin(pdir) * Feel.HALF_WIDTH
	var q: Vector3 = p.line.project(x, y, p.at + nose, 40)
	if q.y > 0.0 and q.z > 1.05: return false       # half a car, and the 15 cm they need
	# Still turning out of a roundabout in their own lane is not pulling out: the middle of the car must have moved over too.
	return p.line.project(px, py, p.at + nose + NOSE, 40).y < 2.3


## Can this vehicle go through the next narrow place on its line?  Returns {} when there is none near, else
## {pin, own, d, clear, hold: metres to where it should stop (1e9 = go), by: [ids it waits for], yield}
func _at_pin(l: DriveLine, s: float, v: float, hl: float, id: int, c: Car = null) -> Dictionary:
	for e in l.pins:
		var d: float = e.a - s - hl
		if d > 100.0: return {}
		if s - hl > e.b: continue
		var w: float = d - e.back          # to the waiting place
		var out := {"pin": e.pin, "own": e.own, "d": d, "clear": true, "hold": 1e9, "by": [], "yield": false}
		if d < -0.6 and (c == null or not c.meet.get("hold", 1e9) < 9.0 or d < -3.0) and not (id == 0 and e.own): return out   # already in: keep going
		var us := _users(e.pin)
		var top := minf(l.speed(e.at), 11.0 if c == null else minf(11.0, c.cruise))
		var t_in := maxf(d, 0.0) / maxf(v, 3.0)
		var t_out := _time_for(maxf(d, 0.0) + e.b - e.a + 2.0 * hl, v, top)
		var kind_d := 1e9                                         # a driver letting us through holds back everyone behind them
		for u in us:
			if u[1] == e.own: continue
			if u[5] or id > 0 and u[9] == id and u[2] > 0.0: kind_d = minf(kind_d, u[2])       # or it waits at its give-way line for us: then we go
		for u in us:
			if u[0] == id: continue
			if u[1] == e.own:
				# Never go in without room to come out: someone going our way has stopped in there or just beyond.
				if u[2] < d - 1.0 and u[4] < 1.0 and u[3] > 0.0 and u[2] < 0.0: out.clear = false; out.by.append(u[0])
				continue
			if u[2] < -0.6:                                       # they are in it
				if u[7] or u[4] < 1.0 or u[3] / u[4] > t_in - 0.7: out.clear = false; out.by.append(u[0])
			elif e.own:
				if u[2] >= kind_d: continue                      # they are letting us through
				var t_them: float = _time_for(u[2], u[4], maxf(u[4], u[8])) + (1.5 if u[4] < 0.5 else 0.0)
				if t_them < t_out + (1.5 if w > -1.0 else -0.5): out.clear = false; out.by.append(u[0])
		if c and not e.own and w > 0.0: _be_kind(c, w, us, out)
		if out.clear or id == 0 and d < -0.6 and _learner_out(e): return out       # once in, keep going
		if w > -1.0 and (v * v / 6.0 < w + 1.0 or v < 1.0): out.hold = maxf(0.0, w + 0.6)
		elif v * v / 6.0 < d + 1.0 or v < 1.0: out.hold = maxf(0.0, d + 0.6)
		return out
	return {}


## Time to cover this distance, speeding up gently to top.
static func _time_for(dist: float, v: float, top: float) -> float:
	var vt := maxf(top, v)
	var ta := (vt - v) / 1.4
	var da := (v + vt) * 0.5 * ta
	return ta + (dist - da) / vt if da < dist else (sqrt(v * v + 2.8 * dist) - v) / 1.4


## Someone has waited a long time behind the parked car. A kind driver stops well back and lets them through.
## They only wait where all can see it. No flashing: Highway Code rule 110 says that only means "I am here".
func _be_kind(c: Car, d: float, us: Array, out: Dictionary) -> void:
	var on: bool = c.owes == out.pin or c.meet.get("yield", false) and c.meet.get("pin", -1) == out.pin
	if not on and (c.v * c.v / 3.6 > d or c.kind_t < 0.0): return
	for u in us:
		if not u[1] or u[2] > 50.0 or u[2] < 0.0 and not on or u[3] < 0.0: continue
		var waited: float = still if u[0] == 0 and not meeting.get("clear", true) else 0.0
		if u[0] != 0:
			for o in cars: if o.id == u[0]: waited = o.held_pin
		if on and u[4] > 0.3: out.yield = true                       # they are taking it
		elif on or waited > (KIND_AFTER if c.nice else KIND_AFTER * 2.0):
			# The clock only runs once we have stopped and the way is open to them.
			if c.v < 1.0 and not us.any(func(q): return q[1] == out.own and q[2] < -0.6 and q[3] > 0.0): c.kind_t += 6.0 / Engine.physics_ticks_per_second
			out.yield = c.kind_t < 12.0
			if not out.yield: c.kind_t = -1.0; c.owes = -1                       # they did not want it
		if out.yield: out.clear = false; out.by.append(u[0]); return
	c.owes = -1


## Nose to nose and nobody can go: a traffic car backs out, with the ones behind it making room first.
func _unjam(c: Car) -> void:
	var asked := clock - c.ask < 0.5
	if c.back:
		var e := {}
		for q in c.line.pins: if c.s + c.hl > q.a - q.back - 2.5 and c.s - c.hl < q.b: e = q; break
		var enough: bool = c.facing == 0 and not asked if e.is_empty() else false
		# The way through opened while it was backing: go, instead of on backwards to the waiting place, maybe over a roundabout.
		if c.facing == 0 and not asked and c.meet.get("clear", false) and c.meet.get("d", -1.0) >= 0.0: enough = true
		if enough or not _can_back(c) or c.s < c.hl + 3.0:
			c.back = false
			while c.give > 0 and c.line.gives[c.give - 1].s > c.s + c.hl: c.give -= 1; c.passed = false      # behind its line again: give way again
		return
	if asked: c.back = _can_back(c); return
	# Turning in where somebody waits at the line, in our way: they make room, or neither ever moves.
	if c.facing == 0 and c.stuck > 6.0 and c.block > 0 and not c.fixed:
		for o in cars: if o.id == c.block and o.v < 0.1 and o.fixed and cos(angle_difference(o.dir, c.dir)) < 0.7: o.ask = clock
	# Turned across somebody, and now each is in the other's way: the one who came over the line goes back a little.
	if c.facing == 0 and c.stuck > 5.0 and c.block > 0 and c.v < 0.1 and _joining(c):
		for o in cars: if o.id == c.block and o.block == c.id and o.v < 0.1 and not o.back and not (_joining(o) and o.id > c.id): c.ask = clock + 1.5
	if c.facing == 0 or c.stuck < 4.0 or c.v > 0.1: return
	# The learner has less far to go back than we have: give them the time to do it.
	if c.facing < 0 and c.stuck < 14.0 and not meeting.is_empty() and meeting.get("back_up", false): return
	if c.facing > 0:                                             # two traffic cars: the one with less far to go
		for o in cars:
			if o.id != c.facing: continue
			if o.back: return
			var mine := _to_back(c)
			var theirs := _to_back(o)
			if theirs < mine - 0.5 and o.stuck < 12.0 or absf(theirs - mine) <= 0.5 and o.id < c.id and o.stuck < 12.0: return
	c.back = _can_back(c)
	c.kind_t = 0.0
	for q in c.line.pins: if c.s + c.hl > q.a and c.s - c.hl < q.b: c.owes = q.pin


func _to_back(c: Car) -> float:
	for q in c.line.pins:
		if c.s + c.hl > q.a and c.s - c.hl < q.b: return c.s + c.hl - q.a
	return 8.0


## Room behind? Asks a car there to move back too.
func _can_back(c: Car) -> bool:
	var f := Vector2(sin(c.dir), cos(c.dir))
	var ok := true
	for o in cars:
		if o == c or absf(o.x - c.x) > 16.0 or absf(o.y - c.y) > 16.0: continue
		var r := Vector2(o.x - c.x, o.y - c.y)
		var gap_b := -r.dot(f) - c.hl - o.hl
		if r.dot(f) > 0.0 or absf(r.x * f.y - r.y * f.x) > c.hw + o.hw + 0.3 or gap_b > 4.5: continue
		if cos(angle_difference(o.dir, c.dir)) > 0.5: o.ask = clock
		if gap_b < 1.8: ok = false
	var p := Vector2(px - c.x, py - c.y)
	if player and p.dot(f) < 0.0 and -p.dot(f) - c.hl - Feel.HALF_LENGTH < 3.0 and absf(p.x * f.y - p.y * f.x) < c.hw + Feel.HALF_WIDTH + 0.3: ok = false
	return ok


## What the examiner needs about the learner at a narrow place, or stopped in the way of someone coming.
func _learner_meeting(dt: float) -> void:
	if player == null: return
	var g := _at_pin(route, ps, pv, NOSE, 0) if route and ps >= 0.0 else {}
	var k: int = g.get("pin", -1)
	var in_way := _held_by_learner()
	if k < 0 and not in_way.is_empty(): g = {"pin": -1, "own": true, "d": 0.0, "clear": false, "by": []}      # no obstruction: just in the wrong place
	if not meeting.is_empty() and (g.is_empty() or meeting.pin != k):
		if meeting.pin >= 0 or in_way.is_empty():
			if meeting.entered or meeting.held_s > 0.0: meetings.append(meeting)
			meeting = {}
	if g.is_empty(): return
	if meeting.is_empty() or meeting.pin != k:
		meeting = {"id": "meet%d:%d" % [k, int(clock)], "pin": k, "s": pins[k].s if k >= 0 else ps, "side": "mine" if g.own else "theirs", "priority": "other" if g.own else "player",
			"dist": 0.0, "in": false, "entered": false, "clear": true, "clear_in": true, "seen": false, "seen_s": 0.0, "could_wait": false, "invited": false,
			"held": false, "held_s": 0.0, "held_id": 0, "by": "", "why": "", "stopped_s": 0.0, "blocked": false, "faced": false, "oncoming": {}, "back_up": false}
	var m := meeting
	m.dist = g.d
	m.clear = g.clear
	var near := {}
	if k >= 0:
		for u in _users(k):
			if u[0] == 0 or u[1] == g.own or u[3] < 0.0: continue
			if near.is_empty() or u[2] < near.gap: near = {"id": u[0], "gap": u[2], "v": u[4] * 2.23694, "yield": u[5]}
	m.oncoming = near
	m.invited = near.get("yield", false)
	# Seen for a second, and still able to stop gently before the narrow part: then waiting was possible.
	var ids: Array = g.by if not g.by.is_empty() else ([near.id] if near else [])
	if _tick % 6 == 0: m.seen = ids.any(func(i): return _sees(i))
	m.seen_s = m.seen_s + dt if m.seen else maxf(0.0, m.seen_s - dt)
	var e := {}
	if k >= 0:
		for q in route.pins: if q.pin == k and ps - NOSE < q.b: e = q; break
	var was: bool = m.in
	m.in = k < 0 or (g.d < 0.0 and (not g.own or _learner_out(e)))
	if not m.in and not g.clear and g.own and m.seen_s >= 1.0 and pv * pv / 5.0 < float(e.at) - 5.0 - ps - NOSE: m.could_wait = true
	if not m.in and k >= 0 and g.d > -PIN_BEFORE: m.entered = false; m.clear_in = true     # back in their own lane: nothing has happened yet
	if m.in and not was and k >= 0:
		m.clear_in = m.entered and m.clear_in or _was_clear
		m.entered = true
	# Three seconds' grace: a driver may give up waiting for them just as they set off.
	if g.clear or m.invited or cars.any(func(c): return c.owes == k and c.back): _clear_at = clock     # backing out for them counts as letting them through
	_was_clear = clock - _clear_at < 3.0
	m.blocked = false
	for c in cars:                                             # something in front of them going their way
		var r := Vector2(c.x - px, c.y - py)
		var al := r.x * sin(pdir) + r.y * cos(pdir)
		if al > 0.0 and al < 10.0 and absf(r.x * cos(pdir) - r.y * sin(pdir)) < 1.6 and cos(angle_difference(c.dir, pdir)) > 0.5: m.blocked = true
	if absf(pv) > 0.3:                                         # they stop because somebody is already coming at them in there
		m.faced = false
		for c in cars:
			var r := Vector2(c.x - px, c.y - py)
			var al := r.x * sin(pdir) + r.y * cos(pdir)
			if al > 0.0 and al < 16.0 and absf(r.x * cos(pdir) - r.y * sin(pdir)) < 1.9 and cos(angle_difference(c.dir, pdir)) < -0.5: m.faced = true
	elif m.faced: m.blocked = true
	m.stopped_s = m.stopped_s + dt if m.in and absf(pv) < 0.3 and not m.blocked else 0.0 if absf(pv) > 1.5 else m.stopped_s
	m.back_up = false                                           # going back is quicker for them than for the driver facing them
	for c in cars:
		if c.facing == -1 and k >= 0 and m.in and g.own and -g.d < 12.0 and -g.d < _to_back(c) - 4.0: m.back_up = true
	m.held = not in_way.is_empty()
	if not m.held: return
	m.held_s += dt
	m.held_id = in_way.id
	if m.by == "player": return
	if k < 0: m.by = "player" if world.track and world.track.wrong_side > 0.4 and not m.blocked else "other"; m.why = "wrong_side" if m.by == "player" else ""
	elif not g.own or not m.in: m.by = "other"
	elif not m.clear_in and m.could_wait: m.by = "player"; m.why = "went"
	elif m.stopped_s > 5.0 and not m.blocked and in_way.get("waits", false): m.by = "player"; m.why = "stopped"
	else: m.by = "other"

var _was_clear := true
var _clear_at := -99.0


## An oncoming driver who is stopped, or nearly, because of the learner. waits = they stayed out of the narrow part.
func _held_by_learner() -> Dictionary:
	for c in cars:
		if absf(c.x - px) > 70.0 or absf(c.y - py) > 70.0 or cos(angle_difference(c.dir, pdir)) > -0.3: continue
		if c.meet.get("yield", false): continue
		var at: bool = 0 in c.meet.get("by", []) and not c.meet.own and c.meet.hold < 25.0
		if (at and c.v < 4.0) or c.facing == -1 or (c.back and c.v < 0.0): return {"id": c.id, "waits": at}
	return {}


func _sees(id: int) -> bool:
	for c in cars:
		if c.id != id: continue
		if Vector2(c.x - px, c.y - py).length() > 180.0: return false
		_sight.collision_mask = 1
		_sight.from = player.global_transform * Vector3(0.35, 1.15, 0.1)
		_sight.to = Vector3(c.x, c.h + 1.1, -c.y)
		return get_world_3d().direct_space_state.intersect_ray(_sight).is_empty()
	return false


func _blame(c: Car, room: float) -> void:
	if _told.get(c.id, -99.0) > clock - 6.0: return
	_told[c.id] = clock
	var fresh: bool = not last_entry.is_empty() and clock - last_entry.t < 7.0
	var by := "other"
	var kind := "lane"
	if cos(angle_difference(pdir, c.dir)) > 0.8 and not (fresh and not last_entry.safe):
		kind = "behind"     # they were following: up to them to keep back
		if world.track and world.track.sideways > 1.4: kind = "lane"; by = "player"
	elif fresh:
		kind = "crossing" if last_entry.kind == "oncoming" else "emerge"
		by = "other" if last_entry.safe else "player"
	elif cos(angle_difference(pdir, c.dir)) < -0.3:
		kind = "meeting"
		by = "player" if world.track and world.track.wrong_side > 0.4 else "other"
	elif world.track and world.track.sideways > 1.4:
		by = "player"
	if c.kind != "car" and kind == "lane": kind = "cyclist"
	var rule := c.breaking if c.breaking else c.broke if clock - c.broke_t < 5.0 else ""
	if rule: by = "other"
	conflicts.append({"id": c.id, "kind": kind, "by": by, "rule": rule, "decel": snappedf(c.for_player, 0.1), "swerve": false, "hit": room <= 0.05, "v": snappedf(c.v, 0.1), "room": snappedf(room, 0.1), "turn": roundi(rad_to_deg(angle_difference(pdir, c.dir))), "mine": snappedf(pv, 0.1)})


## Two cars, each at its own line and each waiting for the other: the one further over its line goes, if nobody else is coming.
var _skip := -1
func _after_you(c: Car, id: int, d: float) -> bool:
	for o in cars:
		if o.id != id: continue
		if o.waits != c.id or o.v > 0.1 or c.v > 0.1 or o.passed or o.held < 4.0 or o.give >= o.line.gives.size(): return false
		var theirs: float = float(o.line.gives[o.give].s) - o.s - o.hl
		var me_first := d < theirs if absf(d - theirs) > 0.3 else c.id < o.id
		if not me_first and c.held < 14.0: return false            # after 14 s the other one may try
		_skip = id
		var others: Dictionary = gap(c.line, c.line.gives[c.give].s, c.v, c.id, c.s)
		_skip = -1
		if others.clear: c.agreed = clock + 6.0
		return others.clear
	return false


## Is it safe to go now?  line/s_line: the path and the line on it.  v0: speed now.  me: car id, 0 = the learner.
## Returns {clear, safe, need, id}. clear = nobody has to slow for you. safe = nobody has to brake hard or swerve.
func gap(line: DriveLine, s_line: float, v0: float, me := 0, start_from := -1.0, quick := false) -> Dictionary:
	var out := {"clear": true, "safe": true, "need": 0.0, "id": 0, "near": 0}
	var s0 := start_from if start_from >= 0.0 else s_line - NOSE
	var here := line.at(s_line)
	var mhl: float = Feel.HALF_LENGTH
	var mhw: float = Feel.HALF_WIDTH
	var fast := 99.0
	for o in cars:
		if o.id == me: mhl = o.hl; mhw = o.hw; fast = o.cruise
	if start_from < 0.0: s0 = s_line - mhl
	var mid := line.at(minf(line.L, s_line + 20.0))
	var list: Array = []
	var waits := false                                           # the learner stands still for others to come through
	for o in cars:
		if o.id == me or o.id == _skip or _on_pavement(o) or absf(o.x - here.x) > 95.0 or absf(o.y - here.y) > 95.0 or absf(o.h - here.z) > 14.0: continue
		var g_s: float = 1e9
		if o.fixed and not o.passed:
			if o.v < 0.5: g_s = o.s + 0.3
			else: g_s = o.s + 40.0 if o.give >= o.line.gives.size() else float(o.line.gives[o.give].s) - o.hl
		elif (o.meet.get("hold", 1e9) < 9.0 or o.back) and o.v < 0.5: g_s = o.s + 0.3        # waiting at a narrow place
		elif o.give < o.line.gives.size() and not o.passed: g_s = float(o.line.gives[o.give].s) - o.hl
		if not _comes_near(o, g_s, mid): continue
		list.append([o.line, o.s, o.v, g_s, o.id, o.hl, o.hw, SPEEDY if o.breaking == "speeding" else 1.0])
	if me != 0 and not _alone and player and route and ps >= 0.0 and absf(px - here.x) < 95.0 and absf(py - here.y) < 95.0:
		# A learner still behind their own line will wait for us, unless they are already rolling over it.
		var hold := 1e9
		for g in route.gives:
			if g.s > ps + NOSE - 0.5: hold = g.s - NOSE; break
		# If they are rolling up to it, assume they may go: the learner gets the benefit of the doubt.
		if pv > 1.2 and hold - ps < 16.0: hold = 1e9
		# Standing still in front of a narrow place that is not clear: they are waiting for the others, so those must go.
		if pv < 0.2 and still > 2.0 and not meeting.is_empty() and meeting.pin >= 0 and not meeting["in"] and not meeting.clear: waits = true; hold = ps + 0.3
		list.append([route, ps, pv, hold, 0, Feel.HALF_LENGTH, Feel.HALF_WIDTH, 1.0])
	if list.is_empty(): return out
	var s := s0
	var v := v0
	var t := 0.0
	const DT := 0.35
	var os: Array = list.map(func(q): return q[1])
	while t < 9.5 and s < s_line + 44.0:
		var p := line.at(s)
		var d := line.dir(s)
		var f := Vector2(sin(d), cos(d))
		for i in list.size():
			var q: Array = list[i]
			var ol: DriveLine = q[0]
			var c := ol.at(minf(os[i], ol.L))
			var rel := Vector2(c.x - p.x, c.y - p.y)
			if rel.length_squared() > 900.0 or absf(c.z - p.z) > 4.2: continue   # up to 4.2 m is a hill, more is a bridge
			var od := ol.dir(minf(os[i], ol.L))
			var ov: float = minf(q[2] + _pick_up(q, t, me), ol.speed(os[i]) * float(q[7]) + 1.0) if os[i] < q[3] else 0.0
			var same := cos(angle_difference(od, d))
			var spare: bool = q[2] > 0.3 or (q[4] == 0 and still < 3.0)      # a learner who has stopped is not about to hit us
			out.near += 1
			var past := s + mhl > s_line + 0.6      # our nose is over the line
			if not past: continue
			if waits and q[4] == 0:                      # is there room past them? Exactly, because it is often tight there
				if apart(Vector2(p.x, p.y), d, mhl, mhw, Vector2(px, py), pdir, Feel.HALF_LENGTH, Feel.HALF_WIDTH) < 0.3: _worst(out, 9.0, 0)
				continue
			if same > 0.55:
				# They are behind us in the same lane, or about to be: how hard must they brake?
				var of := Vector2(sin(od), cos(od))
				var back := -rel.dot(of) - mhl - float(q[5])
				var side := absf(rel.x * of.y - rel.y * of.x)
				if side < mhw + float(q[6]) - 0.05 and back > -mhl - float(q[5]) - 1.0 and rel.dot(of) < 0.0:
					var need := 9.0 if back < 0.6 else (maxf(0.0, ov - v) ** 2) / (2.0 * maxf(back - 0.8, 0.1))
					_worst(out, need, q[4])
				elif side < mhw + float(q[6]) - 0.1 and rel.dot(f) > 0.0 and rel.dot(f) < mhl + float(q[5]) + 0.3 and v > ov + 2.0: _worst(out, 9.0, q[4])
			if same < 0.95 and (ov > 0.3 or os[i] < q[3]):
				# Crossing or merging paths: keep our box and theirs apart by a second or so.
				for lag in [0.0, 0.5, 1.0, -0.5, -1.0]:
					var e := ol.at(clampf(os[i] + ov * lag, 0.0, ol.L))
					var r := Vector2(e.x - p.x, e.y - p.y)
					var al := absf(r.dot(f))
					var la := absf(r.x * f.y - r.y * f.x)
					var ex := absf(same) * float(q[5]) + sqrt(1.0 - same * same) * float(q[6])
					var ey := absf(same) * float(q[6]) + sqrt(1.0 - same * same) * float(q[5])
					if al < mhl + ex + (0.3 if spare else 0.05) and la < mhw + ey + (0.25 if spare else 0.1): _worst(out, 9.0 if lag == 0.0 else 2.0 if absf(lag) < 0.8 else 1.7, q[4])
		if not out.safe or quick and not out.clear: return out
		t += DT
		v = minf(v + (0.0 if t < 0.5 else 1.7 if fast > 20.0 else 0.8) * DT, minf(fast, maxf(3.0, line.speed(s))))
		s += v * DT
		for i in list.size():
			var q: Array = list[i]
			if os[i] < q[3]: os[i] = minf(q[3], os[i] + minf(q[2] + _pick_up(q, t, me) if q[2] > 0.5 or q[3] < 1e8 else 0.0, q[0].speed(os[i]) * float(q[7]) + 1.0) * DT)
	return out

## Can this car get to the 44 m after the line within the next 10 s? Looks at places along its road no more than 16 m apart.
func _comes_near(o: Car, g_s: float, mid: Vector3) -> bool:
	var to := minf(g_s, o.s + (o.v + 7.0) * 9.5 + 4.0) if o.s < g_s else o.s
	var s := o.s
	while true:
		var p := o.line.at(minf(s, o.line.L))
		if (p.x - mid.x) ** 2 + (p.y - mid.y) ** 2 < 2025.0: return true
		if s >= to: return false
		s = minf(to, s + maxf(16.0, sqrt((p.x - mid.x) ** 2 + (p.y - mid.y) ** 2) - 45.0))
	return false


## Traffic also allows for the others still speeding up. Not when the learner is judged: they go by what they could see.
static func _pick_up(q: Array, t: float, me: int) -> float: return 1.3 * t if me != 0 and q[4] != 0 and q[2] > 0.5 else 0.0

func _worst(out: Dictionary, need: float, id: int) -> void:
	if need > out.need: out.need = need; out.id = id
	if need > 1.4: out.clear = false
	if need > 3.0: out.safe = false
