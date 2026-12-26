extends SceneTree
## The small screen in the dash: a picture, at most four big words, a smaller "Next", nothing said twice, nothing cut off,
## and letters big enough from the seat in both cars. A lesson that breaks this also writes SMALL SCREEN in last-run.log.
## godot --headless --xr-mode off --fixed-fps 90 --path game -s res://player/test/small_screen.gd -- --flat --mute --nosave     (--pics=<folder>: every face as drawn, not headless)
const MAIN_DEG := 1.2
const NEXT_DEG := 0.8
var main: Node
var bad := 0


func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func wait(s: float) -> void: await create_timer(s).timeout
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func go() -> void:
	await wait(1.0)
	rules()
	await sizes()
	for d in said(): check(d)
	await live()
	await pictures()
	print("BAD ", bad)
	quit(1 if bad else 0)


func check(d: Dictionary) -> void:
	var w := DashScreen.wrong(d)
	ok("%s | %s | %s" % [d.get("icon", ""), d.get("main", ""), d.get("next", "")], w == "", w)


func rules() -> void:
	for q in [[{"main": "Full lock left now please"}, "five words"], [{"main": "Stop", "next": "look over your left shoulder"}, "five words after Next"], [{"main": "Reverse slowly", "next": "reverse slowly"}, "the same twice"],
		[{"main": "Stop", "title": "Step 2 of 5"}, "a title"], [{"main": "Stop", "icon": "nonsense"}, "an unknown picture"], [{"main": "Extraordinarily uncomfortable circumstances"}, "too wide"], [{"next": "stop"}, "no main words"]]:
		ok("refused: " + q[1], DashScreen.wrong(q[0]) != "", DashScreen.wrong(q[0]))
	ok("nothing at all is fine: the clock", DashScreen.wrong({}) == "")


## Height of a capital letter in degrees, seen from the seat, where the words stand.
func sizes() -> void:
	for car in ["automatic", "celica"]:
		main.manual.set_on(car == "celica"); await wait(0.3)
		var eye: Vector3 = main.car.body.global_transform * main.rig.eye()
		for q in [["main", DashScreen.BIG, DashScreen.TEXT.get_center().y / 432.0, MAIN_DEG], ["next", DashScreen.NEXT, DashScreen.NEXT_AT / 432.0, NEXT_DEG]]:
			var cap: float = q[1] * 0.714       # Open Sans
			var per := _px_per_degree(eye, q[2])
			ok("%s, %s: %.2f degrees high, at least %.1f" % [car, q[0], cap / per, q[3]], per > 0.0 and cap / per >= q[3], "%.0f px, %.1f px a degree" % [cap, per])


func _px_per_degree(eye: Vector3, v: float) -> float:
	var first := {}
	for y in range(-500, 0, 1):
		for x in range(100, 450, 25):
			var d: Vector3 = main.car.body.global_basis * (Basis(Vector3.UP, deg_to_rad(x * 0.1)) * Basis(Vector3.RIGHT, deg_to_rad(y * 0.1)) * Vector3.FORWARD)
			var h: Vector3 = main.cockpit.screen_ray(eye, d)
			if h.z <= 0.0 or h.x < 0.05 or h.x > 0.95 or absf(h.y - v) > 0.12: continue
			if not first.has(x): first[x] = [y * 0.1, h.y, 0.0, 0.0]
			first[x][2] = y * 0.1; first[x][3] = h.y
	var most := 0.0
	for x in first:
		var q: Array = first[x]
		if absf(q[2] - q[0]) > 1.0: most = maxf(most, absf(q[3] - q[1]) * 432.0 / absf(q[2] - q[0]))
	return most


## Every fixed line that can be known without driving.
func said() -> Array:
	var out := []
	for t in ["left", "right", "ahead"]:
		for e in [0, 1, 2, 3, 4]: for y in [5.0, 90.0, 190.0, 850.0, 2600.0]: out.append(main._sat_nav(t, e, y))
	for w in MeetingCoach.ASK.values() + MeetingCoach.CHANGED.values() + [MeetingCoach.START, MeetingCoach.CLEAR_NOW]: out.append({"icon": "stop", "main": w[0], "next": w[1]})
	return out


## Each place for some seconds: what is shown is always allowed, the same as on the windscreen, and gone with Guidance off or in a test.
func live() -> void:
	main.manual.set_on(true)
	for id in ["learn", "park-reverse-bay", "park-parallel", "park-forward-bay", "park-pull-up-right", "gears-move", "gears-drill", "meet-cars", "guide", "mock"]:
		for on in [true, false]:
			main.set_guidance(on)
			while main._starting: await process_frame
			if id == "guide": main.start_level(Guide.own_route(), main.guide.how())
			elif id == "mock": main.start_level("rio-10")
			else: main.start_level(id, {"mode": "first"} if id == "learn" else {})
			while main._starting: await process_frame
			var seen := {}
			for i in 450:
				await process_frame
				var s: DashScreen = main.cockpit.screen
				var w := DashScreen.wrong(s.now)
				if w != "": seen["WRONG " + w] = true
				elif s.now.hash() != main.step.hash(): seen["NOT THE STEP"] = true
				elif s.now.is_empty(): seen["(clock)"] = true
				else: seen["%s / %s" % [s.now.main, s.now.get("next", "")]] = true
				if not on and str(s.now.get("next", "")) != "": seen["WRONG next with Guidance off"] = true
				if id == "mock" and not s.now.is_empty(): seen["WRONG tip in a test"] = true
			ok("%s, Guidance %s" % [id, "on" if on else "off"], not seen.keys().any(func(k): return k.begins_with("WRONG") or k.begins_with("NOT")), seen.keys())
	main.set_guidance(true)
	while main._starting: await process_frame
	main._menu()


func pictures() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): out = a.trim_prefix("--pics=")
	if out == "": return
	var vp := SubViewport.new(); vp.size = Vector2i(768, 432); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var n := 0
	for q in [[{}, {}], [{"icon": "wheel-left-2", "main": "Full lock left", "next": "reverse slowly"}, {"share": 0.4}], [main._sat_nav("left", 2, 190.0), {}], [{}, {"strip": true, "near": "lights"}]]:
		var s := DashScreen.new(); s.put(q[0]); s.tick()
		for k in q[1]: s.set(k, q[1][k])
		vp.add_child(s)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/face-%d.png" % [out, n]); s.queue_free(); n += 1
