extends SceneTree
## Mirrors, switch, wheel, seat and saving, worked by made-up hands in the real game. Nobody's own file is touched.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://setup/test/hands.gd -- --simvr --manual --mute --nosave --setup-file=user://setup-test.json
var main; var rig; var car; var s; var bad := 0; var good := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
var at: Array[Vector3] = [Vector3(0.05, 0.86, 0.15), Vector3(0.62, 0.80, 0.10)]
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
var turn: Array[Basis] = [FIST, FIST]
const OUT := [Vector3(0.05, 0.86, 0.15), Vector3(0.62, 0.80, 0.10)]
var told := []

func _initialize() -> void:
	DirAccess.remove_absolute("user://setup-test.json")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if c: good += 1
	else: bad += 1

func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)):
		rig.sim_state = st
		for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(turn[i], at[i])
		await process_frame

func move(i: int, to: Vector3, secs := 0.4) -> void:
	var a := at[i]; var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, (k + 1.0) / n); await wait(0.01)

func twist(i: int, by: Vector3, secs := 0.6) -> void:
	var a := turn[i]; var n := maxi(1, roundi(secs * 90.0))
	for k in n: turn[i] = Basis.from_euler(by * (k + 1.0) / n) * a; await wait(0.01)

func home(i: int) -> void:
	st.grip[i] = 0.0; await wait(0.05); await move(i, OUT[i]); turn[i] = FIST; await wait(0.05)

func mirror_at() -> Vector3: return s._glass("rear").origin + Vector3(0.06, -0.03, 0.03)

## The fingertip on a point of the switch: `off` metres in front of it.
func finger(i: int, n: String, off: float) -> void:
	for k in 3:           # the tip depends on the hand's own place
		var t: Node3D = s.touch_point(n)
		var want: Vector3 = car.body.global_transform.affine_inverse() * (t.global_transform.orthonormalized() * Vector3(0, 0, off))
		at[i] += want - car.body.global_transform.affine_inverse() * rig.fingertip(i)
		await wait(0.12)

func press(i: int, n: String, secs := 0.1) -> void:
	await finger(i, n, 0.05); await finger(i, n, 0.02); await finger(i, n, -0.004); await wait(secs); await finger(i, n, 0.05)

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; car = main.car; s = main.setup
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	s.changed.connect(func(w): told.append(w))
	ok("Celica", s.kind == "celica", s.kind)
	for id in s.IDS: ok("first time: %s well set by itself" % id, s.good(id) and s.useful(id))
	ok("not in the menu", not s.allowed())
	await main.start_level("learn"); await wait(0.5)
	if main.coach: main.coach.set_physics_process(false); main.coach.set_process(false)
	ok("parked: may adjust", s.allowed(), car.speed_mph)

	# Middle mirror
	var was: Vector2 = s.angles("rear"); var d0: Vector3 = s.glass_direction("rear")
	await move(0, mirror_at()); await wait(0.1)
	ok("hand near: it glows", rig.areas.lit("rear"))
	st.grip[0] = 1.0; await wait(0.1)
	ok("L1 takes it", s.held[0] == "rear"); ok("the wheel does not get that hand", not rig.grab.held[0]); ok("car held", car.adjusting and not car.enabled)
	await twist(0, Vector3(0, deg_to_rad(20), 0)); await wait(0.4)
	var a: Vector2 = s.angles("rear")
	ok("wrist to the right turns the glass right", a.x > was.x + 8.0 and a.x < was.x + 20.0, a - was)
	ok("the glass really turned", s.glass_direction("rear").angle_to(d0) > deg_to_rad(8.0), s.glass_direction("rear"))
	await move(0, at[0] + Vector3(-0.03, 0, 0)); await wait(0.4)
	ok("pushing it left turns it left", s.angles("rear").x < a.x - 1.5, s.angles("rear") - a)
	a = s.angles("rear")
	await move(0, at[0] + Vector3(0, 0.03, 0)); await wait(0.4)
	ok("pushing it up tips it up", s.angles("rear").y > a.y + 1.5, s.angles("rear") - a)
	await twist(0, Vector3(0, deg_to_rad(80), 0), 1.0); await wait(0.3)
	ok("stops at its end", absf(s.angles("rear").x) <= s.limit("rear").x + 0.01, s.angles("rear"))
	ok("glove stays on the mirror", (car.body.global_transform.affine_inverse() * s.glove(0).origin).distance_to(s._glass("rear").origin) < 0.14)
	await wait(0.6)
	ok("a mirror turned away has a reason", not s.useful("rear"), s.why("rear"))
	a = s.angles("rear"); await home(0); await wait(0.6)
	ok("stays when let go", s.angles("rear").distance_to(a) < 0.3, s.angles("rear") - a)
	ok("told: rear", told.has("rear")); ok("told the car why", car.mirrors_bad.has("rear"), car.mirrors_bad)
	ok("car released, waits for a pedal", not car.adjusting and car.enabled and car.hold)
	# Set it well again with small hand moves, the way a learner would.
	await move(0, mirror_at()); st.grip[0] = 1.0; await wait(0.1)
	var n := 0
	while not s.good("rear") and n < 60:
		n += 1
		var o: Vector2 = s.best("rear") - s.angles("rear")
		await move(0, at[0] + Vector3(clampf(o.x, -5, 5), clampf(o.y, -5, 5), 0) * 0.004, 0.1)
		if at[0].distance_to(mirror_at()) > 0.2: st.grip[0] = 0.0; await wait(0.1); await move(0, mirror_at()); st.grip[0] = 1.0; await wait(0.1)
	await home(0); await wait(0.5)
	ok("a hand can set it well", s.good("rear") and car.mirrors_bad.is_empty(), "%d small moves" % n)
	var mine: Vector2 = s.angles("rear")

	# The head moves, the glass does not.
	var dir: Vector3 = s.glass_direction("rear")
	rig.camera.position += Vector3(0.05, 0.03, -0.05); await wait(0.2)
	ok("glass stays when the head moves", s.glass_direction("rear").distance_to(dir) < 1e-4)
	main._act("recentre_now"); await wait(0.2)
	ok("recentring keeps the glass", s.angles("rear") == mine and s.glass_direction("rear").distance_to(dir) < 1e-4)

	# Switch
	var r: Vector2 = s.angles("right"); var l: Vector2 = s.angles("left")
	if s.touch_point("Pad/TouchUp"):
		await press(1, "Pad/TouchUp", 0.4); ok("off: the pad does nothing", s.angles("right") == r and s.angles("left") == l)
		await press(1, "Switch/TouchRight"); ok("finger picks the right mirror", s.side == 1, s.side)
		await press(1, "Pad/TouchUp", 0.6); ok("pad up: right glass up", s.angles("right").y > r.y + 1.0 and absf(s.angles("right").x - r.x) < 0.01, s.angles("right") - r)
		ok("left did not move", s.angles("left") == l); ok("told: right", told.has("right"))
		var up: float = s.angles("right").y
		await press(1, "Pad/TouchDown", 0.6); ok("pad down", s.angles("right").y < up - 1.0)
		var x: float = s.angles("right").x
		await press(1, "Pad/TouchRight", 0.5); ok("pad right", s.angles("right").x > x + 1.0)
		await press(1, "Switch/TouchLeft"); await press(1, "Pad/TouchLeft", 0.5); ok("left mirror, pad left", s.side == -1 and s.angles("left").x < l.x - 1.0, s.angles("left") - l)
		await press(1, "Switch/TouchOff"); ok("off again", s.side == 0)
		ok("motor quiet, car free", not s._hum.playing and not car.adjusting)
		await home(1)
	else: print("skip switch: ART's part is not in this copy")
	s.nudge("right", Vector2(1, 0), 0.0)
	for k in 45: s.nudge("right", Vector2(1, 0), 1.0 / 90.0); await wait(0.01)
	for k in 30: s.nudge("right", Vector2.ZERO, 1.0 / 90.0); await wait(0.01)
	ok("keys move it as well", s.angles("right").x > r.x, s.angles("right") - r)

	# Wheel
	if s.has_column():
		var w0: Vector3 = main.cockpit.pivot.position
		var rim: Vector3 = main.cockpit.pivot.transform * Vector3(-0.185, 0, 0)
		var grip_at: Vector3 = car.body.global_transform.affine_inverse() * s._node("TiltLever/Grip").global_position
		await move(0, grip_at); st.grip[0] = 1.0; await wait(0.15); ok("hand takes the lever", s.held[0] == "lever")
		var rr: Vector3 = main.cockpit.pivot.transform * Vector3(0.185, 0, 0)
		await move(1, rr); st.grip[1] = 1.0; await wait(0.15); ok("other hand holds the wheel to move it", s.held[1] == "wheel" and not rig.grab.held[1])
		await move(1, rr + Vector3(0, 0.02, 0.02)); await wait(0.1)
		var c: Vector3 = s.column()
		ok("wheel came up and closer", c.x > 0.015 and c.y > 0.015, c)
		await home(1); await home(0)
		var node: Node3D = s._node("SteeringWheel")
		ok("hands hold it where it is drawn", main.cockpit.pivot.global_position.distance_to(node.global_position) < 0.0005 and main.cockpit.pivot.position.distance_to(w0) > 0.015)
		rim = main.cockpit.pivot.transform * Vector3(-0.185, 0, 0)
		await move(0, rim); st.grip[0] = 1.0; await wait(0.15); ok("then it steers again", rig.grab.held[0] and s.column() == c)
		await home(0)
	else: print("skip wheel: ART's column is not in this copy")

	# Seat: hand-set glass stays, a seat is remembered for this car.
	var b: Vector2 = s.angles("left")
	rig.move_seat(Vector3(0, 0.02, -0.04)); main.mirrors.adjust(rig.eye()); await wait(0.8)
	ok("seat moved, hand-set glass stays", s.angles("left") == b and rig.seat.z < -0.02, rig.seat)

	# Rolling: nothing can be moved.
	main.retry(); await wait(0.3); car.speed = 5.0; car.enabled = true
	await move(0, mirror_at(), 0.1); st.grip[0] = 1.0; car.speed = 5.0; await wait(0.05)
	ok("not while moving", s.held[0] == "" and not s.allowed(), car.speed_mph)
	await home(0); car.speed = 0.0; main.retry(); await wait(0.3)

	# Everything is kept.
	var all: Array = s.IDS.map(func(id): return s.angles(id)) + [s.column(), rig.seat]
	var now := func() -> Array: return s.IDS.map(func(id): return s.angles(id)) + [s.column(), rig.seat]
	var same := func(x: Array) -> bool:
		for i in 5: if x[i].distance_to(all[i]) > 0.002: return false
		return true
	main.retry(); await wait(0.2); ok("kept after a retry", same.call(now.call()))
	s.dip(true); ok("parking lesson tips the doors only", s.angles("left") == all[0]); var low: Vector3 = s.glass_direction("left"); s.dip(false)
	ok("and gives them back", low.y < s.glass_direction("left").y - 0.05 and same.call(now.call()))
	main.manual.set_on(false); await wait(0.3)
	ok("automatic has its own", s.kind == "automatic" and s.good("left") and s.good("right") and s.good("rear"), s.kind)
	main.manual.set_on(true); await wait(0.3)
	ok("kept after a change of car", s.kind == "celica" and same.call(now.call()), now.call())
	main.queue_free(); await process_frame; await process_frame
	main = load("res://main.tscn").instantiate(); root.add_child(main); await create_timer(1.0).timeout
	rig = main.rig; car = main.car; s = main.setup
	ok("kept after a restart", same.call(now.call()), now.call())
	if OS.get_cmdline_user_args().has("--route"):
		await main.start_level("rio-10"); await wait(1.0)
		ok("kept in a mock test", main.is_test() and same.call(now.call()), now.call())
		main.retry(); await wait(0.3); ok("and when it starts again", same.call(now.call()))
	DirAccess.remove_absolute("user://setup-test.json")
	print("SETUP %s  %d ok, %d failed" % ["PASS" if bad == 0 else "FAIL", good, bad]); quit(bad)
