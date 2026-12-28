extends SceneTree
## Pretend learners park with nothing but the cue and the wheel bar. Good, sloppy, bad (late, overshoots, goes the wrong
## way) and one who grabs the wheel and turns it the wrong way for a moment. Checks: always parked, the car is never
## moved, the route never jumps, there is always a clear cue.
## godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/parking.gd -- --mute --nosave --flat --onethread
##   (--manual, --seeds=5, --only=parallel, --who=bad, --from=0, --v each run, --nohelp: guidance off, only that it is quiet, --time: what it costs, --save= --merge=a,b,c: see merge(),
##   --nosignal --nolook --keepsignal: a learner who forgets that)
const WHO := {
	"good": {"react": 0.15, "stop": 0.15, "noise": 0.03, "v": 0.7, "slip": 0.0, "wrong": 0.0},
	"sloppy": {"react": 0.6, "stop": 0.45, "noise": 0.12, "v": 0.9, "slip": 0.0, "wrong": 0.0},
	"bad": {"react": 1.0, "stop": 1.1, "noise": 0.22, "v": 1.2, "slip": 0.0, "wrong": 0.5},
	"words": {"react": 0.7, "stop": 0.5, "noise": 0.05, "v": 0.7, "slip": 0.0, "wrong": 0.0},      # hears the words and nothing else: straight, a little, full lock
	"swerve": {"react": 0.4, "stop": 0.4, "noise": 0.10, "v": 0.9, "slip": 1.0, "wrong": 0.0}}
var main: Node
var a := {}
var bad := 0
var times: Array[int] = []
var what: Array[String] = []         ## what happened in that tick


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func go() -> void:
	await create_timer(0.5).timeout
	if a.has("nohelp"):
		await quiet()
		print("BAD ", bad); quit(1 if bad else 0)
		return
	for id in ([] if a.has("merge") else ParkingGeo.IDS):
		if a.has("only") and a.only != id: continue
		for who in WHO:
			if a.has("who") and a.who != who: continue
			var all := []
			for s in int(a.get("seeds", "4")): all.append(await run(id, who, int(a.get("from", "0")) + s))
			sum(id, who, all)
	if a.has("save"): FileAccess.open(a.save, FileAccess.WRITE).store_var([times, what])
	if a.has("merge"): merge()
	if not times.is_empty():
		times.sort()
		print("lesson and its drawing a tick: middle %d us, 99 of 100 under %d us, worst %d us, over 1 ms: %d of %d" % [times[times.size() / 2], times[times.size() * 99 / 100], times[-1], times.filter(func(x): return x > 1000).size(), times.size()])
	print("BAD ", bad)
	quit(1 if bad else 0)


## Other programs pause a run now and then. The same run three times (--time --onethread --save=file), and the quickest of
## each tick is our own work. Ticks in which a route was worked out are left out: in the game that is on another thread.
func merge() -> void:
	var all := []
	for f in str(a.merge).split(","): all.append(FileAccess.open(f, FileAccess.READ).get_var())
	var best := {}              # the runs drift a tick or so apart, so the same kind of tick, counted, is compared
	for q in all:
		var seen := {}
		for i in q[1].size():
			seen[q[1][i]] = seen.get(q[1][i], 0) + 1
			var key := "%s  no. %d" % [q[1][i], seen[q[1][i]]]
			if not best.has(key): best[key] = []
			best[key].append(q[0][i])
	var t := []
	for k in best: if best[k].size() == all.size() and not k.begins_with("PLAN"): t.append([best[k].min(), k])
	t.sort_custom(func(x, y): return x[0] > y[0])
	print("%d ticks, middle %d us, 99 of 100 under %d us, over 1 ms: %d" % [t.size(), t[t.size() / 2][0], t[t.size() / 100][0], t.filter(func(x): return x[0] > 1000).size()])
	for q in t.slice(0, 12): print("  %d us %s" % q)


func sum(id: String, who: String, all: Array) -> void:
	var most := func(k: String) -> float: return all.map(func(r): return float(r[k])).max()
	var ok: bool = all.all(func(r): return r.done and r.ok_pose) and most.call("jump") < 0.06 and most.call("teleport") < 0.02
	if not ok: bad += 1
	print("%s %-13s %-7s parked %d of %d  end off: side %.2f m, %.1f deg  time %.0f-%.0f s  route jump %.3f m  no cue %.1f s  touches %d  bends %d  plans %d  none %d  corrections %d  starts again %d  moved %.3f" % ["ok  " if ok else "FAIL", id, who, all.filter(func(r): return r.done and r.ok_pose).size(), all.size(),
		most.call("side"), most.call("deg"), all.map(func(r): return r.t).min(), most.call("t"), most.call("jump"), most.call("nocue"), all.map(func(r): return r.touches).reduce(func(x, y): return x + y), most.call("bends"), most.call("plans"), most.call("stuck"), most.call("tries"), most.call("starts"), most.call("teleport")])


func run(id: String, who: String, seed_: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, who, seed_])
	var w: Dictionary = WHO[who]
	main.settings.guidance = true
	main.settings.parking = int(a.get("show", "0"))
	main.start_level("park-" + id, {})
	while main._starting or main.state != 1: await physics_frame
	var c: ParkingCoach = main.coach
	var car: PlayerCar = main.car
	var r := {"done": false, "ok_pose": false, "jump": 0.0, "nocue": 0.0, "teleport": 0.0, "t": 0.0, "side": 0.0, "deg": 0.0}
	var dt := 1.0 / 90
	var buf := []                 # what the learner has seen, acted on late
	var steer := 0.0
	var little := rng.randf_range(0.28, 0.52)         # what this one takes "a little" to be
	var drift := 0.0
	var no := 0.0
	var was := car.global_position
	var pts := PackedVector3Array()
	var slip_at := rng.randf_range(4.0, 14.0) if w.slip > 0.0 else 1e9
	var slip_way := 1.0 if rng.randf() < 0.5 else -1.0
	var wrong := {}
	var leg := -1
	var ends := []
	var slow_until := -1.0
	var log := []
	var cue_was := ""
	while c.phase != "done" and r.t < float(a.get("t", "240")):
		await physics_frame
		r.t += dt
		if a.has("time"):          # what the lesson costs a frame. Leave out --onethread, as in the game
			c.set_physics_process(false)
			c.marks.set_process(false)
			var us := Time.get_ticks_usec()
			var had := [c.plans, c.cue.get("main", ""), c.parts.size()]
			c._physics_process(dt)
			c.marks._process(dt)
			times.append(Time.get_ticks_usec() - us)
			what.append("%s %s: %s -> %s, parts %d -> %d" % ["PLAN" if c.plans != had[0] else "", id, had[1], c.cue.get("main", ""), had[2], c.parts.size()])
		if car.speed > -9 and was.distance_to(car.global_position) > absf(car.speed) * dt * 1.6 + 0.03: r.teleport = maxf(r.teleport, was.distance_to(car.global_position))
		was = car.global_position
		# How far a drawn point moves in one tick, in the same part. A new part is a new picture.
		var now: PackedVector3Array = c.marks.pts
		if now.size() == pts.size() and not now.is_empty() and pts != now and c.marks._back == bool(r.get("_b", false)):
			for q in [now.size() - 1, now.size() / 2]: r.jump = maxf(r.jump, now[q].distance_to(pts[q]) - (absf(car.speed) * dt))
		pts = now.duplicate(); r._b = c.marks._back
		if c._asked > 0.8 and not c._look_due().is_empty():          # does what it says, 0.8 s later
			var due: Array = c._look_due()
			if due[0] == "Signal right": car.input.indicator = 0 if a.has("nosignal") else 1
			elif due[0] == "Cancel the signal": car.input.indicator = 0
			else: c._seen[{"Left mirror": "left", "Middle mirror": "rear", "Right mirror": "right", "Left shoulder": "shoulder_l", "Right shoulder": "shoulder_r", "Look left": "left", "Look right": "right"}.get(due[1], "shoulder_r")] = true
		if cue_was == "Cancel the signal" and c._begun and car.indicator != 0 and rng.randf() < 0.05: car.input.indicator = 0
		if cue_was == "Signal right" and c._begun and c._cue_age > 0.8 and not a.has("nosignal"): car.input.indicator = 1
		if a.has("keepsignal") and c.leg.kind == "right" and c._signalled and not r.has("_off"):          # it never cancels itself: the cue must come
			if cue_was == "Cancel the signal": r._off = true; print("ok   asked to cancel the signal, leg ", c.n)
			else: car.input.indicator = 1
		if c._look_cue > 0.0 and c._look_cue < 1.0 and not a.has("nolook"): c._seen.shoulder_l = true; c._seen.shoulder_r = true; c._no_look = 0.0; c._look_cue = 0.0
		if c._emerge > 0.0 and c._emerge < 1.6: c._seen.left = true; c._seen.right = true
		no = no + dt if c.phase == "drive" and c.cue.is_empty() else 0.0
		r.nocue = maxf(r.nocue, no)
		if str(c.cue.get("main", "")) != cue_was:
			cue_was = str(c.cue.get("main", ""))
			if DashScreen.wrong(c.cue) != "": bad += 1; print("FAIL screen: ", DashScreen.wrong(c.cue))
			var p := c.pose()
			log.append("%5.1f %-20s next %-18s  (%.2f, %.2f, %.0f) left %.2f parts %d" % [r.t, cue_was, c.cue.get("next", ""), p.x, p.y, rad_to_deg(p.z), c.left() if c.parts else -1.0, c.parts.size()])
		if c.touches > int(r.get("_t", 0)): r._t = c.touches; log.append("%5.1f TOUCH leg %d part back %s pose %s" % [r.t, c.n, c.parts[0].back if c.parts else "-", c.pose()])
		if c._blind and not r.has("_blind"): r._blind = true; log.append("%5.1f BLIND leg %d cue %s seen %s asked %.1f" % [r.t, c.n, c.cue, c._seen, c._asked])
		if c.phase == "rest" and ends.size() <= c.n: ends.append(c.pose())
		if who == "words":
			var said: Dictionary = {"Wheel straight": 0.0, "Full lock left": -1.0, "Full lock right": 1.0, "A little left": -little, "A little right": little}
			for k in ["main"]: if said.has(cue_was): r._w = said[cue_was]
		buf.append([c.want if who != "words" else r.get("_w", 0.0), c.way(), cue_was])
		var seen: Array = buf[maxi(0, buf.size() - 1 - int(w.react / dt))]
		var stopping: Array = buf[maxi(0, buf.size() - 1 - int(w.stop / dt))]
		drift = lerpf(drift, rng.randfn(0.0, 1.0) * w.noise * 9.0, 0.012)
		var to := clampf(float(seen[0]) + drift, -1.0, 1.0)
		if r.t > slip_at and r.t < slip_at + 1.6: to = slip_way
		steer = move_toward(steer, to, 1.4 * dt)
		var dir: int = c.way()
		var key := "%d %d" % [c.n, c.parts.size()]
		if w.wrong > 0.0 and not wrong.has(key) and c.parts.size() > 0: wrong[key] = r.t if rng.randf() < w.wrong else -99.0
		if wrong.has(key) and r.t - float(wrong[key]) < 2.6: dir = -dir
		var held: bool = c.phase == "rest" or c.parts.is_empty() or stopping[2] in ["Stop", "Wait: car coming", ""] or not c._begun and c._look_cue <= 0.0 and stopping[2] in ["Look all round", "Look both ways", "Right blind spot", "Check mirrors", "Signal right", "Cancel the signal"]
		if absf(car.speed) < 0.1 and absf(steer - to) > 0.3 and who in ["good", "words"]: held = true      # wheel first, then go
		if who == "good" and c.cue.get("icon", "") == "gear": held = true
		var d := {"steer": steer, "reverse": dir < 0}
		if car.gearbox: d.merge({"gear": dir, "handbrake": false})
		var v := car.speed * dir
		if stopping[2] == "Slow down": slow_until = r.t + 6.0
		var fast := 0.6 if r.t < slow_until else 2.5 if c.leg.kind in ["right", "rejoin"] and c.left() > 5.0 else 1.0
		var turn_round: bool = v < -0.1
		if (held and not c._none > 0) or turn_round: d.brake = 0.35
		elif v > w.v * fast: d.brake = 0.10
		elif v < w.v * fast * 0.85: d.throttle = 0.14
		car.set_robot(d)
	car.set_robot(null)
	r.done = c.phase == "done"
	if id == "pull-up-right" and (c._no_signal != a.has("nosignal") or car.indicator != 0):
		bad += 1; print("FAIL signal: missing %s, still on %d" % [c._no_signal, car.indicator])
	r.tries = c.most_tries; r.starts = c._starts; r.touches = c.touches; r.bends = c.bends; r.plans = c.plans; r.stuck = c.stuck
	var e: Vector3 = ends[0] if not ends.is_empty() else c.pose()
	r.ok_pose = c._end.get("ok", false)
	r.side = absf(e.x) if id.ends_with("bay") else absf((e.y if id == "parallel" else ParkingGeo.ROAD - e.y) - ParkingGeo.HALF - (0.28 if id == "parallel" else 0.42))
	r.deg = absf(rad_to_deg(angle_difference(e.z, PI if not id.ends_with("bay") else PI / 2 if id == "reverse-bay" else -PI / 2)))
	if a.has("v") or not r.done or not r.ok_pose:
		print("  %s %s seed %d: done %s %s" % [id, who, seed_, r.done, c.result()])
		if a.get("v", "2") != "1": for l in (log if a.has("v") else log.slice(-70)): print("     ", l)
	await create_timer(0.8).timeout
	main._menu()
	await physics_frame
	return r


func quiet() -> void:
	main.settings.guidance = false
	for id in ParkingGeo.IDS:
		main.start_level("park-" + id, {})
		while main._starting or main.state != 1: await physics_frame
		var c: ParkingCoach = main.coach
		await create_timer(7.0).timeout
		var none: bool = c.cue.is_empty() and c.parts.is_empty() and main.hud.kind != "step" and c.marks.look.get_children().all(func(x): return not x.visible)
		if not none: bad += 1
		print("ok  " if none else "FAIL", " guidance off, nothing shown: ", id)
		main._menu()
		await physics_frame
