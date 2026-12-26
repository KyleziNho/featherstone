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
	var held := 0.0           ## how long it has waited at a line
	var fixed := false        ## stopped behind a line or a red light, so it will not move into us
	var for_player := 0.0     ## braking caused by the learner
	var shy := 0.0
	var hl := 2.04            ## half length and half width of this vehicle
	var hw := 0.88
	var look: Node3D
	var stuck := 0.0          ## stopped nose to nose with someone, not at a line or a light

var world: Node
var lines: Array[DriveLine] = []
var cars: Array[Car] = []
var want := 14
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
var _narrow := 0.0           ## how long the learner has been out on the other side
var _cells := {}
var _pool: Array = []         ## ready-made cars, so nothing is built while driving
var _tick := 0
var _id := 0
var _rng := RandomNumberGenerator.new()
var _told := {}


func setup(w: Node) -> void:
	world = w
	_rng.seed = 7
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
	_side_roads_give_way(d)
	for i in lines.size():
		var l := lines[i]
		if _turns_back(l): continue
		var s := 12.0
		while s < l.L - 260.0:
			var p := l.at(s)
			var k := Vector2i(floori(p.x / 120.0), floori(p.y / 120.0))
			if not _cells.has(k): _cells[k] = []
			_cells[k].append([i, s])
			s += 30.0
	_parked(d)
	if not lines.is_empty():
		for i in want + 2: _pool.append(_make(i))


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
	var kind: String = ["hatchback", "saloon", "hatchback", "suv", "van", "hatchback", "saloon", "bus"][i % 8]
	var n := _body(kind, COLOURS[i % COLOURS.size()])
	add_child(n)
	n.global_position = Vector3(0, -60, 0)
	n.visible = false
	return {"node": n, "kind": kind}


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
		n.global_transform = DriveWorld.pose(q.x, q.y, q.h, q.dir)


static func size_of(kind: String) -> Vector2:   ## half length, half width: the same numbers for looks, following, gaps and crashes
	var i: Array = ArtVehicle.INFO.get(kind, ArtVehicle.INFO.hatchback)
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
	box.size = Vector3(z.y * 2.0, float(ArtVehicle.INFO[kind][2]) - 0.25, z.x * 2.0)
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
	_told.clear()


## Fill the roads round the learner. first = also close by, because nobody saw them arrive.
func _spawn(first: bool) -> void:
	var f := Vector2(sin(pdir), cos(pdir))
	var c := Vector2(px, py) + f * (110.0 if first else 150.0)
	var bag: Array = []
	for i in range(-2, 3):
		for j in range(-2, 3): bag.append_array(_cells.get(Vector2i(floori(c.x / 120.0) + i, floori(c.y / 120.0) + j), []))
	if bag.is_empty() or _pool.is_empty(): return
	for tries in 6:
		var q: Array = bag[_rng.randi() % bag.size()]
		var l: DriveLine = lines[q[0]]
		var p := l.at(q[1])
		var to := Vector2(p.x - px, p.y - py)
		var d := to.length()
		var ahead := to.dot(f) > 0.0
		if d > 370.0 or d < (55.0 if first else 190.0 if ahead else 90.0): continue
		if cars.any(func(o): return absf(o.x - p.x) < 22.0 and absf(o.y - p.y) < 22.0): continue
		if l.gives.any(func(g): return g.s > q[1] - 6.0 and g.s < q[1] + 30.0): continue
		var n := Car.new()
		_id += 1
		n.id = _id
		n.line = l
		n.s = q[1]
		n.v = l.speed(n.s) * 0.9
		while n.give < l.gives.size() and l.gives[n.give].s < n.s + n.hl: n.give += 1
		n.shy = _rng.randf_range(0.88, 1.0)
		var pick := _rng.randi() % _pool.size()
		if _pool[pick].kind == "bus" and not _gentle(l, q[1]): continue   # no bus on a tight little road
		var got: Dictionary = _pool.pop_at(pick)
		n.node = got.node
		n.look = got.node.get_node("Look")
		var z := size_of(got.kind)
		n.hl = z.x; n.hw = z.y
		n.node.visible = true
		n.node.set_meta("car_id", n.id)
		_pose(n)
		n.node.reset_physics_interpolation()
		cars.append(n)
		return


func _gentle(l: DriveLine, s: float) -> bool:
	for i in range(l.idx(s), l.n, 3):
		if l.v[i] < 4.6: return false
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
		_narrow = _narrow + dt if world.track and world.track.wrong_side > 0.4 else 0.0
	if lines.is_empty(): return
	if cars.size() < want and (_tick < 60 or _tick % 20 == 0): _spawn(_tick < 60)
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if (c.id + _tick) % 6 == 0: _think(c)
		c.v = maxf(0.0, c.v + c.a * dt)
		c.s += c.v * dt
		c.off = move_toward(c.off, c.goal, c.v * 0.16 * dt)
		if (c.s > c.line.L - 6.0 and not _carry_on(c)) or Vector2(c.x - px, c.y - py).length() > 420.0 or c.stuck > 25.0:
			_drop(c)
			cars.remove_at(i)
			continue
		_pose(c)
		if absf(c.x - px) < 60.0 and absf(c.y - py) < 60.0: c.look.roll(c.v * dt, clampf(atan(2.6 * angle_difference(c.dir, c.line.dir(minf(c.line.L, c.s + 2.6))) / 2.6), -0.6, 0.6))
		if (_tick + c.id) % 6 == 0: _lamps(c)


## At the end of its line a car joins another one that runs through the same place.
func _carry_on(c: Car) -> bool:
	for q in _cells.get(Vector2i(floori(c.x / 120.0), floori(c.y / 120.0)), []):
		var l: DriveLine = lines[q[0]]
		if l == c.line: continue
		var p := l.project(c.x, c.y, q[1], 34)
		if p.z < 0.8 and absf(angle_difference(l.dir(p.x), c.dir)) < 0.15 and p.x < l.L - 60.0:
			c.line = l; c.s = p.x; c.give = 0; c.passed = false
			while c.give < l.gives.size() and l.gives[c.give].s < c.s + c.hl: c.give += 1
			return true
	return false


func _lamps(c: Car) -> void:
	c.ind = 0
	for w in c.line.winks:
		if c.s > w[0] and c.s < w[1]: c.ind = int(w[2])
	c.look.set_indicator(c.ind)
	c.look.set_brake(c.a < -0.7 or c.v < 0.1)


func _think(c: Car) -> void:
	var nose := c.s + c.hl
	var top := maxf(1.0, c.line.speed(c.s + c.v * 0.4) * c.shy)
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
		if st == "green" or (st == "amber" and c.v * c.v / 5.0 > g): continue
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
		elif c.passed and d > 0.2 and c.v * c.v / 7.0 < d and not gap(c.line, g.s, c.v, c.id, c.s).safe:
			c.passed = false       # changed its mind while it still can
			stop_at.call(g.s)
			c.fixed = true
		elif d < 40.0 and not c.passed:
			if d < (12.0 if g.kind == "ring" else 7.0):
				var ok: Dictionary = gap(c.line, g.s, c.v, c.id, c.s)
				if ok.clear or (c.held > 9.0 and ok.safe): c.passed = true
				else: c.held += 6.0 / Engine.physics_ticks_per_second
			if not c.passed:
				stop_at.call(g.s)
				c.fixed = true
	if hold[0] < room: room = maxf(0.0, hold[0]); lead = 0.0
	# everyone in the way
	var reach := 9.0 + c.v * 3.6
	var player_room := 1e9
	for o in cars:
		if o == c or absf(o.x - c.x) > reach or absf(o.y - c.y) > reach or absf(o.h - c.h) > 2.5 + reach * 0.13: continue   # room for hills
		# Two cars each waiting for the other: the older one squeezes past.
		var r := _ahead(c, o.x, o.y, o.h, o.dir, reach, o.hl, o.hw, 0.55 if c.stuck > 2.5 and o.v < 0.1 and (c.id < o.id or c.stuck > 6.0) and absf(angle_difference(o.dir, c.dir)) > 0.12 else 1.0)
		if r < room: room = r; lead = maxf(0.0, o.v * cos(angle_difference(o.dir, c.dir)))
	c.goal = _round_learner(c)
	if player and absf(px - c.x) < reach and absf(py - c.y) < reach:
		player_room = _ahead(c, px, py, player.global_position.y, pdir, reach, Feel.HALF_LENGTH, Feel.HALF_WIDTH, 0.55 if c.stuck > 4.0 and absf(pv) < 0.1 and absf(angle_difference(pdir, c.dir)) > 0.12 else 1.0, maxf(c.goal, c.off))
		if player_room < room: room = player_room; lead = maxf(0.0, pv * cos(angle_difference(pdir, c.dir)))
	# Meeting the learner beside parked cars: they have the easier choice, so hold back.
	var meet := _meeting(c)
	if meet < room: room = meet; lead = 0.0
	var jam := player_room < 5.0 and absf(pv) < 0.1 and cos(angle_difference(pdir, c.dir)) < -0.5      # nose to nose, even if a line is near
	c.stuck = c.stuck + 6.0 / Engine.physics_ticks_per_second if c.v < 0.1 and (jam or not c.fixed) and room < 5.0 else maxf(0.0, c.stuck - 0.02)
	# Intelligent Driver Model, comfortable values
	var free := 1.0 - pow(c.v / top, 4.0)
	var a := 1.6 * free
	if room < 1e8:
		var gap_want := 2.0 + maxf(0.0, c.v * 1.3 + c.v * (c.v - lead) / (2.0 * sqrt(1.6 * 2.0)))
		a = 1.6 * (free - pow(gap_want / maxf(room, 0.3), 2.0))
		if room < 0.8: a = minf(a, -3.0)
	c.a = clampf(a, -8.0, 1.8)
	if c.v > top: c.a = maxf(c.a, -2.2) if room > 60.0 else c.a
	# Nobody rolls over a give-way line they have not been cleared to cross.
	if c.give < c.line.gives.size() and not c.passed and c.fixed:
		var left: float = float(c.line.gives[c.give].s) - nose
		if left > -1.5 and left < 6.0: c.a = clampf(minf(c.a, -c.v * c.v / (2.0 * maxf(left - 0.2, 0.3))), -8.0, 1.8)
	# What they really had to do because of the learner, not the cautious value the model uses.
	var must := (maxf(0.0, c.v - lead) ** 2) / (2.0 * maxf(player_room - 1.0, 0.2)) if player_room <= room and player_room < 1e8 else 0.0
	c.for_player = must if c.a < -0.4 else 0.0
	if c.for_player > 2.6: _blame(c, player_room)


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


## Distance to a car body lying across our path (1e9 = not in the way).
func _ahead(c: Car, ox: float, oy: float, oh: float, od: float, reach: float, ohl: float, ohw: float, squeeze := 1.0, off := 0.0) -> float:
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
			x += cos(ld) * off; y -= sin(ld) * off
		if absf(x) < far and absf(y) < far and absf(c.line.h[i] - oh) < 2.5:
			for k in n:
				var dx := x - sx * (k - mid)
				var dy := y - sy * (k - mid)
				if dx * dx + dy * dy < near: return maxf(0.0, s - c.s - c.hl - 0.75)
		s += 1.6
	return 1e9


func _meeting(c: Car) -> float:
	if route == null or ps < 0.0: return 1e9
	for q in world.data.get("parked", []):
		if absf(q.x - c.x) > 60.0 or absf(q.y - c.y) > 60.0: continue
		if cos(angle_difference(q.dir, c.dir)) > -0.7: continue
		var me := c.line.project(q.x, q.y, c.s + 25.0, 60)
		if me.z > 6.5: continue
		var mine := me.x - 20.0 - (c.s + c.hl)     # where to wait: clear of the learner swinging back in
		if mine < -5.0 or mine > 45.0 or (c.v > 1.0 and c.v * c.v / 7.0 > mine + 5.0): continue
		var theirs: float = float(q.get("s", 1e9)) - 15.0 - (ps + NOSE)
		var inside := theirs < 0.0 and theirs > -38.0
		# Would the learner get there before we are through and out of the way?
		if inside or (theirs > 0.0 and theirs < 90.0 and pv > 0.8 and theirs / maxf(pv, 1.0) < (mine + 42.0) / maxf(c.v, 4.0) + 1.0): return maxf(0.0, mine + 0.6)
	return 1e9


## A parked car on our side is next to the learner, or just ahead of them.
func _beside_parked() -> bool:
	if ps < 0.0: return false
	return world.data.get("parked", []).any(func(q): return absf(float(q.get("s", 1e9)) - ps) < 20.0)


func _blame(c: Car, room: float) -> void:
	if _told.get(c.id, -99.0) > clock - 6.0: return
	_told[c.id] = clock
	var fresh: bool = not last_entry.is_empty() and clock - last_entry.t < 7.0
	var by := "other"
	var kind := "lane"
	if cos(angle_difference(pdir, c.dir)) > 0.8 and not (fresh and not last_entry.safe):
		kind = "behind"     # they were following: up to them to keep back
		if world.track and world.track.sideways > 1.4: kind = "lane"; by = "player"
	elif cos(angle_difference(pdir, c.dir)) < -0.7 and _beside_parked() and (last_entry.is_empty() or ps + NOSE - float(last_entry.s) > 8.0):
		# Head on beside parked cars. Ours if we went out into their side while they could be seen coming.
		kind = "meeting"
		by = "player" if world.track and world.track.wrong_side > 0.4 and Vector2(c.x - px, c.y - py).length() + c.v * _narrow < 70.0 else "other"
	elif fresh:
		kind = "crossing" if last_entry.kind == "oncoming" else "emerge"
		by = "other" if last_entry.safe else "player"
	elif cos(angle_difference(pdir, c.dir)) < -0.3:
		kind = "meeting"
		by = "player" if world.track and world.track.wrong_side > 0.4 else "other"
	elif world.track and world.track.sideways > 1.4:
		by = "player"
	conflicts.append({"id": c.id, "kind": kind, "by": by, "decel": snappedf(c.for_player, 0.1), "swerve": false, "hit": room <= 0.05, "v": snappedf(c.v, 0.1), "room": snappedf(room, 0.1), "turn": roundi(rad_to_deg(angle_difference(pdir, c.dir))), "mine": snappedf(pv, 0.1)})


## Is it safe to go now?  line/s_line: the path and the line on it.  v0: speed now.  me: car id, 0 = the learner.
## Returns {clear, safe, need, id}. clear = nobody has to slow for you. safe = nobody has to brake hard or swerve.
func gap(line: DriveLine, s_line: float, v0: float, me := 0, start_from := -1.0) -> Dictionary:
	var out := {"clear": true, "safe": true, "need": 0.0, "id": 0, "near": 0}
	var s0 := start_from if start_from >= 0.0 else s_line - NOSE
	var here := line.at(s_line)
	var mhl: float = Feel.HALF_LENGTH
	var mhw: float = Feel.HALF_WIDTH
	for o in cars:
		if o.id == me: mhl = o.hl; mhw = o.hw
	if start_from < 0.0: s0 = s_line - mhl
	var list: Array = []
	for o in cars:
		if o.id == me or absf(o.x - here.x) > 95.0 or absf(o.y - here.y) > 95.0 or absf(o.h - here.z) > 14.0: continue
		var g_s: float = 1e9
		if o.fixed and not o.passed:
			if o.v < 0.5: g_s = o.s + 0.3
			else: g_s = o.s + 40.0 if o.give >= o.line.gives.size() else float(o.line.gives[o.give].s) - o.hl
		elif o.give < o.line.gives.size() and not o.passed: g_s = float(o.line.gives[o.give].s) - o.hl
		list.append([o.line, o.s, o.v, g_s, o.id, o.hl, o.hw])
	if me != 0 and player and route and ps >= 0.0 and absf(px - here.x) < 95.0 and absf(py - here.y) < 95.0:
		# A learner still behind their own line will wait for us, unless they are already rolling over it.
		var hold := 1e9
		for g in route.gives:
			if g.s > ps + NOSE - 0.5: hold = g.s - NOSE; break
		# If they are rolling up to it, assume they may go: the learner gets the benefit of the doubt.
		if pv > 1.2 and hold - ps < 16.0: hold = 1e9
		list.append([route, ps, pv, hold, 0, Feel.HALF_LENGTH, Feel.HALF_WIDTH])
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
			var ov: float = minf(q[2], ol.speed(os[i]) + 1.0) if os[i] < q[3] else 0.0
			var same := cos(angle_difference(od, d))
			out.near += 1
			var past := s + mhl > s_line + 0.6      # our nose is over the line
			if not past: continue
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
					if al < mhl + ex + 0.3 and la < mhw + ey + 0.25: _worst(out, 9.0 if lag == 0.0 else 2.0 if absf(lag) < 0.8 else 1.7, q[4])
		if not out.safe: return out
		t += DT
		v = minf(v + (0.0 if t < 0.5 else 1.7) * DT, maxf(3.0, line.speed(s)))
		s += v * DT
		for i in list.size():
			var q: Array = list[i]
			if os[i] < q[3]: os[i] = minf(q[3], os[i] + minf(q[2] if q[2] > 0.5 or q[3] < 1e8 else 0.0, q[0].speed(os[i]) + 1.0) * DT)
	return out

func _worst(out: Dictionary, need: float, id: int) -> void:
	if need > out.need: out.need = need; out.id = id
	if need > 1.4: out.clear = false
	if need > 3.0: out.safe = false
