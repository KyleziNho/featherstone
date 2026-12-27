extends SceneTree
## Walks the mock test flow: no question, drive a bit, controls, pause, resume from disk, report, retry a bit.
var main; var n := 0; var step := 0; var t := 0.0; var D := "user://test-flow-"
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func snap(id: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(D + id + ".png")
func wait(s: float) -> void: await create_timer(s).timeout
func ok(n2: String, c: bool, x = "") -> void: print(("ok   " if c else "FAIL "), n2, "  ", x)
func press(k: Key) -> void:
	for d in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = k; e.pressed = d; root.push_input(e)
	await process_frame
func go() -> void:
	await wait(1.5)
	if not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	await snap("menu")
	main.settings.stop_at_fail = false      # this driver moves off without looking, which would end the test
	var t0 := Time.get_ticks_msec()
	main._chosen("mock")
	if not main._starting: main._chosen("go:rio-10")
	while main._starting or main.state != 1: await process_frame
	print("load ", Time.get_ticks_msec() - t0, " ms")
	await wait(3.0)
	ok("no question on the way in", not main.panel.visible and main.card_open.is_empty() and main.coach.examiner.phase == "drive", main.card_open.get("q", ""))
	ok("none waiting further on, not even in an old saved test", main.coach.examiner._show_state == "skip" and main.coach.examiner._show == "")
	ok("car stays in park", main.car.speed_mph < 0.1 and main.car.hold)
	await wait(6.0)
	main.car.set_robot({"throttle": 0.35, "steer": 0.0})
	await wait(3.0)
	ok("pulls away from park", main.car.speed_mph > 3.0, main.car.speed_mph)
	await press(KEY_H); await press(KEY_6)
	await snap("drive")
	main.car.set_robot({"brake": 1.0}); await wait(2.5); main.car.set_robot(null)
	await press(KEY_ESCAPE)
	ok("paused", main.state == 2 and not main.car.enabled)
	await snap("pause")
	var p: Vector3 = main.car.global_position; var f0 = main.coach.save_state()
	# write the resume file as a real player would get it
	main._write(main.RESUME_FILE + ".test", {"route": main.level.id, "seed": 1, "pose": main.car.global_transform, "minutes": 1.0, "coach": f0})
	await wait(1.0)
	ok("nothing moves while paused", main.car.global_position.distance_to(p) < 0.001 and is_equal_approx(main.coach.save_state().t, f0.t))
	f0.examiner.show_state = "todo"; f0.examiner.show = "horn"; f0.examiner.wrong = 1       # as an older version left it
	main._write(main.RESUME_FILE + ".test", {"route": main.level.id, "seed": 1, "pose": main.car.global_transform, "minutes": 1.0, "coach": f0})
	var d: Dictionary = main._read(main.RESUME_FILE + ".test"); DirAccess.remove_absolute(main.RESUME_FILE + ".test")
	main.start_level("learn"); await wait(2.0); ok("switch to headset check", main.world is TestPad)
	main.start_level(d.route, {"resume": d.coach, "pose": d.pose, "seed": 1})
	while main._starting or main.state != 1: await process_frame
	await wait(0.5)
	ok("resumes at the same place", main.car.global_position.distance_to(p) < 0.3, main.car.global_position.distance_to(p))
	ok("resumes without the question", main.card_open.is_empty() and main.coach.examiner.phase == "drive")
	ok("the old question is gone, and so is its fault", main.coach.examiner._show_state == "skip" and main.coach.examiner._wrong == 0)
	var none: Dictionary = main.coach.result()
	ok("the result says it once: not included", Rewards.asked_rows(none).size() == 1 and "not included" in str(Rewards.asked_rows(none)) and not none.headings.any(func(h): return h.id == "vehicle_checks") and not none.faults.any(func(q): return q.heading == "vehicle_checks"))
	# a made-up set of faults, only to look at the report
	var L = main.coach.ledger
	for i in 7: main.coach.fault.emit({"severity": "driving", "heading": "x", "show": "x"})
	var fs := []
	var kinds: Array = L.marking.headings.filter(func(h): return h.detect != "no" and not h.kinds.is_empty())
	for i in 9:
		var h = kinds[i * 2 % kinds.size()]; var k = h.kinds.values()[0]
		fs.append({"id": "f%d" % i, "severity": ["driving", "serious", "driving"][i % 3] if i < 3 else "driving", "heading": h.id, "name": h.name, "say": k.say, "show": k.show, "t": 60.0 * i + 25, "s": 300.0 * i + 400, "retry_s": 300.0 * i + 200, "place": "Stafford Road"})
	var r: Dictionary = L.result(); r.faults = fs; r.worst_first = fs.map(func(f): return f.id); r.driving = 8; r.serious = 1; r.why = "Fail: a serious fault."
	main.coach.counters.emit({"driving": 8, "serious": 1, "dangerous": 0, "last": fs[-1].show})
	await snap("counter")
	main.coach.finished.emit(r)
	await wait(3.0); await snap("report")
	main._chosen("fault:f1"); await snap("fault")
	main._chosen("headings:0"); await snap("headings")
	main._chosen("untested"); await snap("untested")
	main._fault_card("f5"); main._chosen("bit")
	while main._starting or main.state != 1: await process_frame
	await wait(2.0)
	var P: Array = main.world.data.paths[0].P[1700]
	ok("retry starts at the right place", main.car.global_position.distance_to(Vector3(P[0], main.car.global_position.y, -P[1])) < 1.5)
	main.settings.exam = true
	main.coach.examiner._set_mode("satnav"); main.cockpit.screen.hide_counts = true
	await wait(1.0); print("NAV mode=", main.coach.examiner.mode, " s=", main.coach.last_frame.get("s", "none"), " nav=", main.cockpit.screen.nav, " hold=", main.car.hold); await snap("bit")
	main.settings.exam = false; main.cockpit.screen.hide_counts = false; main.cockpit.redraw(); await snap("nav")
	main._report(); quit()
