extends SceneTree
## Hands on the controls, with fake controllers: lost tracking, the lever, the stalk, and driving
## with no controllers. Uses the practice road; with --mock, a real mock test from P (heavy).
## --pics saves pictures to user://hands-*.png (not headless).
var main; var rig; var car; var cockpit; var bad := 0
var st := {}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # hands in the car's space
var turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
const OUT := [Vector3(0.05, 0.78, -0.05), Vector3(0.70, 0.78, -0.05)]     # near nothing
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x)); if not c: bad += 1
func set_hands() -> void:
	rig.sim_state = st
	for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(turn[i], at[i])
func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)): set_hands(); await process_frame
func move(i: int, to: Vector3, secs := 0.4) -> void:
	var a := at[i]
	var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, (k + 1.0) / n); await wait(0.01)
func reset(p := false) -> void:
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [OUT[0], OUT[1]]; turn = [FIST, FIST]
	main.retry(); car.hold = p; rig.lever_wanted = p
	if main.coach: main.coach.set_physics_process(false)
	car.enabled = true
	await wait(0.5)
func snap(id: String) -> void:
	if not OS.get_cmdline_user_args().has("--pics"): return
	await wait(0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hands-%s.png" % id)
func aim(p: Vector3, fov := 60.0) -> void:
	rig.camera.fov = fov
	rig.camera.transform = Transform3D(Basis.looking_at(p - VRRig.EYE), VRRig.EYE)
func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func rim(deg: float) -> Vector3:
	return cockpit.pivot.transform * Vector3(sin(deg_to_rad(deg)) * 0.185, cos(deg_to_rad(deg)) * 0.185, 0.0)
func place(g: int) -> Vector3: return Cockpit.SELECTOR_AT + Vector3(0, Cockpit.KNOB + 0.02, (g - 1.5) * Cockpit.PLACE)
func take_lever(from: int) -> void:
	await move(0, place(from)); await wait(0.1); st.grip[0] = 1.0; await wait(0.1)
func go() -> void:
	await create_timer(1.0).timeout
	if not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	rig = main.rig; car = main.car; cockpit = main.cockpit
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [false, false], "stick": [Vector2.ZERO, Vector2.ZERO]}
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	aim(Vector3(0.36, 1.0, -0.6), 75.0)
	if OS.get_cmdline_user_args().has("--mock"): await mock(); return
	var lines := []
	rig.presence.fell_asleep.connect(func(x): lines.append(x))
	rig.presence.ever.fill(false)      # as if never seen
	await wait(0.1)
	ok("menu: both hands there with no controllers", main.panel.visible and rig.gloves[0].is_visible_in_tree() and rig.gloves[1].is_visible_in_tree())
	await wait(3.0); ok("menu: prompt", lines == ["Press PS on both controllers"], lines); await snap("menu-asleep")
	st.tracked = [true, true]; at = [Vector3(0.16, 0.95, -0.25), Vector3(0.56, 0.95, -0.25)]; turn = [FIST, FIST]
	await wait(1.0); ok("menu: awake again", not rig.gloves[0].faded and rig.presence.prompt == ""); await snap("menu-awake")
	st.grip = [1.0, 0.0]; await wait(0.4); ok("menu: fist closes", rig.gloves[0]._curl.x > 0.9 and rig.gloves[1]._curl.x < 0.1); await snap("menu-fist")
	main.start_level("learn"); while main._starting or main.state != 1: await process_frame

	# from P with the lever
	await reset(true)
	ok("P: starts parked", car.gear == "P" and car.speed_mph < 0.1)
	st.trigger = [0.0, 0.5]; await wait(1.0)
	ok("P: the trigger waits and asks for the lever", car.gear == "P" and car.speed_mph < 0.1 and rig.controls.hint == "selector", main.caption.text)
	aim(Vector3(0.1, 0.65, -0.3)); await snap("lever-hint")
	st.trigger = [0.0, 0.0]; await wait(0.2)
	await move(0, place(0)); await wait(0.1)
	ok("lever: glows in reach", cockpit.is_glowing("selector")); await snap("lever-near")
	st.grip[0] = 1.0; await wait(0.1); ok("lever: taken, glow off", rig.controls.held[0] == "selector" and not cockpit.is_glowing("selector"))
	var seen := []
	var on_move := func(i, v): seen.append([i, v])
	rig.controls.moved.connect(on_move)
	await move(0, place(0) + Vector3(0, 0, 0.075), 0.8); await wait(0.1)
	ok("lever: clicks R, N, D", seen == [["selector", "R"], ["selector", "N"], ["selector", "D"]] and car.gear == "D", seen); await snap("lever-held")
	ok("lever: hint gone", rig.controls.hint == "")
	st.grip[0] = 0.0; await wait(1.5)
	ok("D: with no foot on the brake it waits for a pedal", not car.hold and car.speed_mph < 0.1 and absf(car.speed) < 0.05)
	st.trigger = [0.0, 0.4]; await wait(2.0); ok("D: go drives off", car.speed_mph > 3.0, car.speed_mph)
	# refusals on the move
	await take_lever(3)
	await move(0, place(3) - Vector3(0, 0, 0.075), 0.5)
	ok("moving: R refused", car.gear == "N" and car.speed > 1.0, car.gear)
	st.grip[0] = 0.0; await wait(0.2); ok("moving: springs back to D", car.gear == "D")
	# parked again: foot on the brake, D, brake off = creep
	await reset(true); st.trigger = [0.8, 0.0]; await take_lever(0); await move(0, place(0) + Vector3(0, 0, 0.075)); st.grip[0] = 0.0; await wait(0.5)
	ok("brake on: D chosen, still", car.gear == "D" and car.speed_mph < 0.1)
	st.trigger = [0.0, 0.0]; await wait(2.0); ok("brake off: creeps like a real automatic", car.speed_mph > 1.5, car.speed_mph)
	# never stuck
	await reset(true); st.trigger = [0.0, 0.6]; await wait(4.5); ok("P: holding go slides the lever over in the end", car.gear == "D" and car.speed_mph > 2.0, car.speed_mph)
	await reset(true); st.tracked = [false, false]; st.trigger = [0.0, 0.5]; await wait(1.5); ok("P: triggers alone drive off when no hand is tracked", car.speed_mph > 2.0, car.speed_mph)
	await reset(true); st.tracked = [false, false]; key(KEY_W, true); await wait(2.0); ok("P: keyboard drives with no controllers", car.speed_mph > 3.0, car.speed_mph)
	key(KEY_D, true); await wait(0.6); ok("and steers", car.steer > 0.03 and car.yaw_rate < -0.01, car.steer); key(KEY_D, false); key(KEY_W, false)
	await reset(true); rig._pressed("by_button", 1); await wait(1.0); ok("Circle from P: R, and it waits", car.gear == "R" and car.speed_mph < 0.1)
	st.trigger = [0.0, 0.5]; await wait(1.5); ok("then go reverses", car.speed < -0.5, car.speed)
	await reset(true); rig.stick_only = true; st.trigger = [0.0, 0.5]; st.stick[0] = Vector2(0.7, 0); await wait(1.5); ok("thumbstick option: trigger drives from P", car.speed_mph > 2.0 and car.steer > 0.02); rig.stick_only = false
	# wheel, and losing the hand that holds it
	await reset(); st.trigger = [0.0, 0.3]; await move(1, rim(60)); await wait(0.1); ok("wheel: glows in reach", cockpit.is_glowing("wheel"))
	aim(Vector3(0.37, 0.92, -0.4)); await snap("wheel-near")
	st.grip[1] = 1.0; await wait(0.1); for k in 30: at[1] = rim(60 + k * 2.0); await wait(0.012)
	var a: float = rig.grab.angle; ok("wheel: turns with the hand", rig.grab.held[1] and a > 50.0, a)
	st.tracked = [true, false]; at[1] = Vector3(2, 2, 2); await wait(0.4)
	ok("lost hand: wheel holds still and the hand fades on it", absf(rig.grab.angle - a) < 1.0 and rig.gloves[1].faded and rig.gloves[1].position.distance_to(cockpit.pivot.position) < 0.25)
	await snap("wheel-lost")
	st.stick[0] = Vector2(-0.8, 0); await wait(0.6); ok("lost hand: the thumbstick can steer", car.steer < 0.0, car.steer)
	st.stick[0] = Vector2.ZERO; st.tracked = [true, true]; at[1] = OUT[1]; st.grip[1] = 0.0; await wait(0.5)
	# hands at ten to two take the wheel, not the stalk
	await reset(); var took := []
	for z in [-0.02, 0.0, 0.03]:
		for d in [-90, -75, -60, -45]:
			at[0] = OUT[0]; await wait(0.05)
			at[0] = rim(d) + cockpit.pivot.basis.z * z; await wait(0.05); st.grip[0] = 1.0; await wait(0.05)
			if not rig.grab.held[0]: took.append([d, z, rig.controls.held[0]])
			st.grip[0] = 0.0; await wait(0.05)
	ok("rim grips are never taken for the stalk", took.is_empty(), took)
	# stalk
	await reset(); seen.clear(); rig.grab.angle = 0.0
	var home: Vector3 = cockpit.stalk_point(0.9) - cockpit.pivot.basis.z * 0.015
	await move(0, home); await wait(0.1); ok("stalk: glows in reach", cockpit.is_glowing("stalk"), rig.controls.near); await snap("stalk-near")
	st.grip[0] = 1.0; await wait(0.1); ok("stalk: taken", rig.controls.held[0] == "stalk")
	await move(0, home - cockpit.stalk_up() * 0.03); await wait(0.1); ok("stalk: down is left", car.indicator == -1 and seen == [["stalk", -1]], seen); await snap("stalk-left")
	ok("stalk: the tip is down for left", cockpit.stalk.transform.origin.y > (cockpit.stalk.transform * Vector3(-0.137, 0, 0)).y)
	await move(0, home + cockpit.stalk_up() * 0.03, 0.6); await wait(0.1); ok("stalk: up is right", car.indicator == 1, seen)
	st.grip[0] = 0.0; await wait(0.1); await move(0, OUT[0]); ok("stalk: stays on", car.indicator == 1)
	# self cancel, with the wheel
	var off := [0]; car.indicator_cancelled.connect(func(): off[0] += 1)
	st.trigger = [0.0, 0.25]; await move(1, rim(0)); st.grip[1] = 1.0; await wait(0.1)
	for k in 45: at[1] = rim(k * 2.0); await wait(0.012)
	ok("turning: still indicating", car.indicator == 1 and car.steer > 0.16, car.steer)
	for k in 45: at[1] = rim(90 - k * 2.0); await wait(0.012)
	await wait(0.4); ok("after the turn it cancels itself", car.indicator == 0 and off[0] == 1, car.steer)
	# lesson, menu
	st.grip = [1.0, 1.0]; main._pause(); await wait(0.2); ok("menu: nothing held", not rig.controls.holding("wheel") and not rig.controls.holding("selector") and not rig.controls.holding("stalk")); ok("menu: hands still drawn", rig.gloves[0].visible and rig.gloves[1].visible)
	print("BAD ", bad); quit(bad)
func mock() -> void:
	main.start_level("rio-10"); while main._starting or main.state != 1: await process_frame
	st.tracked = [true, true]; at = [OUT[0], OUT[1]]; turn = [FIST, FIST]; rig.sim_state = st
	await wait(3.0); ok("mock: question first, in P", not main.card_open.is_empty() and car.gear == "P")
	main._chosen("answer:0"); await wait(1.0); ok("mock: lever wanted", rig.lever_wanted and car.lever_first)
	st.trigger = [0.0, 0.4]; await wait(0.6); ok("mock: trigger alone waits", car.speed_mph < 0.1 and car.gear == "P", main.caption.text); st.trigger = [0.0, 0.0]
	st.trigger[0] = 0.8; await take_lever(0); await move(0, place(0) + Vector3(0, 0, 0.075)); st.grip[0] = 0.0; await wait(0.2)
	ok("mock: D lets the car out of park", car.gear == "D" and not car.hold)
	st.trigger = [0.0, 0.35]; await wait(2.0); ok("mock: drives off", car.speed_mph > 3.0, car.speed_mph)
	main._pause(); await wait(0.3); main._resume(); await wait(0.3); st.trigger = [0.0, 0.35]; await wait(1.0); ok("mock: carries on after a pause", car.speed_mph > 1.0, car.speed_mph)
	print("BAD ", bad); quit(bad)