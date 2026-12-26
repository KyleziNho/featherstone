extends SceneTree
## Rewards in the real game on the rio-10 road: a quick look, moving off, praise, exam mode, report.
## godot --headless --xr-mode off --path game -s res://player/test/rewards_game.gd -- --mute --nosave --flat
## Add --pics=<folder> without --headless for pictures.
var main
var bad := 0
var pics := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.substr(7)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func ok(name: String, yes: bool, extra: Variant = "") -> void:
	print("ok   " if yes else "FAIL ", name, "  ", extra)
	if not yes: bad += 1


func wait(s: float) -> void: await create_timer(s).timeout


func snap(id: String) -> void:
	if pics == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics.path_join(id + ".png"))


## Turn the head to a mirror or shoulder for some seconds, then back.
func glance(yaw: float, pitch: float, secs: float) -> void:
	main.look_yaw = -yaw
	main.look_pitch = pitch + 3.0
	main.args.view = "test"
	var t0: float = main.clock
	while main.clock - t0 < secs:
		main.look_yaw = -yaw
		main.look_pitch = pitch + 3.0
		await process_frame
	main.look_yaw = 0.0
	main.look_pitch = 0.0


func playing(list: Array) -> bool: return list.any(func(p): return p.playing)


func go() -> void:
	await wait(1.0)
	main.settings.exam = false
	main.start_level("rio-10")
	while main._starting or main.state != 1: await process_frame
	await wait(0.5)
	main._answer(0)
	await wait(1.0)
	var w = main.rewards
	ok("rules run with the real examiner", w.rules != null and w.rules.det == main.coach.detectors)
	await glance(82.0, -4.0, 0.3)
	ok("nothing while still parked", w.rules.looks == 0 and not playing(w._chimes))
	main.car.hold = false
	main.car.speed = 1.0          # sets off
	var chimed := false
	var ticked := false
	for i in 40:
		await physics_frame
		chimed = chimed or playing(w._chimes)
		ticked = ticked or w._tick.visible
	ok("quick blind spot look is rewarded as the car moves", w.rules.looks == 1 and ticked, [w.rules.looks, chimed, ticked])
	var id: String = w.rules._go_id
	await wait(3.5)
	var led = main.coach.ledger
	ok("the examiner agrees", led.chances.get("move_off_safely", {}).has(id) and not led.misses.get("move_off_safely", {}).has(id), led.faults.map(func(f): return f.show))
	main.car.set_robot({"brake": 1.0})
	await wait(1.0)
	for v in [["left", -46.0, -6.0], ["rear", -20.0, 6.0], ["right", 32.0, -9.0]]:
		if pics == "": break
		main.car.set_robot(null)
		for i in 12:
			main.look_yaw = -v[1]; main.look_pitch = v[2] + 3.0
			if i == 6: w._wait = 0.0; w._look_good(v[0], [])
			await process_frame
		await snap("tick-" + v[0])
		# straight ahead: the tick must not be over the road
		w._wait = 0.0
		main.look_yaw = 0.0; main.look_pitch = 0.0
		for i in 4: await process_frame
		w._look_good(v[0], [])
		await process_frame
		await snap("ahead-" + v[0])
	w.rules.clean = 3
	w._well_done("Lovely roundabout", false)
	ok("praise is on the dash", main.cockpit.screen.praise == "Lovely roundabout" and main.cockpit.screen.streak == 3 and playing(w._warm))
	await wait(0.3)
	await snap("dash-praise")
	await wait(3.2)
	ok("and goes away", main.cockpit.screen.praise == "")
	var f := {"severity": "driving", "heading": "x", "show": "Signalled too late"}
	main.coach.fault.emit(f)
	main.coach.counters.emit({"driving": 1, "serious": 0, "dangerous": 0, "last": f.show})
	await wait(0.3)
	ok("a fault pauses the streak", main.cockpit.screen.streak == 3 and main.cockpit.screen.streak_paused)
	await snap("dash-paused")
	main.cockpit.screen.nav = {"turn": "left", "exit": 2, "metres": 180.0, "name": "Stafford Road"}
	w._well_done("Well signalled", false)
	await wait(0.3)
	await snap("dash-nav")
	main.cockpit.screen.nav = {}
	w._praise = 0.0
	# Exam conditions
	main._chosen("exam")
	await wait(1.3)
	main.panel.clear()
	for p in w._chimes + w._warm: p.stop()
	w._wait = 0.0
	w._hide_tick()
	w._look_good("left", [])
	w._well_done("Lovely roundabout", false)
	ok("exam conditions: silent, no words, no tick, no streak", main.settings.exam and not playing(w._chimes + w._warm) and not w._tick.visible and main.cockpit.screen.praise == "" and main.cockpit.screen.streak == 0)
	ok("  but still counted", w.rules.clean == 3)
	await wait(0.3)
	await snap("dash-exam")
	main._chosen("exam")
	main._options(4)
	await snap("options")
	main.panel.clear()
	# Resume keeps the count
	var saved: Dictionary = main.coach.save_state()
	saved.rewards = w.rules.summary()
	main.start_level("rio-10", {"resume": saved, "pose": main.car.global_transform, "seed": 1})
	while main._starting or main.state != 1: await process_frame
	ok("counts come back after resuming", w.rules.clean == 3 and w.rules.looks == 1, w.rules.summary())
	# Report
	var r: Dictionary = main.coach.ledger.result()
	var kinds: Array = main.coach.ledger.marking.headings.filter(func(h): return h.id in ["junction_cut", "mirrors_signal", "signals_timed"])
	r.faults = []
	for i in kinds.size():
		var h = kinds[i]
		var k = h.kinds.values()[0]
		r.faults.append({"id": "f%d" % i, "severity": "serious" if h.id == "junction_cut" else "driving", "heading": h.id, "name": h.name, "say": k.say, "show": k.show, "t": 60.0 * i + 25, "s": 400.0, "retry_s": 200.0, "place": "Stafford Road"})
	r.worst_first = r.faults.filter(func(x): return x.severity == "serious").map(func(x): return x.id) + r.faults.filter(func(x): return x.severity != "serious").map(func(x): return x.id)
	r.merge({"driving": 2, "serious": 1, "passed": false, "why": "Fail: a serious fault."}, true)
	w.rules.waits = 2
	main.coach.finished.emit(r)
	await wait(3.0)
	ok("report opens with what went well", main.panel.visible and main.panel.cards[0].id == "fault:" + r.worst_first[0] and Rewards.good_things(main.report)[0] == "3 clean junctions", Rewards.good_things(main.report))
	await snap("report")
	main._chosen("page:0")
	await snap("report-faults")
	main.report.merge({"faults": [], "worst_first": [], "passed": true, "why": "Pass: no serious faults, 0 driving faults.", "rewards": {}, "headings": []}, true)
	main._report_open()
	ok("an empty report claims nothing", Rewards.good_things(main.report) == ["You got some practice in"])
	await snap("report-empty")
	print("BAD ", bad)
	quit(bad)