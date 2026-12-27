extends SceneTree
## How often a hand gets the part it goes for: from where it rests, for short and tall people, up to 15 cm off, with the
## part asked for (tutorial) and not (driving). Prints a line for each part: got it, nothing, and what it got instead.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/areas.gd -- --simvr --manual --mute --nosave
var main; var rig; var car; var s; var gb; var bad := 0
var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
var at: Array[Vector3] = [Vector3(0.05, 0.86, 0.15), Vector3(0.62, 0.80, 0.10)]
var FIST := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
var rng := RandomNumberGenerator.new()
const REST := {"short": [Vector3(0.20, 0.84, -0.10), Vector3(0.52, 0.84, -0.10)], "tall": [Vector3(0.16, 0.76, 0.16), Vector3(0.58, 0.76, 0.16)]}
const BANDS := [0.0, 0.05, 0.10, 0.15]
## [what, hand, asked at least at 5, 10 and 15 cm]
const PARTS := [["wheel", 0], ["wheel", 1], ["lever", 0], ["brake", 0], ["stalk", 0], ["rear", 0], ["tilt", 0]]

func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func step(n := 1) -> void:
	for k in n:
		rig.sim_state = st
		for i in 2: rig.hands[i].global_transform = car.body.global_transform * Transform3D(FIST, at[i])
		await process_frame

func goal(id: String, i: int) -> Vector3:
	if id == "wheel": return main.cockpit.pivot.transform * Vector3(-0.185 if i == 0 else 0.185, 0, 0)
	var l: Array = rig.areas.line(id)
	return (l[0] + l[1]) * 0.5

func holding(i: int) -> String:
	if s.held[i] != "": return {"lever": "tilt"}.get(s.held[i], s.held[i])
	if i == 0 and gb._hb_hold: return "brake"
	if i == 0 and gb.lever.held: return "lever"
	if rig.controls.held[i] != "": return rig.controls.held[i]
	return "wheel" if rig.grab.held[i] else "nothing"

func reset(i: int, rest: Vector3) -> void:
	st.grip = [0.0, 0.0]; await step(2)
	gb.lever.reset(0); gb.drive.set_gear(0); gb.handbrake = true; car.input.indicator = 0; car.indicator = 0
	at[i] = rest; await step(4)

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; car = main.car; s = main.setup; rng.seed = 11
	if "rest" in rig.controls: rig.controls.rest = false
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	main.start_level("learn"); await create_timer(1.5).timeout
	gb = car.gearbox; gb.drill = true; gb.settings.help = "gears"; gb.settings.land = [0.0, 0.0, 0.0]; gb.settings.record = false; gb.apply()
	var many := 12
	for a in OS.get_cmdline_user_args(): if a.begins_with("--n="): many = int(a.substr(4))
	print("part      asked   exact  to 5  to 10  to 15 cm    instead")
	for asked in [true, false]:
		for part in PARTS:
			var id: String = part[0]; var i: int = part[1]
			if id != "wheel" and rig.areas.line(id).is_empty(): continue
			var hit := []; var wrong := {}
			for b in BANDS.size():
				var got := 0; var n := 0
				for who in REST: for k in (many if b > 0 else 3):
					await reset(i, REST[who][i])
					rig.areas.ask_only([[id, TouchAreas.HOLD]] if asked else [])
					if id == "rear" and asked: s.asking = "rear"
					var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * (rng.randf_range(BANDS[b - 1], BANDS[b]) if b > 0 else 0.0)
					var from := at[i]; var to := goal(id, i) + off
					for f in 30: at[i] = from.lerp(to, smoothstep(0.0, 1.0, (f + 1) / 30.0)); await step()
					await step(6); st.grip[i] = 1.0; await step(4)
					var h := holding(i)
					n += 1
					if h == id: got += 1
					else: wrong[h] = wrong.get(h, 0) + 1
					s.asking = ""
				hit.append(roundi(100.0 * got / n))
			print("%-9s %-6s %4d%% %5d%% %5d%% %5d%%       %s" % [id + (" R" if i == 1 else ""), "yes" if asked else "no", hit[0], hit[1], hit[2], hit[3], wrong])
			if hit[0] < 100 or hit[1] < 90 or asked and hit[2] < 90: bad += 1; print("FAIL ", id)
	await misses(many * 3)
	await buttons(many)
	print("AREAS ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)


## Not asked for, and the hand does what it would do with the part: a flick for the stalk, a pull for the tilt lever.
## When something else was taken, how far did the wheel turn, and did the car or the column move?
func misses(many: int) -> void:
	for id in ["stalk", "tilt"]:
		for secs in [0.3, 1.0]:
			var rim := 0.0; var on_rim := 0
			var most := 0.0; var moved := 0.0; var column := 0.0; var n := 0; var on_wheel := 0; var signals := 0
			for who in REST: for k in many:
				await reset(0, REST[who][0])
				rig.areas.ask_only([]); rig.grab.follow(0.0)
				var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.05, 0.15)
				var from := at[0]; var to := goal(id, 0) + off
				for f in 30: at[0] = from.lerp(to, smoothstep(0.0, 1.0, (f + 1) / 30.0)); await step()
				await step(6)
				var a0: float = rig.grab.angle; var p0: Vector3 = car.global_position; var c0: Vector3 = s.column()
				st.grip[0] = 1.0; await step(4)
				var h := holding(0)
				if h != id:
					n += 1; on_wheel += int(h == "wheel")
					var way: Vector3 = main.cockpit.stalk_up() * 0.035 if id == "stalk" else Vector3(0, -0.03, 0.04)
					var held_rim: bool = rig.areas.far("wheel", at[0]) < rig.areas.far(id, at[0])
					on_rim += int(held_rim)
					var here := at[0]; var frames := int(secs * 90)
					for f in frames:
						at[0] = here + way * sin(PI * (f + 1) / frames); await step()
						if held_rim: rim = maxf(rim, absf(rig.grab.angle - a0))
						else: most = maxf(most, absf(rig.grab.angle - a0))
					moved = maxf(moved, car.global_position.distance_to(p0)); column = maxf(column, s.column().distance_to(c0))
					signals += int(car.indicator != 0)
			print("missed %-5s %.1f s   %d misses, %d took the wheel: it turned %.1f deg at most, car %.3f m, column %.4f m, signals %d" % [id, secs, n, on_wheel, most, moved, column, signals])
			print("             %d were nearer to the rim than to the part, so holding it is right: it turned %.1f deg" % [on_rim, rim])
			if most > 1.0 or moved > 0.005 or column > 0.0005 or (id == "tilt" and signals > 0): bad += 1; print("FAIL missed ", id)

func tip_to(i: int, p: Vector3, frames := 8) -> void:
	for f in frames:
		at[i] += (p - car.body.global_transform.affine_inverse() * rig.fingertip(i)) / float(frames - f); await step()

## A finger straight on to a button, up to 3 cm beside it.
func push(i: int, face: Transform3D, off: Vector2) -> void:
	var f: Transform3D = car.body.global_transform.affine_inverse() * face.orthonormalized()
	for z in [0.10, 0.05, 0.025, 0.010, -0.006, -0.008]: await tip_to(i, f * Vector3(off.x, off.y, z), 8 if z > 0.03 else 5)
	for z in [0.02, 0.06, 0.12]: await tip_to(i, f * Vector3(off.x, off.y, z), 5)

func buttons(many: int) -> void:
	print("button        exact  to 1  to 2  to 3 cm    instead")
	var hits: Array = []
	main.dash_hands.pressed.disconnect(main._control)
	main.dash_hands.pressed.connect(func(x): hits.append(x))
	var list: Array = ["Switch/TouchLeft", "Switch/TouchRight", "Pad/TouchUp", "Pad/TouchDown", "Pad/TouchLeft", "Pad/TouchRight", "screen"]
	list += DashScreen.CONTROLS + ["skip"]
	for id in list:
		var i := 0 if id == "screen" or id == "skip" or id in DashScreen.CONTROLS else 1
		if id == "skip":
			main.start_level("learn", {"mode": "first"}); await create_timer(2.0).timeout
		main.cockpit.screen.strip = id in DashScreen.CONTROLS
		var line := []; var wrong := {}
		for b in 4:
			var got := 0; var n := many if b > 0 else 3
			for k in n:
				await reset(i, REST.tall[i]); hits.clear(); s._switch(1 if id.begins_with("Pad") else 0)
				var off := Vector2.from_angle(rng.randf() * TAU) * (rng.randf_range(b - 1, b) * 0.01 if b > 0 else 0.0)
				var h := "nothing"
				if id.begins_with("Switch") or id.begins_with("Pad"):
					var was := {}
					var note := func(): if s._pushed[i]: was[s._finger[i]] = true
					process_frame.connect(note); await push(i, (s._touch[id] as Node3D).global_transform, off); process_frame.disconnect(note)
					if not was.is_empty(): h = "+".join(was.keys())
				elif id == "skip":
					var c = main.coach; var before: int = c.log_.size()
					while c._gap > 0.0 or not c._pill.visible: await step()
					await push(i, c._pill.global_transform, off)
					if c.log_.size() > before: h = "skip"; c.k = -1; c._go_on()
				else:
					var ck = main.cockpit; var g: Transform3D = ck.glass.global_transform * ck._face
					var uv := Vector2(0.5, 0.5)
					if id != "screen": var r: Rect2 = ck.screen._tile(DashScreen.CONTROLS.find(id)); uv = r.get_center() / Vector2(768, 432)
					var x := g.basis.x.normalized(); var z := g.basis.z.normalized(); var y := z.cross(x).normalized()
					await push(i, Transform3D(Basis(x, y, z), g * Vector3(uv.x, uv.y, 0)), off)
					if not hits.is_empty(): h = "+".join(hits)
				if h == id or id == "screen" and h == "menu": got += 1
				else: wrong[h] = wrong.get(h, 0) + 1
			line.append(roundi(100.0 * got / n))
		print("%-17s %4d%% %4d%% %4d%% %4d%%      %s" % [id, line[0], line[1], line[2], line[3], wrong])
		if line[0] < 100: bad += 1; print("FAIL ", id)
