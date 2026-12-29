extends "res://player/test/manual_route.gd"
## Roundabout practice in the real game: the careful driver takes every way in and out and gets no faults; the same driver
## with one mistake gets that fault and no other. Lanes from test/ring_lanes.json, which are made up; --part=real takes the real ones.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/ring.gd -- --manual --mute --nosave --flat [--part=good|bad|guess|real] [--way=n-a449>s-a449] [--only=drift] [--trace]
const PLACE := "vine-island"
## mistake -> [way, what must be marked]
const BAD := {
	"change": ["s-a449>n-a449", ["position_lane/ring"]],
	"drift": ["n-a449>w-wobaston", ["position_lane/drift"]],
	"straddle": ["n-a449>s-a449", ["position_lane/straddle"]],
	"wrong lane": ["w-wobaston>n-a449", ["position_lane/choice"]],
	"leaving": ["n-a449>s-a449", ["position_lane/exit"]],
	"early stop": ["n-a449>s-a449", ["progress_hesitation/early"]],
	"waits": ["s-a449>w-wobaston", ["progress_hesitation/wait"]],
	"no signal": ["w-wobaston>n-a449", ["signals_necessary/missing"]],
	"late signal": ["w-wobaston>n-a449", ["signals_timed/late"]],
	"no mirror": ["w-wobaston>s-a449", []]}
var bad := 0
var mistake := ""
var e := {}
var hold_t := 0.0
var words_seen := {}


func check(what: String, c: bool, x: Variant = "") -> void:
	if not c: bad += 1
	ok(what, c, x)


func _go() -> void:
	await wait(1.5)
	var part: String = a.get("part", "good")
	if part != "real": RingRounds.file = "res://player/test/ring_lanes.json" if part != "guess" else "res://none.json"
	var cars: Variant = main.settings.traffic
	var ways := ["n-a449>w-wobaston", "s-a449>n-a449", "n-a449>s-a449", "s-a449>w-wobaston", "w-wobaston>n-a449", "w-wobaston>s-a449"]
	if part == "bad":
		for m in BAD:
			if a.has("only") and a.only != m: continue
			mistake = m
			var got: Array = await _drive(BAD[m][0])
			var kinds := got.map(func(f): return "%s/%s" % [f.heading, f.kind])
			if m == "no mirror": check("no mirror: only mirrors and looks are marked", not kinds.is_empty() and kinds.all(func(k): return k.begins_with("mirrors") or k == "junction_obs/nolook"), kinds)
			else: check("%s: exactly %s" % [m, BAD[m][1]], kinds == BAD[m][1], got.map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.severity]))
			check("  not by leaving the route", main.panel.visible and _page()[0] != "Another exit", _page())
			print("PAGE ", _page())
	else:
		for w_ in ways:
			if a.has("way") and a.way != w_: continue
			var got: Array = await _drive(w_)
			check("%s: no faults" % w_, got.is_empty() and _page()[0] == "No faults" and not main.world.track.off_route, got.map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.why]))
			print("PAGE ", _page(), "  took %.0f s" % t)
		if part == "guess": check("a guess: never told a lane", not words_seen.has("Read the arrows") and words_seen.has("Follow the arrows"), words_seen.keys())
		elif part == "good" and not a.has("way"): check("told: read, pick, stay, centre lane, signal", ["Read the arrows", "Pick your lane", "Stay in your lane", "Centre lane", "Signal left"].all(func(q): return words_seen.has(q)), words_seen.keys())
	check("the learner's own traffic setting is as it was", main.settings.traffic == cars)
	print("BAD ", bad)
	quit(1 if bad else 0)


func _page() -> Array: return main.panel.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text)


func _drive(way: String) -> Array:
	main.start_level("ring-" + PLACE, {"way": way})
	while main._starting or main.state != 1: await process_frame
	_hook()
	var t0 := 0.0
	while not main.car.enabled and t0 < 6.0: await process_frame; t0 += 1.0 / 90.0
	t = 0.0; s = float(main.level.from_s); give = 0; still = 0.0; worst_still = 0.0; off_t = 0.0; hold_t = 0.0; wait_t = 0.0; a.lift = 0.0; step = "go"; gas_i = 0.3; clutch = 0.0
	e = main.ring.now.route.events[0]
	print("START %s mph %.1f gear %d lat %.1f moves_out %s" % [way, car.speed_mph, car.gearbox.gear if car.gearbox else 0, w.track.lat, main.ring.now.moves_out])
	going = true
	while main.state == 1 and t < 150.0: await process_frame
	going = false
	car.set_robot(null)
	check("  it ends by itself", main.state == 3 and t < 150.0, t)
	return coach.ledger.faults.filter(func(f): return not f.estimate)


func _stuck(why: String) -> void:
	print("STUCK ", why)
	t = 999.0


func _tick() -> void:
	if going and main.state == 1 and not e.is_empty(): _mistake()
	super()
	if not going or main.state != 1 or car == null or car.input._robot == null: return
	if main.step.has("main"): words_seen[main.step.main] = true
	var r: Dictionary = car.input._robot
	var d := float(e.sLine) - nose
	var dt := 1.0 / 90.0
	if a.has("trace") and int(t * 90.0) % 45 == 0: print("T %.1f d %.1f v %.1f lat %.2f ind %d gear %d gap %s" % [t, d, car.speed, w.track.lat, car.indicator, car.gearbox.gear if car.gearbox else 0, w.track._gap])
	match mistake:
		"early stop":
			if d < 38.0 and hold_t < 6.0: r.brake = 0.5; r.throttle = 0.0; hold_t += dt if car.speed < 0.2 else 0.0
		"waits":
			if d < 2.5 + car.speed * car.speed / 6.0 and hold_t < 7.0 and d > 0.0:
				r.brake = 0.5; r.throttle = 0.0
				if car.speed < 0.2 and w.track._gap.get("clear", false): hold_t += dt
		"late signal": if d > 5.0: r.indicator = 0
		"no signal": r.indicator = 0
		"no mirror":
			car.look_target = ""; car.head_yaw = 0.0
	car.set_robot(r)


## Metres to the right of the right line.
func _mistake() -> void:
	var d := float(e.sLine) - nose
	var gone := nose - float(e.sExit)
	var to := 0.0
	match mistake:
		"change": if d < -14.0 and gone < -6.0: to = 3.0
		"drift": if d < -20.0 and d > -42.0: to = -1.45
		"straddle": if d < 16.0 and d > 1.0: to = 1.83
		"wrong lane": if d < 45.0 and gone < 0.0: to = 3.66
		"leaving": if gone > -2.0 and gone < 30.0: to = 1.7
	a.lift = move_toward(float(a.get("lift", 0.0)), to, maxf(car.speed, 1.0) * 0.18 / 90.0)
