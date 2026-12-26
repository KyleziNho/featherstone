extends SceneTree
## Scripted drivers, good and bad, through all nine "parked cars" situations with the real car physics.
## Flags after --: --seeds=30 --from=1 --only=<situation> --who=<driver> --v (every run)
## The test keeps its own record of what really happened (braking, contact), and never reads the
## judge's reasons to decide how to drive.
##
## good: looks far ahead, waits when a moving car would meet them, uses the gaps.
## careful: the same, but also stands and looks for 3 to 4 seconds first. Must never be blamed.
## racer: never gives way.  dither: waits for ever.  poke: pulls out, then stops across their path.
## tight: skims the parked cars.  late: gives way, but brakes at the last moment.

const Learner := preload("res://player/test/meeting_learner.gd")
const Feet := preload("res://player/test/manual_feet.gd")
var car: PlayerCar
var road: MeetingRoad
var coach: MeetingCoach
var opt := {}
var bad: Array = []
var tally := {}
var slowest := 0.0
var longest_stand := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	go()


func fail(what: String) -> void:
	bad.append(what)
	if bad.size() < 40: print("FAIL ", what)


func go() -> void:
	MeetingRoad.bare = true
	road = MeetingRoad.new()
	root.add_child(road)
	road.load_scene("meet-solo")
	car = PlayerCar.new()
	root.add_child(car)
	car.world = road
	if opt.has("manual"):
		var gb = load("res://gearbox/gearbox.gd").new()
		gb.attach(car, null, null, false)
		gb.settings.help = "gears"
		gb.apply()
		car.set_gear("D")
	coach = MeetingCoach.new()
	root.add_child(coach)
	await physics_frame
	await physics_frame
	var t0 := Time.get_ticks_msec()
	var runs := 0
	for kind in MeetingRoad.KINDS:
		if opt.has("only") and opt.only != kind: continue
		for who in ["good", "careful", "racer", "dither", "poke", "tight", "late"]:
			if opt.has("who") and opt.who != who: continue
			for i in range(int(opt.get("from", "1")), int(opt.get("from", "1")) + int(opt.get("seeds", "30"))):
				await one(kind, who, i)
				runs += 1
	print("")
	for k in tally: print("%-20s %s" % [k, tally[k]])
	print("%d runs, longest go %.0f s, longest wait nose to nose %.1f s, %d s real time" % [runs, slowest, longest_stand, (Time.get_ticks_msec() - t0) / 1000])
	print("BAD ", bad.size())
	quit(1 if bad.size() > 0 else 0)


func one(kind: String, who: String, p_seed: int) -> void:
	var L := Learner.new()
	L.car = car
	L.coach = coach
	L.d = Learner.person(who, p_seed)
	coach.force = {"kind": kind, "seed": p_seed}
	coach.start({"id": "meet-solo"}, car, road)
	await physics_frame
	await physics_frame
	if absf(car.global_position.x - MeetingRoad.LEARNER_X) > 0.02: fail("pushed aside at the start: %s %d %s" % [kind, p_seed, car.global_position])
	var truth := {"brake": 0.0, "brake_v": 0.0, "hit": false, "hit_still": false, "stand": 0.0, "bump": false}
	var on_bump := func(_o, _v): truth.bump = true
	car.bumped.connect(on_bump)
	while coach.phase == "drive" and coach.t < 100.0:
		car.set_robot(Feet.add(L.drive(), car))
		await physics_frame
		if opt.has("trace") and coach._tick % 45 == 0: print("  %5.1f me s %.1f x %.2f v %.1f h %.2f | " % [coach.t, coach.me.nose - coach.plan.blocks[0].x, coach.me.x, coach.me.v, coach.me.h], coach.cars.map(func(c): return "%s nose %.1f x %.2f v %.1f must %.1f" % [c.mode, c.nose() - coach.plan.blocks[0].x, c.x, c.v, c.must]), " acc %.1f from %.1f %s" % [coach.rules._acc, coach.rules._blk[0].from, coach.plan.blocks.map(func(b): return (b - Vector2.ONE * coach.plan.blocks[0].x).round())])
		truth.stand = truth.stand + 1.0 / 90.0 if coach.me.v < 0.2 else 0.0
		for c in coach.cars:
			if c.must > truth.brake and c.v > 1.0: truth.brake = c.must; truth.brake_v = c.v
			longest_stand = maxf(longest_stand, c.stand)
			if ParkingGeo.gap(coach.me.box, c.corners()) < 0.01:
				if not truth.hit and truth.stand > 0.5: truth.hit_still = true
				truth.hit = true
	car.bumped.disconnect(on_bump)
	var v: Dictionary = coach.result
	slowest = maxf(slowest, coach.t)
	var key := "%s / %s" % [kind, who]
	if not tally.has(key): tally[key] = {}
	var got: String = v.get("id", "STUCK") if v.get("id", "") != "" else "ok"
	tally[key][got] = tally[key].get(got, 0) + 1
	var line := "%s %s seed %d: %s [%s | %s] %.0f s, braking %.1f, hit %s, moves %s" % [kind, who, p_seed, got, v.get("good"), v.get("fix"), coach.t, truth.brake, truth.hit, coach.plan.moves]
	if opt.has("v"): print(line, "  ", coach.rules.errors, coach.rules.goods, coach.rules.tips)
	# --- What must hold for everyone
	if v.is_empty() or got == "STUCK": fail("never ended: " + line); return
	if truth.hit_still: fail("drove into someone standing still: " + line)
	if coach.t > 94.0 and who != "dither": fail("endless wait: " + line)
	if (truth.hit or truth.bump) and not coach.rules.errors.has("touch") and not truth.hit_still: fail("contact not marked: " + line)
	# --- Good drivers are never blamed and never crash
	if who in ["good", "careful"]:
		if v.verdict == "error": fail("blamed a good driver: " + line)
		if truth.hit or truth.bump: fail("a good driver crashed: " + line)
		if v.id == "missed": fail("a good driver got lost: " + line)
	# --- Real errors are found
	var must_meet: bool = kind in ["close", "starts", "hidden"] or (kind == "flash" and coach.plan.moves)
	match who:
		"racer":
			if must_meet and v.verdict != "error" and truth.brake > 1.5: fail("missed a racer: " + line)
			if truth.brake >= 3.5 and truth.brake_v > 2.0 and v.verdict != "error": fail("hard braking not marked: " + line)
			if kind in ["clear", "waits"] and v.verdict == "error": fail("blamed for going when clear: " + line)
		"dither":
			if v.id != "waited": fail("missed the waiting: " + line)
		"poke":
			if must_meet and v.verdict != "error" and L.longest_block > 2.0: fail("missed the blocking: " + line)
		"tight":
			if kind != "theirs" and v.verdict != "error": fail("missed the squeeze past parked cars: " + line)
		"late":
			if kind == "close" and v.verdict == "good" and L.hardest > 5.0: fail("missed late braking: " + line)
			if v.verdict == "error" and v.id not in ["late", "went"] and kind not in ["committed", "theirs"]: fail("wrong reason: " + line)
