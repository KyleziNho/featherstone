extends SceneTree
## The set-up lesson, the one-minute drill, recording, press-once grip and thumbstick flicks, with a pretend hand.
## godot --headless --fixed-fps 90 -s res://gearbox/test/feel.gd -- --level=gears-place --simvr --mute --nosave
var main; var bad := 0; var gb; var st; var home: Transform3D
const LOG := "user://gear-shifts-test.jsonl"
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); run()
func secs(t: float) -> void: for i in int(t * 90): await physics_frame
var p := Vector3(0, 0.27, 0.0)        ## hand, from the knob's own frame
func hand(to: Vector3, t := 0.2) -> void:
	var a := p; var n := maxi(int(t * 90), 1)
	for i in n:
		p = a.lerp(to, (i + 1.0) / n)
		main.rig.hands[0].position = home * p
		await physics_frame
func aim() -> void: home = main.rig.origin.global_transform.affine_inverse() * gb._root.global_transform
## Out, across and in, pulling a little to the right as an arm does.
func gear(to: int, slope := 0.15) -> void:
	var a: Vector2 = gb.lever.pos; var b: Vector2 = gb.lever.slot(to)
	var o := Vector2(p.x - a.x - slope * a.y, p.z - a.y)
	for q in [Vector2(a.x, 0), Vector2(b.x, 0), b * Vector2(1, 1.15)]: await hand(Vector3(o.x + q.x + slope * q.y, p.y, o.y + q.y), 0.12)
	await secs(0.08)
func run() -> void:
	create_timer(200.0).timeout.connect(func(): print("FAIL timed out"); quit(9))
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, false], "stick": [Vector2.ZERO, Vector2.ZERO]}
	while main.coach == null or not main.coach.has_method("own_clutch"): await physics_frame
	main.rig.sim_state = st
	gb = main.car.gearbox
	gb.settings.help = "gears"; gb.settings.land = [0.0, 0.0, 0.0]; gb.lever.lean = 0.10; gb.settings.hold = "hold"; gb.settings.stick = "hand"; gb.settings.gate = "5r"; gb.apply()
	if FileAccess.file_exists(LOG): DirAccess.remove_absolute(LOG)
	gb.rec.file = LOG
	main.retry(); await secs(0.3)
	var over := []
	main.coach.finished.connect(func(r): over.append(r))
	aim()
	check(main.coach.steps[0].do.begins_with("Rest your hand"), "set-up asks for the hand first")
	var k0: Vector3 = gb._stick.position
	var stick0: Transform3D = gb._stick.global_transform; var boot0: Vector3 = gb._art_node("Gaiter").position; var seat0: Vector3 = main.rig.seat
	await hand(Vector3(-0.03, 0.27 + 0.06, 0.10), 0.3)
	st.grip[0] = 1.0; await secs(0.6); st.grip[0] = 0.0; await secs(0.2)
	check(main.coach.steps[main.coach.k].do.contains("seat") and main.rig.seat == seat0, "hand far off: offers a seat move, moves nothing yet: %s | %s" % [main.coach.steps[main.coach.k].do, main.coach.steps[main.coach.k].note])
	st.grip[0] = 1.0; await secs(0.5); var part: Vector3 = main.rig.seat - seat0; st.grip[0] = 0.0; await secs(0.3)
	check(part.length() > 0.01 and part.length() < 0.03 and (main.rig.seat - seat0).distance_to(part) < 0.003, "seat moves slowly, only while they hold: %s" % part)
	st.grip[0] = 1.0; await secs(3.0); st.grip[0] = 0.0; await secs(0.3)
	check((main.rig.seat - seat0).z < -0.07 and (main.rig.seat - seat0).y < -0.03, "seat came closer and lower: %s" % (main.rig.seat - seat0))
	check(gb._stick.global_transform.is_equal_approx(stick0) and gb._art_node("Gaiter").position == boot0, "the stick and its boot have not moved")
	check(not gb.settings.has("place"), "no place for the stick is kept")
	aim(); await hand(Vector3(0.02, 0.28, 0.02))
	check(gb.lever.glow and gb.shown.halo.visible, "near: glows")
	st.grip[0] = 1.0; await secs(0.1)
	check(gb.lever.held and gb.shown.hand.visible and gb.shown.picture.visible, "held: hand on the knob, small gear picture shown")
	for n in 8:
		var want: int = gb.asked
		await gear(want, 0.35)
		if gb.gear != want and over.is_empty(): check(false, "wanted %d, got %d" % [want, gb.gear])
	await secs(0.2)
	check(not over.is_empty(), "set-up finished: %s" % (over[0].good if over else ""))
	check(gb.lever.lean > 0.15, "learnt this arm: lean %.2f" % gb.lever.lean)
	st.grip[0] = 0.0; await secs(0.1)
	# The drill
	main.start_level("gears-drill"); await secs(1.0)
	gb = main.car.gearbox; gb.rec.file = LOG; over.clear(); main.coach.finished.connect(func(r): over.append(r))
	aim(); await hand(Vector3(0.0, 0.28, 0.0)); st.grip[0] = 1.0; await secs(0.1)
	var calls := 0
	while over.is_empty() and calls < 200:
		if gb.asked == 99: await physics_frame; continue
		calls += 1
		var want: int = gb.asked
		if calls % 7 == 0 and want in [2, 3]: want += 1 if want == 2 else -1        # a slip now and then
		await secs(0.4); await gear(want, 0.3)
	st.grip[0] = 0.0; await secs(0.2)
	check(not over.is_empty(), "drill ends: %s | %s" % [over[0].good, over[0].fix] if over else "drill ends")
	check(main.car.speed == 0.0, "the car stayed still")
	check(gb.rec.written >= 1, "changes written down: %d lines" % gb.rec.written)
	var text := FileAccess.get_file_as_string(LOG)
	check(text.length() > 500 and not text.contains("Users") and not text.contains("20" + "26-"), "%d bytes, no path or date in it" % text.length())
	# Press once to hold
	main.start_level("gears-move"); await secs(1.0)
	gb = main.car.gearbox; gb.choose("hold"); aim(); gb.handbrake = true
	await hand(Vector3(0, 0.28, 0)); st.grip[0] = 1.0; await secs(0.1); st.grip[0] = 0.0; await secs(0.5)
	check(gb.lever.held, "press once: still holding with the grip open")
	await gear(1); check(gb.gear == 1, "and it goes into 1st")
	st.grip[0] = 1.0; await secs(0.1); st.grip[0] = 0.0; await secs(0.1)
	check(not gb.lever.held and gb.gear == 1, "press again: let go, still in 1st")
	gb.choose("hold")
	# Flicks
	gb.choose("stick"); gb.lever.reset(0); gb.drive.set_gear(0); await secs(0.2)
	await hand(Vector3(0, 0.28, 0)); check(not gb.lever.glow, "flick choice: the lever does not take the hand")
	var flick := func(y: float, t: float): st.stick[0] = Vector2(0, y); await secs(t); st.stick[0] = Vector2.ZERO; await secs(0.6)
	await flick.call(1.0, 0.1); check(gb.gear == 1, "flick forward: 1st")
	await flick.call(1.0, 0.1); check(gb.gear == 2, "flick forward: 2nd")
	await flick.call(-1.0, 0.1); await flick.call(-1.0, 0.1); check(gb.gear == 0, "two back: neutral")
	await flick.call(-1.0, 0.1); check(gb.gear == 0, "a short flick back never gives reverse")
	await flick.call(-1.0, 0.8); check(gb.gear == -1, "a long pull back, standing still: reverse")
	gb.choose("stick")
	for o in gb.options(): check(o.title.length() < 24, "menu row: %s: %s" % [o.title, o.sub])
	gb.choose("gate"); check(gb.lever.six and gb.lever.pattern().begins_with("R"), "six-speed gate can be chosen"); gb.choose("gate")
	check(gb._stick.position == k0, "the stick is where it was built, after everything")
	var on_wheel: Vector3 = (main.cockpit.pivot.global_transform * Vector3(-0.185, 0, 0))
	aim(); p = gb._root.global_transform.affine_inverse() * on_wheel; await hand(p, 0.1)
	st.grip[0] = 1.0; await secs(0.1); check(main.rig.grab.held[0] and not gb.lever.held, "hand on the wheel takes the wheel"); st.grip[0] = 0.0
	if bad == 0: DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG)) if not OS.get_cmdline_user_args().has("--keep") else OK
	print("FEEL ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
