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
var also := {}                ## roundabout practice: other lanes for the same exit {lane: DriveLine}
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
var _haz := {}               ## hazard id -> {id, kind, on, event}
var _view := -1.0
var _stood := false
var _faced := false           ## we stopped because a car was coming at us
var _slope := 0.0             ## uphill positive, the way the car points
var _pass_t := -99.0
var _over_line := {}
var _clear_t := -99.0         ## last time the give-way line ahead was clear
var _against := 0.0          ## seconds driving the wrong way along a one-way road or roundabout
var _over_solid := false
var _keep: Array = []        ## keep-left signs
var _side_of := {}           ## keep-left sign -> metres still to go when last seen
var _rid := {}               ## rider id -> {near, lat}: how it moved sideways while we were close
const HAZ_NEED := 1.8        ## braking (m/s2) needed for something in our path before it is a hazard. Game estimate


func setup(w: Node) -> void:
	world = w
	line = w.route_line
	for q in w.data.get("graph", {}).get("route", []):
		if q[0] >= 0:
			if not _route_of.has(int(q[0])): _route_of[int(q[0])] = []
			_route_of[int(q[0])].append(float(q[1]))
	_ray.collision_mask = 1
	_keep = w.data.get("signs", []).filter(func(q): return q.type == "keepleft")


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
		t.px = g.x; t.py = -g.z            # traffic may stand still now (a count-in) and would keep the old place
		t.pdir = atan2(-t.player.global_basis.z.x, t.player.global_basis.z.z)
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
	var off: float = p.z
	if s >= 0.0 and off >= 5.5: for l in also.values(): off = minf(off, l.project(x, y, hint, 40).z)      # in another lane that is right too
	var fits := off < 5.5 and cos(angle_difference(line.dir(p.x), t.pdir)) > (0.2 if s >= 0.0 else 0.8)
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
	sideways = maxf(absf(lat - _hist.max()), absf(lat - _hist.min())) if s >= 0.0 else 0.0      # out and straight back still counts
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
			_enter(t, g)
			_next_give += 1
			_gap = {}
			_clear_t = -99.0
			_over_line = g
		elif d < 25.0:
			if _tick % 6 == 0 or _gap.is_empty(): _gap = t.gap(line, g.s, maxf(t.pv, 0.0), 0, s)
			if _gap.clear: _clear_t = t.clock
		else: _gap = {}
	else: _gap = {}
	# Waiting with the nose just over the line: what counts is the moment they really go.
	if not _over_line.is_empty():
		var past := s + NOSE - float(_over_line.s)
		if s < 0.0 or past > 3.0 or past < -1.0: _over_line = {}
		elif t.pv < 0.7 and _tick % 6 == 0:
			_clear_t = -99.0
			_enter(t, _over_line)
			_gap = {"clear": t.last_entry.clear, "safe": t.last_entry.safe}


## The learner goes over a give-way line. Never say "clear" and then blame them: if it was clear
## when they could still have stopped, it counts as clear.
func _enter(t: DriveTraffic, g: Dictionary) -> void:
	var r := t.gap(line, g.s, maxf(t.pv, 0.0), 0, s)
	var ok: bool = r.clear or t.clock - _clear_t < 0.8 + maxf(t.pv, 0.0) / 6.0
	t.last_entry = {"t": t.clock, "safe": r.safe or ok, "clear": ok, "kind": g.kind, "need": r.need, "s": g.s}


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
	if not world.data.has("graph"): return      # roundabout practice: another exit ends the go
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
		f.sideways = sideways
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
	if _tick % 6 == 0: _slope = world.slope_at(t.px, t.py, t.pdir)
	f.slope = _slope
	# Why we stopped: was somebody already coming at us in our path? Decided once, as the car comes to a stand.
	if absf(t.pv) > 1.0: _stood = false
	elif absf(t.pv) < 0.3 and not _stood:
		_stood = true
		_faced = _someone_facing(t)
	f.stopped_for = _stood and _faced
	var fw := Vector2(sin(t.pdir), cos(t.pdir))
	var near := 0
	var on_ring: bool = s >= 0.0 and _next_give > 0 and line.gives[_next_give - 1].kind == "ring" and s - float(line.gives[_next_give - 1].s) < 120.0
	var onc := 1e9
	for c in t.cars:
		var r := Vector2(c.x - t.px, c.y - t.py)
		if r.length() > 90.0 or absf(c.h - car.global_position.y) > 2.5 + 0.13 * r.length(): continue     # hills yes, bridges no
		if r.length() < 60.0: near += 1
		var al := r.dot(fw)
		var la := absf(r.x * fw.y - r.y * fw.x)
		var same := cos(angle_difference(c.dir, t.pdir))
		if same > 0.6 and absf(al) < Feel.HALF_LENGTH + c.hl and la > 0.8 and la < 5.0 and not (on_ring and c.fixed and absf(c.v) < 0.3):      # level with us, not one waiting to come in
			f["beside_r" if r.x * fw.y - r.y * fw.x > 0.0 else "beside_l"] = true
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
				if d < 30.0 and d > -4.0 and q.state in ["waiting", "crossing"] and q.e.get("type", "side") != "signal": blocked = true
	if f.has("lead") and f.lead.v < 2.0 and f.lead.gap < 9.0: blocked = true
	_riders(t, f)
	# Narrow places at parked cars. Traffic decides who goes first, with the same rule the other cars obey.
	var m: Variant = t.get("meeting")
	if m is Dictionary and not m.is_empty():
		f.meet = m
		if absf(v) < 0.7 and not m.clear and m.dist < 25.0: blocked = true
	var over: Variant = t.get("meetings")
	if over is Array and not over.is_empty():
		f.met = over.duplicate()
		over.clear()
	f.blocked = blocked
	if _passing(t): _pass_t = t.clock
	f.passing = t.clock - _pass_t < 0.1
	f.conflicts = []
	for c in t.conflicts:
		# Not clear, they went, and someone really did have to brake hard.
		if c.kind in ["emerge", "crossing"] and not t.last_entry.is_empty() and not t.last_entry.clear and float(c.decel) >= 3.0: c.by = "player"
		if t.clock - _pass_t < 2.5 and wrong_side > 0.4 and c.kind in ["meeting", "lane"]: c.kind = "overtake"
		f.conflicts.append(c)
	t.conflicts.clear()
	if s >= 0.0:
		if _tick % 6 == 0: _hazards(t)
		f.hazards = _haz.values()
		for k in _haz.keys(): if not _haz[k].on: _haz.erase(k)
		if _tick % 12 == 0: _view = _see(car)
		if _view >= 0.0: f.view = _view
		_approach_lane(f)
		_parallel(car, f)
	else: _haz.clear()
	if absf(v) < 0.3: f.stop_bad = _bad_place(t)
	_breach(t, f)
	_marked_areas(t, f)
	f.off_route = off_route
	if s >= 0.0 and not also.is_empty():
		f.also_lat = {}
		for n in also: f.also_lat[n] = also[n].project(world.traffic.px, world.traffic.py, s, 40).y
	return f


# --- Cyclists, motorbikes and drivers breaking a rule ---------------------

## "cycle", "motorbike" or "" (from traffic.gd, Car.kind).
static func _rider(c: Object) -> String:
	var k := str(c.get("kind"))
	return k if k in ["cycle", "motorbike"] else ""

## The rule this driver is breaking right now, "" if none (from traffic.gd, Car.breaking).
static func _breaking(c: Object) -> String:
	var k: Variant = c.get("breaking")
	return k if k is String else ""


func _riders(t: DriveTraffic, f: Dictionary) -> void:
	f.riders = []
	f.breaking = {}
	var fw := Vector2(sin(t.pdir), cos(t.pdir))
	var now := {}
	for c in t.cars:
		var r := Vector2(c.x - t.px, c.y - t.py)
		if r.length() > 60.0 or absf(c.h - t.player.global_position.y) > 2.5 + 0.13 * r.length(): continue
		if _breaking(c) != "": f.breaking[str(c.id)] = _breaking(c)
		var kind := _rider(c)
		if kind == "": continue
		var al := r.dot(fw)
		var side := r.x * fw.y - r.y * fw.x
		var same := cos(angle_difference(c.dir, t.pdir))
		# Its own sideways movement towards us since we got close is not the learner's doing.
		var moved := 0.0
		if s >= 0.0:
			var p := line.project(c.x, c.y, s, 30)
			if absf(al) < 12.0:
				if not _rid.has(c.id): _rid[c.id] = p.y
				moved = maxf(0.0, (p.y - _rid[c.id]) * -signf(side))
				now[c.id] = true
		f.riders.append({"id": c.id, "kind": kind, "ahead": al, "gap": absf(al) - Feel.HALF_LENGTH - c.hl, "side": side, "clear": absf(side) - Feel.HALF_WIDTH - c.hw,
			"v": c.v * 2.23694, "way": "same" if same > 0.7 else "oncoming" if same < -0.7 else "across", "moved": moved})
	for k in _rid.keys(): if not now.has(k): _rid.erase(k)


## Something in our path that needs braking now. Anything beyond our own give-way line or a light is judged there instead.
func _hazards(t: DriveTraffic) -> void:
	var nose := s + NOSE
	var v := maxf(t.pv, 0.0)
	var end := nose + clampf(v * 5.0, 15.0, 75.0)
	if _next_give < line.gives.size(): end = minf(end, float(line.gives[_next_give].s))
	for q in line.stops:
		if q.s > nose - 1.0 and world.signal_state(q.id) != "green": end = minf(end, float(q.s))
	var now := {}
	for c in t.cars:
		var same := cos(angle_difference(c.dir, line.dir(s)))
		if absf(c.x - t.px) > 80.0 or absf(c.y - t.py) > 80.0 or absf(c.h - t.player.global_position.y) > 2.5 + 0.13 * Vector2(c.x - t.px, c.y - t.py).length(): continue
		var u := nose
		while u < end:
			var p := line.at(u)
			var r := Vector2(p.x - c.x, p.y - c.y)
			var far := r.length()
			if far > c.hl + 3.0:
				u += maxf(1.0, far - c.hl - 3.0)
				continue
			var a := Vector2(sin(c.dir), cos(c.dir))
			if absf(r.dot(a)) < c.hl and absf(r.x * a.y - r.y * a.x) < c.hw + Feel.HALF_WIDTH - 0.15:
				if cos(angle_difference(c.dir, line.dir(u))) < -0.5: break     # oncoming: judged as meeting
				var closing := v - c.v * maxf(0.0, same)
				var need := closing * closing / (2.0 * maxf(u - nose - 1.0, 0.5)) if closing > 0.0 else 0.0
				now["car:%d" % c.id] = {"need": need, "kind": "pullout" if same < 0.9 else "slowing"}
				break
			u += 1.0
	if world.people:
		for q in world.people.list:
			var d: float = q.e.sLine - nose
			if q.state == "crossing" and q.e.get("type", "side") != "signal" and d > 0.0 and nose + d <= end + 0.1: now["ped:" + str(q.e.id)] = {"need": v * v / (2.0 * maxf(d, 0.5)), "kind": "stepout", "event": q.e.id}
	for k in now:
		var h: Dictionary = now[k]
		if _haz.has(k): _haz[k].on = h.need > 0.6 or v < 1.0
		# Already too close to stop for when it first appeared: nobody could have reacted.
		elif h.need > HAZ_NEED and h.need < 6.0 and v > 4.0:
			_haz[k] = {"id": k, "kind": h.kind, "on": true}
			if h.has("event"): _haz[k].event = h.event
	for k in _haz: if not now.has(k): _haz[k].on = false


## Metres of our lane the driver can see. Only ground, walls and buildings hide it, so hedges and parked cars are not counted.
func _see(car: Node3D) -> float:
	var space := car.get_world_3d().direct_space_state
	var eye := car.global_transform * Vector3(0.35, 1.15, 0.1)
	var hidden := 0
	for k in range(3, 31):
		var u := s + NOSE + k * 4.0
		if u > line.L - 2.0: return -1.0
		var p := line.at(u)
		var d := line.dir(u)
		var seen := false
		for o in [0.0, 1.2, -1.2]:
			_ray.from = eye
			_ray.to = Vector3(p.x + cos(d) * o, p.z + 0.7, -(p.y - sin(d) * o))
			if space.intersect_ray(_ray).is_empty():
				seen = true
				break
		hidden = 0 if seen else hidden + 1
		if hidden == 2: return (k - 1) * 4.0
	return 124.0


## Moving past a slower vehicle going our way, or already out on the wrong side to do it.
func _passing(t: DriveTraffic) -> bool:
	if t.pv < 3.0: return false
	for c in t.cars:
		if cos(angle_difference(c.dir, t.pdir)) < 0.8 or c.v > t.pv: continue
		var r := Vector2(c.x - t.px, c.y - t.py)
		var al := r.x * sin(t.pdir) + r.y * cos(t.pdir)
		var right := r.x * cos(t.pdir) - r.y * sin(t.pdir)
		if al > -c.hl - Feel.HALF_LENGTH - 4.0 and al < c.hl + Feel.HALF_LENGTH + (25.0 if wrong_side > 0.4 else 4.0) and right < -1.2 and right > -4.5: return true
	return false


## Lane on the way in to a roundabout or lights, where the real lanes are known.
func _approach_lane(f: Dictionary) -> void:
	for e in world.data.route.events:
		if not e.has("approach"): continue
		var a: Dictionary = e.approach
		if f.s < float(a.from) or f.s > float(e.sLine) + 1.0: continue
		var k := clampi(int(a.mine) + roundi(lat / float(a.width)), 0, int(a.n) - 1)
		f.lanes = int(a.n)
		f.lane_no = k + 1
		f.lane = "left" if k == 0 else "right" if k == int(a.n) - 1 else "middle"
		f.lane_sure = e.id if f.s < float(e.sLine) - 1.0 else ""
		return


## Parallel park: car lengths from the back of the parked car to the back of ours.
func _parallel(car: Node3D, f: Dictionary) -> void:
	var m: Dictionary = world.data.get("places", {}).get("manoeuvre", {})
	if str(m.get("kind", "")) != "parallel" or not m.has("car"): return
	var r := Vector2(car.global_position.x - float(m.car.x), -car.global_position.z - float(m.car.y))
	if r.length() > 25.0: return
	var back := -(r.x * sin(float(m.car.dir)) + r.y * cos(float(m.car.dir)))
	f.car_lengths = maxf(0.0, back + Feel.HALF_LENGTH - float(m.car.get("hl", 2.04))) / (2.0 * Feel.HALF_LENGTH)


## Why this is a poor place to stop. Only what the map really shows: "" does not promise there is no driveway.
func _bad_place(t: DriveTraffic) -> String:
	var here := Vector2(t.px, t.py)
	var fw := Vector2(sin(t.pdir), cos(t.pdir))
	if s >= 0.0:
		for e in world.data.route.events:
			if e.kind != "crossing" or not e.type in ["zebra", "signal"]: continue
			var d: float = float(e.sLine) - s - NOSE
			if d < 14.0 and d > -(2.0 * Feel.HALF_LENGTH + 17.0): return "zigzag"
	var drive := ""
	for i in world.data.roads.size():
		if not world._box[i].has_point(here): continue
		var r: Dictionary = world.data.roads[i]
		var P: Array = r.pts
		for k in P.size():
			var q := Vector2(P[k][0], P[k][1]) - here
			if q.length() > 22.0: continue
			var o: Array = P[k + 1] if k + 1 < P.size() else P[k - 1]
			var way := (Vector2(o[0], o[1]) - Vector2(P[k][0], P[k][1])).normalized()
			if absf(way.dot(fw)) > 0.8: continue                         # our own road carrying on
			var off := q.x * fw.y - q.y * fw.x                              # + = right
			if off < -4.0 or off > 6.5: continue                         # does not meet our road here
			if k > 0 and k + 1 < P.size() and absf(off) > 4.5: continue
			var left := way.x * fw.y - way.y * fw.x < 0.0 or (k > 0 and k + 1 < P.size())
			var al := absf(q.dot(fw)) - float(r.half)
			if r.service:
				if left and al < Feel.HALF_LENGTH - 0.3: drive = "driveway"
			elif al - Feel.HALF_LENGTH < 10.0: return "junction"           # Highway Code rule 243: 10 m
	return drive


func _someone_facing(t: DriveTraffic) -> bool:
	for c in t.cars:
		var r := Vector2(c.x - t.px, c.y - t.py)
		var al := r.x * sin(t.pdir) + r.y * cos(t.pdir)
		var right := r.x * cos(t.pdir) - r.y * sin(t.pdir)
		if al > 0.0 and al < c.hl + Feel.HALF_LENGTH + 14.0 and absf(right) < c.hw + Feel.HALF_WIDTH + 0.2 and cos(angle_difference(c.dir, t.pdir)) < -0.7: return true
	return false


## Signs and lines you must obey, said once each time.
func _breach(t: DriveTraffic, f: Dictionary) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var wrong: bool = not road.is_empty() and road.oneway and road.over < -0.5 and t.pv > 2.0 and cos(angle_difference(float(road.dir), t.pdir)) < (-0.5 if road.ring else -0.8)
	var was := _against
	_against = _against + dt if wrong else 0.0
	if _against > 0.8 and was <= 0.8: f.breach = {"id": "%s:%d" % [road.name, int(t.clock)], "type": "wrong_way_round" if road.ring else "no_entry"}
	# If the route itself runs on that side of the sign, the map is wrong there, not the learner.
	for i in _keep.size():
		var q: Dictionary = _keep[i]
		var r := Vector2(q.x - t.px, q.y - t.py)
		if r.length_squared() > 100.0 or cos(angle_difference(q.dir, t.pdir)) < 0.85:
			_side_of.erase(i)
			continue
		var al := r.x * sin(t.pdir) + r.y * cos(t.pdir)
		var right := r.x * cos(t.pdir) - r.y * sin(t.pdir)
		if _side_of.get(i, -1.0) > 0.0 and al <= 0.0 and right < -0.6 and right > -5.0 and t.pv > 1.0 and (off_route or s < 0.0 or right + lat > 0.0): f.breach = {"id": "keep%d:%d" % [i, int(t.clock)], "type": "keep_left"}
		_side_of[i] = al
	var over := false
	for q in world.data.get("solid", []):
		for k in range(1, q.pts.size()):
			var a := Vector2(q.pts[k - 1][0], q.pts[k - 1][1])
			var b := Vector2(q.pts[k][0], q.pts[k][1])
			var d := (b - a).normalized()
			var r := Vector2(t.px, t.py) - a
			if r.dot(d) < 0.0 or r.dot(d) > (b - a).length() or d.x * sin(t.pdir) + d.y * cos(t.pdir) < 0.8: continue
			var right := r.x * d.y - r.y * d.x                      # car centre, + = already over the line
			if right > -(Feel.HALF_WIDTH - 0.3) and right < 6.0: over = true
	if over and not _over_solid and t.pv > 1.0: f.breach = {"id": "solid:%d" % int(t.clock), "type": "solid_line"}
	_over_solid = over


## Yellow boxes and parking bays, only where the map has them.
func _marked_areas(t: DriveTraffic, f: Dictionary) -> void:
	if world.data.has("boxes"):
		f.box = false
		for q in world.data.boxes:
			if absf(q.pts[0][0] - t.px) > 60.0 or absf(q.pts[0][1] - t.py) > 60.0: continue
			if Geometry2D.is_point_in_polygon(Vector2(t.px, t.py), PackedVector2Array(q.pts.map(func(z): return Vector2(z[0], z[1])))): f.box = true
	if absf(t.pv) > 0.3: return
	for q in world.data.get("bays", []):
		var r := Vector2(t.px - q.x, t.py - q.y)
		if r.length() > 3.0: continue
		var best: Dictionary = bay_fit(r, t.pdir, float(q.dir), float(q.w), float(q.l))
		if not f.has("bay") or best.wheels_outside + best.wheels_on_line < f.bay.wheels_outside + f.bay.wheels_on_line: f.bay = best


## Where the four tyres are in a bay. Lines are 10 cm wide.
static func bay_fit(r: Vector2, heading: float, dir: float, w: float, l: float) -> Dictionary:
	var on := 0
	var out := 0
	for q in [Vector2(-0.77, 1.28), Vector2(0.77, 1.28), Vector2(-0.77, -1.28), Vector2(0.77, -1.28)]:
		var p: Vector2 = r + Vector2(cos(heading), -sin(heading)) * q.x + Vector2(sin(heading), cos(heading)) * q.y
		var x := absf(p.x * cos(dir) - p.y * sin(dir)) - w * 0.5
		var y := absf(p.x * sin(dir) + p.y * cos(dir)) - l * 0.5
		var m := maxf(x, y)
		if m > 0.15: out += 1
		elif m > -0.15: on += 1
	return {"wheels_on_line": on, "wheels_outside": out, "angle": rad_to_deg(angle_difference(dir, heading))}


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
