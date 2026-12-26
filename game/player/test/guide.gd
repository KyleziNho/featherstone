extends "res://player/test/manual_route.gd"
## A driver that knows nothing but what the Perfect drive shows, when it shows it. Steering, other traffic, people and
## lights are the careful driver's of tests/full_mock.gd: the cues never tell anyone to go.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/guide.gd -- --manual --mute --nosave --flat [--from=1200 --to=2100] [--help_level=gears|helped|real] [--seedcars=n]
##   --style=ignore    drives, but does nothing it is shown      --plan   only writes player/guide_plan_rio-10.txt
##   --rules           exam mode, mock test, the Help button in the middle of a junction, fading, the end page
##   --pics=<folder>   driver's-eye pictures of every new cue (not headless)
class Cued extends DriveLine:
	## The route line, but the only speeds it knows are the ones being shown.
	var guide: Guide
	var meet_s := -1.0
	func _init(real: DriveLine) -> void: for k in ["x", "y", "h", "v", "S", "L", "n", "gives", "stops", "zebras", "winks", "joins", "pins"]: set(k, real.get(k))
	func speed(s: float) -> float:
		# Told to give way to someone coming: stops short of the parked car until they are past.
		var m: Dictionary = guide._coach.last_frame.get("meet", {})
		if guide.cue.get("id") == "meet": meet_s = guide._nose + float(m.get("dist", 20.0)) - 9.0
		elif m.is_empty() or m.get("clear", true) or m.get("entered", false): meet_s = -1.0
		if meet_s > 0.0:
			var now := guide._v
			var to := minf(guide.speed_to_be, sqrt(3.0 * maxf(0.0, meet_s - 2.1 - s)))
			var need := now * now / (2.0 * maxf(meet_s + 6.5 - guide._nose, 0.5))
			return maxf(to, now - maxf(0.45, need * 0.28))        # as gently as the room allows
		# "Hang back": this driver stays behind a cyclist and never passes.
		if guide._rider_gap < 1e8 and not guide._rider_out and s > guide._nose + guide._rider_gap: return minf(guide.speed_to_be, guide._rider_v + 0.6)
		var slow := guide._slowing()
		if slow.is_empty(): return guide.speed_to_be
		return sqrt(slow.v * slow.v + 2.0 * 1.5 * maxf(0.0, slow.at - 2.1 - s))

const REACT := 0.45
var g: Guide
var bad := 0
var _was_clear := true
var ind_now := 0
var cue_t := 0.0
var cue_id := ""
var pics := ""
var shots := 0
var ms := PackedFloat32Array()
var seen_cues := {}
var words_t := {}
var pic_queue: Array = []


func ok(what: String, c: bool, x: Variant = "") -> void:
	if not c: bad += 1
	super(what, c, x)


func _go() -> void:
	pics = a.get("pics", "")
	await wait(1.5)
	g = main.guide
	if a.has("plan"): await _plan(); return
	if a.has("rules"): await _rules(); return
	if a.has("cost"): await _cost(); return
	var extra := Guide.how(float(a.get("from", 0.0)))
	extra.seed = int(a.get("seedcars", 3))
	main.start_level(route, extra)
	while main._starting or main.state != 1: await process_frame
	_hook()
	ok("starts at once: no card, no question", not main.panel.visible and main.card_open.is_empty())
	ok("help is on", main.help_on() and g.on and g.guided)
	ok("nobody breaks the rules on purpose here", not w.traffic.rule_breakers)
	s = float(a.get("from", 6.0))
	g.cue_changed.connect(_cue)
	going = true
	while not over:
		await process_frame
		_pics()
		_read(1.0 / 90)
		if coach.examiner.phase == "done" and going:
			going = false
			car.set_robot(null)
			car.hold = true
		if a.has("to") and s > float(a.to): break
	going = false
	if over:
		car.set_robot(null)
		await wait(3.0)
		ok("the stars page opens", main.panel.visible and main.panel.cards.size() >= 3, main.panel.cards.map(func(c): return c.id))
		if pics != "": await _snap("end")
	_check()
	_done("finished" if over else "end of section")


func _hook() -> void:
	super()
	var c := Cued.new(w.route_line)
	c.guide = g
	line = c
	ind_now = 0


func _cue(c: Dictionary) -> void:
	cue_t = t
	cue_id = str(c.get("id", ""))
	if cue_id != "": print("CUE  s=%d t=%.1f mph=%.0f gear=%s  %s  [%s]" % [g._nose, t, car.speed_mph, car.gearbox.gear if car.gearbox else "-", c.words, c.id])
	if pics != "" and cue_id != "" and (not seen_cues.has(cue_id)): pic_queue.append(["%05d-%s" % [int(g._nose), cue_id.replace("/", "-").replace("@", "_")], t])
	seen_cues[cue_id] = true


func _gear(mph: float, now: int) -> int:
	if a.get("style", "") == "ignore": return super(mph, now)
	# "About 10, then 2nd": brakes first, then that gear.
	if g.cue.get("act") == "slow" and g.cue.has("i") and g._with_gear(g.cue).contains(", then") and mph < g.cue.v / 0.44704 + 4.0: return mini(now, GuidePlan.gear_down(g.cue.v / 0.44704))
	return g.want_gear if g.cue.get("act") == "gear" and g.want_gear > 0 and t - cue_t > REACT else maxi(now, 1)


## Stands still until the cues for moving off are all done. Nothing says go: having done them is what it waits for.
func _pedals(r: Dictionary, dt: float) -> void:
	if _wait_for_cues(): r.throttle = 0.0; r.brake = 0.4
	super(r, dt)
	if r.throttle == 0.0 and g.cue.get("id") == "now/gear" and t - cue_t > REACT: r.clutch = 1.0; r.gear = 1      # with the real clutch, 1st needs it down


func _wait_for_cues() -> bool: return a.get("style", "") != "ignore" and coach.detectors.parked and car.speed < 0.3 and (g._dyn.is_empty() or not g.cue.is_empty() and str(g.cue.id).begins_with("now/"))


func _tick() -> void:
	super()
	if not going or main.state != 1 or car.input._robot == null: return
	var r: Dictionary = car.input._robot
	var c := g.cue
	if a.get("style", "") == "ignore": c = {}; ind_now = 0
	var ready := t - cue_t > REACT
	if ready and c.get("act") == "signal": ind_now = c.side
	if ready and c.get("act") == "off": ind_now = 0
	if c.is_empty() and coach.detectors.parked == false and g._dyn_kind == "" and ind_now == 1 and g._next_signal() == 0 and coach.detectors._junction().is_empty() and not a.has("keep"): ind_now = 0      # after moving off
	r.indicator = ind_now
	if a.has("meets") and not coach.last_frame.get("meet", {}).is_empty() and coach.last_frame.meet.clear != _was_clear:
		_was_clear = coach.last_frame.meet.clear
		print("FLIP s=%.1f v=%.1f %s | %s" % [g._nose, car.speed, coach.last_frame.meet, coach.detectors._meets])
	if a.has("meets") and int(t * 90) % 9 == 0 and not coach.last_frame.get("meet", {}).is_empty(): var mm: Dictionary = coach.last_frame.meet; print("MEET s=%.1f v=%.1f acc %.2f dist %.1f clear %s seen %s entered %s brake %.2f gas %.2f gear %d cue %s" % [g._nose, car.speed, coach.last_frame.accel, mm.dist, mm.clear, mm.seen, mm.entered, car.brake, car.throttle, car.gearbox.gear if car.gearbox else 0, cue_id])
	if a.has("riders") and int(t * 90) % 45 == 0:
		var rr := ""
		for q in coach.last_frame.get("riders", []): rr += " %s ahead %.0f side %.1f v %.0f %s" % [q.kind, q.ahead, q.side, q.v, q.way]
		print("RIDE s=%.0f mph=%.0f out %.1f/%.1f speed %.0f lead %s cue %s |%s" % [g._nose, car.speed_mph, out, out_to, g.speed_to_be / 0.44704, coach.last_frame.get("lead", {}), cue_id, rr])
	if a.has("shifts") and coach.detectors.gears._shift.get("live", false): print("SHIFT s=%.1f %d>%d v=%.2f accel %.2f brake %.2f gas %.2f slope %.3f grip %.2f rpm %.0f peak %.2f" % [s, coach.detectors.gears._shift.from, coach.detectors.gears._shift.to, v_(), coach.last_frame.get("accel", 0.0), car.brake, car.throttle, g._up, car.gearbox.drive.grip, car.gearbox.rpm, coach.detectors.gears._shift.peak])
	car.set_robot(r)
	var look := ""
	var yaw := 0.0
	if ready:
		for z in c.get("zones", []):
			var from: float = g.since[c.i] if c.has("i") else c.get("t", 0.0)
			if g._saw(z, from): continue
			look = {"R": "", "L": ""}.get(z, z)
			yaw = {"rear": -20.0, "right": 45.0, "left": -45.0, "shoulder_r": 85.0, "R": 50.0, "L": -50.0}[z]
			break
	car.look_target = look
	car.head_yaw = yaw


## What it costs: the thinking, and the drawing (only with a window).
func _cost() -> void:
	await _drive(float(a.get("from", 1330.0)), float(a.get("from", 1330.0)) + 85.0)
	car.hold = true
	await wait(1.0)
	var n := 3000
	var t0 := Time.get_ticks_usec()
	for i in n: g._physics_process(0.0)
	print("COST CPU %.3f ms a tick, 90 ticks a second, cue %s" % [(Time.get_ticks_usec() - t0) / 1000.0 / n, g.cue.get("words", "-")])
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var sums := {true: [], false: []}
	g.set_physics_process(false)
	for turn in 10:
		var on: bool = turn % 2 == 0
		g.show.visible = on
		for k in 60:
			await process_frame
			if k > 15: sums[on].append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	for k in sums: sums[k].sort(); print("COST GPU guide ", "on " if k else "off", " median %.3f ms" % sums[k][sums[k].size() / 2])
	quit()


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [pics, n])
	shots += 1


## How long the words of each cue could really be read: the display hides them at a line, and directions come first.
func _read(dt: float) -> void:
	if g.cue.is_empty() or main.hud == null: return
	var id: String = g.cue.id if g.cue.has("i") else "%s %d" % [g.cue.id, int(cue_t)]
	if not words_t.has(id): words_t[id] = [0.0, 0.0, main.hud.kind, int(g._nose)]
	words_t[id][0] += dt
	if main.hud.kind == "guide" and main.hud._text.is_visible_in_tree(): words_t[id][1] += dt
	else: words_t[id][2] = main.hud.kind if main.hud.kind != "guide" else "line"


func _pics() -> void:
	if pic_queue.is_empty() or t - float(pic_queue[0][1]) < 0.25: return
	var q: Array = pic_queue.pop_front()
	_snap(q[0])


## The order, the timing and the count of everything that was shown.
func _check() -> void:
	var first := {}; var again := []; var after := []; var late := []; var wrong := []
	var ended := {}
	for q in g.log_:
		if q[2] == "cue" and "@" in q[3]:
			if ended.has(q[3]): after.append(q[3])
			if not first.has(q[3]): first[q[3]] = q
		elif q[2] in ["done", "missed", "not needed"]: ended[q[3]] = q
	for st in g.plan.steps:
		if not first.has(st.id): continue
		var secs: float = 0.0
		for e in g.early: if e[0] == st.id: secs = e[1]
		if st.act == "signal": secs += (st.at - st.due) / 9.0       # to the line, at about 20 mph
		if st.act in ["mirror", "signal", "slow"] and not st.tag.ends_with("_out") and secs < 1.4: late.append([st.id, snappedf(secs, 0.1)])
	for p in g.plan.places:
		var o := []
		for tag in ["mirror", "signal", "look_r", "look_l", "mirror_out", "signal_out"]: if first.has(p.id + "/" + tag): o.append(first[p.id + "/" + tag][0])
		var sorted := o.duplicate(); sorted.sort()
		if o != sorted: wrong.append(p.id)
	ok("no cue after it was done", after.is_empty(), after)
	ok("mirrors, signal and slow come early enough", late.is_empty(), late)
	ok("the order is right at every place", wrong.is_empty(), wrong)
	for k in words_t: if words_t[k][1] < minf(0.6, words_t[k][0] * 0.8): print("UNREAD s=%d %s up %.1f s, words %.1f s, behind %s" % [words_t[k][3], k, words_t[k][0], words_t[k][1], words_t[k][2]])
	var total := 0
	for k in g.stars: total += g.stars[k]
	print("STARS %d of %d, best streak %d, cues %d, missed %s" % [total, g.stars.size() * 3, g.best, first.size(), g._miss])
	print("PLACES ", g.stars)
	ms.sort()
	print("BAD ", bad)


func _plan() -> void:
	main.start_level(route, Guide.how())
	while main._starting or main.state != 1: await process_frame
	var f := FileAccess.open("res://player/guide_plan_%s.txt" % route, FileAccess.WRITE)
	f.store_string(g.plan.text(route))
	f.close()
	print("PLAN written: %d places, %d steps, %d slows" % [g.plan.places.size(), g.plan.steps.size(), g.plan.slows.size()])
	for q in g.plan.slows: print("SLOW %d to %.1f mph  %s" % [int(q.s), q.v * 2.237, q.place])
	quit()


func _begin(extra: Dictionary) -> void:
	going = false
	if car: car.set_robot(null)
	extra.seed = 3
	main.start_level(route, extra)
	while main._starting or main.state != 1: await process_frame


## Drives a stretch with the cues.
func _drive(from: float, to: float, each := Callable()) -> void:
	await _begin(Guide.how(from))
	_hook()
	s = from
	t = 0.0
	still = 0.0
	off_t = 0.0
	give = 0
	going = true
	while s < to and going:
		await process_frame
		if each.is_valid(): each.call()
	going = false
	car.set_robot(null)


func _nothing() -> bool:
	if not g.cue.is_empty() or g.show and (main.hud.has("guide") or g.show.pip.visible): return false
	return g.show == null or not g.show.pieces.any(func(q): return q.visible)


func _rules() -> void:
	# A marked mock test: off until they press Help, and then the result says so.
	main.settings.help = true
	await _begin({})
	if not main.card_open.is_empty(): main._answer(0)
	await wait(1.5)
	ok("mock test starts with help off, on the button too", not main.help_on() and main.cockpit.screen.help == "off")
	ok("mock test: nothing shown", g.on and not g.guided and _nothing())
	ok("mock test: not marked as helped", not main.rewards.helped)
	main._control("help")
	await wait(0.8)
	ok("mock test: help pressed, the cues come", not g.cue.is_empty(), g.cue.get("words"))
	ok("mock test: now it says with help", main.rewards.helped and main.rewards.state().helped)
	ok("the result says with help", str(Rewards.result_rows({"with_help": true, "drove": "manual"}, Color.WHITE)).contains("With help on"))
	ok("no help, no such words", not str(Rewards.result_rows({"with_help": false, "drove": "manual"}, Color.WHITE)).contains("With help on"))
	main._control("help")
	await wait(0.2)
	ok("mock test: off again, all gone", _nothing())
	# Exam mode.
	main.settings.exam = true
	main._help_shown()
	await _begin({})
	if not main.card_open.is_empty(): main._answer(0)
	await wait(1.5)
	main._control("help")
	await wait(0.5)
	ok("exam mode: nothing, even when Help is pressed", _nothing())
	await _begin(Guide.how())
	await wait(1.0)
	ok("exam mode: nothing in a Perfect drive", _nothing())
	main.settings.exam = false
	main._help_shown()
	# A lesson has the learner's own choice back.
	main.settings.erase("help_was"); main.settings.help = true
	await _begin({})
	main.start_level("park-parallel", {"mode": "show"})
	while main._starting or main.state != 1: await process_frame
	ok("a lesson after a mock test has help back on", main.help_on())
	ok("no guide in a lesson", not g.on)
	# Help off and on in the middle of a roundabout.
	var d := {"off": false, "gone": true, "back": false, "t": 0.0}
	await _drive(1300.0, 1600.0, func():
		if g._nose > 1484.0 and not d.off: d.off = true; d.t = t; main._control("help")
		elif d.off and not main.help_on():
			if t - d.t > 0.1 and not _nothing(): d.gone = false
			if t - d.t > 1.2: main._control("help"); d.t = t
		elif d.off and not g.cue.is_empty(): d.back = true)
	ok("help off in a roundabout: gone at once", d.off and d.gone)
	ok("help on again: back at once, no pause", d.back and main.state == 1)
	ok("what was done while it was off still counts", g.stars.has("roundabout@1480"), g.stars)
	# Help that fades, and comes back.
	var id := "roundabout@1925"
	var count := func(good: int) -> Array:
		main.settings.guide = {"at": 0.0, "places": {id: {"best": 3, "good": good}}, "streak": 0}
		await _drive(1750.0, 2010.0)
		return g.log_.filter(func(q): return q[2] == "cue" and str(q[3]).begins_with(id)).map(func(q): return [q[3], snappedf(q[1], 1.0)])
	var c0: Array = await count.call(0)
	ok("a new place shows its cues", c0.size() >= 4, c0)
	var c2: Array = await count.call(2)
	ok("after 2 good goes they come later", c2.is_empty() or c2[0][1] > c0[0][1] + 5.0, c2)
	var c4: Array = await count.call(4)
	ok("after 4 there are none", c4.is_empty(), c4)
	ok("without cues this driver slips, so they come back", g.good(id) == 0, [g.stars.get(id), g._miss])
	ok("the plan that can be read is the plan that is driven", FileAccess.get_file_as_string("res://player/guide_plan_%s.txt" % route).replace("\r", "") == g.plan.text(route))
	# The page at the end.
	g.page()
	await wait(0.3)
	ok("end page: best streak and one thing to practise", main.panel.visible and main.panel.cards[0].id == "guide_again", main.panel.cards.map(func(c): return c.id))
	g.star_page(0)
	await wait(0.2)
	ok("every star page", main.panel.visible)
	main._chosen("guide_again")
	await process_frame
	while main._starting or main.state != 1: await process_frame
	ok("Try that junction again starts before it", g.on and absf(g._nose - (1925.0 - 230.0)) < 40.0 and g._to > 1970.0, g._nose)
	print("BAD ", bad)
	quit(1 if bad else 0)


func v_() -> float: return absf(car.speed)
