extends SceneTree
## Fair play around the marking, in the real game: pause at speed, start again, "Retry this bit", hands, long captions.
##   godot --headless --xr-mode off --path game -s res://player/test/fair_play.gd -- --simvr --mute --nosave
## Run it in a window, without --headless, to get pictures of the captions, praise and cards in user://fair-*.png.
var main
var bad := 0
var pics := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func wait(s: float) -> void: await create_timer(s).timeout
func ok(what: String, c: bool, x: Variant = "") -> void:
	if not c: bad += 1
	print("ok   " if c else "FAIL ", what, "  ", x)
func ready_to_drive() -> void:
	while main._starting or main.state != 1: await process_frame
	await wait(0.3)
func snap(id: String) -> void:
	if not pics: return
	await wait(0.4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://fair-%s.png" % id)


func go() -> void:
	await wait(1.5)
	var car = main.car
	# "Retry this bit": on the road, not at the kerb.
	main.start_level("rio-10", {"from_s": 4350.0, "seed": 3})
	await ready_to_drive()
	var got := []
	main.coach.fault.connect(func(f): got.append(f.heading))
	ok("a practice bit starts out on the road", not main.coach.detectors.parked)
	car.look_target = ""; car.head_yaw = 0.0
	car.set_robot({"throttle": 0.35, "steer": 0.0})
	await wait(4.0)
	ok("setting off again is not marked as leaving the kerb", not got.any(func(h): return h.begins_with("move_off")), got)

	# Pause at speed.
	var v: float = car.speed_mph
	main._pause()
	var at: Vector3 = car.global_position
	await wait(1.0)
	ok("pausing at %d mph stops the car dead" % v, v > 8.0 and car.global_position.distance_to(at) < 0.01, car.global_position.distance_to(at))
	await snap("pause")
	main._resume()
	await wait(1.0)
	ok("counts down before anything moves", main._count > 0.0 and car.global_position.distance_to(at) < 0.01, main.caption.text)
	main._pause()                                   # pause again in the middle of it
	await wait(0.5)
	main._resume()
	await wait(3.3)
	ok("then carries on at the same speed", main._count <= 0.0 and car.speed_mph > v * 0.7 and car.global_position.distance_to(at) > 0.5, car.speed_mph)
	car.set_robot({"brake": 1.0, "steer": 0.0})
	await wait(3.0)
	main._pause(); await wait(0.2); main._resume(); await wait(0.2)
	ok("no countdown when standing still", main._count <= 0.0)

	# Hands on the wheel.
	car.set_robot(null)
	var rig = main.rig
	if rig._sim:
		car.input.source = "vr"
		rig.sim_state = {"tracked": [true, true]}
		await wait(0.2); car.input.source = "vr"
		ok("controllers seen, no hand on the wheel: counted", main.hands_on_wheel() == 0, main.hands_on_wheel())
		for src in ["keyboard", "pad", "robot"]:
			car.input.source = src
			ok("driving by %s: not counted" % src, main.hands_on_wheel() == -1)
		rig.sim_state = {"tracked": [false, false]}
		await wait(0.2); car.input.source = "vr"
		ok("no controller seen: not counted", main.hands_on_wheel() == -1)

	# Loose hands: told first, marked only if nothing is done about it.
	if rig._sim:
		car.set_robot(null)
		rig.sim_state = {"tracked": [true, true]}
		for holds in [true, false]:
			car.hold = false; car.enabled = true
			var before: int = main.coach.ledger.faults.filter(func(f): return f.kind == "hands").size() + main.coach.ledger._wait.filter(func(f): return f.kind == "hands").size()
			main._hide_caption(); main._loose = 0.0
			var told := -1.0
			var marked := -1.0
			var secs := 0.0
			while secs < 9.0:
				await physics_frame
				secs += 1.0 / Engine.physics_ticks_per_second
				car.input.source = "vr"; car.speed = 6.0
				if told < 0.0 and main.caption.text.begins_with("Hold the wheel"): told = secs
				if holds and told >= 0.0 and secs > told + 1.5: rig.grab.held[0] = true
				if marked < 0.0 and main.coach.ledger.faults.filter(func(f): return f.kind == "hands").size() + main.coach.ledger._wait.filter(func(f): return f.kind == "hands").size() > before: marked = secs
			rig.grab.held[0] = false
			if holds: ok("told to hold the wheel, does it: not marked", told > 0.0 and marked < 0.0, [told, marked])
			else: ok("told, but never does: marked, and only well after", told > 0.0 and marked > told + 4.0, [told, marked])
		car.speed = 0.0

	# The result never stands without the car it was driven in and what was not judged.
	var board := func() -> String: return " ".join(main.panel.find_children("*", "Label3D", true, false).map(func(l): return l.text))

	var led = main.coach.ledger
	var kept: Dictionary = main.report
	for q in [["new", led.result()], ["old", {"passed": true, "why": "Pass: no serious faults, 3 driving faults.", "driving": 3, "faults": []}]]:
		main.report = q[1]
		var car_words: Array = [str(q[1].drove), str(q[1].car_note)] if q[0] == "new" else ["not recorded (older report)", "Do not count this as a manual test."]
		for shown in ["first page", "faults page"]:
			if shown == "first page": main._report_open()
			else: main._report_page(0)
			await process_frame
			var words: String = " ".join(board.call().split(" ", false))
			ok("%s report, %s: shows the car and what was not judged" % [q[0], shown], car_words.all(func(w): return w != "" and words.contains(w)) and words.contains("Not a full manual test."), words)
			await snap("report-%s-%s" % [q[0], shown.replace(" ", "-")])
	var unclear = led.get_script().new()
	unclear.report("judge_meeting", "conflict", "serious", "a", "with:meeting", {"t": 5.0, "s": 50.0, "x": 0.0, "y": 0.0, "place": "Bushbury Lane"}, "They had to wait for you.", "You had waited, so it is not clear who should have gone.")
	unclear.tick(60.0)
	main.report = unclear.result()
	main._report_page(0)
	await process_frame
	var told_so: String = " ".join(board.call().split(" ", false))
	ok("a doubtful serious says Not sure, never Fail", told_so.begins_with("Not sure ") and not told_so.contains("Fail") and told_so.contains("You had waited, so it is not clear"), told_so)
	await snap("report-not-sure")
	main.report = kept
	main.rig.menu_open = false
	main.start_level("rio-10", {"from_s": 4350.0, "seed": 3})
	await ready_to_drive()

	# A step in the tarmac is no crash; the same step in anything else is.
	for q in [["c_road_test", false], ["house", true]]:
		var hits := []
		var hear := func(o, _v): hits.append(o)
		car.bumped.connect(hear)
		var wall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(4.0, 1.2, 0.4)
		cs.shape = bx
		cs.name = q[0]
		wall.add_child(cs)
		car.enabled = true; car.hold = false
		root.add_child(wall)
		wall.global_transform = Transform3D(car.global_basis, car.global_position + car.forward() * 7.0 + Vector3.UP * 0.6)
		car.set_robot({"throttle": 0.3, "steer": 0.0})
		var end := 0.0
		car.speed = 6.0
		while end < 1.2:
			await physics_frame
			end += 1.0 / Engine.physics_ticks_per_second
		ok("drives into %s: crash %s" % [q[0], q[1]], hits.any(func(o): return o == wall) == q[1], [hits.size(), car.speed])
		car.bumped.disconnect(hear)
		wall.queue_free()
		car.speed = 0.0

	# Restart button.
	main._act("retry")
	await process_frame
	ok("a practice bit starts again at once", main._starting or main.level.has("from_s"))
	await ready_to_drive()
	main.level.erase("from_s")                      # now it counts as a whole test
	var was = main.coach
	main._act("retry")
	await wait(0.3)
	ok("a whole test asks first", main.panel.visible and main.coach == was and main.state == 2, main.panel.cards.map(func(c): return c.id))
	await snap("restart")
	main._chosen("resume")
	await wait(0.2)
	ok("Carry on keeps the test", main.state == 1 and main.coach == was)
	main._act("retry"); await wait(0.2)
	var clock: float = main.coach.adapter._t
	main._chosen("retry"); await wait(0.2)
	ok("Start again starts again", main.state == 1 and main.coach.adapter._t < clock, [clock, main.coach.adapter._t])
	await wait(0.5)

	# Captions: nothing wider than the space between the pillars, whatever is said.
	main.panel.clear()
	main.card_open = {}
	var said := ["Turn left.", "At the roundabout, take the third exit, signed Wolverhampton and the city centre.", "Three Tuns Island: keep in the right-hand lane, signal right, then signal left as you pass the exit before yours."]
	for i in said.size():
		main.say(said[i])
		await wait(0.2)
		var size: Vector2 = main.hud._plate.mesh.size
		ok("caption %d fits" % i, main.hud._plate.visible and Hud.width(main.hud.words) * Hud.LEAST < size.x and size.x <= Hud.WIDE, [size, main.hud.words])
		await snap("caption%d" % i)
	print("FAIR PLAY failed ", bad)
	quit(1 if bad else 0)