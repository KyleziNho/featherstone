extends SceneTree
## The manual car in the real game, worked by made-up hands: lever, pedals, handbrake, the left controller
## dropping out, keys, and switching back to the automatic.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/manual.gd -- --simvr --manual --mute --nosave [--only=word]
var main; var rig; var car; var cockpit; var gb; var bad := 0; var n_ok := 0
var st := {}
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # hands in the car's space
var arg := {}
var said := []; var faults := []
const OUT := [Vector3(0.05, 0.86, 0.10), Vector3(0.70, 0.78, -0.05)]     # near nothing
const KNOB := Vector3(0, 0.24, 0)
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if c: n_ok += 1
	else: bad += 1

func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)):
		rig.sim_state = st
		for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(FIST, at[i])
		var was: String = main.caption.text
		await process_frame
		if main.caption.text != was and main.caption.text != "": said.append(main.caption.text)

func until(f: Callable, secs := 6.0) -> bool:
	for k in roundi(secs * 30.0):
		if f.call(): return true
		await wait(0.034)
	return f.call()

func move(i: int, to: Vector3, secs := 0.25) -> void:
	var a := at[i]
	var n := maxi(1, roundi(secs * 90.0))
	for k in n: at[i] = a.lerp(to, (k + 1.0) / n); await wait(0.01)

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func tap(k: Key) -> void:
	key(k, true); await wait(0.05); key(k, false); await wait(0.05)

func rim(deg: float) -> Vector3:
	return cockpit.pivot.transform * Vector3(sin(deg_to_rad(deg)) * 0.185, cos(deg_to_rad(deg)) * 0.185, 0.0)
## A place in the gear gate, in the car's space.
func gate(p: Vector3) -> Vector3: return car.body.global_transform.affine_inverse() * (gb._root.global_transform * (KNOB + p))
func slot(g: int) -> Vector3:
	var s: Vector2 = gb.lever.slot(g)
	return Vector3(s.x, 0, s.y)
func took(what: String) -> bool: return said.any(func(x): return what in x)

## Take the lever, go through the gate as a hand does, let go, move away.
func change(to: int, lift := 0.0, slant := 0.0) -> void:
	st.grip[0] = 0.0; await wait(0.03)
	var from := slot(gb.gear)
	var off := Vector3(0.012, 0.015, 0.01)
	await move(0, gate(from + off)); st.grip[0] = 1.0; await wait(0.06)
	var t := slot(to)
	var up := Vector3(0, lift, 0)
	if from.z != 0.0: await move(0, gate(Vector3(from.x, 0, 0) + off + up), 0.12)
	elif lift > 0.0: await move(0, gate(from + off + up), 0.12)
	await move(0, gate(Vector3(t.x, 0, 0) + off + up), 0.15)
	await move(0, gate(t * Vector3(1, 0, 1.15) + off + up + Vector3(slant, 0, 0)), 0.15)
	st.grip[0] = 0.0; await wait(0.05)
	await move(0, OUT[0], 0.15)

func rest() -> void:
	st = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	at = [OUT[0], OUT[1]]

func begin() -> void:
	rest(); main.retry()
	if main.coach: main.coach.set_physics_process(false)
	car.enabled = true
	await wait(0.6); said.clear()

func level(id: String, extra := {}) -> void:
	main.start_level(id, extra)
	while main._starting or main.state != 1: await process_frame


func go() -> void:
	await create_timer(1.0).timeout
	if main == null or not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	rig = main.rig; car = main.car; cockpit = main.cockpit
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	rest(); await wait(0.2)
	gb = car.gearbox
	ok("--manual: starts with the gear lever", gb is ManualGearbox and gb.settings.help == "gears")
	if gb == null: quit(1); return
	await level("learn")
	for t in ["one_lever", "drive", "wheel_or_lever", "handbrake", "reverse", "prompts", "drop_out", "never_on", "unmarked", "pauses", "keys", "switch", "lesson", "first_time", "struggles", "levels"]:
		if arg.has("only") and not arg.only in t: continue
		print("-- ", t); await call(t)
	print("BAD ", bad, " of ", bad + n_ok); quit(mini(bad, 100))


func one_lever() -> void:
	await begin()
	var old: Node3D = cockpit.art.model.get_node_or_null("Selector") if cockpit.art else null
	ok("one lever: the automatic's is hidden and out of reach", (old == null or not old.is_visible_in_tree()) and cockpit.selector == null and gb._stick.is_visible_in_tree())
	ok("it is the Celica, with its own lever", cockpit.art == null or cockpit.art.manual and gb.model == null)
	seated()
	ok("starts in neutral, handbrake on, engine running, still", gb.gear == 0 and gb.handbrake and gb.running and car.speed == 0.0)
	await move(0, gate(Vector3(0.02, 0.02, 0.02))); await wait(0.1)
	ok("a hand near the stick lights it", gb.lit)
	st.grip[0] = 1.0; await wait(0.3)
	ok("squeeze: the hand has the stick, not the wheel", gb.holds(0) and not rig.grab.held[0] and rig.controls.held[0] == "")
	var g: Vector3 = rig.gloves[0].global_position
	ok("the glove sits on the knob", g.distance_to(gb._stick.global_transform * Vector3(0, 0.24, 0)) < 0.03, g.distance_to(gb._stick.global_transform * Vector3(0, 0.24, 0)))
	st.grip[0] = 0.0; await wait(0.1)
	ok("open hand lets go", not gb.holds(0))


## Eyes at this car's own eye point, and everything the hands need within an arm of it.
func seated() -> void:
	if cockpit.art == null: return
	var e: Vector3 = rig.origin.transform * rig.camera.position
	var own: Vector3 = cockpit.art.eye().origin
	ok("eyes at this car's eye point", absf(e.y - own.y - rig.seat.y) < 0.002 and absf(e.x - own.x) < 0.02, [e, own])
	var reach := {"wheel": cockpit.pivot.position, "stalk": cockpit.stalk_point(0.9), "left hand rest": rig.presence.REST[0] + rig.low}
	if gb:
		for g in [-1, 1, 5]: reach["gear %d" % g] = gate(slot(g))
		reach["handbrake"] = car.body.global_transform.affine_inverse() * gb._brake_node.get_node("GripHandbrake").global_position
	var shoulder := e + Vector3(-0.17, -0.22, 0.12)
	var far := {}
	for k in reach: far[k] = snappedf(shoulder.distance_to(reach[k]), 0.01)
	ok("all within reach of the left shoulder", far.values().max() < 0.65, far)
	var ahead: Vector3 = cockpit.pivot.position - e
	ok("wheel where it is in the automatic", ahead.distance_to(Vector3(0.01, -0.30, -0.455)) < 0.03, ahead)
	ok("card in front of the eyes", (main.panel.position - e).distance_to((main.PANEL_AT - VRRig.EYE) * main.PANEL_NEAR) < 0.002)
	for id in ["left", "rear", "right"]:
		main.mirrors.aim(id)
		var back: Vector3 = car.body.global_basis.inverse() * -main.mirrors.camera_of(id).global_basis.z
		ok("mirror %s is this car's and looks back" % id, back.z > 0.8 and main.mirrors.glass[id] == cockpit.art.mirror_glass(main.mirrors.ART_NAMES[id]), back)


## The same hand movement on the wheel: quarter turn right, back past the middle, and a small one. Angle and steer each time.
func steering() -> Array:
	await begin()
	car.enabled = false
	at = [rim(-60), rim(60)]; await wait(0.1); st.grip = [1.0, 1.0]; await wait(0.1)
	var out := []
	var now := 0.0
	for to in [8.0, 90.0, -45.0, 0.0]:
		for k in 45:
			var a := lerpf(now, to, (k + 1) / 45.0)
			at = [rim(-60 + a), rim(60 + a)]; await wait(0.01)
		now = to
		await wait(0.2); out.append_array([rig.grab.angle, car.steer])
	st.grip = [0.0, 0.0]; car.enabled = true; await wait(0.1)
	return out


func drive() -> void:
	await begin()
	st.trigger[0] = 0.6; await change(1); ok("hand: 1st", gb.gear == 1, gb.gear)
	rig._pressed("by_button", 1); await wait(0.1); ok("Circle: handbrake off", not gb.handbrake and main.caption.text == "Handbrake off", main.caption.text)
	st.trigger[0] = 0.0; await wait(0.3); ok("flat road, no pedals: walks along at idle at most", car.speed_mph < 5.0, car.speed_mph)
	await move(1, rim(60)); st.grip[1] = 1.0; st.trigger[1] = 0.45; await wait(1.8)
	ok("R2 pulls away", car.speed_mph > 6.0, car.speed_mph)
	car._yaw = 0.0
	for g in [2, 3]:
		st.trigger[1] = 0.1; await change(g); ok("hand: up to %d" % g, gb.gear == g, gb.gear); st.trigger[1] = 0.6; await wait(0.8)
	ok("still on the wheel with the right hand", rig.grab.held[1])
	ok("dash shows the gear", cockpit.art == null or cockpit.art._gear.text == str(gb.gear), gb.gear_text())
	st.trigger[1] = 0.0; st.trigger[0] = 0.3; await wait(0.6); await change(2); ok("hand: down to 2", gb.gear == 2, gb.gear)
	st.trigger[0] = 0.8; await wait(2.5)
	ok("L2 stops it, engine still running", car.speed == 0.0 and gb.running, car.speed_mph)
	# all the way up and a block change down, at speed on a straight run
	await begin(); gb.lever.send(1); await wait(0.5); gb.handbrake = false; st.trigger[1] = 0.8
	for g in [2, 3, 4, 5]:
		await wait(1.2); st.trigger[1] = 0.2
		car.speed = [0, 0, 6.0, 10.0, 14.0, 18.0][g]; car._yaw = 0.0; car.global_position = Vector3(-1.85, 0, 40)
		await change(g); ok("at speed: %d" % g, gb.gear == g, gb.gear); st.trigger[1] = 0.6
	car.speed = 9.0; car.global_position = Vector3(-1.85, 0, 40); await change(2); ok("block change 5 to 2", gb.gear == 2 and gb.running, gb.gear)
	car.speed = 9.0; await change(1); ok("2 to 1 at 20 mph: goes in or is refused, never reverse", gb.gear in [0, 1], gb.gear)


func wheel_or_lever() -> void:
	await begin()
	var wrong := []
	for d in [-120, -105, -90, -75, -60, -45]:
		at[0] = OUT[0]; await wait(0.05); at[0] = rim(d); await wait(0.05); st.grip[0] = 1.0; await wait(0.05)
		if not rig.grab.held[0]: wrong.append(d)
		st.grip[0] = 0.0; await wait(0.05)
	ok("a hand on the rim always gets the wheel", wrong.is_empty(), wrong)
	at[0] = rim(-90); await wait(0.05); st.grip[0] = 1.0; await wait(0.1)
	await move(0, gate(Vector3.ZERO)); ok("squeezed on the wheel, it never jumps to the lever", rig.grab.held[0] and not gb.holds(0))
	st.grip[0] = 0.0; await wait(0.1); st.grip[0] = 1.0; await wait(0.1); ok("open and squeeze there: now the lever", gb.holds(0) and not rig.grab.held[0])
	st.grip[0] = 0.0; await wait(0.05)
	at[0] = cockpit.stalk_point(0.9) - cockpit.pivot.basis.z * 0.015; await wait(0.1); st.grip[0] = 1.0; await wait(0.1)
	ok("the stalk is still the stalk", rig.controls.held[0] == "stalk" and not gb.holds(0), rig.controls.held)


func handbrake() -> void:
	await begin()
	rig._pressed("by_button", 1); await wait(0.1); ok("Circle off", not gb.handbrake)
	rig._pressed("by_button", 1); await wait(0.1); ok("Circle on", gb.handbrake)
	var g: Node3D = gb._brake_node.get_node("GripHandbrake")
	at[0] = car.body.global_transform.affine_inverse() * g.global_position; await wait(0.1); st.grip[0] = 1.0; await wait(0.1)
	ok("hand takes the handbrake", gb._hb_hold and gb.holds(0) and not gb.lever.held)
	await move(0, at[0] - Vector3(0, 0.05, 0)); ok("lower it: off", not gb.handbrake)
	await move(0, at[0] + Vector3(0, 0.06, 0)); ok("lift it: on", gb.handbrake)
	st.grip[0] = 0.0; await wait(0.1); ok("let go: stays on", gb.handbrake and not gb.holds(0))


func reverse() -> void:
	await begin()
	var wrong := []
	for up in [-0.03, 0.0, 0.03, 0.08]:
		for slant in [-0.03, 0.0, 0.02]:
			gb.lever.reset(0); await wait(0.1); await change(1, up, slant)
			if gb.gear != 1: wrong.append([up, slant, gb.gear])
	ok("1st by a rising, sinking or slanting hand: always 1st", wrong.is_empty(), wrong)
	ok("reverse is right and back, and the words say so", gb.lever.slot(-1).x > 0.0 and gb.lever.slot(-1).y > 0.0 and gb.reverse_words() == "Push right, then back: R", gb.reverse_words())
	if cockpit.art:
		var gates: Dictionary = cockpit.art.GATE
		ok("the knob shows this gate", gates.size() == gb.lever.top_gear + 2 and range(-1, gb.lever.top_gear + 1).all(func(g): return gates["R" if g < 0 else "N" if g == 0 else str(g)].distance_to(gb.lever.slot(g)) < 0.001), gates)
	gb.lever.reset(0); await wait(0.1); await change(-1); ok("stopped: right and back is reverse", gb.gear == -1 and car.reverse, gb.gear)
	rig._pressed("by_button", 1); st.trigger[1] = 0.3; await wait(1.5); ok("R2 goes backwards", car.speed < -0.5, car.speed)
	st.trigger = [0.8, 0.0]; await wait(1.5); ok("L2 stops it", car.speed == 0.0)
	# rolling forwards: reverse is refused
	await begin(); gb.lever.send(1); await wait(0.4); gb.handbrake = false; st.trigger[1] = 0.5; await wait(2.0); await change(-1)
	ok("moving forwards: reverse refused", gb.gear != -1 and car.speed > 0.0, [gb.gear, said])
	await begin(); gb.lever.send(5); await wait(0.6); await move(0, gate(slot(5))); st.grip[0] = 1.0; await wait(0.06)
	await move(0, gate(slot(5) * Vector3(1, 0, -1.2)), 0.15); st.grip[0] = 0.0; await wait(0.1); ok("straight back out of 5th is never reverse", gb.gear != -1, gb.gear)


func prompts() -> void:
	await begin()
	st.trigger[1] = 0.4; await wait(1.0); ok("go in neutral: asks for 1st", took("Lever to 1st"), said)
	await wait(4.0); ok("held on: the lever goes over by itself", gb.gear == 1, gb.gear)
	await wait(1.0); ok("then asks for the handbrake", took("Handbrake off: press Circle"), said)
	await until(func(): return not gb.handbrake, 6.0); await wait(1.5); ok("never stuck", not gb.handbrake and car.speed_mph > 3.0, car.speed_mph)


func drop_out() -> void:
	await begin(); gb.lever.send(1); await wait(0.5); gb.handbrake = false; await move(1, rim(60)); st.grip[1] = 1.0
	st.trigger[1] = 0.5; await wait(1.5); gb.lever.send(2); await wait(0.6)
	# braking when it vanishes: nothing arrives from it at all, as in the learner's log
	st.trigger = [0.5, 0.0]; await wait(0.3); var v: float = car.speed
	st.tracked[0] = false; st.trigger[0] = 0.0; st.grip[0] = 0.0
	await wait(0.8); ok("lost while braking: it goes on braking", car.speed < v - 0.8, [v, car.speed])
	await wait(1.5); ok("says so within two seconds", took("Left controller lost") or took("Right stick back"), said)
	ok("and the right glove says what to use", "Stick back  Brake" in rig.hints.text(1), rig.hints.text(1))
	st.trigger[1] = 0.5; await wait(1.5); ok("R2 lets the kept brake go", car.speed_mph > 3.0, car.speed_mph)
	var g: int = gb.gear
	var ind: int = car.input.indicator
	rig._pressed("ax_button", 1); await wait(0.4); ok("Cross: next gear, and no signal", gb.gear == g + 1 and car.input.indicator == ind, [g, gb.gear])
	st.trigger[1] = 0.0; st.stick[1] = Vector2(0.05, 0.6); await wait(0.6); ok("right stick up is go, never a gear", gb.gear == g + 1 and car.throttle > 0.2, [gb.gear, car.throttle])
	st.stick[1] = Vector2(0.8, 0.6); await wait(0.4); st.stick[1] = Vector2.ZERO; await wait(0.1)
	ok("steering with a sloppy thumb changes nothing", gb.gear == g + 1, gb.gear)
	rig._pressed("primary_click", 1); await wait(0.5); ok("click: lower gear", gb.gear == g, gb.gear)
	st.trigger[1] = 0.0; st.stick[1] = Vector2(0, -0.9); await wait(3.5); ok("right stick back: stops", car.speed == 0.0, car.speed_mph)
	st.stick[1] = Vector2.ZERO
	st.tracked[0] = true; await wait(0.6); ok("back again: words gone, L2 brakes", rig.hints.always[1] == "" and took("Left controller back"))
	st.trigger[0] = 0.7; await wait(0.2); ok("L2 is the brake again", car.brake > 0.5); st.trigger[0] = 0.0
	st.stick[1] = Vector2(0, 0.95); g = gb.gear; await wait(0.4); ok("with the left one there, the thumbstick changes no gear", gb.gear == g); st.stick[1] = Vector2.ZERO
	# lost with the hand on the lever, half way
	await begin(); await move(0, gate(Vector3.ZERO)); st.grip[0] = 1.0; await wait(0.1); await move(0, gate(Vector3(-0.042, 0, -0.01)))
	st.tracked[0] = false; st.grip[0] = 0.0; await wait(1.5); ok("lost half way: the lever is let go, in neutral", not gb.holds(0) and gb.gear == 0)


func never_on() -> void:
	await begin(); st.tracked[0] = false
	rig.presence._gone[0] = 60.0; rig.presence.ever[0] = false; await wait(0.2); rig.spare._silent[0] = 1e6; rig.spare._life[0] = 1e6; await wait(2.0)
	st.trigger[1] = 0.6; await wait(1.0); ok("left one never on: does not move off before a brake is known", car.speed_mph < 0.5, car.speed_mph)
	st.trigger[1] = 0.0; st.stick[1] = Vector2(0, -0.9); await wait(0.5); st.stick[1] = Vector2.ZERO; await wait(0.2)
	rig._pressed("ax_button", 1); await wait(0.4); ok("Cross: 1st", gb.gear == 1, gb.gear)
	rig._pressed("by_button", 1); st.trigger[1] = 0.6; await wait(2.0); ok("drives with the right hand alone", car.speed_mph > 6.0, car.speed_mph)
	st.trigger[1] = 0.0; st.stick[1] = Vector2(0, -0.9); await wait(3.0); st.stick[1] = Vector2.ZERO; ok("and stops", car.speed == 0.0)
	await wait(0.2); rig._pressed("primary_click", 1); await wait(0.4); rig._pressed("primary_click", 1); await wait(0.5); ok("click twice from 1st: reverse", gb.gear == -1, gb.gear)


## What a lost controller caused is not a fault. Danger still is, and so is anything the hands have no part in.
func unmarked() -> void:
	var coach: Node = load("res://coach/coach.gd").new()
	var led: RefCounted = coach.Ledger.new()
	coach.free()
	var lost_: LostController = main.get_children().filter(func(n): return n is LostController)[0]
	var now := {"t": 1.0, "s": 0.0, "x": 0.0, "y": 0.0, "place": ""}
	var kind := func(h: String) -> String: return led.heads[h].kinds.keys()[0]
	for f in [["progress_hesitation", "driving", "j1"], ["signals_timed", "serious", "g1"], ["progress_speed", "dangerous", "p1"], ["speed", "driving", "v1"]]:
		led.report(f[0], kind.call(f[0]), f[1], f[2], f[2], now)
	var left := func() -> Array: return led._wait.map(func(w): return w.heading + w.event)
	lost_.look(led, false); ok("controllers on: all four faults stay", led._wait.size() == 4, left.call())
	lost_.look(led, true); ok("one off: holding up traffic and signals are not marked", left.call() == ["progress_speedp1", "speedv1"], left.call())
	ok("they are 'could not tell' in the report", led.unsure.has("progress_hesitation") and led.unsure.has("signals_timed"))
	led.report("progress_hesitation", kind.call("progress_hesitation"), "driving", "j1", "j1", now); lost_.look(led, false)
	ok("the same wait, still going on afterwards, is not marked either", not "progress_hesitationj1" in left.call(), left.call())
	led.report("progress_hesitation", kind.call("progress_hesitation"), "driving", "j2", "j2", now); lost_.look(led, false)
	ok("the next one is", "progress_hesitationj2" in left.call(), left.call())
	lost_.excused.clear(); lost_._left = 0.0
	# In a real marked drive, through the examiner's own clock: the same wait with both on, then with the left one off.
	rest(); await level("rio-10", {"from_s": 4350.0, "seed": 3}); gb = car.gearbox
	await wait(LostController.GRACE + 1.0); ok("both on for a while: marking as usual", lost_._left == 0.0, lost_._left)
	for off in [false, true]:
		st.tracked[0] = not off; await wait(1.0)
		var ex = main.coach; var id := "test-%s" % off
		ex.ledger.report("progress_hesitation", kind.call("progress_hesitation"), "driving", id, id, {"t": ex.detectors.t, "s": 4350.0, "x": 0.0, "y": 0.0, "place": ""})
		await wait(ex.ledger.th.settle + 1.5)
		var hit: bool = ex.ledger.faults.any(func(f): return f.event == id)
		ok("real drive, left one %s: %s" % ["off" if off else "on", "not marked" if off else "marked"], hit != off, ex.ledger.faults.map(func(f): return f.heading))
	rest(); lost_.excused.clear(); await level("learn"); gb = car.gearbox


func pauses() -> void:
	await begin(); gb.lever.send(1); await wait(0.5); gb.handbrake = false; await wait(0.2)
	main._pause(); await wait(0.3); main._resume(); await wait(1.0)
	ok("after a pause it stands still in gear until a pedal", car.speed_mph < 0.1 and gb.gear == 1, car.speed_mph)
	st.trigger[1] = 0.4; await wait(1.5); ok("then goes", car.speed_mph > 3.0, car.speed_mph)


func keys() -> void:
	await begin(); st.tracked = [false, false]
	await tap(KEY_PERIOD); await wait(0.4); ok("full stop: 1st", gb.gear == 1)
	await tap(KEY_J); ok("J: handbrake", not gb.handbrake); key(KEY_W, true); await wait(2.0); key(KEY_W, false); ok("W goes", car.speed_mph > 4.0, car.speed_mph)
	await tap(KEY_PERIOD); await wait(0.4); ok("full stop: 2nd", gb.gear == 2); key(KEY_S, true); await wait(3.0); ok("S stops", car.speed == 0.0)
	await tap(KEY_R); await wait(0.5); ok("R: reverse", gb.gear == -1); key(KEY_S, false)


func doing() -> String: return str(main.cockpit.screen.lesson.get("do", ""))


## The Moving off lesson, once, with hands.
func lesson() -> void:
	main._menu(); main._chosen("gears"); await wait(0.1)
	ok("menu: four cards at most, set up, drill, Moving off", main.panel.cards.size() <= 4 and main.panel.cards.slice(0, 3).map(func(c): return c.id) == ["go:gears-place", "go:gears-drill", "go:gears-move"], main.panel.cards.map(func(c): return c.id))
	main._chosen("gears:1"); ok("second page", main.panel.cards.size() <= 4 and main.panel.cards[0].id == "go:gears-hill")
	main._chosen("gears:3"); ok("last page ends in Menu", main.panel.cards.size() <= 4 and main.panel.cards[-1].id == "menu")
	rest(); said.clear()
	await level("gears-move"); gb = car.gearbox; await wait(0.3)
	ok("lesson: on the dash and as a caption", doing() == "Lever into 1st" and main.caption.text == "Lever into 1st", [doing(), main.caption.text])
	await change(1); ok("then look round", doing().begins_with("Look all round"), doing())
	await until(func(): return doing().begins_with("Handbrake off"), 4.0); ok("then the handbrake", doing().begins_with("Handbrake off"), doing())
	await move(1, rim(60)); st.grip[1] = 1.0
	st.trigger[1] = 0.4; await wait(0.2); rig._pressed("by_button", 1)
	await until(func(): return doing().begins_with("Mirrors"), 5.0); st.trigger = [0.4, 0.0]
	await until(func(): return doing().begins_with("Handbrake on"), 6.0); ok("stopped", car.speed_mph < 0.2 and doing().begins_with("Handbrake on"), doing())
	rig._pressed("by_button", 1); st.trigger[0] = 0.0; await change(0); await wait(0.2)
	ok("first of three done, clean", main.coach.turn == 1 and main.coach.clean_turns == 1, [main.coach.turn, main.coach.tips])


## The first start in the manual: the stick, the drill, moving off. Each message once. No page over four cards.
func first_time() -> void:
	main._menu(); main.settings.told = []; gb.settings.erase("clean")
	var ids := func() -> Array: return main.panel.cards.map(func(c): return c.id)
	main.manual.welcome(); ok("first card: set up the stick, lit, and moves are saved on this PC only", ids.call()[0] == "go:gears-place" and main.panel.index == 0 and "record" in main.settings.told)
	var over := func(id: String) -> void:
		main.level = {"id": "gears-" + id}; main.manual.lesson_done({"lesson": id, "good": "x", "fix": "y"})
	over.call("place"); ok("then the drill", ids.call()[0] == "go:gears-drill" and ids.call().size() <= 4 and "reverse" in main.settings.told, ids.call())
	over.call("drill"); ok("then Moving off", ids.call()[0] == "go:gears-move" and ids.call().size() <= 4, ids.call())
	main._menu(); main.manual.welcome(); ok("next start: Moving off", ids.call()[0] == "go:gears-move", ids.call())
	var told: int = main.settings.told.size(); main.manual.welcome(); main.manual.welcome(); ok("messages come once", main.settings.told.size() == told, main.settings.told)
	ok("no choice about a button that is not needed", main.manual._rows().all(func(o): return o.id != "hold"))
	main._chosen("stick"); ok("Hands: squeeze", not main.settings.rest and not rig.controls.rest)
	for p in ["car_page", "gear_page", "clutch_page", "lever:", "lever:page1"]:
		main._chosen(p); ok("page %s: four cards at most" % p, ids.call().size() <= 4 and main.panel.visible, ids.call())
	main._chosen("lever:page0"); main._chosen("lever:hold"); ok("press once can be chosen", gb.settings.hold == "press" and gb.lever.toggle); main._chosen("lever:hold")
	# press-once grip and the controller goes: the right hand can still change gear
	await level("learn"); if main.coach: main.coach.set_physics_process(false)
	await begin(); gb.choose("hold"); await move(0, gate(Vector3.ZERO)); st.grip[0] = 1.0; await wait(0.1); st.grip[0] = 0.0; await wait(0.3)
	ok("pressed once: holds", gb.lever.held and not rig.gloves[0].visible)
	st.tracked[0] = false; await wait(LostController.GRACE + 1.0); rig._pressed("ax_button", 1); await wait(0.5); ok("lost while held: Cross still changes gear", gb.gear == 1, gb.gear)
	rest(); gb.choose("hold"); await wait(0.3); ok("one hand again after letting go", rig.gloves[0].visible)
	main._chosen("stick"); ok("Hands: rest again", main.settings.rest and rig.controls.rest); main.start_level("learn"); while main._starting or main.state != 1: await process_frame


## Flat out up a hill in too high a gear: it slows, sounds heavy, and says so once, but never in a marked test.
func struggles() -> void:
	for tips in [true, false]:
		await begin(); gb.tips = tips
		gb.lever.send(3); await wait(0.6); gb.handbrake = false; car.speed = 11.0; st.trigger[1] = 1.0
		var v0: float = car.speed; said.clear(); var top := 0.0; var loud := -80.0
		for k in 270:
			car.speed = maxf(car.speed - 2.4 / 90.0, 5.0); car.global_position = Vector3(-1.85, 0, 40); car._yaw = 0.0      # a steep hill's pull
			await wait(0.01); top = maxf(top, gb.labour); loud = maxf(loud, main.audio._strain.volume_db)
		ok("steep hill in 3rd: slows and labours", car.speed < v0 and top > 0.9, [v0, car.speed, top])
		ok("practice: says Change down, once" if tips else "marked test: says nothing", said.count("Change down") == (1 if tips else 0), said)
		ok("and it can be heard", loud > -15.0, loud)
	await begin(); gb.tips = true; gb.lever.send(1); await wait(0.5); gb.handbrake = false; st.trigger[1] = 1.0; said.clear(); await wait(3.0)
	ok("pulling away hard in 1st is not labouring", gb.labour == 0.0 and not took("Change down"), [gb.labour, car.speed_mph])
	rest(); await wait(0.5)


## The two levels with the clutch on L2: the check before driving, a drive, and the left controller going.
func levels() -> void:
	for id in ["helped", "real"]:
		await level("learn"); if main.coach: main.coach.set_physics_process(false)
		gb.settings.help = "gears"; gb.apply(); gb._map = "l2_brake"; await begin()
		gb.settings.help = id; gb.apply(); await wait(0.5)
		ok(id + ": stands still and says L2 is the clutch", gb.checking() and took("L2 is the CLUTCH now"), said)
		st.trigger[1] = 0.5; await wait(0.3); st.trigger[1] = 0.0; await wait(0.2); ok("  go does nothing yet", car.speed == 0.0 and gb.checking())
		st.trigger[0] = 1.0; await wait(0.2); st.trigger[0] = 0.0; await wait(0.2)
		st.stick[1] = Vector2(0, -1); await wait(0.2); st.stick[1] = Vector2.ZERO; await wait(0.2)
		st.trigger[1] = 1.0; await wait(0.2); st.trigger[1] = 0.0; await wait(0.2)
		ok("  each pressed once: ready", not gb.checking() and gb._map == "left_foot")
		await change(1); ok("  clutch up: 1st does not go in", gb.gear != 1, gb.gear)
		gb.lever.reset(0); st.trigger[0] = 1.0; await wait(0.2); await change(1); ok("  clutch down: it does", gb.gear == 1, gb.gear)
		rig._pressed("by_button", 1); st.trigger[1] = 0.35
		await foot(0.0, 2.6); await wait(1.0); ok("  off the bite and away", car.speed_mph > 5.0 and gb.running, [car.speed_mph, gb.running])
		st.trigger[1] = 0.0; await foot(1.0, 0.15); await change(2); await foot(0.0, 0.8); ok("  2nd", gb.gear == 2 and gb.running)
		# the left controller goes, nothing arrives
		st.tracked[0] = false; st.trigger[0] = 0.0; st.trigger[1] = 0.3; await wait(1.0)
		ok("  lost: the examiner is told nothing about gears", gb.coach_frame().is_empty())
		await wait(2.0); ok("  still running, the clutch works itself", gb.running and gb.drive.help == 0 and car.speed_mph > 3.0, [gb.running, car.speed_mph])
		st.trigger[1] = 0.0; st.stick[1] = Vector2(0, -0.95); await wait(3.5); ok("  right stick back stops it, no stall", car.speed == 0.0 and gb.running, car.speed_mph)
		st.stick[1] = Vector2.ZERO; st.tracked[0] = true; await wait(0.8); ok("  back: shows the controls again before driving", gb.checking() and gb.drive.help == ["gears", "helped", "real"].find(id), gb.check_text())
		st.trigger[0] = 1.0; await wait(0.2); st.trigger[0] = 0.0; await wait(0.2); st.stick[1] = Vector2(0, -1); await wait(0.2); st.stick[1] = Vector2.ZERO; await wait(0.2)
		st.trigger[1] = 1.0; await wait(0.2); st.trigger[1] = 0.0; await wait(3.2); ok("  and the marking goes on", not gb.checking() and not gb.coach_frame().is_empty())
		# stall and start again
		st.trigger[0] = 1.0; await wait(0.2); await change(1); if gb.handbrake: rig._pressed("by_button", 1)
		st.trigger[0] = 0.0; await wait(1.2); ok("  clutch let go with no gas: stalls", not gb.running)
		st.trigger[0] = 1.0; await wait(0.2)
		if id == "real": rig._pressed("primary_click", 1)
		await wait(1.0); ok("  clutch down%s: runs again" % ("" if id == "helped" else ", right stick click"), gb.running)
		rest(); await wait(0.1)
	gb.settings.help = "gears"; gb.apply(); gb._map = "l2_brake"


## The clutch foot to a place, taking so long.
func foot(to: float, secs: float) -> void:
	var a: float = st.trigger[0]
	var n := maxi(1, roundi(secs * 90.0))
	for k in n: st.trigger[0] = lerpf(a, to, (k + 1.0) / n); await wait(0.01)


func switch() -> void:
	var celica: Array = await steering()
	await begin()
	main.manual.set_on(false); gb = null; await wait(0.2)
	var auto: Array = await steering()
	var apart := 0.0
	for k in auto.size(): apart = maxf(apart, absf(auto[k] - celica[k]))
	ok("steering by hand is the same in both cars", apart < 0.05 and absf(auto[2]) > 60.0, [apart, celica, auto])
	ok("automatic again: its lever is back", car.gearbox == null and cockpit.selector != null and cockpit.selector.is_visible_in_tree())
	seated()
	await begin(); st.trigger[1] = 0.4; await wait(2.0); ok("and it drives as before", car.gear == "D" and car.speed_mph > 4.0, car.speed_mph)
	rig._pressed("by_button", 1); ok("Circle is reverse again, refused on the move", car.gear == "D")
	st.trigger[1] = 0.0; main.manual.set_on(true); gb = car.gearbox; await begin()
	ok("manual again", gb != null and cockpit.selector == null and gb.gear == 0); await change(1); ok("and its lever works", gb.gear == 1, gb.gear)
