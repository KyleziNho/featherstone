extends SceneTree
## Rewards in the real game on the rio-10 road: a quick look, moving off, praise, exam mode, report.
## godot --headless --xr-mode off --path game -s res://player/test/rewards_game.gd -- --mute --nosave --flat
## Add --pics=<folder> without --headless for pictures.
var main
var bad := 0
var pics := ""
var words := ""                  ## what the display would be showing
var icon := ""
var bar := {}
var faults := []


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


## No direction being spoken, nothing said a moment ago: a pop may show.
func quiet() -> void:
	main._hide_caption()
	main.coach.examiner.out.clear()
	main.coach.examiner._quiet = 0.0
	main.coach.ledger._wait.clear()
	main.rewards.pop.clear()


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
	w.praised.connect(func(x, i, _k): words = x; icon = i)
	w.praise_over.connect(func(): words = "")
	w.faulted.connect(func(x, sev, sure): faults.append([x, sev, sure]))
	w.progress.changed.connect(func(d): bar = d)
	bar = w.progress.data()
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
	c.goods.clean_junction = 2
	main.say_caption("Turn left, please.")
	c._good("clean_roundabout", "spoken")
	await wait(0.6)
	ok("no praise while a direction is being given", words == "" and main.cockpit.screen.streak == 3)
	quiet()
	c._good("clean_roundabout", "test")
	await wait(0.4)
	ok("praise is sent, with its picture", icon == "ring" and words in PraisePop.KINDS.clean_roundabout[2] and main.cockpit.screen.streak == 4 and playing(w._warm), words)
	ok("the bar is there too, just begun", bar.get("at", 1.0) < 0.05 and bar.words.begins_with("About"), bar)
	await snap("dash-praise")
	await wait(3.2)
	ok("and goes away", words == "")
	var f := {"severity": "driving", "heading": "x", "show": "Signalled too late"}
	main.coach.fault.emit(f)
	main.coach.counters.emit({"driving": 1, "serious": 0, "dangerous": 0, "last": f.show})
	await wait(0.3)
	ok("a fault pauses the streak", main.cockpit.screen.streak == 4 and main.cockpit.screen.streak_paused and faults == [["Signalled too late", "driving", true]], faults)
	await snap("dash-paused")
	c._good("gave_way", "test")
	ok("  letting someone cross does not restart it", main.cockpit.screen.streak_paused)
	c._good("clean_junction", "test")
	ok("  the next clean junction does", main.cockpit.screen.streak == 5 and not main.cockpit.screen.streak_paused)
	quiet()
	c.ledger.couldnt_tell("position_lane", "unsure", "x")
	c._good("clean_roundabout", "unsure")
	await wait(0.5)
	ok("roundabout with its lane not judged: no praise for the whole of it", words == "", words)
	# the buzz goes by the mirror looked at last (a robot at the wheel has no head)
	main.car.set_robot(null)
	main.car.hold = true
	for v in [["left", -46.0, -6.0], ["rear", -20.0, 6.0], ["right", 32.0, -9.0]]:
		await glance(v[1], v[2], 0.4)
		w._wait = 0.0
		c._good("mirror", "test")
		ok("  mirror praise knows it was the %s one" % v[0], w.side_of("mirror") == v[0], w.side_of("mirror"))
	main.coach.examiner._set_mode("satnav")
	await wait(0.5)
	quiet()
	c._good("gave_way", "wait:test")
	await wait(0.5)
	await snap("dash-nav")
	main.coach.examiner._set_mode("examiner")
	w.pop.clear()
	# Exam conditions
	main._chosen("exam")
	await wait(1.3)
	main.panel.clear()
	for p in w._chimes + w._warm: p.stop()
	w._wait = 0.0
	var had: int = c.goods.mirror
	c._good("mirror", "test")
	quiet()
	c._good("clean_roundabout", "test")
	w._good("mirror", "late")          # even if one slipped through
	ok("exam conditions: silent, no words, no streak", main.settings.exam and not playing(w._chimes + w._warm) and words == "" and main.cockpit.screen.streak == 0)
	ok("  but still counted, and the coach sends nothing", c.goods.mirror == had + 1 and c.goods.clean_roundabout == 4 and c.exam)
	await wait(0.3)
	ok("  no pop later either, but the progress stays", words == "" and not bar.is_empty())
	main.coach.fault.emit(f)
	ok("  nor a fault", faults.size() == 1)
	await snap("dash-exam")
	main._chosen("progress")
	ok("the bar can be switched off", bar.is_empty() and not main.settings.progress)
	main._chosen("progress")
	ok("  and on again", not bar.is_empty())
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
	ok("counts come back after resuming", w.streak() == before and before == 7 and main.coach.goods.blind_spot == 1, main.coach.goods)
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
	# Who is on the road, by kind of drive
	for q in [["whole test", {}, true, "normal"], ["a bit again", {"from_s": 3000.0}, false, "normal"], ["guided", {"mode": "guide"}, false, "light"], ["whole test after that", {}, true, "normal"]]:
		main.start_level("rio-10", q[1])
		while main._starting or main.state != 1: await process_frame
		ok("traffic in %s" % q[0], main.world.traffic.rule_breakers == q[2] and main.world.traffic.density == q[3], [main.world.traffic.rule_breakers, main.world.traffic.density])
	print("BAD ", bad)
	quit(bad)