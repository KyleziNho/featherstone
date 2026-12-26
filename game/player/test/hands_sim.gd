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
	rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(p - VRRig.EYE), VRRig.EYE)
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
	await wait(3.0); ok("menu: prompt", lines == ["Press PS on both controllers"], lines); ok("menu: faded hands wait where they can be found", rig.gloves[0].faded and HandPresence.in_sight(rig.gloves[0].position) and HandPresence.in_sight(rig.gloves[1].position), rig.gloves[0].position); await snap("menu-asleep")
	st.tracked = [true, true]; at = [Vector3(0.16, 0.95, -0.25), Vector3(0.56, 0.95, -0.25)]; turn = [FIST, FIST]
	await wait(1.0); ok("menu: awake again", not rig.gloves[0].faded and rig.presence.prompt == ""); await snap("menu-awake")
	st.grip = [1.0, 0.0]; await wait(0.4); ok("menu: a squeeze makes a fist, the other hand points", rig.gloves[0]._curl.x > 0.9 and not rig.gloves[0].pointing and rig.gloves[1].pointing); await snap("menu-fist")
	await press_tests()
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
	ok("moving: R refused", car.gear == "N" and car.speed > 1.0, [car.gear, car.speed_mph, rig.controls.held, rig.controls.near, rig.controls._refused, cockpit.lever_at, at[0], cockpit.knob(), rig.controls._start, rig.controls._start_at, rig.controls._lost])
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
	await dash_tests()
	await park_tests()
	# lesson, menu
	st.grip = [1.0, 1.0]; main._pause(); await wait(0.2); ok("menu: nothing held", not rig.controls.holding("wheel") and not rig.controls.holding("selector") and not rig.controls.holding("stalk")); ok("menu: hands still drawn", rig.gloves[0].visible and rig.gloves[1].visible)
	print("BAD ", bad); quit(bad)
## Move a hand so that its fingertip is at p, in the car's space.
func tip_to(i: int, p: Vector3, secs := 0.3) -> void:
	var off: Vector3 = car.body.global_transform.affine_inverse() * rig.fingertip(i) - rig.gloves[i].position
	await move(i, p - off, secs)
## A point in front of card n, by metres.
func card(n: int, off: float) -> Vector3:
	var pn = main.panel; var c: Vector2 = pn.cards[n].rect.get_center()
	return car.body.global_transform.affine_inverse() * (pn.global_transform * Vector3(c.x, c.y, 0.022) + pn.global_basis.z.normalized() * off)
func point_hand(i: int, n: int) -> void:
	rig.aims[i].global_position = car.body.global_transform * at[i]
	rig.aims[i].look_at(car.body.global_transform * card(n, 0.0))
func menu() -> void:
	st.trigger = [0.0, 0.0]; st.grip = [0.0, 0.0]; at = [Vector3(0.16, 0.90, -0.15), Vector3(0.56, 0.90, -0.15)]; turn = [FIST, FIST]
	main._menu(); main._chosen("more"); await wait(0.4)      # Settings is on this page
func press_tests() -> void:
	await menu(); aim(Vector3(0.36, 1.12, -0.5), 75.0)
	var got := []
	var on := func(id): got.append(id)
	main.panel.chosen.connect(on)
	var reach: float = card(0, 0.0).distance_to(VRRig.EYE)
	ok("cards are within reach of a seated arm", reach < 0.62, "%.2f m from the eyes" % reach)
	var opts: int = main.panel.cards.find_custom(func(c): return c.id == "options")
	point_hand(0, 0); point_hand(1, 3)
	ok("hint by the hand in the menu", rig.hints.text(1) == "R2  Choose", rig.hints.text(1))
	await snap("menu-point")
	# the hand that is not showing the beam: one pull must do
	main.menu_hands.aim = 1; rig.aims[1].rotation.y += 2.0; point_hand(0, opts); await wait(0.1)
	st.trigger = [1.0, 0.0]; await wait(0.3); st.trigger = [0.0, 0.0]; ok("  the pick shows first", main.panel.pressing() and got.is_empty()); await wait(0.4)
	ok("one trigger pull with the other hand presses its card", got == ["options"], got)
	await menu(); got.clear(); point_hand(0, 0); point_hand(1, opts); main.menu_hands.aim = 0; await wait(0.1)
	st.trigger = [0.0, 1.0]; await wait(0.7); ok("both hands on cards: the pulled one counts", got == ["options"], got)
	await wait(0.6); ok("a held trigger presses once", got.size() == 1, got); st.trigger = [0.0, 0.0]
	# poke
	await menu(); got.clear(); for i in 2: rig.aims[i].look_at(rig.aims[i].global_position + Vector3.UP + Vector3.BACK)
	opts = main.panel.cards.find_custom(func(c): return c.id == "options")
	await tip_to(1, card(opts, 0.05)); await wait(0.1)
	ok("finger near: card lights, nothing pressed", main.panel.index == opts and got.is_empty()); await snap("menu-poke-near")
	await tip_to(1, card(opts, -0.015), 0.15); await wait(0.7)
	ok("finger through: pressed once", got == ["options"], got); await snap("menu-poked")
	await wait(0.5); ok("resting there does not press the next page", got.size() == 1, got)
	await tip_to(1, card(0, 0.05), 0.2); await tip_to(1, card(0, -0.015), 0.1); await wait(0.7)
	ok("back out and in presses again", got.size() == 2, got)
	await menu(); got.clear()
	await tip_to(1, card(opts, -0.05) + Vector3(0.4, 0, 0)); await tip_to(1, card(opts, -0.02)); await wait(0.7)
	ok("sliding in from the side presses nothing", got.is_empty(), got)
	ok("menu hint gone once used", rig.hints.text(1) == "", rig.hints.text(1))
	main.settings.merge(JSON.parse_string("{\"stick\": false, \"sticky\": false}"), true); rig.stick_only = false; rig.drive.sticky = false
	main.panel.chosen.disconnect(on); await menu()
func dash(id: String, off: float) -> Vector3:
	var n: int = DashScreen.CONTROLS.find_custom(func(c): return c[0] == id)
	var u := (n + 0.5) / DashScreen.CONTROLS.size(); var v := 1.0 - 41.0 / 432.0
	cockpit.on_screen(Vector3.ZERO)
	return car.body.global_transform.affine_inverse() * (cockpit.glass.global_transform * (cockpit._face * Vector3(u, v, off)))
func dash_tests() -> void:
	if cockpit.screen == null: print("no centre screen here"); return
	await reset(true); cockpit.screen.face = "test"; cockpit.screen.strip = true; cockpit.redraw()
	ok("hints: what the buttons do", rig.hints.used.has("hold0") and rig.hints.used.has("go"), rig.hints.used.keys())
	rig.hints.used.clear(); at = [Vector3(0.18, 0.92, -0.22), Vector3(0.56, 0.92, -0.22)]; await wait(0.1)
	ok("hints: by both hands when driving", rig.hints.text(0) == "L1  Hold\nL2  Brake" and rig.hints.text(1) == "R1  Hold\nR2  Go"); aim(Vector3(0.36, 0.95, -0.4), 70.0); await snap("hints")
	var got := []; var on := func(id): got.append(id)
	main.dash_hands.pressed.connect(on)
	await tip_to(0, dash("lights", 0.05)); await wait(0.15)
	ok("dash: near lights the button", cockpit.screen.near == "lights" and got.is_empty(), cockpit.screen.near)
	ok("dash: first finger out", rig.gloves[0].pointing and rig.gloves[0]._curl.x > 0.5)
	aim(Vector3(0.05, 0.92, -0.45), 40.0); await snap("dash-near")
	await tip_to(0, dash("lights", -0.02), 0.15); await wait(0.4)
	ok("dash: touch presses once", got == ["lights"] and cockpit.screen.lit.get("lights", false), got); await snap("dash-pressed")
	await tip_to(0, dash("demist_front", -0.02), 0.2); ok("dash: sliding across presses no more", got.size() == 1, got)
	await tip_to(0, dash("horn", 0.05), 0.2); await tip_to(0, dash("horn", -0.02), 0.1); await wait(0.1); ok("dash: out and in presses the next", got == ["lights", "horn"], got)
	await move(0, OUT[0]); got.clear()
	var hub: Vector3 = cockpit.pivot.transform * Vector3(0, 0, 0.08)
	await tip_to(1, hub); await tip_to(1, cockpit.pivot.transform * Vector3(0, 0, 0.015), 0.15); await wait(0.1); ok("horn: push the middle of the wheel", got == ["horn"], got)
	main.dash_hands.pressed.disconnect(on); await move(1, OUT[1])
	# L1 and R1 never arrive
	await reset(); var said := []; rig.controls.noted.connect(func(x): said.append(x))
	rig.controls._grip_seen.fill(false); rig.controls.auto = false; rig.controls._at_wheel = 0.0
	await move(1, rim(60)); await wait(2.0); ok("no grip: waits a little first", not rig.grab.held[1])
	await wait(2.0); ok("no grip: the hand then holds by itself", rig.grab.held[1] and said.size() == 1, said)
	for k in 30: at[1] = rim(60 + k * 2.0); await wait(0.012)
	ok("no grip: and steers", rig.grab.angle > 50.0, rig.grab.angle)
	await move(1, OUT[1]); await wait(0.2); ok("no grip: moving away lets go", not rig.grab.held[1])
	await reset(true); await move(0, place(0)); await wait(0.6); ok("no grip: lever taken", rig.controls.held[0] == "selector")
	await move(0, place(0) + Vector3(0, 0, 0.075)); await wait(0.1); ok("no grip: lever to D", car.gear == "D", car.gear); await move(0, OUT[0]); await wait(0.2); ok("no grip: lever let go", rig.controls.held[0] == "")
	st.grip = [1.0, 0.0]; await wait(0.1); ok("a real squeeze turns it off", not rig.controls.auto, said); st.grip = [0.0, 0.0]; await wait(0.2)
	# a pull that chose a card
	await menu(); st.trigger = [0.0, 1.0]; await wait(0.05); await reset_keep(); await wait(1.0); ok("the pull that chose a card does not drive", car.throttle == 0.0, car.throttle)
	st.trigger = [0.0, 0.0]; await wait(0.1); st.trigger = [0.0, 0.5]; await wait(0.3); ok("the next pull does", car.throttle > 0.2, car.throttle)
	await reset()
## Parking lessons park the car at each step: the trigger, Circle and the lever must all get it going.
func park_tests() -> void:
	st.trigger = [0.0, 0.0]; await wait(0.1)
	main.start_level("park-reverse-bay", {"mode": "show"}); while main._starting or main.state != 1: await process_frame
	main.coach.set_physics_process(false); st.trigger = [0.0, 0.0]; st.grip = [0.0, 0.0]; at = [OUT[0], OUT[1]]; await wait(0.3)
	ok("parking: starts in P", car.gear == "P"); st.trigger = [0.0, 0.3]; await wait(1.0); ok("parking: the trigger alone drives", car.speed > 0.5, car.speed)
	main.car.reset_to(ParkingGeo.car_at(main.coach.geo.start)); main.car.hold = true; st.trigger = [0.0, 0.0]; await wait(0.2); rig._pressed("by_button", 1); await wait(0.2); ok("parking: Circle gives R", car.gear == "R" and car.speed_mph < 0.1)
	st.trigger = [0.0, 0.3]; await wait(1.0); ok("parking: and it reverses", car.speed < -0.3, car.speed)
	main.car.reset_to(ParkingGeo.car_at(main.coach.geo.start)); main.car.hold = true; st.trigger = [0.0, 0.0]; await wait(0.2); await take_lever(0); await move(0, place(0) - Vector3(0, 0, -0.022)); st.grip[0] = 0.0; await wait(0.2)
	ok("parking: the lever gives R", car.gear == "R", car.gear); st.trigger = [0.0, 0.3]; await wait(1.0); ok("parking: and that reverses too", car.speed < -0.3, car.speed)
	st.trigger = [0.0, 0.0]
	main.start_level("learn"); while main._starting or main.state != 1: await process_frame
	await reset()
func reset_keep() -> void:
	main.retry(); if main.coach: main.coach.set_physics_process(false)
	car.enabled = true; await wait(0.05)
func mock() -> void:
	main.start_level("rio-10"); while main._starting or main.state != 1: await process_frame
	st.tracked = [true, true]; at = [OUT[0], OUT[1]]; turn = [FIST, FIST]; rig.sim_state = st
	await wait(3.0); ok("mock: question first, in P", not main.card_open.is_empty() and car.gear == "P")
	main._chosen("answer:0"); await wait(1.0); ok("mock: lever wanted", rig.lever_wanted and car.lever_first)
	st.trigger = [0.0, 0.4]; await wait(0.6); ok("mock: trigger alone waits", car.speed_mph < 0.1 and car.gear == "P", main.caption.text); st.trigger = [0.0, 0.0]
	st.trigger[0] = 0.8; await take_lever(0); await move(0, place(0) + Vector3(0, 0, 0.075)); st.grip[0] = 0.0; await wait(0.2)
	ok("mock: D lets the car out of park", car.gear == "D" and not car.hold)
	st.trigger = [0.0, 0.35]; await wait(2.0); ok("mock: drives off", car.speed_mph > 3.0, car.speed_mph)
	main._pause(); await wait(0.3); st.trigger = [0.8, 0.0]; main._resume(); await wait(0.3); ok("mock: a held brake works straight after a pause", car.brake > 0.5); st.trigger = [0.0, 0.35]; await wait(1.0); ok("mock: carries on after a pause", car.speed_mph > 1.0, car.speed_mph)
	st.trigger = [1.0, 0.0]; await wait(2.0); car.set_gear("P"); st.trigger = [0.0, 0.4]; await wait(0.6); ok("mock: parked on purpose, the lever is wanted again", car.gear == "P" and car.speed_mph < 0.1, car.gear)
	print("BAD ", bad); quit(bad)