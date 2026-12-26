extends Node
## Robot learner. Drives a path from data/<scene>.json through the input layer's set_robot(), either cleanly or with one deliberate mistake.
## Case file: {scene, path:"from>to", fault, out, timeout}. Writes a result JSON to `out` and quits.
## fault: none | signal | lane | cutin | wait | fast | kerb
var case_file := ""
var cs := {}
var data := {}
var path := {}
var pts: Array = []
var S: Array = []
var car: Node3D
var inp: Node
var coach: Node
var t := 0.0
var seg_i := 0
var log := {"said": [], "events": [], "max_mph": 0.0, "line_mph": -1.0, "gap_at_line": -1.0, "off_road_s": 0.0, "stopped_clear_s": 0.0, "max_off_line": 0.0, "fell": false, "worst_frame_ms": 0.0}
var result: Variant = null
var prev_t := {}
var kmax := 0.24
var last_yaw := 0.0
var last_steer := 0.0
var crossed := false
var waited := 0.0
var go_now := false
var still := 0.0
var ring := {}
var limit_ok := 0.0
var done := false
var finish_wait := 0.0
var off := 0.0

func _ready() -> void:
	process_physics_priority = -100
	cs = JSON.parse_string(FileAccess.get_file_as_string(case_file)) if case_file != "" else {}
	if cs == null or cs.is_empty(): return _quit("no case file")
	var f := "res://data/%s.json" % cs.scene
	if not FileAccess.file_exists(f): return _quit("no scene data " + f)
	data = JSON.parse_string(FileAccess.get_file_as_string(f))

func _find(n: Node, test: Callable) -> Node:
	if n != self and test.call(n): return n
	for c in n.get_children():
		var r := _find(c, test)
		if r: return r
	return null

func _attach() -> bool:
	var root := get_tree().root
	if car == null: car = _find(root, func(n): return n is Node3D and n.has_method("reset_to") and "speed_mph" in n) as Node3D
	if inp == null: inp = _find(root, func(n): return n.has_method("set_robot"))
	if coach == null:
		coach = _find(root, func(n): return n.has_signal("finished") and n.has_signal("say"))
		if coach:
			coach.connect("finished", func(r): result = r)
			coach.connect("say", func(s): log.said.append({"t": snappedf(t, .1), "s": str(s)}))
	return car != null and inp != null and coach != null

func _pos() -> Vector2: return Vector2(car.global_position.x, -car.global_position.z)
func _yaw() -> float:
	var f := -car.global_transform.basis.z
	return atan2(f.x, -f.z)

func _choose() -> bool:
	var p := _pos()
	var best := 6.0
	for q in data.get("paths", []):
		var id := "%s>%s" % [q.get("from", ""), q.get("to", "")]
		if cs.get("path", "") != "" and id != cs.path: continue
		var P: Array = q.P
		for i in range(0, mini(P.size() - 3, 200)):
			var d := p.distance_to(Vector2(P[i][0], P[i][1]))
			var h := atan2(P[i + 2][0] - P[i][0], P[i + 2][1] - P[i][1])
			if d < best and absf(angle_difference(h, _yaw())) < .8:
				best = d; path = q; seg_i = i
	if path.is_empty(): return false
	pts = path.P; S = [0.0]
	for i in range(1, pts.size()): S.append(S[i - 1] + _v(i).distance_to(_v(i - 1)))
	var bd := 1e9
	for r in data.get("rings", []):
		var c: Array = r.get("c", r.get("center", [0, 0]))
		if Vector2(c[0], c[1]).length() < bd: bd = Vector2(c[0], c[1]).length(); ring = {"c": Vector2(c[0], c[1]), "R": float(r.get("R", r.get("radius", 12.0))), "half": float(r.get("half", 3.0))}
	return true

func _v(i: int) -> Vector2:
	i = clampi(i, 0, pts.size() - 1)
	return Vector2(pts[i][0], pts[i][1])
func _at(s: float) -> Vector2:
	var i := seg_i
	while i < S.size() - 2 and S[i + 1] < s: i += 1
	var l: float = S[i + 1] - S[i]
	return _v(i).lerp(_v(i + 1), clampf((s - S[i]) / maxf(l, .01), 0, 1))
func _bend(s: float) -> float:
	var a := _at(s); var b := _at(s + 4); var c := _at(s + 8)
	return absf(angle_difference((b - a).angle(), (c - b).angle())) / 4.0

## Seconds until the next ring car reaches our entry point (99 = nothing coming)
func _gap(entry: Vector2) -> float:
	var g := 99.0
	if ring.is_empty(): return g
	var ea := atan2(entry.x - ring.c.x, entry.y - ring.c.y)
	for n in get_tree().get_nodes_in_group("traffic"):
		if not (n is Node3D): continue
		var q := Vector2(n.global_position.x, -n.global_position.z)
		if absf(q.distance_to(ring.c) - ring.R) > ring.half + 1.0: continue
		var v := _speed(n, q)
		var u := fposmod(ea - atan2(q.x - ring.c.x, q.y - ring.c.y), TAU) * float(ring.R)
		if u > float(ring.R) * 5.6: u = 0.0
		g = minf(g, u / maxf(v, 1.0))
	return g
func _speed(n: Node3D, q: Vector2) -> float:
	var k := n.get_instance_id()
	var p: Dictionary = prev_t.get(k, {"q": q, "t": t, "v": 5.0})
	if t - p.t > .2: p = {"q": q, "t": t, "v": q.distance_to(p.q) / (t - p.t)}; prev_t[k] = p
	elif not prev_t.has(k): prev_t[k] = p
	return p.v

func _physics_process(dt: float) -> void:
	if done or data.is_empty(): return
	t += dt
	log.worst_frame_ms = maxf(log.worst_frame_ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0) if t > 3.0 else 0.0
	if not _attach():
		if t > 15.0: _quit("missing: %s%s%s" % ["car " if car == null else "", "set_robot " if inp == null else "", "coach" if coach == null else ""])
		return
	if result != null:
		finish_wait += dt
		inp.set_robot({"steer": 0.0, "throttle": 0.0, "brake": 1.0, "indicator": 0})
		if finish_wait > .5: _quit("")
		return
	if path.is_empty():
		if not _choose():
			if t > 15.0: _quit("car is not on any path of %s: at %s heading %.2f" % [cs.scene, _pos(), _yaw()])
			return
	if t > float(cs.get("timeout", 150)): return _quit("timed out")
	_drive(dt)

func _drive(dt: float) -> void:
	var fault: String = cs.get("fault", "none")
	var p := _pos(); var yaw := _yaw(); var v: float = absf(car.speed_mph) * .44704
	for i in range(seg_i, mini(seg_i + 25, pts.size() - 1)):
		if _v(i + 1).distance_to(p) <= _v(seg_i).distance_to(p): seg_i = i + 1
	var s: float = S[seg_i]
	var h: float = pts[seg_i][2] if pts[seg_i].size() > 2 else 0.0
	if car.global_position.y < h - 3.0: log.fell = true; return _quit("fell through the world")
	var line: float = path.get("sLine", 1e9); var ex: float = path.get("sExit", 1e9); var front := s + 2.2; var D := line - front
	off = p.distance_to(_v(seg_i)); log.max_off_line = maxf(log.max_off_line, off)
	log.max_mph = maxf(log.max_mph, absf(car.speed_mph))
	# speed: bends, then the give-way line, then the car in front
	var top := 11.0; var latg := 1.8
	if fault == "fast": top = 17.0; latg = 9.0
	var vt := top
	for a in range(0, 60, 4):
		var k := _bend(minf(s + a, S[-1] - 9.0))
		vt = minf(vt, sqrt(latg / maxf(k, .0005) + 2.0 * 1.6 * a))
	var gap := _gap(_at(line + 1.5)) if line < 1e8 else 99.0
	if D > 0 and line < 1e8 and fault != "fast":
		vt = minf(vt, sqrt(25.0 + 2.0 * 1.3 * maxf(0.0, D - 14.0)))
		var hold := gap < (3.2 if waited < 12.0 else 2.5)
		if D < 4.0 and v < .6:
			waited += dt
			if gap > 4.0: log.stopped_clear_s += dt
		match fault:
			"wait": hold = log.stopped_clear_s < 7.0 or hold
			"cutin":
				if D < 4.0 and v < .8 and gap > .9 and gap < 2.0: go_now = true
				hold = not go_now
				if waited > 70.0: return _quit("skip: no car came to cut in on")
		if hold and D < 32.0 and not (D < .8 and v > 2.0): vt = minf(vt, 0.0 if D < 1.6 else sqrt(2.0 * 1.3 * (D - 1.4)))
	if not (fault == "cutin" and go_now and D > -12.0):
		for n in get_tree().get_nodes_in_group("traffic"):
			if not (n is Node3D): continue
			var q := Vector2(n.global_position.x, -n.global_position.z)
			if q.distance_to(p) > 40.0: continue
			for a in range(3, 36, 2):
				if _at(s + a).distance_to(q) < 1.9:
					vt = minf(vt, 0.0 if a < 8 else sqrt(pow(_speed(n, q), 2) + 2.0 * 1.6 * (a - 8.0))); break
	if D <= 0 and not crossed and line < 1e8:
		crossed = true; log.line_mph = snappedf(car.speed_mph, .1); log.gap_at_line = snappedf(gap, .1)
	# signals: on early, then left after the exit before ours
	var ind := 0
	var want: int = {"left": -1, "right": 1}.get(path.get("signalOn", "none"), 0)
	if fault != "signal" and line < 1e8:
		if D > 0: ind = want if D < 75.0 else 0
		elif s < ex + 6.0: ind = -1 if s > ex - maxf(10.0, 0.45 * float(ring.get("R", 12.0))) or want < 0 else want
	# mirrors
	var look := ""
	if D < 100.0 and D > 92.0 or (D < 0 and s > ex - 16.0 and s < ex - 8.0): look = "left" if want < 0 or D < 0 else "rear"
	elif D < 90.0 and D > 82.0: look = "right" if want > 0 else "left"
	elif D < 8.0 and D > -2.0: look = "right"
	if "look_target" in car: car.look_target = look
	# steering: aim at a point ahead
	var side := 0.0
	if fault == "lane" and D > 0 and D < 90.0: side = float(cs.get("lane_width", 3.4)) * clampf((90.0 - D) / 25.0, 0, 1) * (-1.0 if path.get("lane", "") == "right" else 1.0)
	if fault == "kerb" and s > S[0] + 40.0 and s < S[0] + 75.0: side = -float(cs.get("kerb_shift", 2.6))
	var ld := clampf(2.5 + .5 * v, 3.5, 9.0)
	var a0 := _at(s + ld); var a1 := _at(s + ld + 1.0); var dir := (a1 - a0).normalized()
	var aim := a0 + Vector2(dir.y, -dir.x) * side
	var e := angle_difference(yaw, atan2(aim.x - p.x, aim.y - p.y))
	var kw := 2.0 * sin(e) / maxf(1.0, aim.distance_to(p))
	var yr := angle_difference(last_yaw, yaw) / dt
	if v > 2.0 and absf(last_steer) > .15:
		var kk := absf(yr) / v / absf(last_steer)
		if kk > .05 and kk < .6: kmax = lerpf(kmax, kk, .03)
	last_yaw = yaw
	var st := clampf(kw / kmax, -1, 1); last_steer = st
	var err := vt - v
	var gas := 0.0; var br := 0.0
	if vt < .15: br = .7 if v > .3 else .5
	elif err > 0: gas = clampf(.15 + err * .22, 0, .8)
	elif err < -.4: br = clampf(-err * .2, 0, .9)
	inp.set_robot({"steer": st, "throttle": gas, "brake": br, "indicator": ind, "reverse": false})
	still = still + dt if v < .1 else 0.0
	if still > 45.0 and fault != "cutin": _quit("stuck for 45 s, %.1f m before the line, gap %.1f s" % [D, gap])
	if seg_i >= pts.size() - 4 and line > 1e8: _quit("reached the end, coach never finished")
	elif seg_i >= pts.size() - 4 and still > 10.0: _quit("reached the end, coach never finished")
	if off > 14.0 and fault != "fast": _quit("lost the path: %.1f m away at %s" % [off, p])

func _quit(why: String) -> void:
	if done: return
	done = true
	var o := {"error": why, "t": snappedf(t, .1), "result": result, "log": log, "path": "%s>%s" % [path.get("from", ""), path.get("to", "")]}
	if car: o["at"] = [snappedf(_pos().x, .1), snappedf(_pos().y, .1)]
	if cs != null and cs.has("out"):
		var f := FileAccess.open(cs.out, FileAccess.WRITE)
		f.store_string(JSON.stringify(o)); f.close()
	print("ROBOT ", JSON.stringify(o)); get_tree().quit(0)
