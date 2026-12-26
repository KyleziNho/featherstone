extends SceneTree
## The session with keys only, on a flat screen. Leave out --manual for the automatic; add --simvr for thumbsticks only.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://setup/test/keys.gd -- --flat --manual --mute --nosave
var main; var s; var bad := 0; var good := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if c: good += 1
	else: bad += 1
func wait(secs: float) -> void:
	for k in maxi(1, roundi(secs * 90.0)):
		main.rig.sim_state = st
		await process_frame
func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)
func push(way: Vector2, on: bool) -> void:
	if main.rig.origin: st.stick[0] = way if on else Vector2.ZERO
	else: key(KEY_LEFT if way.x < 0 else KEY_RIGHT if way.x > 0 else KEY_UP if way.y > 0 else KEY_DOWN, on)
func go() -> void:
	await create_timer(3.0).timeout
	s = main.setup
	main._chosen("fit:start"); await wait(2.0)
	var steps := []
	while s.session and steps.size() < 9:
		var x: String = s.session.step()
		steps.append(x)
		if x == "seat":
			var z: float = main.rig.seat.x + main.rig.seat.y
			push(Vector2(0, 1), true); await wait(0.3); push(Vector2(0, 1), false); await wait(0.1)
			ok("seat moves", main.rig.seat.y > z + 0.01, main.rig.seat)
		elif x == "wheel":
			push(Vector2(0, 1), true); await wait(0.4); push(Vector2(0, 1), false); await wait(0.1); ok("wheel moves", s.column().x > 0.005, s.column())
		elif x in s.IDS:
			ok(x + " starts out of place", not s.good(x), s.advice(x))
			var n := 0
			while not s.good(x) and n < 40:
				n += 1
				var a: String = s.advice(x)
				var way := Vector2(0, 1) if a.begins_with("Up") or "up" in a else Vector2(0, -1) if a.begins_with("Down") or "down" in a else Vector2(-1, 0) if a.ends_with("left") else Vector2(1, 0)
				push(way, true)
				for t in 60:
					if s.advice(x) != a: break
					await wait(0.05)
				push(way, false); await wait(0.15)
			await wait(0.5); ok(x + " set by keys, following the hints", s.good(x), "%d presses" % n)
		if main.rig.origin: main._chosen("fit:next")
		else: key(KEY_ENTER, true); await wait(0.05); key(KEY_ENTER, false)
		await wait(0.5)
	ok("all steps", steps == (["wheel", "rear", "left", "right"] if s.kind == "celica" and not main.rig.origin else ["seat", "wheel", "stick", "rear", "left", "right"] if s.kind == "celica" else ["seat", "rear", "left", "right"] if main.rig.origin else ["rear", "left", "right"]), steps)
	await wait(1.0)
	ok("finished", s.session == null and main.state == main.State.RESULT and main.car.mirrors_bad.is_empty(), [s.session, main.state, main.car.mirrors_bad])
	print("KEYS %s  %d ok, %d failed" % ["PASS" if bad == 0 else "FAIL", good, bad]); quit(bad)
