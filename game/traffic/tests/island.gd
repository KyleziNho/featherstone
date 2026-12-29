extends Node3D
## A busy big roundabout with a stand-in learner who drives properly, round after round, from one approach. Everything is measured.
## --scene=vine-island --from=w-wobaston [--to=s-a449] [--minutes=10] [--park] [--density=busy] [--lanes=file] [--seed=3] [--trace=id,id] [--film=dir --every=s] [--cut] [--time]
class Stand extends AnimatableBody3D:
	var speed := 0.0
	var reverse := false
var a := {}
var w: Node3D
var t: DriveTraffic
var me := Stand.new()
var isle: RefCounted
var ways: Array = []
var way := {}
var line: DriveLine
var s := 0.0
var v := 0.0
var held := 0.0
var clear_t := 0.0
var over := false
var rounds := 0
var time := 0.0
var n := 0
var out := {"waits": [], "hits": [], "touch": {}, "hard": [], "swap": {}, "stuck": 0.0, "stuck_at": [], "conflicts": [], "gaps": [], "cars": 0, "ring": 0, "beside": 0, "braking": 0.0, "vanished": 0, "queue": 0, "through": {}}
var cost := PackedFloat32Array()
var gap_cost := PackedFloat32Array()
var shut := 0.0
var open_t := 0.0
var last := {}
var cam: Camera3D
var shot := 0
var beside := false
var where := {}


func _ready() -> void:
	for q in OS.get_cmdline_user_args(): var kv := q.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	w = load("res://world/world.gd").new()
	add_child(w); w.load_scene(a.get("scene", "vine-island"))
	t = w.traffic
	if t.islands.is_empty(): print("BAD no lane file for this map"); get_tree().quit(1); return
	isle = t.islands[0]
	for q in t.islands: if q.id == a.get("island", "vine-island"): isle = q
	ways = isle.streams.filter(func(q): return q.from == a.get("from", "w-wobaston") and (not a.has("to") or q.to == a.to))
	add_child(me); me.sync_to_physics = false; me.add_to_group("player_car")
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1.7, 1.2, 4.0); cs.shape = b; cs.position.y = 0.8; me.add_child(cs); me.collision_layer = 2
	if a.has("density"): t.set_density(a.density)
	t.rule_breakers = a.has("rules")
	t.player = me
	if a.has("film"):
		cam = Camera3D.new(); cam.far = 1500.0
		if a.get("view", "seat") == "seat": me.add_child(cam); cam.fov = 75.0; cam.position = Vector3(0.35, 1.2, 0.1); cam.rotation.y = deg_to_rad(float(a.get("look", -25)))
		else:
			add_child(cam); cam.fov = 60.0; cam.position = Vector3(isle.c.x + 6.0, w.ground_at(isle.c.x, isle.c.y) + float(a.get("high", 95)), -isle.c.y + float(a.get("back", 60)))
			cam.look_at(Vector3(isle.c.x, w.ground_at(isle.c.x, isle.c.y), -isle.c.y))
		cam.make_current()
	await get_tree().physics_frame
	_round()
	n = 1


func _round() -> void:
	rounds += 1
	way = ways[(rounds - 1) % ways.size()]
	line = way.line
	s = way.ring - 90.0 if not a.has("park") else way.ring - 2.2
	v = 9.0 if not a.has("park") else 0.0
	held = 0.0; clear_t = 0.0; over = false; beside = false; across = 0.0
	_place()
	t.know_route(line)
	t.clear_all()
	t.fill_islands()


func _place() -> void:
	var p := line.at(s)
	var d := line.dir(s)
	me.global_transform = DriveWorld.pose(p.x + cos(d) * across, p.y - sin(d) * across, p.z, d)
	me.speed = v
	t.ps = s


func _physics_process(dt: float) -> void:
	if n == 0: return
	n += 1
	time += dt
	if a.has("film") and fmod(time, float(a.get("every", 4))) < dt and time > 2.0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%03d.png" % [a.film, shot]); shot += 1
	if a.has("time"):
		t.set_physics_process(false)
		var t9 := Time.get_ticks_usec(); t._physics_process(dt)
		cost.append((Time.get_ticks_usec() - t9) / 1000.0)
	t.ps = s
	_look()
	if time > float(a.get("minutes", 10)) * 60.0: _done(); return
	var nose := s + 2.1
	var g: float = way.ring - nose
	var top := line.speed(s + v * 0.5)
	var room := 1e9
	if g > -0.2 and g < 30.0 and not over:
		var u := Time.get_ticks_usec()
		var gap := t.gap(line, way.ring, v)
		if a.has("time"): gap_cost.append((Time.get_ticks_usec() - u) / 1000.0)
		clear_t = clear_t + dt if gap.clear else 0.0
		if a.has("park"):
			if gap.clear: open_t += dt
			elif open_t > 0.0: out.gaps.append([snappedf(shut, 0.1), snappedf(open_t, 0.1)]); open_t = 0.0; shut = 0.0
			if not gap.clear: shut += dt
			v = 0.0; _place(); return
		top = minf(top, 5.0 + maxf(0.0, g) * 0.35)
		if g < 0.8 or v < 0.5 and g < 3.0:
			held += dt
			if a.has('why') and held > 12.0 and n % 90 == 0: print('WHY %.0f held %.0f lane %d>%s need %.1f by ' % [time, held, way.lane, way.to, gap.need], t.cars.filter(func(c): return c.id == gap.id).map(func(c): return [c.id, c.flow.get('from', ''), c.flow.get('to', ''), c.flow.get('lane', 0), snappedf(c.s - c.flow.get('ring', 0.0), 0.1), snappedf(c.v, 0.1), c.fixed, c.passed, c.block, int(c.x - isle.c.x), int(c.y - isle.c.y)]))
			if clear_t > 0.4: over = true; out.waits.append(snappedf(held, 0.1))
		if not over: room = g - 0.3 if clear_t < 0.4 or g > 6.0 else 1e9
		if not over and clear_t > 0.8 and g < 5.0 and v > 2.0: over = true; out.waits.append(0.0)
	for c in t.cars:
		var r := t._ahead(_me_car(), c.x, c.y, c.h, c.dir, 9.0 + v * 3.6, c.hl, c.hw)
		if r < room: room = r + 0.0
	var acc := 1.7 * (1.0 - pow(v / maxf(1.0, top), 4.0))
	if room < 1e8: acc = minf(acc, 1.7 * (1.0 - pow((1.2 + v * 0.9 + v * v / 5.0) / maxf(room, 0.2), 2.0)))
	v = maxf(0.0, v + clampf(acc, -6.0, 1.7) * dt)
	if a.has("cut") and not t._beside_me.is_empty():      # wrong on purpose: across into the other lane while leaving
		var o: DriveLine = t._beside_me.keys()[0]
		var z := o.project(line.at(way.out + 10.0).x, line.at(way.out + 10.0).y)
		across = -signf(z.y) * 3.4 * smoothstep(way.out - 12.0, way.out + 10.0, s) * (1.0 - smoothstep(way.out + 40.0, way.out + 70.0, s))
	s += v * dt
	_place()
	if s > way.out + 110.0: _round()


var across := 0.0             ## metres to the right of the learner's line
var _mine: DriveTraffic.Car
func _me_car() -> DriveTraffic.Car:
	if _mine == null: _mine = DriveTraffic.Car.new(); _mine.hl = 2.1; _mine.hw = 0.87
	_mine.line = line; _mine.s = s; _mine.v = v
	return _mine


func _look() -> void:
	out.cars = maxi(out.cars, t.cars.size())
	var ring := 0
	var queue := 0
	for c in t.cars:
		var d := Vector2(c.x, c.y).distance_to(isle.c)
		if d < isle.r: ring += 1
		var was: Dictionary = last.get(c.id, {})
		if d < isle.r - 1.0 and was and was.line == c.line and absf(c.off) > 0.5: out.swap[c.id] = [snappedf(time, 0.1), snappedf(c.off, 0.1)]
		if d < isle.r + 1.0 and was and was.line != c.line: out.swap[c.id] = [snappedf(time, 0.1), "line", was.flow, c.flow.get("to", "-") + str(c.flow.get("lane", "")), int(c.s), int(c.x - isle.c.x), int(c.y - isle.c.y), t.lines.find(was.line), snappedf(c.off, 0.1), c.line == line]
		if a.has("where") and n % 900 == 0 and c.flow: var k: String = "%s %s" % [c.flow.from.left(1) + ">" + c.flow.to.left(1), "in" if c.s < c.flow.ring else "ring" if c.s < c.flow.out else "out"]; where[k] = where.get(k, 0) + 1
		if d < isle.r and was and was.d >= isle.r and c.flow: out.through[c.flow.from] = out.through.get(c.flow.from, 0) + 1
		if c.fixed and c.v < 0.5: queue += 1
		if c.stuck > out.stuck: out.stuck = snappedf(c.stuck, 0.1); out.stuck_at = [snappedf(time, 0.1), c.id, int(c.x - isle.c.x), int(c.y - isle.c.y)]
		if c.a < -4.5 and was and was.a >= -4.5 and c.v > 1.5 and out.hard.size() < 400: out.hard.append([snappedf(time, 0.1), c.id, c.block, snappedf(c.v, 0.1), int(d)] + ([c.get_meta('w'), snappedf(c.room, 0.1), snappedf(c.get_meta('l'), 0.1), c.kind, int(c.s - c.flow.get('ring', 0.0))] if c.has_meta('w') else []))
		if c.for_player > out.braking: out.braking = snappedf(c.for_player, 0.1)
		last[c.id] = {"flow": c.flow.get("to", "-") + str(c.flow.get("lane", "")), "line": c.line, "a": c.a, "d": d}
		if n % 5 == 0:
			for o in t.cars:
				if o.id <= c.id or absf(o.x - c.x) > 10.0 or absf(o.y - c.y) > 10.0 or absf(o.h - c.h) > 2.5: continue
				var z := DriveTraffic.apart(Vector2(c.x, c.y), c.dir, c.hl, c.hw, Vector2(o.x, o.y), o.dir, o.hl, o.hw)
				if z < 0.0 and not out.touch.has("%d-%d" % [c.id, o.id]): out.touch["%d-%d" % [c.id, o.id]] = [snappedf(time, 0.1), snappedf(z, 0.01), snappedf(c.v, 0.1), snappedf(o.v, 0.1), int(d), c.flow.get("to", "") + str(c.flow.get("lane", "")), o.flow.get("to", "") + str(o.flow.get("lane", ""))]
		var e := t.apart(Vector2(c.x, c.y), c.dir, c.hl, c.hw, Vector2(me.global_position.x, -me.global_position.z), line.dir(s), 2.1, 0.87)
		if e < 0.0 and (out.hits.is_empty() or out.hits[-1][1] != c.id): out.hits.append([snappedf(time, 0.1), c.id, snappedf(e, 0.01), snappedf(v, 0.1), snappedf(c.v, 0.1), int(s - way.ring)])
		if e < 3.0 and e > 0.3 and s > way.out - 14.0 and s < way.out + 25.0 and not beside and cos(angle_difference(c.dir, line.dir(s))) > 0.9:
			var f := Vector2(sin(c.dir), cos(c.dir)); var r := Vector2(me.global_position.x - c.x, -me.global_position.z - c.y)
			if absf(r.dot(f)) < 4.0: beside = true; out.beside += 1
		if a.has("trace") and str(c.id) in a.trace.split(",") and n % 45 == 0: print("T %.1f id%d %s%s s%.0f/%.0f v%.1f a%.1f room%.1f block%d fixed%s waits%d held%.0f stuck%.0f off%.1f | me s%.0f v%.1f" % [time, c.id, c.flow.get("to", "-"), c.flow.get("lane", ""), c.s, c.flow.get("ring", 0), c.v, c.a, minf(99, c.room), c.block, c.fixed, c.waits, c.held, c.stuck, c.off, s - way.ring, v])
	out.ring = maxi(out.ring, ring)
	out.queue = maxi(out.queue, queue)
	for q in t.conflicts: out.conflicts.append([snappedf(time, 0.1), q.kind, q.by, q.decel, int(s - way.ring)])
	t.conflicts.clear()
	out.vanished += t.vanished.size(); t.vanished.clear()


static func _share(x: Array, k: float) -> float:
	if x.is_empty(): return -1.0
	var y := x.duplicate(); y.sort()
	return snappedf(y[mini(y.size() - 1, int(y.size() * k))], 0.01)


func _done() -> void:
	n = 0
	if 'prof' in t: print('PROF ', t.prof.keys().map(func(k): return [k, snappedf(t.prof[k] / 1000.0 / cost.size(), 0.001)]))
	out.rounds = rounds
	print("WAITS ", out.waits, " level with the learner ", t.buddies)
	if a.has("where"): print("PROF ", where)
	out.kept = {"wait_mid": _share(out.waits, 0.5), "wait_90": _share(out.waits, 0.9), "wait_max": out.waits.max() if out.waits else -1.0}
	if a.has("park"):
		var shuts: Array = out.gaps.map(func(q): return q[0]); var opens: Array = out.gaps.filter(func(q): return q[1] > 0.4).map(func(q): return q[1])
		# A careful learner needs it to stay clear for 0.7 s before going.
		var waits: Array = []; var k := 0.0
		for q in out.gaps: k += q[0]; if q[1] >= 0.7: waits.append(snappedf(k, 0.1)); k = 0.0
		out.kept = {"n": waits.size(), "wait_mid": _share(waits, 0.5), "wait_90": _share(waits, 0.9), "wait_max": waits.max() if waits else -1, "open_mid": _share(opens, 0.5), "open_90": _share(opens, 0.9)}
		out.gaps = out.gaps.size()
	if cost.size(): out.ms = [_share(Array(cost), 0.5), _share(Array(cost), 0.99), _share(Array(cost), 1.0)]
	if gap_cost.size(): out.gap_ms = [_share(Array(gap_cost), 0.5), _share(Array(gap_cost), 0.99)]
	var bad: bool = out.hits.size() + out.touch.size() + out.swap.size() > 0 or out.stuck > 10.0 or out.conflicts.size() > 0 or out.braking > 2.6 or out.vanished > 0
	print("ISLAND ", "BAD " if bad else "ok ", a.get("scene", "vine-island"), " ", a.get("from", "w-wobaston"), " ", JSON.stringify(out))
	get_tree().quit(1 if bad else 0)
