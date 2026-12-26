extends SceneTree
## Check pictures of the vehicles: -s res://art/test/cars.gd -- <out_dir> <sky>
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180)
	var vp := SubViewport.new(); vp.size = Vector2i(1800, 1000); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp); var w := Node3D.new(); vp.add_child(w)
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := PanoramaSkyMaterial.new(); pm.panorama = load(a[1]); sk.sky_material = pm; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; w.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-28, 150, 0); sun.light_energy = 1.6; sun.light_color = Color(1, .93, .82); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 60; w.add_child(sun)
	var pl := MeshInstance3D.new(); var p2 := PlaneMesh.new(); p2.size = Vector2(400, 400); pl.mesh = p2; var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.25, .25, .26); pl.material_override = gm; w.add_child(pl)
	var ks := ["hatchback", "saloon", "suv", "van", "bus", "lorry"]; var cs := [Color("#24518c"), Color("#c9ced3"), Color("#7a1c20"), Color("#eeeeec"), Color("#b3262b"), Color("#2c5a86")]; var x := -9.0
	for i in 6:
		var v := Art.vehicle(ks[i], cs[i]) as ArtVehicle; w.add_child(v); v.position = Vector3(x, 0, 0.0 if i < 4 else -5.5); v.rotation.y = 0.0; x += [2.9, 2.9, 3.0, 3.6, 4.2, 0][i]; v.set_brake(i % 2 == 0); v.set_indicator(1 if i % 2 else -1); v.set_headlights(i > 2); v.roll(.3, .3)
	var cam := Camera3D.new(); cam.near = .05; w.add_child(cam); cam.current = true
	for s in [["front", Vector3(-7, 1.7, -12), Vector3(-1.2, .8, 0), 48], ["back", Vector3(6, 2.2, 15), Vector3(-.6, .9, 0), 44], ["near", Vector3(-11.6, 1.25, -4.2), Vector3(-9, .65, 0), 50], ["lods", Vector3(-10, 9, -40), Vector3(-1, 1, 0), 24], ["nearb", Vector3(-3.9, 1.3, 5.2), Vector3(-5.2, .7, 0), 55]]:
		cam.look_at_from_position(s[1], s[2]); cam.fov = s[3]; for i in 6: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png(a[0] + "/c_" + s[0] + ".png")
	quit()
