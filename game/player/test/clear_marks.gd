extends SceneTree
## The arrows stand where the coach marks, and nowhere else.
## godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_marks.gd -- --flat --mute --nosave     (parking | routes: only that half; --pics=<folder>: pictures, not headless)
var main: Node
var bad := 0
var pics := ""

func ok(n: String, c: bool, x = "") -> void:
	if not c: bad += 1
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
func wait(s: float) -> void: await create_timer(s).timeout
func snap(n: String, view := "") -> void:
	if pics == "": return
	if view != "": main.args.view = view
	await wait(0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics + "/" + n + ".png")
	main.args.erase("view")
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func go() -> void:
	await wait(1.0)
	var only := OS.get_cmdline_user_args()
	if not only.has("routes"): await parking()
	if not only.has("parking"): await routes()
	print("BAD ", bad)
	quit(1 if bad else 0)

func begin(id: String, extra := {}) -> void:
	main.start_level(id, extra)
	while main._starting or main.state != 1: await process_frame


# --- Parking ------------------------------------------------------------------------------

func parking() -> void:
	for id in ParkingGeo.IDS:
		await begin("park-" + id, {"mode": "show"})
		var c: ParkingCoach = main.coach
		var pm: ParkMarks = c.marks
		var two := 0; var far := 0.0; var wrong_way := 0; var unlawful := 0; var early_green := 0; var green := {}; var stages := {}; var shown := {}; var step_was := -1; var t := 0.0; var last := -1
		var got_pic := {}
		var left := false; var words := []
		while c.phase != "done" and t < 150.0:
			await process_frame
			t += 1.0 / 90
			if c.phase == "leave":
				if not left: words = [StepWords.now(main)[1]]; main.car.set_robot({"brake": 0.5, "reverse": false}); await wait(2.0); words += StepWords.now(main); await snap("park-leave")
				left = true
				main.car.set_robot(load("res://player/test/parking.gd").leave_robot(c, main.car))
			if c.phase != "move": continue
			var seg: Vector2 = c.geo.segs[c.k]
			var steer := -signf(seg.y) * minf(1.0, absf(seg.y) * ParkingGeo.radius())
			if c.k != last:
				last = c.k
				# First sit with the wheel the other way: the wheel picture must come, then go when it is right.
				main.car.set_robot({"brake": 0.5, "steer": 0.6 if steer == 0.0 else -steer, "reverse": seg.x < 0})
				await wait(1.0)
				stages["%d %s" % [c.k, pm.stage]] = true
				if c.phase == "move" and (pm.stage != "wheel" or not pm._sign_id.begins_with(["left", "ahead", "right"][ParkingCoach.wheel_of(seg) + 1])): wrong_way += 1
				if pm._green > 0.0: early_green += 1
				await snap("park-%s-%d-wheel" % [id, c.k + 1])
				main.car.set_robot({"brake": 0.5, "steer": steer, "reverse": seg.x < 0})
				await wait(1.0)
				if c.phase == "move" and pm.stage == "wheel": wrong_way += 1
				if pm.stage == "look": await snap("park-%s-%d-look" % [id, c.k + 1])
				var guard := 0
				while pm.stage == "look" and guard < 4:
					stages["%d %s" % [c.k, pm.side]] = true
					c.looked[pm.side] = true; guard += 1
					await wait(0.05)
				c._told_stop = false
				await snap("park-%s-%d-go" % [id, c.k + 1])
			# Never two arrows; the box is where the coach ends this step.
			var arrows := int(pm.stop.visible and pm.stop._arrow.visible) + int(c._arrow.visible) + int(pm._sign_id != "" and main.hud.kind == "guide")
			if arrows > 1 or (pm.stop._arrow.visible and pm.stop.visible and c._arrow_m.visible): two += 1
			if pm.stop.visible and pm._green <= 0.0:
				shown[c.k] = true
				if not ParkMarks.lawful(id, c.k): unlawful += 1
				# Independent of ParkMarks: go on from where the car is by the metres the coach says are left, along the coach's own path.
				var end := ParkingGeo.step(c._from, c._len * signf(seg.x), seg.y)
				var tip := ParkingGeo.at(end, ParkingGeo.BASE + ParkingGeo.TAIL if seg.x > 0.0 else -ParkingGeo.TAIL, 0.0)
				var ideal: Vector3 = c.geo.poses[c.k + 1]
				far = maxf(far, maxf(pm.stop.at.distance_to(ParkingGeo.to_world(tip, 0.025)), 0.0))
				far = maxf(far, maxf(0.0, Vector2(end.x - ideal.x, end.y - ideal.y).length() - ParkingCoach.NEAR))
				if pm.stop.good and not (main.car.speed_mph < 0.25 and absf(c.measure()[0]) < 0.45): early_green += 1
			if pm.stop.visible and pm.stop.good: green[c.k if pm._green <= 0.0 else c.k - 1] = true
			var m: Array = c.measure()
			if m[0] < 1.0 and not got_pic.has(c.k): got_pic[c.k] = true; await snap("park-%s-%d-near" % [id, c.k + 1])
			var goal: float = clampf((m[0] - 0.05) * 1.2, 0.0, 1.0)
			var ctl := {"steer": steer, "reverse": seg.x < 0}
			if c._told_stop or goal <= 0.0: ctl.brake = 0.5
			elif absf(main.car.speed) > goal: ctl.brake = 0.12
			else: ctl.throttle = 0.12
			main.car.set_robot(ctl)
			if c._still > 0.25 and c.stopped_right() and not got_pic.has("g%d" % c.k): got_pic["g%d" % c.k] = true; await snap("park-%s-%d-green" % [id, c.k + 1])
		var want: Array = range(c.steps.size()).filter(func(k): return ParkMarks.lawful(id, k))
		ok("%s: done with the arrows up" % id, c.phase == "done", "%d redo, %d touches" % [c.redo, c.touches])
		if id == "pull-up-right":
			var p := ParkingGeo.pose_of(main.car.global_transform)
			ok("  then they move off again, looking first, and end on the left", left and p.y < 2.9 and p.y - ParkingGeo.HALF > 0.2 and c._parked[0] and c._parked[2], [left, p, c._parked])
			ok("  told the gear first, then the looking", words == ["gear", "Look all round. Signal if needed. Move off", "look"], words)
		else: ok("  no moving off step", not left)
		ok("  the wheel arrow turns the coach's way in every step, and goes when the wheel is there", wrong_way == 0, wrong_way)
		ok("  the box is where the coach ends each step", far < 0.03, "%.3f m" % far)
		ok("  shown for every step that ends in a lawful place, and no other", shown.keys() == want and unlawful == 0, shown.keys())
		ok("  green after each of those, never before", want.all(func(k): return green.has(k) or k == c.steps.size() - 1) and early_green == 0, [green.keys(), early_green])
		ok("  one arrow at a time", two == 0, two)
		var backs: Array = range(c.steps.size()).filter(func(k): return c.geo.segs[k].x < 0.0)
		ok("  a look over each shoulder before reversing", backs.all(func(k): return stages.has("%d shoulder_l" % k) and stages.has("%d shoulder_r" % k)), stages.keys().filter(func(s): return s.contains("shoulder")))
		main.car.set_robot(null)
		await wait(0.9)
	# No help where none was asked for.
	for q in [["quiz", 2, false], ["drive", 2, false], ["show", 0, false], ["show", 2, true]]:
		main.settings.arrows = q[1]; main.settings.exam = q[2]
		await begin("park-reverse-bay", {"mode": q[0]})
		if q[0] == "quiz": await wait(0.3); main._chosen("answer:1")
		await wait(0.5)
		var c: ParkingCoach = main.coach
		ok("no markers: %s, arrows %d, exam %s" % q, not c.marks.stop.visible and c.marks._sign_id == "" and [c._arrow, c._arrow_m, c._label, c._trail].all(func(n): return not n.visible))
	main.settings.arrows = 2; main.settings.exam = false
	await begin("park-reverse-bay", {"mode": "show"}); await wait(0.3)
	ok("back on again", main.coach.marks._sign_id != "" or main.coach.marks.stop.visible)
	main._act("menu"); await wait(0.1)
	ok("a page of cards hides them", main.coach.marks._sign_id == "" and not main.coach._arrow.visible)
	main._act("menu")


# --- Routes --------------------------------------------------------------------------------

func routes() -> void:
	# Fading: on, less and less, off.
	var st := func(a, g, e = false): return StopMarks.strength({"arrows": a, "arrow_good": g, "exam": e})
	ok("help fades with good stops, then is gone", st.call(1, 0) == 1.0 and st.call(1, 7) < 0.6 and st.call(1, 14) == 0.0 and st.call(2, 99) == 1.0 and st.call(0, 0) == 0.0)
	ok("never in exam mode", st.call(2, 0, true) == 0.0 and st.call(1, 0, true) == 0.0)
	# An arrow gives way to what is behind it.
	var eye := Vector3(0, 1.2, 0)
	ok("covers: a car behind the arrow", GuideMark.covers(eye, Vector3(0, 0, -20), 1.9, 1.0, [[Vector3(0, 0, -40), 1.0, 0.0, 6.0]]))
	ok("  not one well to the side, nor one in front", not GuideMark.covers(eye, Vector3(0, 0, -20), 1.9, 1.0, [[Vector3(15, 0, -40), 1.0, 0.0, 6.0], [Vector3(0, 0, -10), 1.0, 0.0, 6.0]]))
	for id in ["rio-10", "rio-5", "rio-6", "rio-8", "rio-9"]: await route(id)


func route(id: String) -> void:
	main.settings.exam = false
	await begin(id, {"from_s": 300.0})
	var co: Node = main.coach
	var sm: StopMarks = co.get_node_or_null("StopMarks")
	ok("%s: markers are there" % id, sm != null and not sm._places.is_empty(), sm._places.size() if sm else "")
	if sm == null: return
	sm.set_physics_process(false)
	var L: DriveLine = main.world.route_line
	var right := 0; var tried := 0; var wrong := []; var shown := []; var calm := 0; var calm_ok := 0
	for e in co.detectors.events:
		if not e.has("sLine") or StopMarks.kind_of(e) == "": continue
		var s := StopMarks.line_of(e)
		var f := {"s": s - 20.0, "v": 5.0, "signals": {str(e.get("stop_id", "")): "red"}, "peds": {e.id: "waiting"}}
		var g: Dictionary = sm.find(f)
		tried += 1
		if g.is_empty() or g.s != s:
			if not sm.confirmed(s).is_empty(): wrong.append([e.id, g.get("id")])
			continue
		if sm.confirmed(s).is_empty(): wrong.append(e.id)
		right += 1
		shown.append(e)
		f.signals = {str(e.get("stop_id", "")): "green"}; f.peds = {}
		if g.kind == "stop" and (e.get("stop_id") != null or e.kind == "crossing"):
			calm += 1
			calm_ok += int(sm.find(f).get("s") != s)
	ok("  every marked place is the examiner's own line, and the paint confirms it", wrong.is_empty() and right > 0, "%d of %d places %s" % [right, tried, wrong])
	ok("  nothing on a green light or an empty crossing", calm == calm_ok, [calm_ok, calm])
	# "Pull up on the left"
	var boxes := 0; var asked := 0; var box_bad := []
	for e in co.detectors.events:
		if not e.has("sEnd") or e.has("sLine") or not str(e.kind).contains("stop") and not str(e.kind).contains("pull"): continue
		asked += 1
		var s: float = float(e.s) + 5.0
		while s < float(e.sEnd):
			var spot: Dictionary = sm.spot_at(s)
			if not spot.is_empty():
				boxes += 1
				if sm._bad(spot.place, L.dir(s - RouteTrack.NOSE), s - RouteTrack.NOSE) != "": box_bad.append(e.id)
				break
			s += 3.0
	ok("  pull-up boxes: only where the examiner's own check is happy", box_bad.is_empty(), "%d boxes for %d requests" % [boxes, asked])
	# For real: put the car there, wait, look, then stop at the line.
	sm.set_physics_process(true)
	var give: Array = shown.filter(func(e): return StopMarks.kind_of(e) == "give")
	var stops: Array = shown.filter(func(e): return StopMarks.kind_of(e) == "stop")
	for e in [give[mini(1, give.size() - 1)], give[-1], stops[0], stops[-1]]:
		var s := StopMarks.line_of(e)
		for back in [22.0, 1.2]:
			await begin(id, {"from_s": s - back - RouteTrack.NOSE})
			co = main.coach; sm = co.get_node("StopMarks")
			main.car.hold = true
			main.car.set_robot({"brake": 1.0})
			# A light has to be red for this, so wait for it.
			var t := 0.0
			while t < 100.0 and (sm.now.get("s") != s or sm._alpha < 0.95):
				await physics_frame
				t += 1.0 / 90
			var f: Dictionary = co.last_frame
			var seen: bool = sm.now.get("s") == s and sm.mark.visible
			var p := L.at(s)
			var off := Vector2(sm.mark.at.x - p.x, -sm.mark.at.z - p.y).length() if seen else 99.0
			ok("  %s from %.0f m: marker at the line" % [e.id, s - float(f.get("s", -1))], seen and off < 1.6, "%.2f m from it" % off)
			await wait(0.3)
			ok("    green only at the line", sm.mark.good == (back < 3.0), sm.mark.good)
			while pics != "" and main.hud.kind == "pick": await process_frame
			await snap("route-%s-%s-%d" % [id, str(e.id).replace("@", "-"), back])
	# Exam mode: the same place, nothing.
	main.settings.exam = true
	await begin(id, {"from_s": StopMarks.line_of(give[-1]) - 22.0})
	main.car.set_robot({"brake": 1.0})
	await wait(1.0)
	sm = main.coach.get_node_or_null("StopMarks")
	ok("  exam mode: no marker", sm == null or not sm.mark.visible)
	main.settings.exam = false
	main.car.set_robot(null)
