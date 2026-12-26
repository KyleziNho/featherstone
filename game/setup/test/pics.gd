extends SceneTree
## Pictures of Get comfortable from the driver's eye. Needs a window, so never while the learner plays.
##   godot --xr-mode off --resolution 1280x960 -s res://setup/test/pics.gd -- --simvr --manual --mute --nosave --offer --pics=<folder>
var main; var rig; var s; var out := ""

func _initialize() -> void:
	for q in OS.get_cmdline_user_args(): if q.begins_with("--pics="): out = q.trim_prefix("--pics=")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

## Yaw + = right, pitch + = up, in degrees. fov is the height of the picture.
func look(yaw: float, pitch: float, fov := 75.0) -> void:
	rig.camera.transform.basis = Basis(Vector3.UP, deg_to_rad(-yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	rig.camera.fov = fov

func snap(n: String, secs := 0.8) -> void:
	await create_timer(secs).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n]); print("PIC ", n)

func at_mirror(id: String) -> Vector2:
	var d: Vector3 = (s._glass(id).origin - rig.eye()).normalized()
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(asin(d.y)))

func glasses(n: String) -> void:
	for id in ["left", "rear", "right"]:
		var a := at_mirror(id)
		look(a.x, a.y, 24.0)
		await snap("%s-%s" % [n, id], 0.6)

func go() -> void:
	await create_timer(3.0).timeout
	rig = main.rig; s = main.setup
	rig.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0)); rig.recentre()
	main._menu(); look(0, 0); await snap("1-menu-card")
	main._chosen("fit:start"); await create_timer(2.5).timeout
	var n := 2
	while s.session and s.session.step() != "" and n < 9:
		var a: Array = s.session.looking()
		look(-a[0], a[1]); await snap("%d-step-%s" % [n, s.session.step()])
		n += 1
		s.session.chosen("next"); await create_timer(0.4).timeout
	look(0, 0); await snap("8-finished")
	await main.start_level("rio-10", {"from_s": 2400.0, "seed": 3})
	while main._starting or main.state != main.State.DRIVE: await process_frame
	main.car.set_robot({"brake": 1.0}); await create_timer(6.0).timeout
	for id in s.IDS: s._put(id, s.best(id) + {"rear": Vector2(10, -5), "left": Vector2(-7, 6), "right": Vector2(7, 6)}[id])
	await glasses("9-before")
	s.set_for_me()
	await glasses("9-after")
	var gb: Node = main.car.gearbox
	gb.lever.reset(1); gb.drive.set_gear(1); gb.drive.clutch = 0.0; gb.handbrake = false
	main.car.set_robot({"throttle": 0.5}); look(0, 0, 85.0); await snap("10-driving", 5.0)
	print("speed ", main.car.speed)
	look(-20, -6, 85.0); await snap("10-driving-left", 0.4)
	quit()