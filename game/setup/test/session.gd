extends SceneTree
## The whole "Get comfortable" session with made-up hands: every step done by hand, as a learner would, and timed.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://setup/test/session.gd -- --simvr --manual --mute --nosave --offer
var main; var rig; var car; var s; var bad := 0; var good := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
var at: Array[Vector3] = [Vector3(0.05, 0.86, 0.15), Vector3(0.62, 0.80, 0.10)]
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
var turn: Array[Basis] = [FIST, FIST]
const OUT := [Vector3(0.05, 0.86, 0.15), Vector3(0.62, 0.80, 0.10)]
var told := []

func _initialize() -> void:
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


func ids() -> Array: return main.panel.cards.map(func(c): return c.id)
func title() -> String:
	for c in main.panel.cards[0].back.get_children(): if c is Label3D: return c.text
	return ""

## A fingertip through a card.
func poke(i: int, id: String) -> void:
	var c: Dictionary = main.panel.cards[ids().find(id)]
	for off in [0.05, 0.03, -0.004, 0.05]:
		if not main.panel.visible or not ids().has(id): return
		for k in 3:
			var want: Vector3 = main.panel.transform.origin + main.panel.basis * Vector3(c.rect.get_center().x, c.rect.get_center().y, 0) + main.panel.basis.z.normalized() * (off + 0.006)
			at[i] += want - car.body.global_transform.affine_inverse() * rig.fingertip(i)
			await wait(0.05)

## Where the card belongs for the seat and the car as they are now.
func at_home() -> bool:
	var now: Transform3D = main.panel.transform
	main._place_ui()
	return main.panel.transform.is_equal_approx(now)

func step() -> String: return s.session.step() if s.session else "none"

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; car = main.car; s = main.setup
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	main._menu(); await wait(0.2)
	ok("suggested in the menu, among the others", ids().has("fit:start") and ids().size() > 1, ids())
	main.start_level("learn"); await wait(1.5)
	ok("ignored: the drive starts, nothing asked", main.state == main.State.DRIVE and s.session == null and car.enabled and not ids().any(func(q): return q.begins_with("fit:")), ids())
	main._menu(); await wait(0.2)
	ok("and it is not suggested again", not ids().has("fit:start"), ids())
	main._chosen("fit:start"); await wait(2.0)
	var t0 := Time.get_ticks_msec(); var frames := Engine.get_process_frames()
	ok("starts with the seat", step() == "seat", step())
	var words := []
	for x in s.session.order: words.append(s.session._words(x)[0])
	ok("never more than six words", words.all(func(w): return w.split(" ").size() <= 6), words)
	ok("set them for me is always there", ids().has("fit:auto"))
	var z: float = rig.seat.z
	await poke(1, "fit:closer"); await wait(0.2); ok("closer, by finger", rig.seat.z < z - 0.02, rig.seat)
	var stood: Transform3D = main.panel.transform; await wait(0.3)
	ok("the card stays beside what it is about", main.panel.transform.is_equal_approx(stood) and not main.panel_place.mine)
	await poke(1, "fit:next"); await wait(0.3); await home(1)
	if s.has_column():
		ok("then the wheel", step() == "wheel", step())
		var rr: Vector3 = main.cockpit.pivot.transform * Vector3(0.185, 0, 0)
		await move(1, rr); st.grip[1] = 1.0; await wait(0.1); ok("hold it, no lever needed", s.held[1] == "wheel")
		await move(1, rr + Vector3(0, 0.015, 0.01)); await home(1); await wait(0.2)
		ok("it moved, card says Next", s.column().x > 0.01 and title() == "Next", [s.column(), title()])
		await poke(1, "fit:next"); await wait(0.3); await home(1)
	ok("then the gear stick", step() == "stick", step())
	var stick_at: Vector3 = car.gearbox._stick.position
	var g: Vector3 = car.body.global_transform.affine_inverse() * (car.gearbox._root.global_transform * Vector3(0.0, 0.27, 0.0)) + Vector3(-0.01, 0.03, 0.05)
	await move(0, g); st.grip[0] = 1.0; await wait(1.3); ok("L1: the grab area learns, the stick stays", car.gearbox.settings.land != [0.0, 0.0, 0.0] and car.gearbox._stick.position == stick_at and title() == "Next", car.gearbox.settings.land)
	await home(0); await poke(1, "fit:next"); await wait(0.3); await home(1)
	ok("then the middle mirror, knocked out of place", step() == "rear" and not s.good("rear"), s.advice("rear"))
	await move(0, mirror_at() + Vector3(0, 0, 0.08)); st.grip[0] = 1.0; await wait(0.1); ok("easy to reach: taken from 11 cm", s.held[0] == "rear")
	# Follow the hints only, as a person would.
	var n := 0
	while not s.good("rear") and n < 150:
		n += 1
		var a: String = s.advice("rear")
		await move(0, at[0] + Vector3(-1 if a.ends_with("left") else 1 if a.ends_with("right") else 0, 1 if "up" in a else -1 if "down" in a else 0, 0) * 0.003, 0.05)
	await wait(0.5); await home(0); await wait(0.4)
	ok("the hints lead to a good mirror", s.good("rear") and title() == "Next", "%d nudges" % n)
	await poke(1, "fit:next"); await wait(0.3); await home(1)
	for id in ["left", "right"]:
		ok("then the %s one" % id, step() == id and not s.good(id), s.advice(id))
		if not s.touch_point("Pad/TouchUp"): s._put(id, s.best(id)); await wait(0.5); await poke(0, "fit:next"); await wait(0.3); await home(0); continue
		await press(1, "Switch/Touch" + id.capitalize())
		n = 0
		while not s.good(id) and n < 30:
			n += 1
			var a: String = s.advice(id)
			var p := "Pad/Touch" + ("Up" if a.begins_with("Up") else "Down" if a.begins_with("Down") else "Left" if a.ends_with("left") else "Right")
			await finger(1, p, 0.04); await finger(1, p, 0.02); await finger(1, p, -0.004)
			for x in 80:
				if s.advice(id) != a: break
				await wait(0.05)
			await wait(0.2)                       # a person's reaction
			await finger(1, p, 0.04)
		await wait(0.4); ok("the hints lead to a good %s mirror" % id, s.good(id) and title() == "Next", ["%d presses" % n, s.side, s.angles(id), s.advice(id), s._finger])
		await home(1); await poke(0, "fit:next"); await wait(0.3); await home(0)
	await wait(1.2)
	print("     hands and waiting: %.0f s of game time" % ((Engine.get_process_frames() - frames) / 90.0))
	ok("finished, with somewhere to go next", s.session == null and ids().has("menu"), ids())
	ok("card back in its own place", at_home())
	ok("everything good", car.mirrors_bad.is_empty() and s.IDS.all(func(x): return s.good(x)))
	main.start_level("learn"); await wait(1.5)
	ok("the drive starts, no second offer", main.state == main.State.DRIVE and main.world_name == "learn" and s.session == null and car.enabled, ids())
	# Again, and pressed "Set them for me" at once; then left in the middle.
	main._chosen("fit:start"); await wait(1.5); await poke(1, "fit:auto"); await wait(1.5)
	ok("one press sets all", s.session == null and s.IDS.all(func(x): return s.good(x)) and s.column() == Vector3.ZERO)
	main._chosen("fit:start"); await wait(1.5); while step() != "rear" and s.session != null: main._chosen("fit:next")
	await wait(0.2); var knocked: bool = not s.good("rear"); main._act("menu"); await wait(0.2)
	ok("pause card is where it always is", at_home())
	main._act("menu"); await wait(0.3); ok("carrying on brings the step back", ids().has("fit:auto") and step() == "rear", step())
	main._menu(); await main.start_level("learn"); await wait(0.5)
	ok("left half way: no mirror stays knocked", knocked and s.good("rear") and car.enabled and not car.gearbox.placing)
	# A badly set mirror is mentioned before a test, once.
	s._put("left", Vector2(0, 12)); s.all[s.kind].own = true; s._saved("left")
	ok("bad mirror: never stops a drive", not s.offer("rio-10", {}, func(): pass))
	main._menu(); await wait(0.2)
	ok("  the menu offers to put it right", ids().has("fit:auto_go"), [ids(), car.mirrors_bad])
	main._chosen("fit:auto_go"); await wait(0.2)
	ok("  one press does it, and the card is gone", car.mirrors_bad.is_empty() and not ids().has("fit:auto_go"), ids())
	print("SESSION %s  %d ok, %d failed" % ["PASS" if bad == 0 else "FAIL", good, bad]); quit(bad)
