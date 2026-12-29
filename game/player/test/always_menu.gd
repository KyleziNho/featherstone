extends SceneTree
## Menu always works. Presses it in every state and at hundreds of random moments, by the button, the small screen, the pad
## and the keyboard, and wants a page within half a second and a way back to driving.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/always_menu.gd -- --simvr --manual --mute --nosave [--times=300] [--seed=1]
const SOON := 0.5
var main: Node
var bad := 0
var worst := 0.0
var rng := RandomNumberGenerator.new()
var opt := {}
var ways := ["button", "screen", "stick", "escape", "pad"]


func ok(what: String, good: bool, more: Variant = "") -> void:
	if not good: bad += 1
	print("ok   " if good else "FAIL ", what, "" if good else "   " + str(more))


func wait(s: float) -> void:
	var t := 0.0
	while t < s: await process_frame; t += root.get_process_delta_time()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): opt[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	rng.seed = int(opt.get("seed", "1"))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func press(way: String) -> void:
	match way:
		"button": main.rig.action.emit("menu")
		"stick": main.rig._pressed("primary_click", 0)
		"screen": main._control("menu")       # what a tap on the small screen sends
		"escape":
			var e := InputEventKey.new(); e.physical_keycode = KEY_ESCAPE; e.pressed = true; root.push_input(e)
		"pad":
			var e := InputEventJoypadButton.new(); e.button_index = JOY_BUTTON_START; e.pressed = true; root.push_input(e)


## Pressed now, is there a page within half a second? In a pause the same button drives on, so there it is pressed again.
func menu(what: String, way := "button") -> bool:
	var paused: bool = main.state == main.State.PAUSE and main.panel.visible
	press(way)
	if paused: await wait(0.05); press(way)
	var t := 0.0
	while t < 3.0 and not (main.panel.visible and main.panel.cards.size() > 0 and main._fade < 0.98):
		await process_frame
		t += root.get_process_delta_time()
	worst = maxf(worst, t)
	var good: bool = t <= SOON and main.state != main.State.DRIVE and not main.panel.cards.is_empty()
	if not good: ok("%s, by %s: a page" % [what, way], false, "%.2f s, state %d, panel %s, black %.2f, starting %s" % [t, main.state, main.panel.visible, main._fade, main._starting])
	return good


## From whatever page is up, back to a car that drives.
func drive_again() -> bool:
	for i in 4:
		var ids: Array = main.panel.cards.map(func(c): return c.id)
		if "resume" in ids: main._chosen("resume"); break
		if "tab:gears" in ids: main._chosen("go:gears-move"); break
		main._act("back" if not "menu" in ids else "menu")
		if not "menu" in ids: await process_frame
	var t := 0.0
	while t < 25.0 and not (main.state == main.State.DRIVE and not main._starting and not main.panel.visible and main.car.enabled):
		await process_frame
		t += root.get_process_delta_time()
	return t < 25.0


func start(id: String, how := {}) -> void:
	main.start_level(id, how)
	while main._starting: await process_frame
	main.car.input.throttle = 0.0


func every_state() -> void:
	for way in ways:
		var all := true
		main._menu(); await wait(0.1); all = await menu("the first page", way) and all
		main._chosen("options"); await wait(0.1); all = await menu("settings", way) and all
		main._chosen("go:gears-move"); await wait(0.05); all = await menu("going dark", way) and all
		main._chosen("go:park-parallel"); await wait(0.45); all = await menu("a lesson is starting", way) and all
		await start("learn", {"mode": "first"}); await wait(0.3); all = await menu("tutorial", way) and all
		ok("%s: tutorial, and back" % way, await drive_again())
		await start("learn", {"mode": "comfort"}); await wait(0.3); all = await menu("get comfortable", way) and all
		await start("meet-cars"); await wait(0.5); all = await menu("parked cars", way) and all
		main._chosen("options"); await wait(0.1); all = await menu("settings from a pause", way) and all
		main._chosen("retry"); await wait(0.1); all = await menu("again, going dark", way) and all
		await start("gears-move"); main._finished({"lesson": "move", "good": "x", "fix": "y"}); await wait(0.1); all = await menu("just finished, no page yet", way) and all
		await start("park-parallel"); main._finished({"good": "Parked", "fix": ""}); await wait(1.2); all = await menu("end page", way) and all
		# On the move, and counting down after a pause.
		await start("gears-move"); main.car.speed = 9.0; await wait(0.1); all = await menu("on the move", way) and all
		main._chosen("resume"); await wait(0.6); all = await menu("counting down", way) and all
		ok("%s: a page every time" % way, all)


func failed_pages() -> void:
	for state in [main.State.MENU, main.State.PAUSE, main.State.RESULT]:
		await start("gears-move")
		main.state = state; main.car.enabled = false; main.panel.clear()
		ok("state %d with its page missing" % state, await menu("missing page"))
		ok("  and back", await drive_again())
		main.state = state; main.car.enabled = false; main.panel.clear()
		await wait(5.0)
		ok("  and with nobody pressing, it comes by itself", main.panel.visible)
	# The view stayed black, and a start that died half way.
	await start("gears-move"); main._dark = true; await wait(1.5); ok("never black for good", not main._dark)
	main._menu(); main._starting = true; main._dark = true; await wait(1.0)
	ok("a start that died", await menu("dead start")); ok("  and back", await drive_again())


func the_town() -> void:
	for when in [0.02, 0.3, 1.0, 4.0]:
		main._menu(); await wait(0.1)
		main.start_level("rio-10", {"seed": 1}); await wait(when)
		ok("the town is loading, after %.2f s" % when, await menu("loading"))
	# Late: while it goes into the scene.
	main.start_level("rio-10", {"seed": 1})
	while main._starting and (main._half.is_empty() or main._half.town.built < 0.85): await process_frame
	while main._starting and not main._half.is_empty(): await process_frame
	await process_frame; await process_frame
	ok("the town is going into the scene", main._starting and await menu("going in"), main._starting)
	ok("  a lesson after that", await drive_again())
	main.start_level("rio-10", {"seed": 1})
	while main._starting: await process_frame
	ok("  and the test after all", main.state == main.State.DRIVE and main.world_name == "rio-10" and main.is_mock() and main.world.is_inside_tree(), main.world_name)
	ok("  every slow look-up is done before the drive", main.world.traffic._outs_of == main.world.traffic.route and main.world.traffic._linked)
	for way in ways: ok("in a test, by " + way, await menu("mock", way)); main._chosen("resume"); await wait(0.1)
	# Its own endings.
	main.test_over.over = {}
	await menu("mock"); main._chosen("finish"); await wait(0.1)
	ok("End the test: the result at once", main.panel.visible and main.state == main.State.RESULT and not main.panel.cards.any(func(c): return c.id == "resume"))
	ok("  it is the result", main.panel.cards.any(func(c): return c.id == "retry"), main.panel.cards.map(func(c): return c.id))
	var said := " ".join(main.panel.find_children("*", "Label3D", true, false).map(func(l): return l.text))
	ok("ended early: Not finished, never Pass or Fail", main.report.verdict == "unfinished" and not main.report.passed and said.contains("Not finished") and not said.contains("Pass") and not said.contains("Fail") and said.contains("No faults so far") and main.panel.cards[0].id == "retry", said)
	await wait(3.0)
	ok("  and Menu goes on from there", await menu("result page") and main.state == main.State.MENU)


## Taken off and put back on, in every state; and what is said of a test that was left.
func the_headset() -> void:
	if not main.args.has("simvr"): return
	var sim: Dictionary = main.rig.sim_state
	for what in ["driving", "paused", "loading", "end page", "first page"]:
		match what:
			"driving", "paused": await start("gears-move")
			"loading": main._chosen("go:park-parallel")
			"end page": await start("park-parallel"); main._finished({"good": "Parked", "fix": ""}); await wait(1.2)
			"first page": main._menu()
		if what == "paused": main._pause()
		sim.worn = false; await wait(1.5)
		ok("headset off, %s" % what, await menu("headset off"))
		sim.worn = true; await wait(1.5)
		ok("  on again", await menu("headset on"))
		ok("  and back", await drive_again())
	sim.erase("worn")


func saved_tests() -> void:
	var one := {"heading": "junction_obs", "kind": "conflict", "severity": "driving", "estimate": false, "sure": true}
	var cases := {"clean": [[], {}, true], "15 small faults": [range(15).map(func(_i): return one), {}, true], "16 small faults": [range(16).map(func(_i): return one), {}, false],
		"a serious fault": [[one.merged({"severity": "serious"}, true)], {}, false], "a dangerous fault": [[one.merged({"severity": "dangerous"}, true)], {}, false],
		"a guess about repeats": [[one.merged({"severity": "serious", "estimate": true, "sure": false}, true)], {}, true], "one we are not sure of": [[one.merged({"severity": "serious", "sure": false}, true)], {}, true],
		"failed, saved by an older version": [[], {"failed": true}, false]}
	for c in cases:
		var d := {"ledger": {"faults": cases[c][0], "wait": []}}
		d.merge(cases[c][1])
		main._write(main.RESUME_FILE, {"route": "rio-10", "seed": 1, "minutes": 4.0, "manual": true, "coach": d})
		main._menu()
		main._chosen("tab:tests")
		var offered: bool = main.panel.cards.any(func(k): return k.id == "resume_test")
		ok("left with %s: %s" % [c, "carry on" if cases[c][2] else "not offered again"], offered == cases[c][2], main.panel.cards.map(func(k): return k.id))
		ok("  a new test is there", main.panel.cards.any(func(k): return k.id == "mock"))
	DirAccess.remove_absolute(main.RESUME_FILE)


func random_moments(times: int) -> void:
	var good := 0
	for i in times:
		var way: String = ways[rng.randi_range(0, ways.size() - 1)]
		match rng.randi_range(0, 5):
			0: main._chosen(["go:park-reverse-bay", "go:gears-move", "cars", "first", "fit:start"][rng.randi_range(0, 4)])
			1: main._chosen("options" if main.panel.visible else "")
			2: if main.state == main.State.DRIVE and main.coach and not main._starting: main._finished({"good": "x", "fix": "y", "lesson": "move"})
			3: main._chosen(["retry", "resume", "menu", "back"][rng.randi_range(0, 3)] if main.panel.visible else "")
			4: if main.panel.visible: main.panel.press()
			5: main._act("retry")
		await wait(rng.randf_range(0.0, 1.4) * rng.randf())
		good += int(await menu("random %d" % i, way))
	ok("%d random moments: a page every time" % times, good == times, good)
	ok("  and back to driving", await drive_again())


func go() -> void:
	await wait(1.0)
	var only: String = opt.get("only", "")
	if only in ["", "states"]: await every_state()
	if only in ["", "failed"]: await failed_pages()
	if only in ["", "failed"]: await the_headset(); saved_tests()
	if only in ["", "random"]: await random_moments(int(opt.get("times", "300")))
	if only in ["", "town"]: await the_town()
	print("longest wait for a page %.2f s" % worst)
	print("BAD ", bad)
	quit(mini(bad, 90))
