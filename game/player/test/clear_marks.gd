extends SceneTree
## The arrows stand where the coach marks, and nowhere else.
## godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_marks.gd -- --flat --mute --nosave     (--pics=<folder>: pictures, not headless)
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
	await routes()            # parking has its own: test/parking.gd
	print("BAD ", bad)
	quit(1 if bad else 0)

func begin(id: String, extra := {}) -> void:
	main.start_level(id, extra)
	while main._starting or main.state != 1: await process_frame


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
