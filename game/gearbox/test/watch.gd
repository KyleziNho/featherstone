extends SceneTree
## See the lever, handbrake and glove move in the cockpit. Needs the CONNECT.md lines.
## godot --resolution 1280x800 -s res://gearbox/test/watch.gd -- [--pics=folder]   (three rounds of all the gears, about a minute, then it closes)
var car; var gb; var rig; var cockpit; var cam; var label
var pics := ""

func run() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.get_slice("=", 1)
	await process_frame
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	var g := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); g.add_child(cs); root.add_child(g)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color(0.55, 0.65, 0.75)
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color(0.8, 0.85, 0.9); e.environment.ambient_light_energy = 0.9; root.add_child(e)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); root.add_child(sun)
	var floor_ := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); floor_.mesh = pm; root.add_child(floor_)
	await process_frame
	car = load("res://player/player_car.gd").new(); root.add_child(car)
	rig = load("res://player/vr_rig.gd").new(); car.body.add_child(rig); rig.setup(car, true, true)
	cockpit = load("res://player/cockpit.gd").new(); cockpit.kind = "celica"; car.body.add_child(cockpit); cockpit.setup(); rig.wheel_pivot = cockpit.pivot; if cockpit.art: rig.set_eye(cockpit.art.eye().origin)
	gb = load("res://gearbox/gearbox.gd").new(); gb.attach(car, rig, cockpit, false)
	cam = Camera3D.new(); car.body.add_child(cam); cam.fov = 62; cam.near = 0.03
	cam.position = Vector3(0.34, 1.14, 0.22); cam.look_at_from_position(car.body.global_transform * cam.position, car.body.global_transform * Vector3(0.05, 0.62, -0.18)); cam.current = true
	if OS.get_cmdline_user_args().has("--seat"):      # what the driver sees when glancing down at the lever
		cam.fov = 80; cam.position = rig.eye
		cam.look_at_from_position(car.body.global_transform * rig.eye, car.body.global_transform * Vector3(0.12, 0.74, -0.50))
	label = Label.new(); label.add_theme_font_size_override("font_size", 40); label.position = Vector2(20, 20); root.add_child(label)
	var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, false], "stick": [Vector2.ZERO, Vector2.ZERO]}
	rig.sim_state = st
	car.input.brake = 1.0
	var home: Transform3D = rig.origin.global_transform.affine_inverse() * gb._root.global_transform
	var L = load("res://gearbox/gear_lever.gd")
	var pos := Vector3(-0.05, 0.36, 0.12)
	rig.hands[0].position = home * pos
	await _wait(0.5); await _shot("0-hand-away")
	for t in range(12): pos = pos.lerp(Vector3(0.0, 0.25, 0.0), 0.35); rig.hands[0].position = home * pos; await process_frame
	await _shot("1-near-glows")
	st.grip[0] = 1.0
	for round_ in 3:
		for n in [1, 2, 3, 4, 5, 6, 0, -1, 0]:
			var a: Vector2 = gb.lever.slot(gb.gear); var b: Vector2 = gb.lever.slot(n)
			var way := [a, Vector2(a.x, 0), Vector2(b.x, 0), b]
			for k in 3:
				for i in 10:
					var p: Vector2 = way[k].lerp(way[k + 1], (i + 1) / 10.0)
					rig.hands[0].position = home * Vector3(p.x, 0.25 + (0.04 if n == -1 else 0.0), p.y)
					await process_frame
			await _wait(0.25)
			label.text = "wanted %s   lever in %s" % [n, gb.gear_text()]
			await _shot("gear%d" % n)
		if pics != "":
			gb.handbrake = false; st.grip[0] = 0.0; await _wait(0.4); await _shot("handbrake-off")
			cam.transform = Transform3D(Basis.IDENTITY, rig.eye); cam.fov = 80; await _wait(0.1); await _shot("driver-view")
			quit(); return
	quit()

func _process(dt: float) -> bool:
	if gb and cockpit: cockpit.update(car, 0.0, dt)
	return false

func _wait(t: float) -> void: await create_timer(t).timeout
func _shot(id: String) -> void:
	if pics == "": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics.path_join(id + ".png"))
func _initialize() -> void: run()
