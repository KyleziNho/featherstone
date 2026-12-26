extends SceneTree
## The touch areas in the Celica, on light and dark trim: cyan, amber, green and faint. Then the practice roads.
##   godot --xr-mode off --resolution 1400x1050 -s res://art/test/touch.gd -- --manual --mute --nosave --flat --out=<folder> [--only=touch|roads]
var main
var out := ""
var only := ""
func _initialize() -> void:
	for q in OS.get_cmdline_user_args(): if q.begins_with("--out="): out = q.substr(6)
	for q in OS.get_cmdline_user_args(): if q.begins_with("--only="): only = q.substr(7)
	main = load("res://main.tscn").instantiate(); root.add_child(main); _go()
func _begin(id: String, d := {}) -> void:
	main.start_level(id, d); var n := 0
	while (main._starting or main.state != 1) and n < 900: n += 1; await process_frame
	await create_timer(0.8).timeout
func _shot(name: String, cam: Camera3D) -> void:
	cam.current = true
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
func _go() -> void:
	await create_timer(1.0).timeout
	var cam := Camera3D.new(); cam.near = 0.02; cam.far = 1500; cam.cull_mask = main.rig.camera.cull_mask; root.add_child(cam)
	if only != "roads":
		await _begin("park-reverse-bay"); main.hud.visible = false
		var eye: Vector3 = main.rig.camera.global_position; var body: Transform3D = main.car.body.global_transform; var ar = main.rig.areas; main.rig.set_process(false)
		for s in [["wheel", "wheel", 58], ["lever", "lever", 34], ["brake", "brake", 40], ["stalk", "stalk", 34], ["rear", "rear", 34], ["tilt", "tilt", 40]]:
			for k in 3 if s[0] in ["wheel", "lever"] else 1:
				var l: Array = ar.line(s[1]); var to: Vector3 = main.rig.wheel_pivot.global_position if l.is_empty() else body * ((l[0] + l[1]) * 0.5)
				ar.clear(); ar.ask(s[1], [ar.HOLD, ar.NOW, ar.DONE][k] if s[0] != "stalk" else ar.NOW); cam.fov = s[2]; cam.look_at_from_position(eye, to, body.basis.y)
				await _shot("touch-%s-%d" % [s[0], k], cam)
		ar.clear()
		for i in 40: ar.near("lever"); await process_frame
		main.rig.set_process(true)
	if only != "touch":
		for id in [["learn", {"mode": "first"}], ["gears-hill", {}], ["gears-roundabout", {}], ["meet-road", {}]]:
			await _begin(id[0], id[1]); main.hud.visible = false; cam.fov = 75; cam.global_transform = main.rig.camera.global_transform
			await _shot("road-" + id[0], cam)
	quit()
