extends SceneTree
## The learner's car from outside: -s res://art/test/celica_out.gd -- <out_dir> [colour]
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180)
	var vp := SubViewport.new(); vp.size = Vector2i(1600, 1000); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp); var w := Node3D.new(); vp.add_child(w); w.add_child(Art.sky())
	var pl := MeshInstance3D.new(); var p2 := PlaneMesh.new(); p2.size = Vector2(400, 400); pl.mesh = p2; var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.25, .25, .26); pl.material_override = gm; w.add_child(pl)
	var v := Art.vehicle("celica", Color(a[1]) if a.size() > 1 else Color("#9c1418")) as ArtVehicle; w.add_child(v)
	var cam := Camera3D.new(); cam.near = .05; w.add_child(cam); cam.current = true
	for s in [["front", Vector3(-3.0, 1.5, -4.6), Vector3(0, .6, -.2), 45, 0], ["back", Vector3(2.9, 1.6, 4.7), Vector3(0, .65, .2), 45, 0], ["side", Vector3(-6.6, 1.1, 0), Vector3(0, .65, 0), 42, 0], ["lights", Vector3(-1.6, 1.3, 5.2), Vector3(0, .65, 0), 42, 1], ["lightsf", Vector3(1.8, 1.0, -5.0), Vector3(0, .6, 0), 42, 1], ["far1", Vector3(-15, 5, -20), Vector3(0, .6, 0), 10, 0], ["far2", Vector3(35, 14, 55), Vector3(0, .6, 0), 4, 0], ["steer", Vector3(-3.4, .7, -3.4), Vector3(-.4, .5, -1.2), 40, 2]]:
		cam.look_at_from_position(s[1], s[2]); cam.fov = s[3]; v.set_brake(s[4] == 1); v.set_headlights(s[4] == 1); v.set_reverse(s[4] == 1); v.set_indicator(-1 if s[4] == 1 else 0); v.roll(.3, .45 if s[4] == 2 else 0.0)
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png(a[0] + "/o_" + s[0] + ".png")
	quit()
