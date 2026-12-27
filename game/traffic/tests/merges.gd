extends Node3D
## Every place where two traffic lines run together: a car and a cyclist get there at about the same time, both ways round.
## The car must leave 1.5 m, whatever the timing. No learner, no other traffic.
## godot --path game --headless --xr-mode off res://traffic/tests/merges.tscn -- --scene=rio-9 [--trace=12]
var t: DriveTraffic
var bad := 0
var met := 0
var waits := 0
var trace := -1
var part := -1            ## --part=0, 1 or 2: a third of the places, to run three at once
var tried := 0


func _ready() -> void:
	var scene := "rio-10"
	for q in OS.get_cmdline_user_args():
		if q.begins_with("--scene="): scene = q.substr(8)
		if q.begins_with("--part="): part = int(q.substr(7))
		if q.begins_with("--trace="): trace = int(q.substr(8))
	var w: Node3D = load("res://world/world.gd").new()
	add_child(w)
	w.load_scene(scene)
	t = w.traffic
	t.set_physics_process(false)
	t.want = 0
	t.rule_breakers = false
	t.know_route(w.route_line)
	await get_tree().physics_frame
	var spots := _spots()
	var places := {}
	print(scene, ' places ', spots.size(), ' found in ms ', Time.get_ticks_msec())
	for i in spots.size():
		if i % 3 != part and part >= 0 or trace >= 0 and i != trace: continue
		tried += 10
		for role in 2:
			for lag in [-3.0, -1.5, 0.0, 1.5, 3.0]:
				var got := _run(spots[i], role, lag, i == trace)
				if got.room < 1.45 or got.stuck > 12.0:
					bad += 1
					var key := "%d %d" % [i, role]
					if not places.has(key) or places[key].room > got.room: places[key] = got
	for k in places:
		var g: Dictionary = places[k]
		print("BAD  spot %s: room %.2f, car %.1f m/s, cyclist %.1f, stuck %.0f, at x %d y %d, route %d m (%d m off), timing %.1f" % [k, g.room, g.v, g.cv, g.stuck, g.x, g.y, g.s, g.far, g.lag])
	print("%s: %d places where lines run together, %d tries, they met in %d, %d too close, %d places" % [scene, spots.size(), tried, met, bad, places.size()])
	get_tree().quit(mini(bad, 1))


## [line a, metres, line b, metres]: 25 m earlier they are still apart. Each place once for each pair of ways in.
func _spots() -> Array:
	var out: Array = []
	var seen := {}
	var grid := {}                                               # 8 m squares: [line, point]
	var use := t.lines.filter(func(l): return not l.unused)
	for i in use.size():
		for k in range(0, use[i].n, 4):
			var key := Vector2i(floori(use[i].x[k] / 8.0), floori(use[i].y[k] / 8.0))
			if not grid.has(key): grid[key] = {}
			if not grid[key].has(i): grid[key][i] = k
	for i in use.size():
		var a: DriveLine = use[i]
		var before := {}
		var s := 50.0
		while s < a.L - 40.0:
			var p := a.at(s)
			var here := {}
			for cx in range(-1, 2):
				for cy in range(-1, 2):
					var got: Dictionary = grid.get(Vector2i(floori(p.x / 8.0) + cx, floori(p.y / 8.0) + cy), {})
					for j in got:
						if j == i or here.has(j): continue
						var b: DriveLine = use[j]
						var z := b.project(p.x, p.y, b.S[got[j]], 24)
						if z.z > 0.8 or absf(b.at(z.x).z - p.z) > 1.5 or absf(angle_difference(a.dir(s), b.dir(z.x))) > 0.15: continue
						here[j] = z.x
			for j in here:
				if before.has(j) or here[j] < 50.0 or here[j] > use[j].L - 40.0: continue
				var b: DriveLine = use[j]
				var p2 := a.at(s - 25.0)
				var q2 := b.at(here[j] - 25.0)
				if Vector2(p2.x - q2.x, p2.y - q2.y).length() < 3.0: continue
				var da := roundi(a.dir(s - 25.0) / 0.5)
				var db := roundi(b.dir(here[j] - 25.0) / 0.5)
				var key := "%d %d %d %d" % [roundi(p.x / 12.0), roundi(p.y / 12.0), mini(da, db), maxi(da, db)]
				if not seen.has(key): seen[key] = 1; out.append([a, s, b, here[j]])
			before = here
			s += 3.0
	return out


func _run(q: Array, role: int, lag: float, tell: bool) -> Dictionary:
	for c in t.cars: t._drop(c)
	t.cars.clear()
	var l: DriveLine = q[0] if role == 0 else q[2]
	var to: float = q[1] if role == 0 else q[3]
	var o: DriveLine = q[2] if role == 0 else q[0]
	var too: float = q[3] if role == 0 else q[1]
	var at := l.at(to)
	t.px = at.x; t.py = at.y; t.ps = -1.0
	var took := 0.0
	var s := to - 45.0
	while s < to: took += 1.0 / clampf(l.speed(s) * 0.94, 2.0, 12.0); s += 1.0
	var c := t.put("hatchback", l, to - 45.0, minf(l.speed(to - 45.0), 11.0))
	var r := t.put("cyclist", o, maxf(4.0, too - 5.2 * maxf(0.6, took + lag)), 5.2)
	c.shy = 0.95; c.stay = true; r.stay = true; r.cruise = 5.4
	var out := {"room": 9.0, "v": 0.0, "cv": 0.0, "stuck": 0.0, "x": 0, "y": 0, "s": 0, "far": 0, "lag": lag}
	var near := false
	for k in 90 * 24:
		t._physics_process(1.0 / 90.0)
		if t.cars.size() < 2: break
		if k % 6: continue
		var rel := Vector2(c.x - r.x, c.y - r.y)
		if tell and k % 45 == 0: print("  %.1f car s%.1f v%.1f a%.1f off%.1f room%.1f %s| rider s%.1f v%.1f off%.1f room%.1f | %.1f ahead %.1f right" % [k / 90.0, c.s - to, c.v, c.a, c.off, minf(c.room, 99), "passed " if c.passed else "fixed " if c.fixed else "", r.s - too, r.v, r.off, minf(r.room, 99), rel.x * sin(r.dir) + rel.y * cos(r.dir), rel.x * cos(r.dir) - rel.y * sin(r.dir)])
		if c.s > to + 45.0 or r.s > too + 45.0 or near and rel.length() > 28.0: break
		if rel.length() > 12.0: continue
		near = true
		out.stuck = maxf(out.stuck, minf(c.stuck, 99.0) + minf(r.stuck, 99.0))
		var room := DriveTraffic.apart(Vector2(c.x, c.y), c.dir, c.hl, c.hw, Vector2(r.x, r.y), r.dir, r.hl, r.hw)
		# Beside or going past, as in drive_test.gd: waiting behind them with less than that is fine.
		var beside := absf(rel.x * sin(r.dir) + rel.y * cos(r.dir)) < c.hl + r.hl
		var passing := beside and cos(angle_difference(c.dir, r.dir)) > 0.7 and c.v > maxf(1.5, r.v + 0.5)
		if (passing or room < 0.05) and room < out.room:
			var z: Vector3 = t.route.project(c.x, c.y)
			out.room = room; out.v = c.v; out.cv = r.v; out.x = int(c.x); out.y = int(c.y); out.s = int(z.x); out.far = int(z.z)
	if near: met += 1
	return out
