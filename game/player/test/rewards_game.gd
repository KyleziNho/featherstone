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
	var c = main.coach
	ok("listens to the real examiner", w._coach == c and c.good.is_connected(w._good))
	await glance(82.0, -4.0, 0.3)
	ok("nothing while still parked", c.goods.is_empty() and not playing(w._chimes))
	main.car.hold = false
	main.car.speed = 1.0          # sets off
	var chimed := false
	for i in 40:
		await physics_frame
		chimed = chimed or playing(w._chimes)
	ok("quick blind spot look is praised as the car moves", c.goods == {"blind_spot": 1} and chimed and w.side_of("blind_spot") == "right", [c.goods, chimed])
	var id := "moveoff:%d" % c.detectors._off_n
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
			if i == 6: w._wait = 0.0; w._show_tick(v[0])
			await process_frame
		await snap("tick-" + v[0])
		# straight ahead: the tick must not be over the road
		w._wait = 0.0
		main.look_yaw = 0.0; main.look_pitch = 0.0
		for i in 4: await process_frame
		w._show_tick(v[0])
		await process_frame
		await snap("ahead-" + v[0])
	c.goods.clean_junction = 2
	c._good("clean_roundabout", "test")
	ok("praise is on the dash", main.cockpit.screen.praise in Rewards.WORDS.clean_roundabout and main.cockpit.screen.streak == 3 and playing(w._warm))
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
	c._good("gave_way", "test")
	ok("  letting someone cross does not restart it", main.cockpit.screen.streak_paused)
	c._good("clean_junction", "test")
	ok("  the next clean junction does", main.cockpit.screen.streak == 4 and not main.cockpit.screen.streak_paused)
	c.ledger.couldnt_tell("position_lane", "unsure", "x")
	ok("roundabout with its lane not judged: no praise for the whole of it", not w._words("clean_roundabout", "unsure").ends_with("roundabout"))
	# the tick goes by the mirror looked at last (a robot at the wheel has no head)
	main.car.set_robot(null)
	main.car.hold = true
	for v in [["left", -46.0, -6.0], ["rear", -20.0, 6.0], ["right", 32.0, -9.0]]:
		await glance(v[1], v[2], 0.4)
		w._wait = 0.0; w._hide_tick()
		c._good("mirror", "test")
		ok("  mirror praise knows it was the %s one" % v[0], w.side_of("mirror") == v[0] and w._tick.visible, w.side_of("mirror"))
	main.coach.examiner._set_mode("satnav")
	await wait(0.5)
	w._well_done("Well signalled")
	await wait(0.3)
	await snap("dash-nav")
	main.coach.examiner._set_mode("examiner")
	w._praise = 0.0
	# Exam conditions
	main._chosen("exam")
	await wait(1.3)
	main.panel.clear()
	for p in w._chimes + w._warm: p.stop()
	w._wait = 0.0
	w._hide_tick()
	var had: int = c.goods.mirror
	c._good("mirror", "test")
	c._good("clean_roundabout", "test")
	w._good("mirror", "late")          # even if one slipped through
	ok("exam conditions: silent, no words, no tick, no streak", main.settings.exam and not playing(w._chimes + w._warm) and not w._tick.visible and main.cockpit.screen.praise == "" and main.cockpit.screen.streak == 0)
	ok("  but still counted, and the coach sends nothing", c.goods.mirror == had + 1 and c.goods.clean_roundabout == 2 and c.exam)
	await wait(0.3)
	await snap("dash-exam")
	main._chosen("exam")
	main.menus.options(3)
	await snap("options")
	main.panel.clear()
	# Resume keeps the count
	var saved: Dictionary = main.coach.save_state()
	saved.rewards = w.state()
	var before: int = w.streak()
	main.start_level("rio-10", {"resume": saved, "pose": main.car.global_transform, "seed": 1})
	while main._starting or main.state != 1: await process_frame
	ok("counts come back after resuming", w.streak() == before and before == 5 and main.coach.goods.blind_spot == 1, main.coach.goods)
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
	r.faults[0].merge({"fix": ["Read signs and arrows early", "Right-hand lane, if the markings agree", "Wait for a safe gap"], "spot": "Vine Island, right from Wobaston Road"}, true)
	r.goods = {"clean_roundabout": 3, "clean_junction": 5, "gave_way": 1, "blind_spot": 2, "junction": 7, "mirror": 9}
	main.coach.finished.emit(r)
	await wait(3.0)
	ok("report opens with what went well", main.panel.visible and main.panel.cards[0].id == "fault:" + r.worst_first[0] and Rewards.good_things(main.report)[0] == "3 clean roundabouts", Rewards.good_things(main.report))
	await snap("report")
	main._chosen("fault:f0")
	var shown: Array = main.panel.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text)
	ok("the fault card names the tricky place and what to do there", shown.has("Vine Island, right from Wobaston Road") and shown.has("3. Wait for a safe gap"), shown)
	await snap("report-fix")
	main._chosen("page:0")
	await snap("report-faults")
	main.report.merge({"faults": [], "worst_first": [], "passed": true, "why": "Pass: no serious faults, 0 driving faults.", "goods": {}, "headings": []}, true)
	main._report_open()
	ok("an empty report claims nothing", Rewards.good_things(main.report) == ["You got some practice in"])
	await snap("report-empty")
	print("BAD ", bad)
	quit(bad)