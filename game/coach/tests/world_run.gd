extends Node3D
## Proves each signal on the real rio-10 map: a bad drive is marked, a good one is not.
## godot --headless --xr-mode off --fixed-fps 90 --path . res://coach/tests/world_run.tscn -- [--only=word]
const Run := preload("res://coach/tests/route_run.gd")
const Coach := preload("res://coach/coach.gd")
const Ledger := preload("res://coach/ledger.gd")
const Detectors := preload("res://coach/detectors.gd")
const Adapter := preload("res://coach/adapter.gd")
var w: Node3D
var me = Run.Learner.new()
var line: DriveLine
var led: RefCounted
var det: RefCounted
var ad: RefCounted
var goods: Array = []
var s := 0.0
var v := 0.0
var off := 0.0
var turn := 0.0
var look := true
var old := [0.0, 0.0]
var bad := 0
var total := 0
var only := ""
var trace := false
var signals := false        ## indicate as a good driver would
var logf := {}                ## frame values worth seeing when a case fails

func _ready() -> void:
	for q in OS.get_cmdline_user_args(): if q.begins_with("--only="): only = q.substr(7)
	trace = "--trace" in OS.get_cmdline_user_args()
	w = load("res://world/world.gd").new()
	add_child(w)
	var scene := "rio-10"
	for q in OS.get_cmdline_user_args(): if q.begins_with("--scene="): scene = q.substr(8)
	w.load_scene(scene)
	line = w.route_line
	me.sync_to_physics = false
	me.add_to_group("player_car")
	add_child(me)
	await get_tree().physics_frame
	await cases()
	print("WORLD CASES %d, failed %d" % [total, bad])
	get_tree().quit(1 if bad else 0)

func begin(at: float, mph := 0.0, quiet := true) -> void:
	s = at; v = mph * 0.44704; off = 0.0; turn = 0.0; look = true
	led = Ledger.new(); det = Detectors.new(); ad = Adapter.new()
	goods = []; logf = {}
	var ev: Array = Coach.with_lights(w.data.route)
	det.setup(led, ev, s)
	det.good.connect(func(k, id): goods.append(k))
	pose()
	w.traffic.player = me
	w.car_moved(s)
	w.traffic.want = 0 if quiet else 14
	w.traffic.rule_breakers = false
	ad.setup(me, w)
	for i in 3: await get_tree().physics_frame

func pose() -> void:
	var u := maxf(s, 0.0)
	var p := line.at(u)
	var d := line.dir(u)
	me.speed = v
	me.global_transform = DriveWorld.pose(p.x + cos(d) * off, p.y - sin(d) * off, p.z, d + turn)

## Drive for some seconds. goal in mph, side = metres right of the lane path.
func go(secs: float, goal: float, side := 0.0, brake := 2.5, until := 1e9) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in int(secs / dt):
		if s >= until: return
		var was := v
		v = move_toward(v, goal * 0.44704, (brake if goal * 0.44704 < v else 1.8) * dt)
		s += v * dt * (-1.0 if absf(turn) > 2.0 else 1.0)
		off = move_toward(off, side, 1.1 * dt)
		pose()
		me.accel = lerpf(me.accel, (v - was) / dt, 0.2)
		me.brake = 0.3 if v < was - 0.001 else 0.0
		if look:
			var b := int(ad._t * 1.6) % 5
			me.look_target = ["rear", "right", "left", "shoulder_r", "shoulder_l"][b]
			me.head_yaw = [0.0, 45.0, -45.0, 80.0, -85.0][b]
		me.indicator = _signal() if signals else 0
		await get_tree().physics_frame
		var f: Dictionary = ad.frame(dt)
		for k in ["view", "lane", "stop_bad", "car_lengths", "breach", "hazards", "conflicts", "box", "bay", "passing", "kerb_gap", "slope"]: if f.has(k) and (not f[k] is Array or not f[k].is_empty()): logf[k] = f[k]
		det.step(f)
		if trace and Engine.get_physics_frames() % 90 == 0:
			var m: Dictionary = w.traffic.meeting
			print("     TR s=%.1f v=%.1f off=%.1f wrong=%.2f meet=%s cars=%s" % [s, v, off, float(f.get("wrong_side", 0.0)), "-" if m.is_empty() else "%s d%.0f in%d ent%d clr%d cin%d seen%.1f could%d held%.1f by=%s/%s pin%d" % [m.id, m.dist, int(m.in), int(m.entered), int(m.clear), int(m.clear_in), m.seen_s, int(m.could_wait), m.held_s, m.by, m.why, m.pin],
				w.traffic.cars.map(func(c): return "%d s%.0f v%.1f hold%.0f%s" % [c.id, line.project(c.x, c.y, s, 90).x, c.v, minf(99.0, c.meet.get("hold", 99.0)), " BACK" if c.back else ""])])

func _signal() -> int:
	var n: float = s + 2.1
	for e in det.events:
		if not e.has("sExit") or n > float(e.sExit) - 1.0 or n < float(e.sLine) - 60.0: continue
		if e.kind == "roundabout":
			if n > float(e.get("sPrev", e.sLine)) + 1.0: return -1
			if n < float(e.sLine) or str(e.get("signalOn", "")) == "right": return {"left": -1, "right": 1}.get(str(e.get("signalOn", "")), 0)
		elif e.kind == "turn": return {"left": -1, "right": 1}.get(str(e.get("turn", "")), 0)
	return 0

## Put a real traffic car on the route's own lane, or the nearest lane going the given way.
func put(at: float, back := false, speed := 0.0, stay := 0.0, kind := "car") -> Object:
	var p := line.at(at)
	var d := line.dir(at) + (PI if back else 0.0)
	var best: DriveLine
	var bs := 0.0
	var bd := 6.5
	for l in w.traffic.lines:
		var q: Vector3 = l.project(p.x, p.y)
		if q.z < bd and cos(angle_difference(l.dir(q.x), d)) > 0.9 and q.x > stay and q.x < l.L - 80.0: bd = q.z; best = l; bs = q.x
	if not back: best = line; bs = at
	if best == null: return null
	var c = w.traffic.Car.new()
	w.traffic._id += 1
	c.id = w.traffic._id
	c.line = best; c.s = bs; c.v = speed; c.shy = 1.0
	var want := {"cycle": "cyclist", "motorbike": "motorbike"}.get(kind, "") as String
	var at_pool: int = w.traffic._pool.find_custom(func(q): return str(q.kind).begins_with(want) if want != "" else not str(q.kind).begins_with("cycl") and not str(q.kind).begins_with("motorb"))
	if at_pool < 0: return null
	var got: Dictionary = w.traffic._pool[at_pool]
	w.traffic._pool.remove_at(at_pool)
	c.kind = kind
	c.node = got.node; c.look = got.node.get_node("Look")
	var z: Vector2 = w.traffic.size_of(got.kind)
	c.hl = z.x; c.hw = z.y
	c.node.visible = true
	if kind == "cycle": c.cruise = speed; c.ride = w.traffic._ride_side(c); c.goal = c.ride; c.off = c.ride
	while c.give < best.gives.size() and best.gives[c.give].s < c.s + c.hl: c.give += 1
	w.traffic._pose(c)
	w.traffic.cars.append(c)
	return c

func done(name: String, want: Array, ignore := []) -> void:
	led.finish()
	total += 1
	var got := []
	for q in led.faults:
		var k := "%s/%s/%s" % [q.heading, q.kind, q.severity]
		if not ignore.any(func(z): return k.begins_with(z)): got.append(k)
	got.sort(); want.sort()
	var ok := got == want
	if not ok: bad += 1
	print("%s %s  %s%s" % ["ok  " if ok else "FAIL", name, got, "" if ok else "  wanted %s  saw %s" % [want, str(logf).left(500)]])

func cases() -> void:
	var P := ["position_normal", "mirrors", "signals", "junction", "move_off", "progress", "control_footbrake"]     # not what these cases are about
	for q in [["hazard", _hazard], ["wrongway", _wrong_way], ["stop", _stop], ["view", _look_ahead], ["lane", _lane], ["choice", _choice], ["parallel", _par], ["pullout", _pull_out], ["overtake", _over], ["keepleft", _keep], ["pretend", _pretend], ["basics", _basics], ["emerge", _emerge], ["meet", _meet], ["riders", _bikes], ["breakers", _breakers], ["signals", _signals], ["zebra", _zebra], ["traffic", _traffic], ["strays", _strays]]:
		if only == "" or q[0].contains(only): await q[1].call(P)

func _hazard(P: Array) -> void:
	for late in [false, true]:
		await begin(850.0, 28.0)
		await go(1.0, 28)
		var c: Object = put(s + 75.0, false, 11.0)
		for i in 60:
			if c: c.v = maxf(0.0, c.v - 0.6); c.a = 0.0
			var gap: float = (c.s - 2.0) - c.line.project(me.global_position.x, -me.global_position.z).x - 2.1 if c else 99.0
			if not late and gap < 45.0 or gap < 10.0: await go(0.1, 0, 0.0, 3.2 if not late else 8.0)
			else: await go(0.1, 28)
		done("car ahead stops, driver %s" % ("reacts late" if late else "eases off early"), ["awareness/late/driving"] if late else [], P)

func _wrong_way(P: Array) -> void:
	for wrong in [false, true]:
		await begin(3700.0, 0.0)
		turn = PI if wrong else 0.0
		await go(5.0, 20)
		done("dual carriageway, %s way" % ("wrong" if wrong else "right"), ["signs/breach/serious"] if wrong else [], P)
	for wrong in [false, true]:
		await begin(5790.0, 0.0)
		turn = PI if wrong else 0.0
		await go(4.0, 14)
		done("Vine Island, %s way round" % ("wrong" if wrong else "right"), ["signs/breach/serious"] if wrong else [], P)

func _stop(P: Array) -> void:
	var z := 0.0
	for e in w.data.route.events: if e.kind == "crossing" and e.type == "zebra" and z == 0.0: z = e.sLine
	for q in [["the stop place on the route", w.data.places.normal_stop.sEnd - 1.0, []], ["the zigzags of a zebra", z - 8.0, ["normal_stop/illegal/serious"]], ["just before a side road", 0.0, ["normal_stop/place/driving"]], ["across an entrance", -1.0, ["normal_stop/place/driving"]]]:
		var at: float = q[1]
		if at <= 0.0: at = _mouth(at < 0.0)
		await begin(at - 40.0, 18.0)
		det.ask_stop("n")
		await go(12.0, 18, -0.9, 2.5, at - 16.0)
		await go(15.0, 0, -0.9, 2.0)
		done("pulls up at %s (%d m, %s)" % [q[0], s, logf.get("stop_bad")], q[2], P + ["normal_stop/far", "control_steering"])

## A real side road or entrance on the left of the route, away from route junctions.
func _mouth(service: bool) -> float:
	for u in range(700, 11500, 3):
		if w.data.route.events.any(func(e): return e.kind != "limit" and absf(float(e.s) - u) < 70.0): continue
		var p := line.at(u)
		w.traffic.px = p.x; w.traffic.py = p.y; w.traffic.pdir = line.dir(u)
		w.track.s = u
		var why: String = w.track._bad_place(w.traffic)
		if why == ("driveway" if service else "junction"): return u + (3.0 if service else 1.0)
	return 100.0

func _look_ahead(P: Array) -> void:
	# The shortest view on the route away from junctions.
	var best := 0.0
	var short := 99.0
	var e: Array = w.data.route.events.filter(func(q): return q.kind != "limit")
	await begin(700.0)
	for u in range(700, 11600, 12):
		if e.any(func(q): return absf(float(q.s) - u) < 90.0): continue
		s = u; pose(); w.track.s = u
		var see: float = w.track._see(me)
		if see > 0.0 and see < short: short = see; best = u
	print("     shortest view away from junctions: %d m at %d" % [short, best])
	if short > 60.0:
		print("     NOT PROVED: this route has no blind stretch, so only silly speeds could be marked")
	for fast in ([false, true] if short <= 60.0 else [false]):
		var mph: float = line.speed(best) * 2.237
		if fast: mph = 72.0
		await begin(best - (90.0 if fast else 45.0), mph)
		await go(6.0, mph)
		done("blind bit at %d, %d mph" % [best, mph], ["speed/view/driving"] if fast else [], P + ["speed/limit", "speed/bend"])

func _lane(P: Array) -> void:
	P = P.filter(func(q): return q != "position_normal")
	for wrong in [false, true]:
		await begin(3760.0, 28.0)
		me.indicator = 1
		await go(40.0, 24, -3.4 if wrong else 0.0, 2.0, 3925.0)
		await go(20.0, 12, -3.4 if wrong else 0.0, 2.0, 3943.0)
		me.indicator = 0
		var seen: int = led.chances.get("position_lane", {}).size()
		print("     lane read as ", logf.get("lane"), ", chances ", seen)
		await go(3.0, 12)
		done("Three Tuns, %s lane" % ("left (route needs right)" if wrong else "right"), ["position_lane/choice/driving"] if wrong else [], P + ["position_normal"])

## Every roundabout on this route whose lanes are drawn: in the advised lane, one to each side, and moving late.
func _choice(P: Array) -> void:
	P = P.filter(func(q): return q != "position_normal")
	for e in w.data.route.events:
		if e.kind != "roundabout" or not e.has("approach"): continue
		var a: Dictionary = e.approach
		var said: String = e.get("lane", "")
		var arrows: Array = Coach._arrows(e)
		var way: String = {"left": "left", "right": "right"}.get(e.signalOn, "ahead")
		var known: bool = not arrows.is_empty()
		var width := float(a.width)
		var at := float(e.sLine)
		for k in int(a.n) + 4:
			var late: bool = k >= int(a.n)
			var lane: int = k if not late else int(a.mine)
			if late and (int(a.n) < 3 or not known): continue
			var first: int = lane if not late else (0 if (k - int(a.n)) % 2 == 0 else int(a.n) - 1)       # late: from the left, then from the right
			var blind: bool = k >= int(a.n) + 2              # and again without looking
			await begin(at - 75.0, 20.0 if blind else 24.0)      # steady, so that slowing without a mirror is not marked first
			look = not blind
			if blind: me.look_target = ""; me.head_yaw = 0.0
			await go(20.0, 20 if at - float(a.from) > 30.0 else 10, 0.0, 2.0, minf(float(a.from) + 1.0, at - 24.0))      # not before that lane exists
			await go(20.0, 20 if at - float(a.from) > 30.0 else 8, (first - int(a.mine)) * width, 2.0, at - 24.0)
			await go(20.0, 14, (lane - int(a.mine)) * width, 2.0, at + 1.5)
			var there: String = str(logf.get("lane"))
			await go(4.0, 14)          # then onto the route line, as the road bends away from the lane
			led.finish()
			var bad_lane: bool = known and arrows[lane] != null and way not in arrows[lane]
			var why: Array = led.unsure.keys() if led.get("unsure") is Dictionary else []
			print("     ", e.id, " read as ", there, " off ", snappedf(off, 0.1), " all marks ", led.faults.map(func(q): return "%s/%s/%s@%d" % [q.heading, q.kind, q.severity, int(q.s - at)]), " unsure ", why, " notes ", led.result().notes)
			done("%s advice '%s', lane %d of %d%s" % [e.id, said, lane + 1, int(a.n), " moving late from %d%s" % [first + 1, ", not looking" if blind else ""] if late else ""], ["position_lane/choice/driving"] if bad_lane else ["mirrors_direction/none/driving"] if blind else [], P.filter(func(q): return q != "mirrors") + ["mirrors_speed", "mirrors_signal", "position_normal", "lights", "pedestrian_crossings"])

func _par(P: Array) -> void:
	var m: Dictionary = w.data.places.manoeuvre
	for long in [false, true]:
		await begin(m.s - 5.0)
		var back := 2.04 + (1.3 if not long else 2.5) * 4.04 - 2.02
		var fw := Vector2(sin(m.car.dir), cos(m.car.dir))
		me.global_transform = DriveWorld.pose(m.car.x - fw.x * back, m.car.y - fw.y * back, m.car.h, m.car.dir)
		await get_tree().physics_frame
		await get_tree().physics_frame
		det.begin_manoeuvre("parallel", "m")
		for i in 30:
			await get_tree().physics_frame
			var f: Dictionary = ad.frame(1.0 / 90.0)
			logf = {"car_lengths": f.get("car_lengths"), "kerb_gap": f.get("kerb_gap")}
			det.step(f)
		det.end_manoeuvre()
		done("parallel park ends %.1f lengths back" % logf.car_lengths, ["reverse_park_control/long/driving"] if long else [], ["reverse_park_obs"])

func _pull_out(P: Array) -> void:
	for back in [0.0, 33.0, 26.0, 20.0, 15.0]:      # 0 = let it pass. Then closer until they really have to brake
		await begin(4480.0)
		off = -0.5
		det.set_parked("left")
		await go(4.0, 0, -0.5)
		if back == 0.0:
			put(s + 9.0, false, 11.0)          # one that has just gone past
			await go(3.0, 0, -0.5)
			await go(6.0, 20)
		else:
			await go(0.7, 9)
			put(s - back, false, 12.5)
			await go(6.0, 9)
		await go(3.0, 15)
		if back > 0.0 and not logf.has("conflicts"):
			if back == 15.0: print("     PROVES NOTHING: nobody had to brake")
			continue
		done("moves off %s" % ("after the car has passed" if back == 0.0 else "in front of a car %d m back" % back), [] if back == 0.0 else ["move_off_safely/conflict/" + _sev()], P.filter(func(q): return q != "move_off") + ["following"])
		if back > 0.0: return

func _sev() -> String:
	led.finish()
	for q in led.faults: if q.kind == "conflict": return q.severity
	return "driving"

func _over(P: Array) -> void:
	for wrong in [false, true]:
		await begin(9400.0, 28.0)
		var slow: Object = put(s + 28.0, false, 4.0)
		var onc: Object = put(s + 125.0, true, 11.0) if wrong else null
		for i in 80:
			if slow: slow.v = 4.0; slow.a = 0.0
			await go(0.1, 28, 3.2 if i < 50 else 0.0)
		print("     cars placed: ", slow != null, " ", onc != null)
		done("overtakes %s" % ("with a car coming" if wrong else "on a clear road"), ["judge_overtaking/conflict/" + _sev()] if wrong else [], P + ["clearance", "following", "awareness", "eta"])

## The map has no yellow boxes, solid lines, bays, two-way lane counts or people at side roads yet.
## These put some in, for the test only, to show the reader works the day the map has them.
func _pretend(P: Array) -> void:
	var D: Dictionary = w.data
	var ring := func(at: float, half: float) -> Array:
		var p := line.at(at)
		return [[p.x - half, p.y - half], [p.x + half, p.y - half], [p.x + half, p.y + half], [p.x - half, p.y + half]]
	for stop in [false, true]:
		D.boxes = [{"pts": ring.call(9400.0, 7.0)}]
		await begin(9370.0, 20.0)
		await go(20.0, 20, 0.0, 2.5, 9396.0)
		if stop: await go(6.0, 0, 0.0, 4.0)
		await go(4.0, 20)
		done("PRETEND box, %s" % ("stops in it" if stop else "drives through"), ["markings/box/driving"] if stop else [], P)
	D.erase("boxes")
	for over in [false, true]:
		var pts := []
		for u in range(9380, 9440, 4):
			var p := line.at(u)
			var d := line.dir(u)
			pts.append([p.x + cos(d) * 1.9, p.y - sin(d) * 1.9])
		D.solid = [{"pts": pts}]
		await begin(9370.0, 25.0)
		await go(6.0, 25, 2.4 if over else 0.0)
		done("PRETEND solid line, %s" % ("crossed" if over else "kept left of"), ["markings/solid/serious"] if over else [], P)
	D.erase("solid")
	var real: Array = D.get("bays", [])
	for q in [[0.0, []], [0.42, ["forward_park_control/line/driving"]], [0.9, ["forward_park_control/outside/serious"]]]:
		var p := line.at(9400.0)
		D.bays = [{"x": p.x + cos(line.dir(9400.0)) * q[0], "y": p.y - sin(line.dir(9400.0)) * q[0], "dir": line.dir(9400.0), "w": 2.4, "l": 4.8}]
		await begin(9400.0)
		det.begin_manoeuvre("forward_bay", "m")
		await go(1.0, 0)
		det.end_manoeuvre()
		done("PRETEND bay, %.1f m to one side" % q[0], q[1], P)
	D.erase("bays")
	if real:
		D.bays = real
		for q in [[0.0, []], [0.42, ["forward_park_control/line/driving"]], [1.0, ["forward_park_control/outside/serious"]]]:
			var b: Dictionary = real[real.size() / 2]
			await begin(20.0)
			var h := float(b.dir)
			me.global_transform = DriveWorld.pose(b.x + cos(h) * q[0], b.y - sin(h) * q[0], w.height_at(Vector3(b.x, 60.0, -b.y)), h)
			me.speed = 0.0
			for i in 3: await get_tree().physics_frame
			det.begin_manoeuvre("forward_bay", "m")
			det.step(ad.frame(1.0 / 90.0))
			det.end_manoeuvre()
			done("REAL bay at the test centre, %.1f m to one side" % q[0], q[1], P)
	if not real: D.erase("bays")
	var e: Dictionary = D.route.events.filter(func(z): return z.id.begins_with("roundabout@57"))[0]
	var was := e.duplicate()
	e.merge({"approach": {"from": e.sLine - 90.0, "n": 2, "width": 3.2, "mine": 1, "source": "test", "arrows": [["left", "ahead"], ["right"]]}, "laneSource": "markings seen in imagery", "lane": "right"}, true)
	for wrong in [false, true]:
		await begin(e.sLine - 85.0, 20.0)
		await go(30.0, 15, -3.0 if wrong else 0.0, 2.0, e.sLine + 2.0)
		done("PRETEND lanes at Vine Island, %s lane" % ("left" if wrong else "right"), ["position_lane/choice/driving"] if wrong else [], P + ["lights"])          # whatever the lights happen to show
	e.erase("approach")
	e.merge(was, true)
	var j: Dictionary = D.route.events.filter(func(z): return z.kind == "turn" and z.sLine > 8300.0)[0]
	for wait in [true, false]:
		await begin(j.sLine - 50.0, 20.0)
		var q := {"e": j, "state": "crossing", "t": -99.0, "node": Node3D.new(), "rolled": true, "side": 1, "chance": 0.0, "line": j.sLine, "at": Vector2.ZERO, "dir": 0.0, "half": 3.0}
		add_child(q.node)
		w.people.list.append(q)
		await go(20.0, 8, 0.0, 2.0, j.sLine - 5.0)
		if wait: await go(4.0, 0, 0.0, 3.0)
		w.people.list.erase(q)
		if wait: await go(4.0, 8)
		else:
			w.people.list.append(q)
			await go(4.0, 10)
			w.people.list.erase(q)
		done("PRETEND person crossing the side road, %s" % ("waits" if wait else "drives at them"), [] if wait else ["awareness/ped/serious"], P)


## Pulling out at a give-way line with a car coming along the road being joined.
func _emerge(P: Array) -> void:
	var tried := 0
	for g in w.data.route.events:
		if g.kind != "turn" or g.control != "giveway" or tried >= 9: continue
		var probe := line.at(g.sExit + 10.0)
		for how in [0, 1, 2]:
			var go_out: bool = how > 0
			var hurt := false
			# Pulling out is only a test if the other driver has to brake: try from closer until they do.
			for back in ([45.0] if not go_out else [45.0, 34.0, 25.0, 55.0]):
				await begin(g.sLine - 22.0, 9.0)
				await go(20.0, 9, 0.0, 2.2, g.sLine - (5.0 if how == 2 else 7.5))
				await go(2.5, 0, 0.0, 2.2)
				var c: Object = put(g.sExit + 10.0)
				c.line = null
				for l in w.traffic.lines:
					var q: Vector3 = l.project(probe.x, probe.y)
					if q.z < 1.5 and q.x > 60.0 and q.x < l.L - 90.0 and cos(angle_difference(l.dir(q.x), line.dir(g.sExit + 10.0))) > 0.95 and cos(angle_difference(l.dir(q.x - 25.0), line.dir(g.sLine - 5.0))) < 0.6: c.line = l; c.s = q.x - back
				if c.line == null:
					print("     no traffic along the road at ", g.id)
					w.traffic.cars.clear()
					break
				c.v = 11.0; c.give = 0
				while c.give < c.line.gives.size() and c.line.gives[c.give].s < c.s + c.hl: c.give += 1
				w.traffic._pose(c)
				if not go_out: await go(9.0, 0)
				await go(7.0, 12)
				hurt = logf.has("conflicts")
				if go_out and not hurt and back != 55.0: continue
				tried += 1
				if go_out and not hurt:
					print("     PROVES NOTHING: nobody had to brake at %s, case %d" % [g.id, how])
					break
				print("     entry ", w.traffic.last_entry)
				done("%s, %s" % [g.id, ["lets it pass first", "pulls out on a car", "creeps over the line, then pulls out on a car"][how]], ["junction_obs/conflict/" + _sev()] if go_out and logf.has("conflicts") else [], P.filter(func(a): return a != "junction") + ["junction_speed", "junction_right", "junction_left", "junction_cut", "following", "awareness", "eta", "lights"])
				break


## The zebra 16 m after Three Tuns Island (rio-10, 6595 m), reached the way the learner reaches it: round the island.
func _zebra(_P: Array) -> void:
	var z: Dictionary = w.data.route.events.filter(func(a): return a.get("type", "") == "zebra" and absf(a.sLine - 6595.0) < 5.0)[0]
	var who: Dictionary = w.people.list.filter(func(a): return a.e.id == z.id)[0]
	signals = true
	for how in ["waits for them", "nobody there", "steps up when you are already at the line", "drives past someone waiting", "drives at someone crossing"]:
		await begin(z.sLine - 105.0, 24.0)
		for ped in w.people.list: ped.rolled = true
		var show := func() -> void:
			who.state = "waiting"; who.t = 0.0; who.side = 1
			who.node = w.people._figure(); w.people.add_child(who.node); w.people._place(who, 0.0)
		if how in ["waits for them", "drives past someone waiting"]: show.call()
		await go(20.0, 13, 0.0, 2.0, z.sLine - 27.0)          # to the give-way line and round
		await go(20.0, 13, 0.0, 2.0, z.sLine - 9.0)
		match how:
			"waits for them":
				await go(4.0, 0, 0.0, 2.6)
				while who.state in ["waiting", "crossing"]: await go(0.5, 0)
			"drives at someone crossing":
				show.call()
				who.state = "crossing"; who.t = 1.2
			"steps up when you are already at the line":
				await go(20.0, 13, 0.0, 2.0, z.sLine - 4.0)
				show.call()
		await go(7.0, 20)
		done("zebra after Three Tuns: %s" % how, {"drives past someone waiting": ["pedestrian_crossings/waiting/driving"], "drives at someone crossing": ["pedestrian_crossings/crossing/serious"]}.get(how, []))
		if who.node: w.people._gone(who)
	signals = false


## What the traffic does by itself: nobody turns round in the road, nobody rolls over a give-way line uncleared.
func _traffic(_P: Array) -> void:
	if not w.traffic.has_method("_turns_back"): print("skip traffic: this traffic.gd has no _turns_back yet (it comes with pc-manual)"); return
	total += 3
	# Redhurst Drive (rio-10, 5294 m): the side road must wait. Asking again finds nothing left without a line.
	var lines := func() -> int: return w.traffic.lines.reduce(func(n, l): return n + l.gives.size(), 0)
	var near: int = w.traffic.lines.filter(func(l): return l.gives.any(func(g): var q: Vector3 = l.at(g.s); var r: Vector3 = line.project(q.x, q.y); return r.z < 14.0 and absf(r.x - 5294.0) < 12.0)).size()
	var had: int = lines.call()
	w.traffic._side_roads_give_way(w.data)
	var safe: bool = near > 0 and lines.call() == had
	if not safe: bad += 1
	print("%s side roads across the route wait (%d lines at 5294 m, %d still without)" % ["ok  " if safe else "FAIL", near, lines.call() - had])
	var turns := 0
	for k in w.traffic._cells: for q in w.traffic._cells[k]: if w.traffic._turns_back(w.traffic.lines[q[0]]): turns += 1
	if turns > 0: bad += 1
	print("%s no traffic line in use turns back in the road (%d left out of use)" % ["ok  " if turns == 0 else "FAIL", w.traffic.lines.filter(func(l): return w.traffic._turns_back(l)).size()])
	var rolled := 0
	var held := 0
	for at in [1400.0, 5850.0, 6500.0, 9000.0]:
		await begin(at, 0.0, false)
		var was := {}
		for i in 90 * Engine.physics_ticks_per_second:
			await get_tree().physics_frame
			for c in w.traffic.cars:
				if c.give >= c.line.gives.size(): continue
				var d: float = float(c.line.gives[c.give].s) - c.s - c.hl
				var key := "%d:%d" % [c.id, c.give]
				if d < 6.0 and not c.passed: was[key] = d
				if was.has(key) and was[key] >= -0.3 and d < -0.3 and not c.passed: rolled += 1; was[key] = d
		held += was.size()
	if rolled > 0 or held == 0: bad += 1
	print("%s cars at give-way lines: %d waited, %d rolled over" % ["ok  " if rolled == 0 and held > 0 else "FAIL", held, rolled])
	w.traffic.cars.clear()


## The tarmac under the wheels on Bee Lane, and the pavement beside it.
func _strays(_P: Array) -> void:
	for q in [[0.0, []], [-0.5, []], [-1.6, ["up"]]]:
		await begin(3015.0, 15.0)
		var up := 0
		while s < 3080.0:
			await go(0.1, 15, q[0])
			if absf(off - q[0]) < 0.05: up = maxi(up, int(w.coach_frame(me).get("wheels_up", 0)))
		total += 1
		var ok: bool = (up == 0) if q[1].is_empty() else up > 0
		if not ok: bad += 1
		print("%s Bee Lane, %.1f m from the lane middle: %d wheels up at %d" % ["ok  " if ok else "FAIL", q[0], up, s])


func _basics(P: Array) -> void:
	var ev: Array = w.data.route.events
	var q: Dictionary = ev.filter(func(z): return z.get("stop_id") != null and z.kind == "turn")[1]     # lights, straight ahead
	for run in [false, true]:
		await begin(q.sLine - 60.0, 18.0)
		w.clock = 0.0
		while w.signal_state(q.stop_id) != "red": w.clock += 0.5
		w.clock += 1.0
		if run: await go(12.0, 18)
		else:
			await go(20.0, 14, 0.0, 2.0, q.sLine - 13.0)
			await go(5.0, 0, 0.0, 2.0)
			while w.signal_state(q.stop_id) != "green": await go(0.5, 0)
			await go(6.0, 18)
		done("red light, %s" % ("driven through" if run else "waited for"), ["lights/red/serious"] if run else [], P)
	var z: Dictionary = ev.filter(func(a): return a.get("type", "") == "zebra")[0]
	for ped in w.people.list: ped.rolled = true
	var who: Dictionary = w.people.list.filter(func(a): return a.e.id == z.id)[0]
	for run in [false, true]:
		await begin(z.sLine - 55.0, 20.0)
		who.rolled = true; who.state = "waiting"; who.t = 0.0
		who.node = w.people._figure(); w.people.add_child(who.node); w.people._place(who, 0.0)
		if run: await go(7.0, 20)
		else:
			await go(20.0, 14, 0.0, 2.0, z.sLine - 13.0)
			await go(4.0, 0, 0.0, 2.0)
			while who.state in ["waiting", "crossing"]: await go(0.5, 0)
			await go(6.0, 20)
		print("     praise: ", goods, " all faults: ", led.faults.map(func(a): return "%s/%s" % [a.heading, a.kind]), " waiting ", led._wait.size())
		done("person at a zebra, %s" % ("not stopped for" if run else "waited for"), ["pedestrian_crossings/waiting/driving"] if run else [], P)
	var g: Dictionary = ev.filter(func(a): return a.kind == "turn" and a.control == "giveway")[2]
	for fast in [false, true]:
		await begin(g.sLine - 80.0, 28.0)
		if not fast: await go(20.0, 9, 0.0, 2.2, g.sLine - 4.0)
		else: await go(20.0, 28, 0.0, 2.2, g.sLine - 14.0); await go(5.0, 9, 0.0, 6.5, g.sLine + 3.0)
		await go(4.0, 9)
		done("give-way line approached %s" % ("too fast" if fast else "steadily"), ["junction_speed/fast/driving"] if fast else [], P.filter(func(a): return a != "junction") + ["junction_obs", "junction_right", "junction_left"])
	for wait in [false, true]:
		await begin(g.sLine - 30.0, 14.0)
		await go(20.0, 9, 0.0, 2.2, g.sLine - 6.0)
		await go(9.0 if wait else 3.0, 0, 0.0, 2.2)
		await go(5.0, 9)
		done("clear junction, %s" % ("sits there" if wait else "short pause"), ["progress_hesitation/wait/driving"] if wait else [], P.filter(func(a): return a != "progress") + ["progress_speed"])
	for over in [false, true]:
		await begin(1100.0, 35.0 if over else 30.0)
		await go(8.0, 34.5 if over else 30.0)
		done("30 limit at %s mph" % ("34.5" if over else "30"), ["speed/limit/driving"] if over else [], P)
	for near in [false, true]:
		await begin(850.0, 27.0)
		var c: Object = put(s + (17.0 if near else 32.0), false, 12.07)
		for i in 110:
			if c: c.v = 12.07; c.a = 0.0
			await go(0.1, 27)
		done("follows %s" % ("about one second behind" if near else "over two seconds behind"), ["following/close/driving"] if near else [], P)
	var k: Dictionary = w.data.parked[0]
	for close in [false, true]:
		await begin(float(k.s) - 30.0, 18.0)
		var p := line.project(k.x, k.y, k.s)
		await go(7.0, 18, p.y + float(k.hw) + 0.89 + (0.38 if close else 1.0))
		done("passes a parked car with %s" % ("38 cm" if close else "1 m"), ["clearance/close/driving"] if close else [], P + ["judge_meeting"])


func _keep(P: Array) -> void:
	# A keep-left sign the route passes.
	for q in w.data.signs:
		if q.type != "keepleft": continue
		var p := line.project(q.x, q.y)
		if p.z > 5.0 or cos(angle_difference(q.dir, line.dir(p.x))) < 0.95: continue
		for wrong in [false, true]:
			await begin(p.x - 25.0, 14.0)
			await go(6.0, 14, p.y + 1.9 if wrong else 0.0)
			done("keep-left sign at %d, passed on the %s" % [p.x, "right" if wrong else "left"], ["signs/breach/serious"] if wrong else [], P + ["speed", "control_steering", "eta"])
		return
	print("     no keep-left sign beside the route")


## Someone really pulls out on us. Easing off in time is right; carrying on regardless is not.
func _breakers(P: Array) -> void:
	var Q := P.filter(func(z): return z != "progress") + ["progress_speed", "progress_hesitation", "judge_meeting", "clearance", "following", "lights", "speed", "control_steering", "judge_overtaking", "pedestrian"]
	for how in ["eases off", "does nothing"]:
		var met := 0
		for from in [5000.0, 900.0, 2700.0, 4300.0, 9400.0, 4700.0, 5050.0, 9100.0, 10900.0, 4950.0, 600.0, 3000.0, 5600.0, 9700.0, 1500.0, 4850.0, 11300.0, 5000.0]:
			await begin(from, 26.0, false)
			w.traffic.only_rule = "pulls_out"; w.traffic.rule_every = Vector2(500, 500); w.traffic._rule_t = 0.0; w.traffic._breaker = null; w.traffic._rule = ""; w.traffic.broken.clear(); w.traffic.rule_breakers = true
			var n := 0
			while w.traffic.broken.is_empty() and n < 200:
				n += 1
				await go(0.1, 26)
			if w.traffic.broken.is_empty(): continue
			var id: int = w.traffic.broken[0].id
			var gone := false
			for i in 110:
				var c: Array = w.traffic.cars.filter(func(z): return z.id == id)
				var gap := 99.0
				if c.is_empty() and i < 40: gone = true; break
				if not c.is_empty():
					var z: Vector3 = line.project(c[0].x, c[0].y, s, 120)
					if absf(z.y) < 3.5 and z.x > s:
						gap = z.x - s - 2.1 - c[0].hl
						c[0].v = 0.0 if absf(z.y) < 0.8 else minf(c[0].v, 2.0)          # and then stalls across our lane, so doing nothing cannot end well
				await go(0.1, 26 if how == "does nothing" or gap > 45.0 else 4, 0.0, 3.0)
				if gap < 1.0:              # the stand-in cannot crash by itself: report it as the real car does
					ad._bump = {"kind": "vehicle", "id": id, "speed": v}
					v = 0.0
					await go(1.0, 0)
					break
			if gone:
				print("     SKIPPED, the car vanished in view (its line ends there): ", w.traffic.broken[0])
				continue
			met += 1
			print("     pulled out at ", w.traffic.broken[0], " praise ", goods, " conflicts ", str(logf.get("conflicts")).left(200), " hazards ", logf.get("hazards"))
			led.finish()
			var got: Array = led.faults.map(func(q): return "%s/%s/%s" % [q.heading, q.kind, q.severity]).filter(func(k): return not Q.any(func(z): return k.begins_with(z)))
			if how == "eases off" and "hazard" not in goods: got.append("no praise for easing off")
			done("someone pulls out at %d, learner %s" % [w.traffic.broken[0].s, how], got if how == "does nothing" and got.any(func(z): return z.begins_with("awareness") or z.begins_with("eta")) else [] if how == "eases off" else ["awareness or eta"], Q)
			if met >= 2: break
		if met == 0: print("     PROVES NOTHING: nobody pulled out")


## Cyclists and motorbikes from the real traffic. Room is measured from the car's side to the rider.
func _bikes(P: Array) -> void:
	var Q := P.filter(func(z): return z != "junction") + ["clearance", "awareness", "eta"]
	for q in [["cycle", 1.9, []], ["cycle", 1.2, ["judge_overtaking/rider/driving"]], ["cycle", 0.6, ["judge_overtaking/rider/serious"]], ["motorbike", 1.6, []], ["motorbike", 0.3, ["judge_overtaking/rider/serious"]]]:
		await begin(9400.0, 24.0)
		var c: Object = put(s + 32.0, false, 5.0, 0.0, q[0])
		if c == null: print("     no ", q[0], " to be had"); continue
		for i in 130:
			c.v = 5.0; c.a = 0.0
			var ahead: float = c.s - s
			var lat: float = line.project(c.x, c.y, s, 60).y
			await go(0.1, 24, maxf(0.0, lat + c.hw + 0.89 + q[1]) if ahead > -9.0 else 0.0)
		print("     praise ", goods)
		done("%s at 11 mph, passed with %.1f m" % [q[0], q[1]], q[2], Q)
		if q[2].is_empty(): done_praise("rider")
	for close in [false, true]:
		await begin(9400.0, 14.0)
		var c: Object = put(s + (22.0 if not close else 9.5), false, 6.2, 0.0, "cycle")
		if c == null: continue
		for i in 110:
			c.v = 6.2; c.a = 0.0
			await go(0.1, 13.9)
		print("     praise ", goods)
		done("stays behind a cyclist, %s" % ("on their back wheel" if close else "well back"), ["following/rider/driving"] if close else [], Q)
	# A left turn off the main road, with a cyclist going straight on beside us.
	for g in w.data.route.events:
		if g.kind != "turn" or g.turn != "left" or g.get("emerge", false) or str(g.get("control", "none")) != "none": continue
		var main: DriveLine
		var at := 0.0
		for l in w.traffic.lines:
			var u: Vector3 = l.project(line.at(g.sLine - 12.0).x, line.at(g.sLine - 12.0).y)
			if u.z < 1.5 and u.x > 60.0 and u.x < l.L - 90.0 and cos(angle_difference(l.dir(u.x), line.dir(g.sLine - 12.0))) > 0.95 and cos(angle_difference(l.dir(u.x + 45.0), line.dir(g.sLine - 12.0))) > 0.9: main = l; at = u.x
		if main == null: continue
		for how in ["waits", "cuts in", "hook", "squeezes past"]:
			var wait: bool = how == "waits"
			await begin(g.sLine - 70.0, 18.0)
			signals = true
			var c: Object = put(g.sLine - 40.0, false, 5.0, 0.0, "cycle")
			if c == null: continue
			c.line = main; c.s = at - {"waits": 30.0, "cuts in": 45.0, "hook": 26.0, "squeezes past": 29.0}[how]; c.give = 0
			while c.give < main.gives.size() and main.gives[c.give].s < c.s + c.hl: c.give += 1
			w.traffic._pose(c)
			if wait:
				await go(20.0, 9, 0.0, 2.0, g.sLine - 9.0)
				await go(4.0, 0, 0.0, 2.5)
			else:
				var lat: float = line.project(c.x, c.y, s, 60).y
				var side: float = lat + c.hw + 0.89 + 1.8
				await go(20.0, 21, side, 2.0, g.sLine - 20.0)
				await go(20.0, 12, 0.0, 3.5, g.sLine)
			await go(12.0, 11, 0.0, 2.0)
			signals = false
			print("     praise ", goods, " conflicts ", logf.get("conflicts"))
			done("%s, turns left, %s" % [g.id, {"waits": "lets the cyclist go on first", "cuts in": "just after passing a cyclist", "hook": "across a cyclist beside", "squeezes past": "after squeezing past, cyclist has to stop"}[how]], {"waits": [], "cuts in": ["judge_overtaking/cutoff/driving"], "hook": ["junction_obs/hook/serious"], "squeezes past": ["junction_obs/hook/serious"]}[how], Q + ["speed", "junction_left"])
		break


## A parked car on our side and a queue coming the other way, on the real road (the stand-off the learner saw).
func _meet(_P: Array) -> void:
	signals = true
	var Q := []                # nothing is hidden: any wrong mark fails the case
	for k in w.data.parked.filter(func(q): return q.get("role", "") != "manoeuvre" and q.s > 7900.0 and q.s < 8300.0):
		var p := line.project(k.x, k.y, k.s)
		var out: float = p.y + float(k.hw) + 0.89 + 0.9
		for how in ["clear road", "waits", "waits 30 s", "pulls out and stops", "drives on"]:
			await begin(p.x - 75.0, 20.0)
			det.ask_stop("x")
			var c: Array = []
			if how != "clear road": for i in 3: c.append(put(p.x + 45.0 + i * 11.0, true, 7.0))
			print("     oncoming placed: ", c.filter(func(q): return q != null).size())
			var stops := p.x - 31.0
			if how.begins_with("waits"):
				await go(20.0, 15, 0.0, 2.0, stops - 6.0)
				await go(4.0, 0, 0.0, 2.0)
				if how == "waits 30 s": await go(30.0, 0, 0.0, 2.0)
				var n := 0
				while n < 60 and not w.traffic.meeting.get("clear", true):
					n += 1
					await go(0.5, 0)
			elif how == "pulls out and stops":
				await go(20.0, 18, out, 2.0, p.x - 21.0)
				await go(9.0, 0, out, 5.0)
			var held := 0.0
			var u := 0
			while s < p.x + 30.0 and u < 200:
				u += 1
				# Never drive through a car: wait nose to nose.
				var jam: bool = w.traffic.cars.any(func(q): return (Vector2(q.x - w.traffic.px, q.y - w.traffic.py).length() < 9.0 + v * v / 8.0) and cos(angle_difference(q.dir, w.traffic.pdir)) < -0.5 and Vector2(q.x - w.traffic.px, q.y - w.traffic.py).dot(Vector2(sin(w.traffic.pdir), cos(w.traffic.pdir))) > 0.0 and absf(Vector2(q.x - w.traffic.px, q.y - w.traffic.py).dot(Vector2(cos(w.traffic.pdir), -sin(w.traffic.pdir)))) < 2.3)
				held += 0.2 if jam else 0.0
				await go(0.2, 0 if jam else 18, out if s < p.x + 6.0 else 0.0, 6.0 if jam else 2.0)
			await go(3.0, 18)
			print("     nose to nose %.1f s, praise %s, all %s" % [held, goods, led.faults.map(func(q): return q.heading + "/" + q.kind + "/" + q.why) + led._wait.map(func(q): return q.heading + "/" + q.kind + "/" + q.why)])
			var sev := "serious"
			for q in led.faults + led._wait: if q.heading == "judge_meeting" and q.severity == "dangerous": sev = "dangerous"
			done("parked car at %d, %s" % [p.x, how], ["judge_meeting/conflict/" + sev] if how in ["pulls out and stops", "drives on"] else [], Q)
			if how.begins_with("waits"): done_praise("gave_way")

	signals = false

func done_praise(kind: String) -> void:
	total += 1
	if not goods.has(kind): bad += 1
	print("%s praise for %s: %s" % ["ok  " if goods.has(kind) else "FAIL", kind, goods])


## Every set of lights on the route: stop behind the painted line, stop over it, drive through red, drive through green.
func _signals(P: Array) -> void:
	for q in line.stops:
		for how in ["stops just behind", "stops over", "red, drives through", "green"]:
			await begin(float(q.s) - 60.0, 18.0)
			w.people.reset()
			for ped in w.people.list: ped.rolled = true          # nobody crossing: only the lights matter here
			w.clock = 0.0
			var n := 0
			var want := "green" if how == "green" else "red"
			while w.signal_state(q.id) == want and n < 600: w.clock += 0.25; n += 1
			while w.signal_state(q.id) != want and n < 1200: w.clock += 0.25; n += 1
			w.clock += 0.5
			var at: float = float(q.s) - 2.1 + (0.8 if how == "stops over" else -0.3)     # car centre when the nose is there
			if how.begins_with("stops"):
				var red: float = w.clock
				for i in 80:           # hold it at red until we have stopped
					w.clock = red
					if s < at - 6.0: await go(0.25, 12, 0.0, 2.0, at - 6.0)
					elif s < at - 0.15: await go(0.25, 3, 0.0, 2.5, at - 0.15)
					else: break
				await go(2.0, 0, 0.0, 6.0)
				var nose: float = s + 2.1 - float(q.s)
				n = 0
				while w.signal_state(q.id) != "green" and n < 200: n += 1; await go(0.5, 0)
				await go(6.0, 18)
				print("     nose %.2f m past the line, waited %.1f s" % [nose, n * 0.5])
			else: await go(9.0, 18)
			done("lights at %.0f, %s" % [q.s, how], ["lights/over/driving"] if how == "stops over" else ["lights/red/serious"] if how.begins_with("red") else [], P)
