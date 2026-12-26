extends SceneTree
## A fail ends a mock test once, cleanly. A tap on the dash screen opens the menu, and only a tap does.
## godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/test_over.gd -- --simvr --mute --nosave
var main; var rig; var car
var bad := 0
var st := {}
var at: Array[Vector3] = [Vector3(0.16, 0.90, -0.15), Vector3(0.56, 0.90, -0.15)]
var seen := 0
var pics := ""

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func wait(s: float) -> void: await create_timer(s).timeout
func ids() -> Array: return main.panel.cards.map(func(c): return c.id)
func words() -> String:
	var out := []
	for l in main.panel.find_children("*", "Label3D", true, false): out.append(l.text)
	return " | ".join(out)
func snap(n: String) -> void:
	if pics == "": return
	await wait(0.4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics + "/" + n + ".png")

func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func go() -> void:
	await wait(1.0)
	rig = main.rig; car = main.car
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	rig.sim_state = st
	main._seated = true
	if not "--taps" in OS.get_cmdline_user_args(): await endings()
	await taps()
	print("BAD ", bad)
	quit(1 if bad else 0)


# --- The end ---------------------------------------------------------------------------------

func begin(extra := {}) -> void:
	main.start_level("rio-10", {"seed": 1}.merged(extra))
	while main._starting or main.state != 1: await process_frame
	await wait(0.3)
	main.coach.examiner.phase = "drive"

var serial := 0
## The marking's own way in: reported, settled, written down.
func mark(heading: String, kind: String, severity: String) -> void:
	serial += 1
	var c: Node = main.coach
	c.ledger.report(heading, kind, severity, "t%d" % serial, "r%d" % serial, {"t": c.detectors.t, "s": 1500.0, "x": 0, "y": 0, "place": "Vine Island"})
func settle() -> void: await wait(float(main.coach.ledger.th.settle) + 0.6)

func endings() -> void:
	await begin()
	var rules: Dictionary = main.coach.ledger.heads
	# Every heading the game can mark, as serious and as dangerous.
	var n := 0; var wrong := []
	for h in rules:
		if rules[h].detect == "no": continue
		for sev in ["serious", "dangerous"]:
			n += 1
			main.state = 1; main.test_over.begin(); main.coach.running = true
			var ends := 0
			var f := {"id": "x", "heading": h, "severity": sev, "show": rules[h].name, "say": "", "t": 100.0, "last": 100.0, "retry_s": 0.0, "place": "", "estimate": false}
			for k in 3:                                    # and more faults straight after
				var was: bool = not main.test_over.over.is_empty()
				main.test_over.saw(f)
				if not was and not main.test_over.over.is_empty(): ends += 1
			if ends != 1 or main.coach.running: wrong.append(h + " " + sev)
			main.test_over.over = {}                       # so nothing is shown for these
	ok("each kind of serious and dangerous fault ends it, once", wrong.is_empty(), "%d kinds %s" % [n, wrong])
	await wait(0.1)
	ok("  and nothing was shown for a fault that had been cleared", main.state == 1 and not main.panel.visible)

	# For real, at speed.
	for q in [["signs", "stop", "serious"], ["eta", "collision", "dangerous"]]:
		await begin()
		car.hold = false; car.speed = 13.0
		var fired := [0]
		var count := func(_r): fired[0] += 1
		main.coach.finished.connect(count)
		mark("mirrors_signal", rules.mirrors_signal.kinds.keys()[0], "driving"); await settle()
		ok("a driving fault does not end it", main.state == 1 and main.coach.running, main.coach.ledger.counters())
		car.speed = 13.0
		mark(q[0], q[1], q[2]); mark("speed", rules.speed.kinds.keys()[0], "serious"); await settle()
		ok("%s: Test over" % q[2], main.state == 3 and main.panel.visible and words().contains("Test over"), words())
		ok("  Try that bit, Again, Menu, and Carry on anyway", ids() == ["bit", "retry", "menu", "anyway"] and main.panel.index == 0, ids())
		var had: int = main.report.faults.size()
		var where: Vector3 = car.global_position
		var near: Array = main.world.traffic.cars.map(func(c): return Vector2(c.x, c.y))
		await wait(1.0)
		ok("  nothing moves any more, the traffic neither", car.global_position.distance_to(where) < 0.001 and car.speed == 0.0 and near == main.world.traffic.cars.map(func(c): return Vector2(c.x, c.y)))
		var r: Dictionary = main.report
		ok("  the report is whole: both big faults and the small one", r.driving >= 1 and r.serious + r.dangerous >= 2 and [q[0], "speed", "mirrors_signal"].all(func(h): return r.faults.any(func(f): return f.heading == h)) and not r.passed and r.has("goods") and r.has("headings") and r.route == "rio-10" and r.seconds > 0.0, r.why)
		mark("lights", "red", "serious"); await wait(4.0)
		ok("  no second ending", main.state == 3 and ids() == ["bit", "retry", "menu", "anyway"] and fired[0] == 0 and main.report.faults.size() == had)
		await snap("over-" + q[2])
	ok("it says the real test usually carries on", words().count("As in a real test") == 1, words())
	var stood: Vector3 = car.global_position
	var were: Dictionary = main.coach.ledger.counters().duplicate()
	main._chosen("anyway"); await wait(0.5)
	ok("Carry on anyway: from the same spot, standing, the faults still there", main.state == 1 and main.coach.running and car.global_position.distance_to(stood) < 0.05 and main.coach.ledger.counters().serious == were.serious and main.coach.ledger.counters().dangerous == were.dangerous and not main.panel.visible, [were, main.coach.ledger.counters()])
	car.speed = 8.0; mark("lights", "red", "serious"); await settle()
	ok("  the next one is written down and does not stop it again", main.state == 1 and main.coach.running and main.coach.ledger.count("serious") > int(were.serious), main.coach.ledger.counters())
	ok("  and the result is still a fail", main.coach.result().verdict == "fail" and not main.coach.result().passed, main.coach.result().verdict)
	await begin(); mark("signs", "stop", "serious"); await settle()
	main._chosen("bit")
	while main._starting or main.state != 1: await process_frame
	await wait(0.4)
	ok("Try that bit again: from 200 m before, moving again", main.level.has("from_s") and absf(float(main.level.from_s) - 1300.0) < 1.0 and main.coach.running and main.world.is_physics_processing() and not main.panel.visible, main.level.get("from_s"))
	mark("signs", "stop", "serious"); await settle()
	ok("  a bit tried again is practice: a fail does not end it", main.state == 1 and main.coach.running)
	main._report_open(); ok("the result opens", main.panel.visible and "page:0" in ids(), ids())
	main._chosen("page:0"); ok("  with every fault", ids().filter(func(i): return i.begins_with("fault")).size() == mini(4, main.report.faults.size()))
	for h in rules: for k in rules[h].kinds:
		var adv := TestOver.advice({"heading": h, "kind": k, "say": rules[h].kinds[k].say})
		if adv == "" or adv.length() > 60 or adv.begins_with("You ") or adv.begins_with("That ") or adv.begins_with("Someone "): ok("advice, not a description: %s/%s" % [h, k], false, adv)

	# Sixteen small ones.
	await begin()
	var kinds := []
	for h in rules: if rules[h].detect != "no": for k in rules[h].kinds: kinds.append([h, k])
	var ends_at := 0
	for i in 16:
		var used: Array = kinds[i * kinds.size() / 16]
		mark(used[0], used[1], "driving"); main.coach.ledger.finish()
		await wait(0.1)
		if ends_at == 0 and main.state == 3: ends_at = i + 1
	ok("fifteen driving faults carry on, the sixteenth ends it", ends_at == 16, [ends_at, main.report.get("driving")])
	ok("  and says so", words().contains("16 driving faults") and words().contains("Most often"), words())
	await snap("over-many")
	main._menu()

	# What must not end it.
	await begin()
	main.coach.ledger.marked.emit({"id": "f1", "heading": "speed", "severity": "serious", "estimate": true, "show": "Repeated: could be serious", "t": 1.0})
	await wait(0.1); ok("a game estimate does not end it", main.state == 1 and main.coach.running)
	main.coach.ledger.marked.emit({"id": "f1", "heading": "signs", "severity": "serious", "sure": false, "show": "x", "t": 1.0})
	await wait(0.1); ok("nor one the marking is unsure of", main.state == 1 and main.coach.running)
	main.coach.ledger.report("judge_meeting", "conflict", "serious", "meet", "meet", {"t": main.coach.detectors.t, "s": 7952.0, "x": 0, "y": 0, "place": ""}, "", "They may have moved off first."); await settle()
	ok("nor a serious fault that may not have been theirs; it stays on the sheet", main.state == 1 and main.coach.running and main.coach.ledger.doubtful().size() == 1 and main.coach.ledger.ends_test().is_empty())
	main.report = main.coach.result(); main._report_open(); ok("  and the report says Not sure, never Fail", main.report.verdict == "unsure" and words().contains("Not sure") and not words().contains("Fail"), words())
	main._chosen("fault:" + str(main.report.faults[0].id)); ok("  on the fault's own page too", words().contains("Not sure") and not words().contains("Fail"), words())
	await begin()
	var t: float = main.coach.detectors.t
	st.tracked = [false, true]; await wait(1.2)
	mark("signs", "stop", "serious"); st.tracked = [true, true]; await settle()
	ok("nor a fault while a controller is lost", main.state == 1 and main.coach.ledger.count("serious") == 1, [main.test_over._off, t])
	await wait(2.5)
	mark("lights", "red", "serious"); await settle(); ok("  but the next one does", main.state == 3)
	await begin(); main.coach.ledger.report("judge_meeting", "conflict", "serious", "meet", "meet", {"t": main.coach.detectors.t, "s": 4120.0, "x": 0, "y": 0, "place": ""}); await settle(); ok("meeting traffic anywhere else still ends it", main.state == 3)
	await begin(); main.test_over.note_off(main.coach.detectors.t); mark("signs", "stop", "serious"); await settle(); ok("nor one from the gear controls check", main.state == 1)
	main._menu()
	for id in ["park-parallel", "learn"]:
		main.start_level(id)
		while main._starting or main.state != 1: await process_frame
		main.test_over.saw({"id": "x", "heading": "signs", "severity": "serious", "t": 1.0}); await wait(0.1)
		ok("practice never ends like this: " + id, main.state == 1 and main.test_over.over.is_empty())
	main._menu()


# --- The screen -------------------------------------------------------------------------------

func _process(_dt: float) -> bool:
	if rig and not st.is_empty(): for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(Basis.IDENTITY, at[i])
	return false
func tip_to(i: int, p: Vector3, secs := 0.25) -> void:           # p in the car's space
	var goal: Vector3 = p - (car.body.global_transform.affine_inverse() * rig.fingertip(i) - rig.gloves[i].position)
	var from: Vector3 = at[i]
	var n := maxi(1, roundi(secs * 90))
	for k in n:
		at[i] = from.lerp(goal, (k + 1.0) / n)
		await process_frame
	for k in 2: await process_frame
## A point on the screen: across, down (0 to 1), and metres in front.
func on(u: float, v: float, z: float) -> Vector3:
	main.cockpit.on_screen(Vector3.ZERO)
	return car.body.global_transform.affine_inverse() * (main.cockpit.glass.global_transform * main.cockpit._face * Vector3(u, v, z))
## Close in front of a point, finger out and still, as when somebody looks at what they are about to touch.
func ready_at(i: int, u: float, v: float) -> void:
	await tip_to(i, on(u, v, 0.12)); await wait(0.25); await tip_to(i, on(u, v, 0.05)); await wait(0.1); await tip_to(i, on(u, v, 0.04), 0.05)
func rest(i: int) -> void:
	await tip_to(i, on(0.5, 0.4, 0.15)); at[i] = [Vector3(0.16, 0.90, -0.15), Vector3(0.56, 0.90, -0.15)][i]; await wait(0.15)
func fresh() -> void:
	if main.state == 2: main._resume(); await wait(0.2)
	main._count = 0.0; main._freeze(false); car.enabled = true

func taps() -> void:
	var heard := []
	main.help_changed.connect(func(on): heard.append(on))
	ok("Guidance: on for a new player", main.help_on() and main.settings.guidance)
	main.set_guidance(false); ok("off: the signal says so, once", heard == [false] and not main.help_on()); main.set_guidance(true); heard.clear()
	for manual in [false, true]:
		main._menu(); main.manual.set_on(manual); st.grip = [0.0, 0.0]
		await begin({"from_s": 300.0})
		main._hide_caption()
		var who := "manual, " if manual else "automatic, "
		for i in 2:
			var hand: String = who + ["left", "right"][i] + " hand: "
			await ready_at(i, 0.5, 0.4)
			ok(hand + "close, the screen lights up and nothing happens", main.state == 1 and main.cockpit.screen.near == "tap", main.cockpit.screen.near)
			if i == 0: await snap("tap-near-%s" % manual)
			await tip_to(i, on(0.5, 0.4, -0.01), 0.08)
			ok(hand + "touching shows", main.cockpit.screen.near == "tap!" and main.state == 1, [main.cockpit.screen.near, main.cockpit.on_screen(rig.fingertip(i))])
			if i == 0: await snap("tap-touch-%s" % manual)
			await tip_to(i, on(0.5, 0.4, 0.04), 0.10)
			ok(hand + "a tap opens the menu", main.state == 2 and ids()[0] == "resume", ids())
			await rest(i); await fresh()
			await ready_at(i, 0.4, 0.3); await tip_to(i, on(0.4, 0.3, -0.01), 0.10); await wait(0.4)
			ok(hand + "resting on it counts too, once", main.state == 2)
			await fresh(); await wait(0.5); ok(hand + "left there it does not open again", main.state == 1)
			await rest(i)
			# On the way somewhere else.
			await tip_to(i, on(-0.6, 0.4, -0.01)); await tip_to(i, on(1.6, 0.4, -0.01), 0.35); await wait(0.3); ok(hand + "across it from the side: nothing", main.state == 1)
			await rest(i)
			await tip_to(i, on(-0.3, 0.2, 0.04)); await tip_to(i, on(1.0, 0.95, -0.03), 0.30); await wait(0.3); ok(hand + "sweeping over it: nothing", main.state == 1)
			await rest(i)
			await ready_at(i, 0.5, 0.4); await tip_to(i, on(0.5, 0.4, -0.16), 0.12); await wait(0.3); ok(hand + "an arm going through: nothing", main.state == 1)
			await rest(i)
			st.grip[i] = 1.0; await ready_at(i, 0.5, 0.4); await tip_to(i, on(0.5, 0.4, -0.01), 0.1); await tip_to(i, on(0.5, 0.4, 0.05), 0.1); ok(hand + "a closed hand: nothing", main.state == 1)
			st.grip[i] = 0.0; await rest(i)
			# Real trips: from the wheel to the lever and back, at three speeds.
			var knob: Vector3 = main.cockpit.knob()
			if manual: knob = car.body.global_transform.affine_inverse() * car.gearbox._root.global_transform * Vector3(0, car.gearbox.Model.LEN, 0)
			var rim: Vector3 = car.body.global_transform.affine_inverse() * main.rig.wheel_pivot.global_transform * Vector3(-0.17, 0.05, 0)
			for secs in [0.25, 0.5, 1.0]:
				at[i] = rim; await process_frame
				for goal in [knob, rim]:
					var from: Vector3 = at[i]; var n: int = roundi(secs * 90)
					for k in n: at[i] = from.lerp(goal, (k + 1.0) / n) + Vector3(0, 0.05, -0.05) * sin(PI * (k + 1.0) / n); await process_frame
			ok(hand + "to the lever and back: nothing", main.state == 1)
			await rest(i)
			# Its row of buttons still works.
			var hits := []
			var note := func(id): hits.append(id)
			main.dash_hands.pressed.connect(note)
			await ready_at(i, 0.5, 0.92); await tip_to(i, on(0.5, 0.92, -0.01), 0.1); await tip_to(i, on(0.5, 0.92, 0.05), 0.1); await wait(0.3)
			ok(hand + "the row of buttons is not the menu", hits == ["lights"] and main.state == 1, hits)
			# The two big buttons over it.
			hits.clear()
			await ready_at(i, 0.75, 0.70); await tip_to(i, on(0.75, 0.70, -0.01), 0.1); await tip_to(i, on(0.75, 0.70, 0.05), 0.1); await wait(0.1)
			ok(hand + "Help OFF at once, no pause", hits == ["help"] and main.state == 1 and not main.help_on() and main.cockpit.screen.help == "off" and car.is_physics_processing(), hits)
			await tip_to(i, on(0.75, 0.70, -0.01), 0.1); await tip_to(i, on(0.75, 0.70, 0.05), 0.1); await wait(0.1)
			ok(hand + "and ON again", main.help_on() and main.cockpit.screen.help == "on" and heard == [false, true], heard); heard.clear()
			await ready_at(i, 0.2, 0.70); await tip_to(i, on(0.2, 0.70, -0.01), 0.1); await tip_to(i, on(0.2, 0.70, 0.05), 0.1); await wait(0.1)
			ok(hand + "the Menu button", main.state == 2); await fresh()
			main.dash_hands.pressed.disconnect(note)
			await rest(i)
			# Pointing, close, standing still.
			car.speed = 0.0
			await tip_to(i, on(0.5, 0.35, 0.10)); rig.aims[i].global_position = rig.hands[i].global_position; rig.aims[i].look_at(car.body.global_transform * on(0.5, 0.35, 0.0)); await wait(0.6)
			st.trigger[i] = 1.0; await wait(0.1); ok(hand + "pointing from close and a pull opens it", main.state == 2, main.state); st.trigger[i] = 0.0
			await fresh(); await wait(0.2)
			at[i] = [Vector3(0.16, 0.90, -0.15), Vector3(0.56, 0.90, -0.15)][i]; await process_frame; await process_frame
			rig.aims[i].global_position = rig.hands[i].global_position; rig.aims[i].look_at(car.body.global_transform * on(0.5, 0.35, 0.0)); await wait(0.6)
			st.trigger[i] = 1.0; await wait(0.2); ok(hand + "from the lap the trigger is a pedal", main.state == 1); st.trigger[i] = 0.0; await wait(0.2)
		# On the move: as Options does.
		car.hold = false; car.speed = 12.0
		await ready_at(0, 0.5, 0.4); await tip_to(0, on(0.5, 0.4, -0.01), 0.06); await tip_to(0, on(0.5, 0.4, 0.05), 0.08)
		ok(who + "on the move it pauses", main.state == 2 and not car.is_physics_processing())
		await rest(0); await fresh()
