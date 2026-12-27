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
	print("AREAS ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
