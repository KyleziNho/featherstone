extends SceneTree
## Drives the mock test in the REAL game: real menu, real car and pedals, real traffic, real marking.
## The driver is careful: it looks all round, signals as the route says, waits for traffic.gap(), and never speeds.
##   godot --headless --xr-mode off --fixed-fps 90 --path game -s res://tests/full_mock.gd -- --mute --flat [--from=3150 --to=4130]
## Without --from it starts at the menu, answers the tell-me card, and drives to the report (12 km: many minutes).
##   --pause_at=<s>    pause there, go to the menu, resume from disk, carry on (not with --from: the game does not save those)
##   --after=<style>   drive in this style after the resume
##   --style=<x>       good, nolook, nosignal, nogap (does not wait for gaps), late (looks only once a second)
##   --route=<id>      rio-10 (default), rio-5, rio-8
##   --lift=<m>        hold this far right of the lane line      --seedcars=<n>   different traffic
##   --wrong_at=<s>    put the car on another road there, then follow the way back       --trace   a line every 10 s
##   --rules=<n>     drivers who break a rule, n to 2n seconds apart, also with --from      --only_rule=<name>  just that one (see traffic.gd, RULES)
## --simvr in place of --flat marks as if a headset were on with no controllers found.
## Set APPDATA to an empty folder first: this writes real save files.
var main; var a := {}
var route := "rio-10"
var car; var w; var line; var coach
var going := false; var t := 0.0; var s := 0.0
var nose := 0.0; var beat := 0; var give := 0; var still := 0.0; var worst_still := 0.0
var stops := []; var lines := []; var faults := []; var conf := []
var off_max := 0.0; var up_t := 0.0; var up_at := []; var tight := []
var did_pause := false; var over := false; var res := {}; var asked := 0
var last_st := 0.0; var max_mph := 0.0; var waits := []; var wait_t := 0.0
var left := 0; var said_wait := {}; var off_t := 0.0; var was_clear := false; var flips := []; var shown := 0.0; var box := []; var boxed := -99.0; var wrong_t := -1.0; var other = null; var back := false
var out := 0.0; var out_to := 0.0      # metres right of the lane, to give a cyclist room
var bar := []; var bar_back := 0.0; var pops := []; var pop_bad := []
const LOOKS := ["rear", "right", "left", "shoulder_r", "shoulder_l"]
const YAWS := [-20.0, 45.0, -45.0, 85.0, -88.0]


func _initialize() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	route = a.get("route", route)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	physics_frame.connect(_tick)
	_go()


func wait(x: float) -> void: await create_timer(x).timeout
func ok(what: String, c: bool, x: Variant = "") -> void: print("ok   " if c else "FAIL ", what, "  ", x)
func press(k: Key) -> void:
	for d in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k; e.pressed = d
		root.push_input(e)
	await process_frame


func _hook() -> void:
	if a.has("simvr"): main.rig.sim_state = {"tracked": [false, false]}      # headset on, controllers missing
	car = main.car; w = main.world; line = w.route_line; coach = main.coach
	if a.has("seedcars"): w.traffic._rng.seed = int(a.seedcars); w.people._rng.seed = int(a.seedcars) + 5
	coach.say.connect(func(x): lines.append("%d %s" % [s, x]))
	coach.fault.connect(func(f): faults.append(f); print("FAULT s=%d t=%d %s %s/%s root=%s place=%s why=%s | mph %.1f lat %.2f last_entry %s" % [f.s, f.t, f.severity, f.heading, f.kind, f.root, f.place, f.why, car.speed_mph, w.track.lat, w.traffic.last_entry]); _box())
	coach.finished.connect(func(r): res = r; over = true)
	if not w.track.left_route.is_connected(_left): w.track.left_route.connect(_left)
	if not car.bumped.is_connected(_bump):
		car.bumped.connect(_bump)
		car.kerb.connect(func(k): print("KERB s=%d t=%d %.2f lat %.2f mph %.1f" % [s, t, k, w.track.lat, car.speed_mph]))
	if a.has("rules"): w.traffic.rule_breakers = true; w.traffic.rule_every = Vector2(float(a.rules), float(a.rules) * 2.0); w.traffic._rule_t = 5.0
	if a.has("only_rule"): w.traffic.only_rule = a.only_rule
	var w_ = main.rewards
	if not w_.pop.popped.is_connected(_popped): w_.pop.popped.connect(_popped)
	give = 0


func _popped(kind: String, _icon: String, words: String) -> void:
	pops.append([int(s), kind, words])
	print("POP s=%d t=%d %s: %s" % [s, t, kind, words])
	if main._cap_left > 0.0 or t - coach.detectors._haz_t < 2.0 or main.settings.exam: pop_bad.append(int(s))
	for q in faults: if q.t > coach.detectors.t - 5.0: pop_bad.append(int(s))


## Pedal that holds this speed, and pedal that slows by this much (m/s2).
func _hold(v: float) -> float: return pow(clampf((v - Feel.CRUISE_BASE) / Feel.CRUISE_SPAN, 0.0, 1.0), 1.0 / Feel.CRUISE_CURVE)
func _press(slow: float) -> float:
	var x := 0.0
	while x < 0.85 and Feel.brake_bite(x) * Feel.BRAKE_MAX < slow: x += 0.01
	return x


func _bump(o: Object, speed: float) -> void:
	var c = null
	for q in w.traffic.cars: if q.node == o: c = q
	print("BUMP s=%d t=%d by %s into %.1f mine %.1f %s" % [s, t, o, speed, car.speed, "" if c == null else "car %d v %.1f passed %s turn %d" % [c.id, c.v, c.passed, rad_to_deg(angle_difference(-car._yaw, c.dir))]])


func _box() -> void:
	if t - boxed < 5.0: return
	boxed = t
	for q in box: print("BOX", q)


func _left() -> void:
	left += 1
	print("LEFT ROUTE at ", s)


func _go() -> void:
	await wait(1.5)
	var t0 := Time.get_ticks_msec()
	if a.has("from"):
		main.start_level(route, {"from_s": float(a.from), "seed": int(a.get("seedcars", 3))})
	else:
		ok("menu is open", main.panel.visible and main.state == 0, main.panel.cards.map(func(c): return c.id))
		if a.has("simvr"): main._chosen("mock")  # in a headset the menu starts on Headset check
		else:                                      # Mock test is straight below Carry on
			if main.panel.cards[0].id == "first": main._chosen("not_now")      # the very first start offers the controls
			await wait(0.3)
			await press(KEY_DOWN)
			ok("down from Carry on is Mock test", main.panel.cards[main.panel.index].id == "mock")
			await press(KEY_ENTER)
			await wait(0.8)
		if not main._starting: main._chosen("go:" + route)      # more than one route to pick from
		main.level.seed = int(a.get("seedcars", 3))     # the same questions and stops each time
	while main._starting or main.state != 1: await process_frame
	print("LOAD ", Time.get_ticks_msec() - t0, " ms")
	_hook()
	if not a.has("from"):
		await wait(0.5)
		ok("tell-me card shown", main.panel.visible and not main.card_open.is_empty(), main.card_open.get("q", ""))
		var right: int = main.coach.examiner._tell_right
		for i in right: await press(KEY_DOWN)
		await press(KEY_ENTER)
		await wait(0.8)
		ok("tell-me answered right", main.coach.examiner._wrong == 0 and main.coach.examiner.phase == "drive", "wrong=%d" % main.coach.examiner._wrong)
	else: s = float(a.from)
	going = true
	while not over:
		await process_frame
		if coach.examiner.phase == "done" and going:       # hand back the pedals, so the report is saved
			going = false
			car.set_robot(null)
			car.hold = true
		if a.has("pause_at") and not did_pause and s > float(a.pause_at) and car.speed < 14.0 and coach.detectors.act.is_empty():
			did_pause = true
			await _pause_and_resume()
			if a.has("after"): a.style = a.after
		if a.has("to") and s > float(a.to): break
	going = false
	if over:
		car.set_robot(null)
		await wait(4.0)
		ok("report page opens", main.state == 3 and main.panel.visible, main.panel.cards.map(func(c): return c.id))
		ok("report kept on disk", a.has("nosave") or FileAccess.file_exists("user://last-report.dat"))
		ok("resume file gone", not FileAccess.file_exists("user://resume.dat"))
		print("REPORT ", res.why, " | couldn't tell: ", res.couldnt_tell.map(func(h): return h.name), " | not tested: ", res.not_tested.size())
		print("HEADINGS ", res.headings.map(func(h): return [h.id, h.chances, h.missed, h.unsure]))
	_done("finished" if over else "end of section")


## As a player: Escape, Menu, Resume.
func _pause_and_resume() -> void:
	going = false
	car.set_robot(null)                            # a robot at the wheel stops saving
	var at: Vector3 = car.global_position
	var before: Dictionary = coach.ledger.counters()
	var secs: float = coach.detectors.t
	var mph: float = car.speed_mph
	await press(KEY_ESCAPE)
	var saves: bool = not a.has("nosave")
	ok("paused", main.state == 2 and (not saves or FileAccess.file_exists("user://resume.dat")))
	await wait(1.0)
	ok("still while paused", car.global_position.distance_to(at) < 0.5, car.global_position.distance_to(at))
	var kept := {"resume": coach.save_state(), "pose": car.global_transform, "seed": main.level.seed}
	main._chosen("menu")
	await process_frame
	if saves: ok("menu offers Resume", main.panel.cards[0].id == "resume_test" and not main.panel.cards[0].get("off", false))
	if saves: main._chosen("resume_test")
	else: main.start_level(route, kept)
	await process_frame
	while main._starting or main.state != 1: await process_frame
	_hook()
	await physics_frame
	await physics_frame
	ok("resumes in place", car.global_position.distance_to(at) < 1.5, "%.2f m away, was doing %.0f mph" % [car.global_position.distance_to(at), mph])
	ok("counters kept", coach.ledger.counters() == before, before)
	ok("clock kept", absf(coach.detectors.t - secs) < 12.0, [secs, coach.detectors.t])
	going = true


func _tick() -> void:
	if not going or main.state != 1 or not main.card_open.is_empty(): return
	var dt := 1.0 / Engine.physics_ticks_per_second
	t += dt
	var tr = w.track
	var x: float = car.global_position.x
	var y: float = -car.global_position.z
	var yaw: float = -car._yaw
	var v: float = absf(car.speed)
	var p: Vector3 = line.project(x, y, s, 40)
	if p.z < 12.0: s = p.x
	if a.has("wrong_at") and s > float(a.wrong_at) and wrong_t < 0.0:
		wrong_t = t
		var best := {}
		for q in w.data.graph.edges:      # a road close by that heads well away from the route
			if best.is_empty() and float(q.L) > 60.0 and Vector2(q.pts[0][0] - x, q.pts[0][1] - y).length() < 60.0 and line.project(q.pts[-1][0], q.pts[-1][1], s, 200).z > 40.0: best = q
		if best.is_empty(): _stuck("no other road near here"); return
		var l := RouteTrack._lane_line(best.pts.map(func(z): return Vector3(z[0], z[1], z[2])), best.pts.map(func(_z): return float(best.off)))
		var o := l.at(25.0)
		car.reset_to(DriveWorld.pose(o.x, o.y, o.z, l.dir(25.0)))
		other = l
		print("WRONG TURN at s=%d" % s)
		return
	if wrong_t >= 0.0 and not back:
		if tr.off_route and tr.way_back: other = tr.way_back
		if tr.s >= 0.0 and t - wrong_t > 3.0: back = true; s = tr.s; give = 0; print("BACK ON ROUTE at s=%d after %d s" % [s, t - wrong_t])
		else:
			var u: Vector3 = other.project(x, y)
			var q: Vector3 = other.at(u.x + 4.0 + v * 0.5)
			var turn := angle_difference(yaw, atan2(q.x - x, q.y - y))
			car.set_robot({"steer": clampf(turn * 1.6, -1.0, 1.0), "throttle": 0.35 if v < 6.0 - absf(turn) * 5.0 else 0.0, "brake": 0.25 if v > 7.0 or (absf(turn) > 0.5 and v > 3.5) else 0.0, "indicator": 0, "reverse": false})
			if t - wrong_t > 200.0: _stuck("did not get back in 200 s")
			return
	nose = s + 2.1
	off_max = maxf(off_max, absf(p.y))
	max_mph = maxf(max_mph, car.speed_mph)
	var style: String = a.get("style", "good")
	var room := 1e9                                 # clear road ahead of the nose
	var top: float = minf(line.speed(s), line.speed(s + v * 0.7))
	for k in range(2, 45, 2):                       # slow in time for what is ahead
		var u: float = line.speed(s + k)
		if u < top: top = minf(top, sqrt(u * u + 2.0 * 1.3 * k))
	while give < line.gives.size() and line.gives[give].s < nose - 0.3:
		give += 1
		print("GIVE s=%d entry %s | %s" % [s, w.traffic.last_entry, flips])
		flips = []; was_clear = false
		if wait_t > 0.5: waits.append([int(s), snappedf(wait_t, 0.1)])
		wait_t = 0.0
	# lights
	for q in line.stops:
		var g: float = q.s - nose
		if g < -0.8 or g > 80.0: continue
		var st: String = w.signal_state(q.id)
		if st == "green" or (st == "amber" and v * v / 5.0 > g): continue
		room = minf(room, g - 0.9)
	# people at zebras, and anyone crossing (or waiting to cross) the road we turn into
	for q in w.people.list:
		if q.e.kind == "turn" and q.state in ["waiting", "crossing"]:
			var to_them: float = float(q.line) - nose
			if to_them > -1.0 and to_them < 45.0: room = minf(room, maxf(0.0, to_them - 0.9))
		var g: float = q.e.sLine - nose
		if g > -0.5 and g < 45.0 and q.state in ["waiting", "crossing"] and q.e.get("type", "") == "zebra": room = minf(room, g - 0.9)
	# give way
	if give < line.gives.size() and style != "nogap":
		var g: float = line.gives[give].s - nose
		if g < 25.0 and g > 0.0:
			var clear_now: bool = not tr._gap.is_empty() and tr._gap.clear
			if clear_now != was_clear:
				was_clear = clear_now
				flips.append("%.1f m %s at %.1f m/s t=%.1f need %.1f car %s" % [g, "CLEAR" if clear_now else "not clear", v, t, tr._gap.get("need", -1.0), tr._gap.get("id", "-")])
			top = minf(top, sqrt(pow(float(a.get("roll", 3.0)), 2.0) + 2.0 * 1.3 * maxf(0.0, g - 1.0)))
			if not (not tr._gap.is_empty() and tr._gap.clear) and (g > v * v / 9.0 + 0.1 or v < 0.5):
				room = minf(room, g - 0.5)
				if v < 0.3: wait_t += dt
	# a parked car on our side: wait for whoever is coming
	if style != "nogap": room = minf(room, w.traffic.meet_room(line, s, v))
	out_to = w.traffic.pass_rider(line, s, v, Feel.HALF_LENGTH, Feel.HALF_WIDTH, out_to, 0) if style != "nogap" else 0.0
	out = move_toward(out, out_to, v * 0.16 * dt)
	# anyone in the way
	for c in w.traffic.cars:
		if absf(c.x - x) > 75.0 or absf(c.y - y) > 75.0: continue
		# Someone about to cross or join in front: a careful driver eases off before it is a problem.
		if style != "nogap" and c.v > 0.5 and (c.passed or not c.fixed) and v > 2.0:
			for k in range(1, 8):
				var tau := k * 0.4
				var mine: Vector3 = line.at(s + v * tau)
				var o: Vector3 = c.line.at(minf(c.line.L, c.s + c.v * tau))
				if Vector2(mine.x - o.x, mine.y - o.y).length() < 2.4:
					room = minf(room, maxf(0.0, v * tau - 5.0 + (c.v * c.v / 3.2 if cos(angle_difference(c.line.dir(minf(c.line.L, c.s + c.v * tau)), line.dir(s + v * tau))) > 0.5 else 0.0)))
					break
		var same := cos(angle_difference(c.dir, yaw))
		for k in range(0, 40):
			var q: Vector3 = line.at(s + 2.0 + k * 1.6)
			var aside: float = minf(out, out_to) if c.kind == "cycle" else maxf(out, out_to)
			var qd: float = line.dir(s + 2.0 + k * 1.6)
			q.x += cos(qd) * aside; q.y -= sin(qd) * aside
			var wide: float = 0.45 if c.kind == "cycle" and same > 0.6 else 0.0      # 1.5 m of room, or stay behind
			var hit := false
			for m in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				if Vector2(c.x + sin(c.dir) * m * (c.hl - 0.7) - q.x, c.y + cos(c.dir) * m * (c.hl - 0.7) - q.y).length() < c.hw + 1.0 + wide: hit = true
			if hit:
				room = minf(room, k * 1.6 - 3.0 + (c.v * c.v / 3.2 - v * 1.5 if same > 0.5 and c.v > 2.0 else 0.0))
				break
	# never queue on a crossing: wait before it until there is room beyond it
	for e in w.data.route.events:
		if e.kind != "crossing": continue
		var g: float = float(e.sLine) - nose
		if g > 0.3 and g < 30.0 and room > g - 0.5 and room < g + 8.0: room = maxf(0.0, g - 0.9)
	# what the examiner asked for
	var det = coach.detectors
	var ex = coach.examiner
	var pull := 0.0
	var backing := false
	if not det.stopping.is_empty() or s > line.L - 55.0: room = minf(room, maxf(0.0, _park_room())); pull = 1.0
	if not det.estop.is_empty(): room = 0.0
	if not ex._man.is_empty():
		room = 0.0
		# Not a real parallel park: a short straight reverse, enough for the examiner to finish it.
		if ex._man.step == "go" and ex._man.far < 3.4 and v < 2.0: backing = true
	if coach.running and det.parked and t < 6.0: room = 0.0
	var vt := top
	if room < 1e8: vt = minf(top, sqrt(maxf(0.0, 2.0 * 1.6 * (room - 0.3 - v * 0.15))))
	# pedals
	var err := vt - v
	var gas := 0.0
	var br := 0.0
	if vt < 0.3 and v < 1.0: br = 0.35
	elif err > 0.0: gas = clampf(_hold(v) + err * 0.35, 0.06, 0.85)
	elif err < -0.1 or room < 25.0: br = _press(clampf(-err * 4.0, 0.05, 5.0))
	else: gas = _hold(v)
	if not det.estop.is_empty(): gas = 0.0; br = 1.0
	# steering: aim at the lane line a little ahead of the rear axle
	var side := float(a.get("lift", 0.0)) + out
	if pull > 0.0: side = clampf(float(tr.lat) - float(coach.last_frame.get("kerb_gap", 0.35)) + 0.35, -1.6, 0.6)
	var ld := clampf(2.6 + 0.55 * v, 3.4, 11.0)
	var aim: Vector3 = line.at(s - 1.27 + ld)
	var ad: float = line.dir(s - 1.27 + ld)
	var rx := x - sin(yaw) * 1.275
	var ry := y - cos(yaw) * 1.275
	var dx := aim.x + cos(ad) * side - rx
	var dy := aim.y - sin(ad) * side - ry
	var e := angle_difference(yaw, atan2(dx, dy))
	var kw := 2.0 * sin(e) / maxf(1.0, sqrt(dx * dx + dy * dy))
	var st := clampf(atan(kw * Feel.WHEELBASE * (1.0 + Feel.UNDERSTEER * v * v)) / Feel.MAX_ROAD_WHEEL, -1.0, 1.0)
	if absf(st) > 0.97 and (tight.is_empty() or s - tight[-1] > 8.0): tight.append(int(s))
	# show me
	if ex._show_state == "asked":
		shown += dt
		if shown > 3.0: main._control(ex._show); shown = -99.0
	# signals
	var ind := 0
	if det.parked: ind = 1
	elif pull > 0.0: ind = -1
	for ev in det.events:
		if ev.kind not in ["turn", "roundabout"]: continue
		var at := float(ev.sLine)
		var out := float(ev.sExit)
		if nose < at - 65.0: break
		if nose > out: continue
		var on := str(ev.get("signalOn", "none"))
		if ev.kind == "roundabout" and on != "left" and nose > float(ev.sPrev) + (0.0 if out - float(ev.sPrev) > 12.0 else -6.0): on = "left"
		ind = {"left": -1, "right": 1}.get(on, 0)
		break
	if ind == 0 and out_to > 0.5 and out < 0.5: ind = 1
	if style == "nosignal": ind = 0
	car.set_robot({"steer": st, "throttle": gas, "brake": br, "indicator": ind, "reverse": false} if not backing else {"steer": 0.0, "throttle": 0.0 if v > 0.8 else 0.2, "brake": 0.0, "indicator": -1, "reverse": true})
	# head
	beat = int(t * 1.6) % 5
	car.look_target = "" if style == "nolook" else LOOKS[beat]
	car.head_yaw = 0.0 if style == "nolook" else YAWS[beat]
	# notes
	var f: Dictionary = coach.last_frame
	if not f.is_empty():
		for c in f.get("conflicts", []): print("CONFLICT s=%d t=%d %s entry=%s" % [s, t, c, w.traffic.last_entry])
		if int(f.get("wheels_up", 0)) > 0:
			up_t += dt
			if up_at.is_empty() or s - up_at[-1][1] > 3.0: up_at.append([int(s), int(s), f.wheels_up, snappedf(float(f.get("lat", 0)), 0.01), snappedf(float(f.get("kerb_gap", 9)), 0.01)])
			else: up_at[-1][1] = int(s); up_at[-1][2] = maxi(up_at[-1][2], f.wheels_up)
	var pr = main.rewards.progress
	if int(t * 90.0) % 90 == 0:
		if not bar.is_empty(): bar_back = maxf(bar_back, bar[-1][1] - pr.fraction)
		bar.append([t, pr.fraction, pr.minutes])
	# black box: the last 6 s of everyone near, printed when something goes wrong
	if int(t * 90.0) % 27 == 0:
		var near := []
		for c in w.traffic.cars:
			var r := Vector2(c.x - x, c.y - y)
			if r.length() < 32.0: near.append("car %d ahead %.0f right %.0f turn %d v %.1f a %.1f give=%s passed=%s fixed=%s" % [c.id, r.x * sin(yaw) + r.y * cos(yaw), r.x * cos(yaw) - r.y * sin(yaw), rad_to_deg(angle_difference(yaw, c.dir)), c.v, c.a, c.line.gives[c.give].kind if c.give < c.line.gives.size() else "-", c.passed, c.fixed])
		box.append("  t=%.1f s=%.1f v=%.1f room=%.1f | %s" % [t, s, v, minf(room, 999.0), "; ".join(near)])
		if box.size() > 20: box.pop_front()
	still = still + dt if v < 0.05 else 0.0
	worst_still = maxf(worst_still, still)
	if a.has("trace") and int(t * 90.0) % 900 == 0: print("AT t=%d s=%d mph=%.0f want=%.0f room=%.1f lat=%.2f parked=%s stopping=%s man=%s em=%s mode=%s out=%s" % [t, s, car.speed_mph, vt * 2.237, room, p.y, det.parked, det.stopping, ex._man.get("step", ""), ex._em.get("step", ""), ex.mode, ex.out])
	if still > 75.0 and s < line.L - 90.0: _stuck("not moving for 75 s, room %.1f gap %s lights %s" % [room, tr._gap, f.get("signals")])
	off_t = off_t + dt if p.z > 6.0 else 0.0
	if off_t > 3.0: _stuck("lost the route, %.1f m away" % p.z)
	if t > float(a.get("max", 3600)): _stuck("out of time")


## Metres to a tidy stop: at once, but never beside a junction.
func _park_room() -> float:
	if not has_meta("pa") or coach.detectors.stopping.get("id", "end") != get_meta("pid", ""):
		set_meta("pid", coach.detectors.stopping.get("id", "end"))
		var at := nose + 50.0
		while at < nose + 110.0 and _poor_place(at): at += 5.0
		set_meta("pa", at if s < line.L - 60.0 else line.L - 14.0)
	return float(get_meta("pa")) - nose


## Would the examiner call it a poor place to pull up with our nose here? Asks the same test the marking uses.
func _poor_place(at: float) -> bool:
	var tr = w.track
	var tf = w.traffic
	var keep := [tf.px, tf.py, tf.pdir, tr.s]
	var p: Vector3 = line.at(at - 2.1)
	tf.px = p.x; tf.py = p.y; tf.pdir = line.dir(at - 2.1); tr.s = at - 2.1
	var why: String = tr._bad_place(tf)
	tf.px = keep[0]; tf.py = keep[1]; tf.pdir = keep[2]; tr.s = keep[3]
	return why != ""


func _stuck(why: String) -> void:
	if not going: return
	going = false
	print("STUCK s=%.0f t=%.0f %s" % [s, t, why])
	boxed = -99.0
	_box()
	_done("stuck")


func _done(how: String) -> void:
	coach.ledger.finish()
	print("SUMMARY ", how, " s=", int(s), " of ", int(line.L), " drive_s=", int(t), " counters=", coach.ledger.counters(), " left_route=", left, " max_lat=", snappedf(off_max, 0.01), " max_mph=", snappedf(max_mph, 0.1), " waits=", waits)
	for f in coach.ledger.faults: print("MARKED s=%d %s %s/%s %s | %s" % [f.s, f.severity, f.heading, f.kind, f.place, f.why])
	print("RULES on=%s broken %d: %s" % [w.traffic.rule_breakers, w.traffic.broken.size(), w.traffic.broken])
	if not bar.is_empty():
		var out := bar.map(func(q): return absf((t - q[0]) / 60.0 - maxf(q[2], 0)))
		print("BAR ended at %.3f (%s), went back %.4f, minutes: said %d at first, drive took %.1f, worst %.1f out, marks %s" % [main.rewards.progress.fraction, main.rewards.progress.words, bar_back, bar[0][2], t / 60.0, out.max() if how == "finished" else -1.0, main.rewards.progress.marks.map(func(q): return [q.id, q.state])])
		if how == "finished":
			for q in [0.25, 0.5, 0.75]:
				var z: Array = bar.filter(func(u): return u[1] >= q)[0]
				print("BAR at %d%%: said %d min left, really %.1f" % [q * 100, z[2], (t - z[0]) / 60.0])
		var by := {}
		for q in pops: by[q[1]] = by.get(q[1], 0) + 1
		print("POPS ", pops.size(), " ", by, " at a bad moment ", pop_bad, " | counted ", coach.goods)
	print("WHEELS_UP [from, to, wheels, lat, kerb_gap] ", up_at)
	print("FULL_LOCK near ", tight)
	for q in lines: print("SAID ", q)
	quit()
