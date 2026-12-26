class_name RouteTrack
extends Node
## Knows where the learner is on the practice route, and finds a way back after a wrong turn.
signal direction(text: String)
signal left_route
signal rejoined

const NOSE := 2.1
var world: Node
var line: DriveLine          ## the whole route
var s := -1.0                ## car centre along the route, -1 when off it
var lat := 0.0
var last_s := 0.0
var off_route := false
var way_back: DriveLine
var back_s := 0.0
var turns: Array = []        ## on the way back: [{s, text, done}]
var wrong_side := 0.0
var sideways := 0.0          ## metres moved across the lane in the last 3 s
var road := {}
var frame := {}
var _lost := 0.0
var _tick := 0
var _hist: Array = []
var _next_give := 0
var _gap := {}
var _route_of := {}          ## graph edge -> [route s at its end]
var _ray := PhysicsRayQueryParameters3D.new()


func setup(w: Node) -> void:
	world = w
	line = w.route_line
	for q in w.data.get("graph", {}).get("route", []):
		if q[0] >= 0:
			if not _route_of.has(int(q[0])): _route_of[int(q[0])] = []
			_route_of[int(q[0])].append(float(q[1]))
	_ray.collision_mask = 1


## Call after the car has been moved. at = distance along the route if known.
func jump(at := -1.0) -> void:
	s = -1.0
	off_route = false
	way_back = null
	_lost = 0.0
	_hist.clear()
	_gap = {}
	last_s = maxf(at, 0.0)
	var t: DriveTraffic = world.traffic
	if t and t.player:
		var g := t.player.global_position
		var p := line.project(g.x, -g.z, at, 90) if at >= 0.0 else line.project(g.x, -g.z)
		if p.z < 8.0:
			s = p.x; lat = p.y; last_s = s
	_next_give = 0
	while _next_give < line.gives.size() and float(line.gives[_next_give].s) < s + NOSE: _next_give += 1


func _physics_process(dt: float) -> void:
	var t: DriveTraffic = world.traffic
	if t == null or t.player == null: return
	_tick += 1
	var x := t.px
	var y := t.py
	if last_s == 0.0 and s < 0.0 and not off_route: jump()
	var hint := s if s >= 0.0 else last_s
	var p := line.project(x, y, hint, 24 if s >= 0.0 else 160)
	var fits := p.z < 5.5 and cos(angle_difference(line.dir(p.x), t.pdir)) > (0.2 if s >= 0.0 else 0.8)
	if s >= 0.0:
		if p.z < 9.0 and (fits or absf(t.pv) < 1.0 or t.player.get("reverse") == true or p.z < 3.0):
			s = p.x; lat = p.y; last_s = s; _lost = 0.0
		else:
			_lost += dt
			if _lost > 1.0: _leave()
	elif fits and p.z < 2.6:
		s = p.x; lat = p.y; last_s = s
		off_route = false; way_back = null; _lost = 0.0
		_next_give = 0
		while _next_give < line.gives.size() and float(line.gives[_next_give].s) < s + NOSE: _next_give += 1
		rejoined.emit()
	elif off_route: _guide(t, dt)
	t.route = line
	t.ps = s
	_hist.append(lat)
	if _hist.size() > 3 * Engine.physics_ticks_per_second: _hist.pop_front()
	sideways = absf(lat - _hist[0]) if s >= 0.0 else 0.0
	if _tick % 9 == 0 or road.is_empty():
		road = world.road_at(x, y, t.player.global_position.y)
		wrong_side = 0.0
		if not road.is_empty() and not road.oneway and not road.ring and not road.service and int(road.lanes) != 1:
			var c := cos(angle_difference(float(road.dir), t.pdir))
			if absf(c) > 0.94 and road.over < 0.0: wrong_side = maxf(0.0, Feel.HALF_WIDTH - float(road.off) * float(road.side) * signf(c))
	# the give-way line ahead, judged by the one shared test
	if s >= 0.0 and _next_give < line.gives.size():
		var g: Dictionary = line.gives[_next_give]
		var d := float(g.s) - s - NOSE
		if d < 0.0:
			var r := t.gap(line, g.s, maxf(t.pv, 0.0), 0, s)
			t.last_entry = {"t": t.clock, "safe": r.safe, "clear": r.clear, "kind": g.kind, "need": r.need, "s": g.s}
			_next_give += 1
			_gap = {}
		elif d < 25.0:
			if _tick % 6 == 0 or _gap.is_empty(): _gap = t.gap(line, g.s, maxf(t.pv, 0.0), 0, s)
		else: _gap = {}
	else: _gap = {}


# --- Wrong turn -----------------------------------------------------------

func _leave() -> void:
	s = -1.0
	off_route = true
	_gap = {}
	left_route.emit()
	_plan()


func _guide(t: DriveTraffic, dt: float) -> void:
	if way_back == null:
		if _tick % 90 == 0: _plan()
		return
	var p := way_back.project(t.px, t.py, back_s, 30)
	back_s = p.x
	_lost = _lost + dt if p.z > 9.0 else 0.0
	if _lost > 1.5: _lost = 0.0; _plan(); return
	for q in turns:
		if not q.done and q.s - back_s < 85.0:
			q.done = true
			direction.emit(q.text)


## Shortest legal way from here back to a later part of the route, without U-turns.
func _plan() -> void:
	way_back = null
	turns = []
	var t: DriveTraffic = world.traffic
	var E: Array = world.data.graph.edges
	var here := -1
	var bd := 14.0
	for i in E.size():
		var P: Array = E[i].pts
		if absf(P[0][0] - t.px) > float(E[i].L) + 20.0 or absf(P[0][1] - t.py) > float(E[i].L) + 20.0: continue
		for k in range(1, P.size()):
			var a := Vector2(P[k - 1][0], P[k - 1][1])
			var b := Vector2(P[k][0], P[k][1])
			var d := Geometry2D.get_closest_point_to_segment(Vector2(t.px, t.py), a, b).distance_to(Vector2(t.px, t.py)) + (0.0 if cos(angle_difference(atan2(b.x - a.x, b.y - a.y), t.pdir)) > 0.5 else 20.0)
			if d < bd: bd = d; here = i
	if here < 0: return
	var dist := {here: 0.0}
	var prev := {}
	var heap: Array = [[0.0, here]]
	var done := {}
	var goal := -1
	while not heap.is_empty():
		var q: Array = heap.pop_front()
		var e: int = q[1]
		if done.has(e): continue
		done[e] = true
		if e != here and _route_of.has(e) and _route_of[e].any(func(z): return z > last_s + 20.0 and z < last_s + 2500.0): goal = e; break
		for f in E[e].out:
			var n := int(f)
			var c: float = dist[e] + float(E[n].L)
			if c < dist.get(n, 1e18):
				dist[n] = c; prev[n] = e
				heap.insert(heap.bsearch_custom([c, n], func(a, b): return a[0] < b[0]), [c, n])
	if goal < 0: return
	var chain: Array = [goal]
	while prev.has(chain[0]): chain.push_front(prev[chain[0]])
	var P: Array = []
	var W: Array = []
	for i in chain.size():
		var e: Dictionary = E[chain[i]]
		if i > 0:
			var a: Array = E[chain[i - 1]].pts
			var h0 := atan2(a[-1][0] - a[-2][0], a[-1][1] - a[-2][1])
			var h1 := atan2(e.pts[1][0] - e.pts[0][0], e.pts[1][1] - e.pts[0][1])
			var turn := angle_difference(h0, h1)
			if absf(turn) > 0.7:
				var r := {}
				for q in world.data.roads:
					if q.id == e.w: r = q; break
				turns.append({"at": P.size(), "done": false, "text": "Turn %s%s." % ["right" if turn > 0 else "left", " onto " + r.name if r.get("name", "") != "" else ""]})
		for k in e.pts.size():
			if k == 0 and i > 0: continue
			P.append(Vector3(e.pts[k][0], e.pts[k][1], e.pts[k][2]))
			W.append(float(e.off))
	way_back = _lane_line(P, W)
	for q in turns:
		var c: Vector3 = P[mini(q.at, P.size() - 1)]
		q.s = way_back.project(c.x, c.y).x
	back_s = way_back.project(t.px, t.py).x


static func _lane_line(P: Array, W: Array) -> DriveLine:
	var Q: Array = []
	for i in range(1, P.size()):
		var a: Vector3 = P[i - 1]
		var b: Vector3 = P[i]
		var d := Vector2(b.x - a.x, b.y - a.y)
		var n := maxi(1, int(d.length()))
		var left := Vector2(-d.y, d.x).normalized() * float(W[i])
		for k in n: Q.append(a.lerp(b, float(k) / n) + Vector3(left.x, left.y, 0))
	for pass_i in 2:
		var R: Array = []
		for i in Q.size():
			var r := mini(4, mini(i, Q.size() - 1 - i))
			var t := Vector3.ZERO
			for j in range(i - r, i + r + 1): t += Q[j]
			R.append(t / (2 * r + 1))
		Q = R
	return DriveLine.from_points(Q.map(func(v): return [v.x, v.y, v.z]), [])


# --- What the examiner reads ----------------------------------------------

## See game/coach/INPUTS.md. Anything unknown is left out.
func coach_frame(car: Node3D) -> Dictionary:
	var t: DriveTraffic = world.traffic
	var f := {}
	var v := t.pv
	if s >= 0.0:
		f.s = s + NOSE
		f.lat = lat
		f.sensible = line.speed(s) * 2.23694
	if not road.is_empty() and road.over < 0.5:
		f.limit = _limit()
		if int(road.lanes) > 0: f.lanes = int(road.lanes)
		if road.oneway and int(road.lanes) > 1:
			var c := signf(cos(angle_difference(float(road.dir), t.pdir)))
			var half: float = float(road.off) - float(road.over)
			var u := clampf((half - float(road.off) * float(road.side) * c) / (2.0 * half), 0.0, 0.999)   # 0 = left edge
			var k := int(u * int(road.lanes))
			f.lane = "left" if k == 0 else "right" if k == int(road.lanes) - 1 else "middle"
	f.wrong_side = wrong_side
	_kerbs(car, f)
	f.wet = false
	var fw := Vector2(sin(t.pdir), cos(t.pdir))
	var near := 0
	var onc := 1e9
	for c in t.cars:
		var r := Vector2(c.x - t.px, c.y - t.py)
		if r.length() > 90.0 or absf(c.h - car.global_position.y) > 2.5: continue
		if r.length() < 60.0: near += 1
		var al := r.dot(fw)
		var la := absf(r.x * fw.y - r.y * fw.x)
		var same := cos(angle_difference(c.dir, t.pdir))
		if same > 0.6 and la < Feel.HALF_WIDTH + c.hw + 0.3:
			var g := absf(al) - Feel.HALF_LENGTH - c.hl
			if al > 0.0 and g < 80.0 and g < f.get("lead", {"gap": 1e9}).gap: f.lead = {"id": c.id, "gap": g, "v": c.v * 2.23694}
			elif al < 0.0 and g < f.get("behind", {"gap": 1e9}).gap: f.behind = {"id": c.id, "gap": g, "v": c.v * 2.23694, "held": c.for_player > 0.3}
		elif same < -0.7 and al > 0.0 and la < 7.0: onc = minf(onc, al - Feel.HALF_LENGTH - c.hl)
	f.near = near
	if onc < 1e8: f.oncoming = onc
	f.parked = []
	for i in world.data.get("parked", []).size():
		var q: Dictionary = world.data.parked[i]
		var r := Vector2(q.x - t.px, q.y - t.py)
		if r.length_squared() > 36.0 or absf(r.dot(fw)) > 4.0: continue
		f.parked.append({"id": i, "clear": absf(r.x * fw.y - r.y * fw.x) - Feel.HALF_WIDTH - float(q.hw), "room": onc > 25.0})
	if not _gap.is_empty(): f.gap = {"clear": _gap.clear, "safe": _gap.safe}
	f.signals = {}
	f.peds = {}
	var blocked := false
	if s >= 0.0:
		for q in line.stops:
			var d: float = q.s - s - NOSE
			if d > -12.0 and d < 120.0:
				var st: String = world.signal_state(q.id)
				f.signals[str(q.id)] = st
				if d < 30.0 and d > -1.0 and st != "green": blocked = true
	if world.people:
		for q in world.people.list:
			var d: float = q.e.sLine - s - NOSE
			if s >= 0.0 and d > -12.0 and d < 120.0:
				f.peds[q.e.id] = "none" if q.state == "done" else q.state
				if d < 30.0 and d > -4.0 and q.state in ["waiting", "crossing"] and q.e.type == "zebra": blocked = true
	if f.has("lead") and f.lead.v < 2.0 and f.lead.gap < 9.0: blocked = true
	f.blocked = blocked
	f.conflicts = t.conflicts.duplicate()
	t.conflicts.clear()
	f.off_route = off_route
	return f


func _limit() -> int:
	if s >= 0.0:
		var m := 0
		for q in world.data.route.limits:
			if q[0] <= s: m = int(q[1])
		return m
	return int(road.get("limit", 0)) if not road.get("service", false) else 0


func _kerbs(car: Node3D, f: Dictionary) -> void:
	var space := car.get_world_3d().direct_space_state
	var o := car.global_position + Vector3.UP * 0.055
	var r := car.global_basis.x
	r.y = 0.0
	r = r.normalized()
	for side in [-1, 1]:
		_ray.from = o
		_ray.to = o + r * 6.0 * side
		var hit := space.intersect_ray(_ray)
		if hit: f["kerb_gap" if side < 0 else "kerb_gap_r"] = (hit.position - o).length() - Feel.HALF_WIDTH
	var up := 0
	var b := car.global_basis
	for w in [Vector3(-0.77, 0, -1.28), Vector3(0.77, 0, -1.28), Vector3(-0.77, 0, 1.28), Vector3(0.77, 0, 1.28)]:
		var p: Vector3 = car.global_position + b * w
		_ray.from = p + Vector3.UP * 0.5
		_ray.to = p + Vector3.DOWN
		var hit := space.intersect_ray(_ray)
		if hit and hit.collider is CollisionObject3D and hit.shape >= 0:
			var o2: Object = hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
			if not str(o2.name).begins_with("c_road"): up += 1
	f.wheels_up = up
