extends "res://player/test/manual_route.gd"
## Roundabout practice in the real game: the careful driver takes every way in and out and gets no faults; the same driver
## with one mistake gets that fault and no other. Lanes from test/ring_lanes.json, which are made up; --part=real takes the real ones.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/ring.gd -- --manual --mute --nosave --flat [--part=good|bad|guess|real|flow|waiting] [--way=n-a449>s-a449] [--only=drift] [--trace]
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
var other_lane := false
var words_seen := {}
var icons_seen := {}
var prompts := ""               ## --part=prompts: "follow" does only what it is shown, "ignore" does all of it but the mirrors
var told: Array = []           ## [prompt, metres to the line, metres to the exit before ours]
var broke: Array = []           ## what must never happen: two things at once, an arrow that changes
var lane_icons: Array = []


func check(what: String, c: bool, x: Variant = "") -> void:
	if not c: bad += 1
	ok(what, c, x)


func _go() -> void:
	await wait(1.5)
	var part: String = a.get("part", "good")
	if part not in ["real", "waiting"]: RingRounds.file = "res://player/test/ring_lanes.json" if part != "guess" else "res://none.json"
	var cars: Variant = main.settings.traffic
	var ways := ["n-a449>w-wobaston", "s-a449>n-a449", "n-a449>s-a449", "s-a449>w-wobaston", "w-wobaston>n-a449", "w-wobaston>s-a449"]
	if part == "flow": await _flow()
	elif part == "prompts":
		for p in ["follow", "ignore"]:
			prompts = p
			if a.has("only") and a.only != p: continue
			for w_ in ways:
				if a.has("way") and a.way != w_: continue
				told.clear(); broke.clear(); lane_icons.clear()
				if p == "ignore": mistake = "no traffic"
				var got: Array = await _drive(w_)
				mistake = ""
				var kinds := got.map(func(f): return "%s/%s" % [f.heading, f.kind])
				var ticks: Array = coach.ledger.checks("ring")
				print("TICKS ", ticks.map(func(q): return "%s %s" % [q.id, q.ok]))
				check("  the ticks say the same", ticks.size() >= 5 and ticks.all(func(q): return q.ok == (p == "follow" or q.id != "mirrors")), ticks)
				print("ASKED %s %s %s" % [p, w_, told])
				var ids := told.map(func(q): return q[0]).filter(func(q): return q != "again")
				if p == "follow": check("%s: only what the prompts say, no faults" % w_, got.is_empty() and _page()[0] == "No faults", [_page(), got.map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.why])])
				else: check("%s: the mirrors ignored, exactly that fault" % w_, not kinds.is_empty() and kinds.all(func(k): return k.begins_with("mirrors_")), kinds)
				var order := ["mirrors", "signal", "shoulder", "look", "mirror_out", "signal_out"].filter(func(k): return k in ids)
				check("  each once and in the order as taught", ids == order and "mirrors" in ids and ("look" in ids or "shoulder" in ids) and ("mirror_out" in ids) == (e.signalOn != "left"), ids)
				check("  never two things at once, one arrow until the paint changes", broke.is_empty() and lane_icons.size() <= 2, [broke, lane_icons])
	elif part == "waiting":            # over a lane to the left, past the cars waiting at the Wobaston Road entry, in the real traffic
		mistake = "past waiting"
		for i in int(a.get("times", 4)):
			a.seedcars = str(int(a.get("first", 1)) + i)
			var got: Array = await _drive("s-a449>n-a449")
			var lane := got.filter(func(f): return f.heading == "position_lane")
			print("WAITING seed %s: level %d, driving beside %d, marked %s" % [a.seedcars, waited_level.size(), beside_ids.size(), got.map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.severity])])
			if beside_ids.is_empty(): check("nobody driving beside us: the lane change is a driving fault only", lane.size() == 1 and lane[0].severity == "driving", waited_level.size())
			waited_total += waited_level.size()
			waited_level.clear(); beside_ids.clear()
		check("cars waiting at an entry did come level", waited_total > 0, waited_total)
	elif part == "bad":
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
			# Where another lane is painted for the same exit, that one is right too.
			if main.world.track.also.is_empty(): continue
			other_lane = true
			got = await _drive(w_)
			other_lane = false
			check("%s in the other lane for it: no faults" % w_, got.is_empty() and _page()[0] == "No faults", [_page()[0], w.track.last_s, got.map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.why])])
		if part == "guess": check("a guess: never told a lane, and no arrow", words_seen.has("Follow the arrows") and not words_seen.keys().any(func(q): return "lane:" in q or q in ["Left lane", "Middle lane", "Right lane"]) and not icons_seen.keys().any(func(q): return q.begins_with("lane-")), [words_seen.keys(), icons_seen.keys()])
		elif part == "good" and not a.has("way"): check("told: the lane, stay in it, left mirror, signal", ["Stay in this lane", "Left mirror", "Signal left"].all(func(q): return words_seen.has(q)) and words_seen.keys().any(func(q): return q.ends_with(": middle lane")), words_seen.keys())
		elif part == "real": _signs()
	check("a car waiting at an entry never counted as beside us", counted_wrong.is_empty(), "%d waiting cars came level, %d driving ones" % [waited_level.size(), beside_ids.size()])
	check("the learner's own traffic setting is as it was", main.settings.traffic == cars)
	print("BAD ", bad)
	quit(1 if bad else 0)


## Which one comes next, that it comes by itself or with one press, and what Guidance off leaves out.
func _flow() -> void:
	var R: GDScript = RingPractice
	var ids := ["n-a449>w-wobaston", "s-a449>n-a449", "a", "b", "c", "d"]
	var kept := {"count": 0, "ways": {}}
	var order := []
	var last := ""
	for i in 40:
		last = R.pick(ids, kept, last)
		order.append(ids.find(last))
		R.remember(kept, last, not (i == 0))      # only the very first goes wrong
	check("the two from the last lesson first, in order", order[0] == 0 and order[1] == 1, order)
	check("the one that went wrong is back after two others", order[3] == 0, order)
	check("never the same twice running", range(1, 40).all(func(i): return order[i] != order[i - 1]))
	check("all six come round in the first ten", range(6).all(func(k): return k in order.slice(0, 10)))
	main.settings.ring = {}
	main.start_level("ring-" + PLACE)
	await _rolling()
	check("Vine Island begins with north to Wobaston Road", main.ring.now.id == ids[0], main.ring.now.id)
	check("on the move, in a gear for it, handbrake off", car.speed_mph > 20.0 and (car.gearbox == null or car.gearbox.gear >= 3 and not car.gearbox.handbrake and car.gearbox.running), car.speed_mph)
	check("the voice gives the direction as on the test", lines_said.any(func(x): return x == "At the roundabout, turn right, 2nd exit."), lines_said)
	check("the lane is shown on the road", main.ring.show.pieces.any(func(p): return p.visible) and main.step.get("main", "") != "", main.step)
	# Who counts as beside us: somebody level with us and going our way, not one waiting at an entry.
	var tf: DriveTraffic = main.world.traffic
	while tf.cars.is_empty(): await process_frame
	var c = tf.cars[0]
	var was := [c.x, c.y, c.h, c.dir]
	var beside := func(turn: float, ahead: float) -> bool:
		c.dir = tf.pdir + turn
		c.h = main.car.global_position.y
		c.x = tf.px + cos(tf.pdir) * 3.2 + sin(tf.pdir) * ahead
		c.y = tf.py - sin(tf.pdir) * 3.2 + cos(tf.pdir) * ahead
		return main.world.track.coach_frame(main.car).has("beside_r")
	check("a car level with us in the next lane is beside us", beside.call(0.0, 0.5))
	check("one waiting to come in is not, nor one behind", not beside.call(PI * 0.5, 0.5) and not beside.call(-PI * 0.5, 0.5) and not beside.call(0.0, -9.0))
	c.x = was[0]; c.y = was[1]; c.h = was[2]; c.dir = was[3]
	# Nobody drives: it goes on, ends, and waits.
	main._finished(main.coach.end_now())
	var used := [main.ring._used, main.ring._left]
	await wait(9.0)
	check("nobody drove: no next one by itself", main.state == 3 and main.panel.visible, [main.state, used, main.ring._used, car.throttle, car.brake, car.steer])
	check("one press is once more", main.panel.cards[1].id == "retry" and main.panel.cards[0].id == "ring-next", main.panel.cards.map(func(c): return c.id))
	main._chosen("retry"); await _rolling()
	check("Again is the same one", main.ring.now.id == ids[0], main.ring.now.id)
	main.ring._used = true
	main._finished(main.coach.end_now())
	var t0 := 0.0
	while main.state == 3 and not main._starting and t0 < 20.0: await process_frame; t0 += 1.0 / 90.0
	check("the next one starts by itself after the few words", t0 > 3.0 and t0 < 9.0, t0)
	await _rolling()
	check("and it is another way", main.ring.now.id == ids[1], main.ring.now.id)
	main.ring._used = true
	main._finished(main.coach.end_now())
	await wait(1.0); main._chosen("menu"); await wait(12.0)
	check("Menu stops it", main.state == 0 and not main._starting, main.state)
	main.settings.guidance = false
	lines_said.clear()
	main.start_level("ring-" + PLACE); await _rolling()
	await wait(3.0)
	check("Guidance off: nothing on the road, nothing on the small screen, only the direction", not main.ring.show.pieces.any(func(p): return p.visible) and main.step.is_empty() and lines_said.size() == 1 and lines_said[0].begins_with("At the roundabout"), [main.step, lines_said])
	main.settings.guidance = true
	RingRounds.file = "res://data/lanes.json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vine-island.json"))
	var real := RingRounds.build(data, PLACE)
	var by := {}
	for r in real: by[r.id] = r
	check("real lanes: north to Wobaston Road is the right-hand C'SALL lane, and it moves out", by[ids[0]].lane == 3 and by[ids[0]].painted == ["C'SALL"] and by[ids[0]].moves_out and by[ids[0]].sure)
	check("real lanes: south to north is the centre lane", R.centre(by[ids[1]]) and by[ids[1]].painted[0] == "A449(N)", by[ids[1]].painted)
	# Words long before the roundabout: the go starts before them.
	var known: Dictionary = RingRounds._lanes(PLACE)
	var arm: Dictionary = known["s-a449"].duplicate(true)
	arm.early = [{"n": 1, "painted": ["TEST", "A449(N)", "C'SALL"], "at": 150, "to": ["n-a449", "w-wobaston"], "certain": "seen"}]
	check("early words: the one that is on our lane as well", RingRounds._early(arm, "w-wobaston", ["C'SALL"]) == {"at": 150.0, "word": "C'SALL"} and RingRounds._early(arm, "s-a449", []).is_empty())
	_paint(real)
	for r in real:
		if not r.early.is_empty(): check("  %s starts before its first words" % r.id, r.route.events[0].sLine - r.line.project(r.start.origin.x, -r.start.origin.z).x >= r.early.at + 40.0, r.early)
	var wrong := []
	for r in real:
		for d in range(200, -80, -5):
			for told in [{}, {"id": "mirror_out", "icon": "mirror-l"}, {"id": "signal_out", "icon": "turn-left"}]:
				var q: String = DashScreen.wrong(R.words(d, true, told, r))
				if q != "" and not q in wrong: wrong.append(q)
	check("the small screen's words are allowed and fit", wrong.is_empty(), wrong)
	for q in ["Left mirror, then signal left", "Mirrors: middle, right", "Mirrors: middle, left", "Right shoulder, move if clear", "Stay in this lane"]: check("one page on the windscreen: " + q, Hud.split(q).size() == 1, Hud.split(q))
	var arm2: Dictionary = known["s-a449"].duplicate(true)
	for q in arm2.lanes: q.painted = []
	check("words nobody could read are not made up", LaneSign.make(arm2, "n-a449", 2).main == "Middle lane")
	for q in arm2.lanes: q.arrowCertain = "guess"
	check("an arrow that is a guess is not shown", LaneSign.make(arm2, "n-a449", 2).icon == LaneSign.NONE)
	for q in arm2.lanes: q.certain = "guess"
	check("a lane that is a guess is not shown", LaneSign.make(arm2, "n-a449", 2).is_empty())


## The arrow on the screen is the arrow in the paint: read both, from the two files, and compare them lane by lane.
func _paint(real: Array) -> void:
	var paint: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/traced/vine-island.json")).paint.filter(func(q): return q.kind == "arrow")
	var arms := {"A449 north": "n-a449", "A449 south": "s-a449", "Wobaston Road": "w-wobaston"}
	var by := {}
	for q in paint:
		for name_ in arms:
			if not str(q.name).begins_with(name_): continue
			var early: bool = " early" in q.name
			var n: int = (1 if "left lane" in q.name else 2) if early else int(str(q.name)[-1])
			by["%s %s%d" % [arms[name_], "early " if early else "", n]] = LaneSign.arrow({"certain": q.certain, "arrow": q.dirs})
	print("PAINT ", by)
	var bad_ := []
	var shown := 0
	for r in real:
		var here: String = by.get("%s %d" % [r.from, r.lane], "?")
		if r.sign.icon != (here if here != "" else LaneSign.NONE): bad_.append([r.id, r.sign.icon, here])
		shown += 1
		if r.sign.early.is_empty(): continue
		for q in RingRounds._lanes(PLACE)[r.from].early:
			if r.to in q.to and q.lanes.any(func(k): return int(k) == r.lane):
				here = by.get("%s early %d" % [r.from, int(q.n)], "?")
				if r.sign.early.icon != (here if here != "" else LaneSign.NONE): bad_.append([r.id, "early", r.sign.early.icon, here])
				shown += 1
		print("SIGN ", r.id, " ", r.sign)
	check("every arrow on the screen is the one painted in that lane", bad_.is_empty() and shown >= 10, [shown, bad_])


func _rolling() -> void:
	while main._starting or main.state != 1: await process_frame
	if not main.coach.say.is_connected(_heard): main.coach.say.connect(_heard)
	car = main.car
	var t0 := 0.0
	while not main.car.enabled and t0 < 8.0: await process_frame; t0 += 1.0 / 90.0
	await wait(0.3)


var lines_said := []
func _heard(x: String) -> void: lines_said.append(x)


func _page() -> Array: return ["nothing"] if not main.panel.visible else main.panel.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text)


func _drive(way: String) -> Array:
	main.start_level("ring-" + PLACE, {"way": way})
	while main._starting or main.state != 1: await process_frame
	_hook()
	var t0 := 0.0
	while not main.car.enabled and t0 < 6.0: await process_frame; t0 += 1.0 / 90.0
	t = 0.0; s = float(main.level.from_s); give = 0; still = 0.0; worst_still = 0.0; off_t = 0.0; hold_t = 0.0; wait_t = 0.0; a.lift = 0.0; step = "go"; gas_i = 0.3; clutch = 0.0
	e = main.ring.now.route.events[0]
	was_cue = ""; cue_t = 0.0; ind_now = 0; moved = absf(w.track.lat) < 1.8; start_lat = w.track.lat
	if mistake not in ["", "past waiting"]:            # an empty road: the mistake alone, and no crash because of it
		w.traffic.want = 0; w.traffic.bikes = 0; w.traffic.islands = []
		w.traffic.clear_all()
	if other_lane:
		var l: DriveLine = w.track.also.values()[0]
		for k in ["gives", "stops"]:      # the same lines, in metres along this lane
			l.set(k, line.get(k).map(func(q):
				var at: Vector3 = line.at(float(q.s))
				return q.merged({"s": l.project(at.x, at.y).x}, true)))
		line = l
	print("START %s mph %.1f gear %d lat %.1f moves_out %s" % [way, car.speed_mph, car.gearbox.gear if car.gearbox else 0, w.track.lat, main.ring.now.moves_out])
	going = true
	while main.state == 1 and t < 150.0: await process_frame
	going = false
	car.set_robot(null)
	check("  it ends by itself", main.state == 3 and t < 150.0, t)
	return coach.ledger.faults.filter(func(f): return not f.estimate)


func _stuck(why: String) -> void:
	print("STUCK s=%.1f of line %.1f, exit %.1f: %s" % [s, e.sLine, e.sExit, why])
	boxed = -99.0
	_box()
	t = 999.0


func _tick() -> void:
	if going and main.state == 1 and not e.is_empty(): _mistake()
	super()
	if not going or main.state != 1 or car == null or car.input._robot == null: return
	if main.step.has("main"): words_seen[main.step.main] = true; icons_seen[main.step.icon] = true
	_watch()
	var r: Dictionary = car.input._robot
	var d := float(e.sLine) - nose
	var dt := 1.0 / 90.0
	if a.has("trace") and int(t * 90.0) % 45 == 0: print("T %.1f d %.1f v %.1f lat %.2f ind %d gear %d gap %s" % [t, d, car.speed, w.track.lat, car.indicator, car.gearbox.gear if car.gearbox else 0, w.track._gap])
	_level(d)
	if prompts != "": _obey(r)
	match mistake:
		"early stop":
			if d < 38.0 and hold_t < 12.0: r.brake = 0.5; r.throttle = 0.0; hold_t += dt if car.speed < 0.2 else 0.0
		"waits":
			if d < 2.5 + car.speed * car.speed / 6.0 and hold_t < 7.0 and d > 0.0:
				r.brake = 0.5; r.throttle = 0.0
				if car.speed < 0.2 and w.track._gap.get("clear", false): hold_t += dt
		"late signal": if d > 5.0: r.indicator = 0
		"no signal": r.indicator = 0
		"no mirror":
			car.look_target = ""; car.head_yaw = 0.0
	car.set_robot(r)


## Knows nothing but the prompts: looks, signals and moves over only when it is shown, half a second later.
const REACT := 0.45
var was_cue := ""
var cue_t := 0.0
var ind_now := 0
var moved := true
var start_lat := 0.0
func _obey(r: Dictionary) -> void:
	var c: Dictionary = main.ring.cue
	var id := str(c.get("id", ""))
	if id != was_cue: was_cue = id; cue_t = t
	if id == "" and main.ring._done.has("mirrors") and (main.ring._done.has("shoulder") or absf(w.track.lat) < 1.8) and (moved or _free(1.0 if w.track.lat < 0.0 else -1.0)): moved = true
	var look := ""
	var yaw := 0.0
	if id != "" and t - cue_t > REACT:
		if c.act == "signal": ind_now = c.side
		for z in c.zones:
			if main.ring._seen(z) or prompts == "ignore" and c.act == "mirror": continue
			look = "" if z == "R" else z
			yaw = {"rear": -20.0, "right": 45.0, "left": -45.0, "shoulder_r": 85.0, "shoulder_l": -85.0, "R": 50.0}[z]
			break
	r.indicator = ind_now
	car.look_target = look
	car.head_yaw = yaw


## Is there room in the next lane? As a careful person sees it over the shoulder.
func _free(side: float) -> bool:
	var tf: DriveTraffic = w.traffic
	var fw := Vector2(sin(tf.pdir), cos(tf.pdir))
	for c in tf.cars:
		var q := Vector2(c.x - tf.px, c.y - tf.py)
		var right := (q.x * fw.y - q.y * fw.x) * side
		if right > 1.5 and right < 5.5 and q.dot(fw) < 9.0 + c.hl and q.dot(fw) > -9.0 - c.hl - maxf(0.0, c.v - car.speed) * 3.0: return false
	return true


## What is asked for, where, and that it is one thing at a time.
func _watch() -> void:
	var c: Dictionary = main.ring.cue
	var id := str(c.get("id", ""))
	var d: float = float(e.sLine) - nose
	if id != "" and (told.is_empty() or told[-1][0] != id): told.append([id, snappedf(d, 1.0), snappedf(nose - float(e.sPrev), 1.0)])
	if id != "" and main.hud.has("turn") and not "direction and " + id in broke: broke.append("direction and " + id)
	if d > 0.5 and str(main.step.get("icon", "")).begins_with("lane-") and (lane_icons.is_empty() or lane_icons[-1] != main.step.icon): lane_icons.append(main.step.icon)
	elif d > 0.5 and main.ring.now.sure and main.ring.now.sign.icon.begins_with("lane-") and main.step.get("icon") != main.ring.now.sign.early.get("icon", main.ring.now.sign.icon) and not str(main.step.get("icon")).begins_with("lane-") and not "no arrow" in broke: broke.append("no arrow")


## Every arrow that was on the small screen during the drives.
func _signs() -> void: print("ICONS ", icons_seen.keys(), " WORDS ", words_seen.keys())


## Cars level with us once we are on the roundabout: the ones that wait at an entry must not count as beside us.
var waited_level := {}
var waited_total := 0
var beside_ids := {}
var counted_wrong := []
func _level(d: float) -> void:
	if d > 0.0 or w.track.s < 0.0: return
	var tf: DriveTraffic = w.traffic
	var fr: Dictionary = coach.last_frame
	var fw := Vector2(sin(tf.pdir), cos(tf.pdir))
	var moving := {"beside_l": false, "beside_r": false}
	for c in tf.cars:
		var r := Vector2(c.x - tf.px, c.y - tf.py)
		var right := r.x * fw.y - r.y * fw.x
		if absf(r.dot(fw)) > Feel.HALF_LENGTH + c.hl or absf(right) > 7.5: continue
		var side := "beside_r" if right > 0.0 else "beside_l"
		if c.fixed and absf(c.v) < 0.3:
			if not waited_level.has(c.id): waited_level[c.id] = true; print("LEVEL waiting car %d %.1f m %s, turned %d, %.0f past the line" % [c.id, absf(right), side, rad_to_deg(angle_difference(c.dir, tf.pdir)), -d])
		else:
			moving[side] = true
			if fr.has(side) and not beside_ids.has(c.id): beside_ids[c.id] = true; print("BESIDE car %d %s v %.1f, %.0f past the line" % [c.id, side, c.v, -d])
	for k in moving: if fr.has(k) and not moving[k] and not counted_wrong.has(k): counted_wrong.append(k); print("WRONG ", k)


## Metres to the right of the right line.
func _mistake() -> void:
	var d := float(e.sLine) - nose
	var gone := nose - float(e.sExit)
	var to := 0.0
	match mistake:
		"change": if d < -14.0 and gone < -6.0: to = 3.0
		"past waiting": if d < -6.0 and gone < -6.0: to = -2.5
		"drift": if d < -3.0 and d > -27.0: to = -1.45
		"straddle": if d < 16.0 and d > 1.0: to = 1.83
		"wrong lane": if d < 45.0 and gone < 0.0: to = 3.66
		"leaving": if gone > -2.0 and gone < 30.0: to = 1.7
	if prompts != "" and not moved: to = start_lat; a.lift = to
	a.lift = move_toward(float(a.get("lift", 0.0)), to, maxf(car.speed, 1.0) * 0.18 / 90.0)
