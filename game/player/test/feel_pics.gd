extends SceneTree
## Pictures of the wheel and hands. Needs a window: no --headless.   -- --level=learn --simvr --plain --out=<folder> --tag=<name>
var main; var rig; var out := "user://"; var tag := "now"; var n := 0; var angle := 0.0; var pull := 0.0; var grip := 0.0
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
## Both hands turn by `angle`; `pull` metres of drift towards the driver and outwards.
func place() -> void:
	for i in 2:
		var a := deg_to_rad(angle + (-60.0 if i == 0 else 60.0)); var r := 0.185 + pull * 0.5
		rig.hands[i].global_transform = main.cockpit.pivot.global_transform * Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(sin(a) * r, cos(a) * r, pull))
	rig.sim_state = {"grip": [grip, grip], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
func hold(secs: float, to := 0.0, drift := 0.0) -> void:
	var a := angle; var b := pull; var k := int(secs * 90.0)
	for i in k:
		angle = lerpf(a, to, (i + 1.0) / k); pull = lerpf(b, drift, (i + 1.0) / k); place(); await process_frame
func snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/pic-%s-%s.png" % [out, tag, id])
	print(id, "  hands ", snappedf(angle, 0.1), "  wheel ", snappedf(rig.grab.angle, 0.1), "  held ", rig.grab.held, "  steer ", snappedf(main.car.steer, 0.001))
func go() -> void:
	await create_timer(1.5).timeout
	rig = main.rig
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	rig.camera.fov = 55.0
	rig.camera.transform = rig.origin.transform.affine_inverse() * Transform3D(Basis.looking_at(Vector3(0.36, 0.90, -0.36) - VRRig.EYE), VRRig.EYE)
	if main.coach: main.coach.set_physics_process(false)
	main.car.enabled = true
	await hold(0.5, 0.0, 0.17); await snap("1-near")
	grip = 1.0; await hold(0.5, 0.0, 0.17); await snap("2-squeezed-17cm-away")
	await hold(0.3); grip = 0.0; await hold(0.3); grip = 1.0; await hold(0.2)
	await hold(1.0, 90.0); await snap("3-turned-90")
	await hold(0.8, 90.0, 0.40); await snap("4-hands-drifted-40cm")
	await hold(0.8, 45.0, 0.40); await snap("5-still-steering-from-there")
	quit()
