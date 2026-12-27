extends Node3D
## Headless check of the living world: a stand-in learner drives the route by the rules, and everything is measured.
## -- --scene=rio-10 --from=0 --to=12000 [--mode=good|rude|wrong] [--speed=8] [--out=file.json] [--film=dir --every=s]
class Stand extends AnimatableBody3D:
	var speed := 0.0
	var reverse := false
var w: Node3D
var me := Stand.new()
var a := {}
var s := 0.0
var v := 0.0
var line: DriveLine
var stat := {"t": 0.0, "hits": [], "conflicts": [], "waits": [], "worst_ms": 0.0, "reds": 0, "clear_then_blame": 0, "peds": 0, "left": 0, "back": 0, "said": [], "frame_us": 0.0, "others": {"red": 0, "ran": [], "gave": 0, "stopped": 0, "touch": {}, "stuck": 0.0}, "meets": []}
var seen := {}
var held := 0.0
var give := 0
var last_hit := -9.0
var n := 0
var cam: Camera3D
var shot := 0
var ped_seen := {}
var wrong_at := -1.0
var was_clear := false
var pause := 0
var cost := PackedFloat32Array()
var out_to := 0.0       ## moving right to pass a cyclist: wanted, and now
var out := 0.0
var tcost := PackedFloat32Array()
var slow := 0.0
var cost2 := PackedFloat32Array()

func _ready() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	w = load("res://world/world.gd").new()
	add_child(w)
	var t0 := Time.get_ticks_msec()
	w.load_scene(a.get("scene", "rio-10"))
	print("load ms ", Time.get_ticks_msec() - t0)
	add_child(me)
	me.sync_to_physics = false
	me.add_to_group("player_car")
	line = w.route_line
	s = maxf(6.0, float(a.get("from", 0)))
	me.global_transform = w.spawn_at(s)
	await get_tree().physics_frame
	w.traffic.player = me
	w.traffic.rule_breakers = not a.has("polite")
	if a.has("density"): w.traffic.set_density(a.density)
	if a.has("often"): w.traffic.rule_every = Vector2(3, 8); w.traffic._rule_t = 4.0
	if a.has("bikes"): w.traffic.bikes = int(a.bikes)
	if a.has("rule"): w.traffic.only_rule = a.rule; w.traffic.rule_every = Vector2(5, 10); w.traffic._rule_t = 5.0
	w.car_moved(s)
	while give < line.gives.size() and line.gives[give].s < s + 2.1: give += 1
	w.track.left_route.connect(func(): stat.left += 1)
	w.track.rejoined.connect(func(): stat.back += 1; stat.said.append("rejoined at %d" % int(w.track.s)))
	w.track.direction.connect(func(x): stat.said.append(x))
	if a.has("film"):
		cam = Camera3D.new()
		cam.fov = 75.0; cam.far = 1500.0
		me.add_child(cam)
		cam.position = Vector3(0.35, 1.2, 0.1)
		cam.make_current()
	n = 1

func _physics_process(dt: float) -> void:
	if n == 0 or line == null or not w.track: return
	n += 1
	stat.t += dt
	if s > stat.get("mark_at", s): stat.get_or_add("mark", []).append([int(s), int(stat.t)])
	if s > stat.get("mark_at", 0.0): stat.mark_at = s + 500.0
	if a.has("time"):                     # what the traffic itself costs
		w.traffic.set_physics_process(false)
		var t9 := Time.get_ticks_usec()
		w.traffic._physics_process(dt)
		if n > 90: tcost.append((Time.get_ticks_usec() - t9) / 1000.0)
	if a.has("log") and fmod(stat.t, float(a.log)) < dt and s > float(a.get("log_from", 0)): print("LOG ", _who())
	var t: DriveTraffic = w.traffic
	if a.has("draw") and n > 90 and n % 45 == 0: stat.get_or_add("draw", []).append([Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	var t1 := Time.get_ticks_usec()
	var f: Dictionary = w.coach_frame(me)
	stat.frame_us = maxf(stat.frame_us, Time.get_ticks_usec() - t1) if n > 90 else 0.0
	if n > 90: cost.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0); cost2.append((Time.get_ticks_usec() - t1) / 1000.0)
	if n > 90: stat.worst_ms = maxf(stat.worst_ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if a.has("watch") and n % 6 == 0:                # everything about these cars: --watch=12,30
		for c in t.cars: if str(c.id) in a.watch.split(","): print("WATCH %.1f me %.0f %s%d s%.1f v%.1f a%.1f off%.1f goal%.1f room%.1f %s%s%s x%.1f y%.1f dir%.0f line%d/%d F%d stuck%.0f meet%s rule%s gives%s stops%s joins%s" % [t.clock, s, c.kind, c.id, c.s, c.v, c.a, c.off, c.goal, minf(c.room, 999), "fixed " if c.fixed else "", "passed " if c.passed else "", "back " if c.back else "", c.x, c.y, rad_to_deg(c.dir), t.lines.find(c.line), c.line.L, c.facing, c.stuck, c.meet.get("hold", 0) if c.meet else "", c.breaking, c.line.gives.filter(func(g): return absf(g.s - c.s) < 40.0).map(func(g): return [snappedf(g.s - c.s - c.hl, 0.1), g.kind]), c.line.stops.filter(func(g): return absf(g.s - c.s) < 60.0).map(func(g): return [snappedf(g.s - c.s - c.hl, 0.1), w.signal_state(g.id)]), c.line.joins.filter(func(g): return absf(g - c.s) < 25.0).map(func(g): return int(g - c.s))])
	var mode: String = a.get("mode", "good")
	var way: DriveLine = line
	if mode == "wrong" and w.track.off_route and w.track.way_back:
		if way != w.track.way_back: way = w.track.way_back; s = w.track.back_s
	elif mode == "wrong" and w.track.s >= 0.0: s = w.track.s
	if pause > 0:
		pause -= 1
		me.speed = 3.0
		return
	var top := way.speed(s + v * 0.5)
	var room := 1e9
	var nose := s + 2.1
	if way == line:
		for q in line.stops:
			var g: float = q.s - nose
			if g > -0.5 and g < 60.0 and w.signal_state(q.id) != "green" and not (w.signal_state(q.id) == "amber" and v * v / 5.0 > g): room = minf(room, g)
			if g <= 0.0 and g > -v * dt and w.signal_state(q.id) == "red": stat.reds += 1
		for q in w.people.list:
			var g: float = q.line - nose      # a zebra, or someone crossing the side road we turn into (rule H2)
			if q.state in ["waiting", "crossing"] and not ped_seen.has(q.e.id): ped_seen[q.e.id] = 1; stat.peds += 1
			if g > -0.5 and g < 40.0 and q.state in ["waiting", "crossing"] and q.e.get("type", "side") != "signal": room = minf(room, g)
		if give < line.gives.size():
			var g: float = line.gives[give].s - nose
			if g < 0.0:
				if was_clear and not t.last_entry.is_empty() and not t.last_entry.safe: stat.clear_then_blame += 1
				if held > 0.5: stat.waits.append([int(line.gives[give].s), line.gives[give].kind, snappedf(held, 0.1)])
				give += 1; held = 0.0
			elif g < 25.0 and mode != "rude":
				was_clear = f.has("gap") and f.gap.clear
				if not was_clear and (g > 0.6 or v < 0.5):
					room = minf(room, g - 0.3)
					if v < 0.3: held += dt
	if way == line and mode == "good": room = minf(room, t.meet_room(line, s, v)) # wait behind parked cars for anyone coming
	for c in t.cars: # do the other cars keep to the lights and give-way lines?
		var was: Dictionary = seen.get(c.id, {"s": c.s, "line": c.line})
		if was.line == c.line and c.s > was.s:
			for q in c.line.stops:
				if q.s > was.s + c.hl and q.s <= c.s + c.hl:
					var st: String = w.signal_state(q.id)
					if st == "red": stat.others.red += 1; stat.others.ran.append([int(s), c.id, snappedf(c.v, 0.1), c.breaking])
			for q in c.line.gives:
				if q.s > was.s + c.hl and q.s <= c.s + c.hl: stat.others.gave += 1
		for o in t.cars: # and never drive through each other
			if o.id > c.id and absf(o.x - c.x) < 9.0 and absf(o.y - c.y) < 9.0 and absf(o.h - c.h) < 2.5 and n % 9 == 0:
				var z := _apart(Vector2(c.x, c.y), c.dir, c.hl, c.hw, Vector2(o.x, o.y), o.dir, o.hl, o.hw)
				if z < -0.05 and not stat.others.touch.has("%d-%d" % [c.id, o.id]): stat.others.touch["%d-%d" % [c.id, o.id]] = [int(s), snappedf(z, 0.01), int(c.x), int(c.y), snappedf(c.v, 0.1), snappedf(o.v, 0.1), int(rad_to_deg(angle_difference(c.dir, o.dir))), "%s%d-%s%d" % [c.kind, c.id, o.kind, o.id]]
		if c.stuck > stat.others.stuck: stat.others.stuck = snappedf(c.stuck, 0.1); stat.others.stuck_at = [int(c.x), int(c.y), c.id, c.facing]
		if c.v < 0.2 and was.get("v", 1.0) >= 0.2: stat.others.stopped += 1
		seen[c.id] = {"s": c.s, "line": c.line, "v": c.v}
	out_to = t.pass_rider(line, s, v, Feel.HALF_LENGTH, Feel.HALF_WIDTH, out_to, 0) if way == line and mode == "good" else 0.0
	out = move_toward(out, out_to, v * 0.16 * dt)
	for c in t.cars: # follow anything in our way
		var off_way := absf(c.x - t.px) + absf(c.y - t.py)
		if off_way > 40.0 + v * v / 4.0: continue
		for k in range(2, maxi(14, int(v * v / 8.0) + 6)):      # further when faster: 20 m/s needs 80 m
			var p := way.at(s + 1.5 + k * 1.6)
			var side := minf(out, out_to) if c.kind == "cycle" else maxf(out, out_to)
			if side > 0.0: p.x += cos(way.dir(s + 1.5 + k * 1.6)) * side; p.y -= sin(way.dir(s + 1.5 + k * 1.6)) * side
			var wide: float = 0.6 if c.kind == "cycle" and t._on_pavement(c) else 1.45 if c.kind == "cycle" and mode == "good" and cos(angle_difference(c.dir, t.pdir)) > 0.6 else 0.0
			if mode == "good" and c.kind != "cycle" and c.v > 0.3 and c.breaking == "pulls_out" and cos(angle_difference(c.dir, t.pdir)) > -0.5: wide = 1.5        # sees it coming out, not only when it is in the lane
			if absf(c.x - p.x) > c.hl + 2.0 + wide or absf(c.y - p.y) > c.hl + 2.0 + wide: continue
			for m in [-1.0, -0.5, 0.0, 0.5, 1.0].map(func(z): return z * (c.hl - 0.7)):
				if Vector2(c.x + sin(c.dir) * m - p.x, c.y + cos(c.dir) * m - p.y).length() < c.hw + 0.92 + wide and (mode != "rude" or cos(angle_difference(c.dir, t.pdir)) > 0.8): room = minf(room, k * 1.6 - 3.0 + (c.v * c.v / 7.0 if cos(angle_difference(c.dir, t.pdir)) > 0.5 else 0.0))
	room = minf(room, _hook())
	var vt := minf(top, sqrt(maxf(0.0, 2.0 * 1.8 * (room - 0.5)))) if room < 1e8 else top
	var v_was := v
	v = move_toward(v, vt, (1.7 if vt > v else 5.0) * dt)
	if t._breaker and t._breaker.breaking: # how hard did it make us brake, over half a second?
		slow = lerpf(slow, (v_was - v) / dt, dt * 2.0)
		var hard: Dictionary = stat.get_or_add("hard", {})
		if slow > hard.get(t._breaker.breaking, 0.0): hard[t._breaker.breaking] = snappedf(slow, 0.1)
	else: slow = 0.0
	s += v * dt
	me.speed = v
	var p := way.at(s)
	var off := _side() + out
	me.global_transform = DriveWorld.pose(p.x + cos(way.dir(s)) * off, p.y - sin(way.dir(s)) * off, p.z, way.dir(s) + _yaw())
	if mode == "wrong" and way == line and wrong_at < 0.0 and s > float(a.get("wrong_at", 1e9)):
		# take a different road: teleport onto a side road heading away
		var e: Dictionary = {}
		for q in w.data.graph.edges:
			if e.is_empty() and float(q.L) > 60.0 and Vector2(q.pts[0][0] - p.x, q.pts[0][1] - p.y).length() < 60.0 and line.project(q.pts[-1][0], q.pts[-1][1], s, 200).z > 40.0: e = q
		if not e.is_empty():
			wrong_at = s
			var l := RouteTrack._lane_line(e.pts.map(func(z): return Vector3(z[0], z[1], z[2])), e.pts.map(func(_z): return float(e.off)))
			var o := l.at(25.0)
			me.global_transform = DriveWorld.pose(o.x, o.y, o.z, l.dir(25.0))
			pause = 200
			v = 0.0
			stat.said.append("put on another road at %d" % int(s))
	for c in t.cars: # room between cyclists and everybody passing them
		if c.kind != "cycle" or t._on_pavement(c): continue
		for o in t.cars + [null]:
			if o == c or o and o.kind == "cycle": continue
			var q := Vector2(o.x, o.y) if o else Vector2(t.px, t.py)
			var od: float = o.dir if o else t.pdir
			var ov: float = o.v if o else v
			if ov < c.v + 0.5 or ov < 1.5 or absf(q.x - c.x) > 9.0 or absf(q.y - c.y) > 9.0 or cos(angle_difference(od, c.dir)) < 0.7: continue
			var rel := q - Vector2(c.x, c.y)
			if absf(rel.x * sin(c.dir) + rel.y * cos(c.dir)) > c.hl + (o.hl if o else Feel.HALF_LENGTH): continue
			var room2 := _apart(Vector2(c.x, c.y), c.dir, c.hl, c.hw, q, od, o.hl if o else Feel.HALF_LENGTH, o.hw if o else Feel.HALF_WIDTH)
			var who := "%s>%d" % [str(o.id) if o else "me", c.id]
			if a.has("why") and room2 < 1.35 and o: print("LOG close %d>%d %.2f v%.1f/%.1f off%.1f/%.1f goal%.1f at %d,%d same line %s ride s%.0f joins %s" % [o.id, c.id, room2, ov, c.v, o.off, c.off, o.goal, c.x, c.y, o.line == c.line, o.s, o.line.joins.filter(func(z): return absf(z - o.s) < 50.0)])
			if not stat.has("passes"): stat.passes = {}
			if not stat.passes.has(who) or stat.passes[who][0] > room2: stat.passes[who] = [snappedf(room2, 0.01), snappedf(ov, 0.1), int(s)]
	for q in f.get("met", []): stat.meets.append(q)
	# Stuck behind a cyclist: how long, the longest time behind one, and in all.
	for c in t.cars:
		if c.kind != "cycle" or c.v < 1.0 or v > maxf(c.v + 2.0, top * 0.6) or cos(angle_difference(c.dir, t.pdir)) < 0.6: continue
		var r := Vector2(c.x - t.px, c.y - t.py)
		var al := r.dot(Vector2(sin(t.pdir), cos(t.pdir)))
		if al < 0.0 or al > 60.0 or way.project(c.x, c.y, s, 80).z > 4.5: continue
		var h: Dictionary = stat.get_or_add("behind", {})
		h[str(c.id)] = h.get(str(c.id), 0.0) + dt
		stat.behind_s = stat.get("behind_s", 0.0) + dt
		break
	for c in f.conflicts: stat.conflicts.append([int(s), c.kind, c.by, c.decel, c.hit, c.v, c.room, c.turn, c.mine])
	for c in t.cars:
		if absf(c.x - t.px) > 14.0 or absf(c.y - t.py) > 14.0 or absf(c.h - me.global_position.y) > 2.5: continue
		var apart := _apart(Vector2(t.px, t.py), t.pdir, Feel.HALF_LENGTH, Feel.HALF_WIDTH, Vector2(c.x, c.y), c.dir, c.hl, c.hw)
		if v < 0.05 and apart < stat.get("closest_when_stopped", 99.0): stat.closest_when_stopped = snappedf(apart, 0.01); stat.closest_at = int(s)
		if apart <= 0.0 and stat.t - last_hit > 3.0:
			last_hit = stat.t
			stat.hits.append([int(s), "id %d v %.1f mine %.1f give %d passed %s heading %.1f" % [c.id, c.v, v, c.give, c.passed, rad_to_deg(angle_difference(t.pdir, c.dir))]])
	if cam and stat.t > shot * float(a.get("every", 5)) + 1.0:
		get_viewport().get_texture().get_image().save_png("%s/f%02d.png" % [a.film, shot]); shot += 1
	stat.still = stat.get("still", 0.0) + dt if v < 0.05 else 0.0
	if stat.still > 60.0: stat.stuck = "room %.1f gap %s blocked %s give %s nearest %s" % [room, f.get("gap", {}), f.get("blocked"), line.gives[give] if give < line.gives.size() else {}, t.cars.filter(func(c): return Vector2(c.x - t.px, c.y - t.py).length() < 40.0).map(func(c): return [c.id, int(c.x - t.px), int(c.y - t.py), snappedf(c.v, 0.1), c.fixed, c.passed, c.give, snappedf(c.held, 0.1), c.id, "for", c.waits, c.meet.get("by", [])])]
	if stat.has("stuck") or s > minf(line.L - 12.0, float(a.get("to", 1e9))) or stat.t > float(a.get("max", 3000)):
		_done()


## One line about everybody near, for finding out why something stopped. d = to the narrow place, G = to a give-way line.
func _who() -> String:
	var t: DriveTraffic = w.traffic
	var m := t.meeting
	return "%d s=%.1f v=%.1f %s | %s" % [stat.t, s, v, "" if m.is_empty() else "d%.1f %s %s %.1f" % [m.dist, "clear" if m.clear else "wait", m.by, m.held_s], "  ".join(t.cars.filter(func(c): return absf(c.x - t.px) < 70.0 and absf(c.y - t.py) < 70.0).map(func(c):
		var r := Vector2(c.x - t.px, c.y - t.py)
		var o := "%s%d(%d,%d) v%.1f" % [c.look.kind.left(2), c.id, r.dot(Vector2(sin(t.pdir), cos(t.pdir))), r.dot(Vector2(cos(t.pdir), -sin(t.pdir))), c.v]
		if not c.meet.is_empty(): o += " d%d%s%s" % [c.meet.d, "wait" if c.meet.hold < 1e8 else "", "Y" if c.meet.yield else ""]
		if c.back: o += " back"
		if c.facing: o += " F%d" % c.facing
		if absf(c.off) > 0.05: o += " off%.1f" % c.off
		if c.fixed and c.give < c.line.gives.size(): o += " G%d held%d by%d" % [c.line.gives[c.give].s - c.s - c.hl, c.held, c.waits]
		return o))]


## For tests: metres this learner may still go, whatever the road says.
func _hook() -> float: return 1e9


## For tests: metres right of the line.
func _side() -> float: return 0.0
func _yaw() -> float: return 0.0      # and turned this far from it


func _done() -> void:
		cost.sort(); cost2.sort()
		stat.physics_ms = [0.5, 0.95, 0.99, 0.999].map(func(q): return snappedf(cost[int(q * (cost.size() - 1))], 0.01))
		stat.coach_ms = [0.5, 0.95, 0.99, 0.999].map(func(q): return snappedf(cost2[int(q * (cost2.size() - 1))], 0.01))
		stat.meets = stat.meets.map(func(q): return [int(q.s), q.side, q.by, q.why, snappedf(q.held_s, 0.1), q.clear_in])
		tcost.sort()
		if a.has("time"): stat.traffic_ms = [0.5, 0.95, 0.99, 0.999].map(func(q): return snappedf(tcost[int(q * (tcost.size() - 1))], 0.01))
		stat.vanished = w.traffic.vanished
		stat.broken = w.traffic.broken.map(func(q): return [q.rule, q.s, q.room, q.v])
		stat.s = int(s); stat.cars = w.traffic.cars.size()
		print("DRIVE ", JSON.stringify(stat))
		get_tree().quit()
		n = 0


## Clear distance between two cars seen from above (0 or less = touching). Exact at any angle.
func _apart(p: Vector2, pd: float, pl: float, pw: float, q: Vector2, qd: float, ql: float, qw: float) -> float:
	var best := -99.0
	for d: float in [pd, pd + PI / 2.0, qd, qd + PI / 2.0]:
		var ax := Vector2(sin(d), cos(d))
		var reach := 0.0
		for z: Array in [[pd, pl, pw], [qd, ql, qw]]:
			reach += absf(cos(z[0] - d)) * z[1] + absf(sin(z[0] - d)) * z[2]
		best = maxf(best, absf((q - p).dot(ax)) - reach)
	return best
