extends SceneTree
## The three mirrors from the driver's seat, at about the sharpness of the headset, with traffic behind on rio-10. Mirror pictures have the size the game uses.
## -s res://art/test/mirrors.gd -- <out_dir> [celica|automatic] [tag] [set: "Centre:yaw:pitch,Left:.."]
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var kind := a[1] if a.size() > 1 else "celica"; var tag := a[2] if a.size() > 2 else "now"; root.size = Vector2i(320, 180)
	var vp := SubViewport.new(); vp.size = Vector2i(1200, 900); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w: Node3D = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene("rio-10"); w.process_mode = Node.PROCESS_MODE_DISABLED
	var car := Node3D.new(); w.add_child(car); car.global_transform = w.spawn_at(2500.0); var c := Art.cockpit(kind) as ArtCockpit; car.add_child(c); var cam := Camera3D.new(); cam.near = .05; cam.far = 1500; car.add_child(cam); cam.current = true; cam.position = c.eye().origin
	cam.cull_mask = 0xFFFFF & ~(1 << 17)
	var mir := {}
	for n: String in ArtCockpit.MIRROR:
		var px := 640 if n == "Centre" else 384; var v := SubViewport.new(); v.size = Vector2i(px, roundi(px / c.mirror_aspect(n))); v.msaa_3d = Viewport.MSAA_4X; v.positional_shadow_atlas_size = 0; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.world_3d = vp.find_world_3d(); root.add_child(v)
		var k := Camera3D.new(); k.cull_mask = 0xFFFFF & ~(3 << 18); v.add_child(k); k.current = true; c.mirror_show(n, v.get_texture()); mir[n] = k
	for q in [[-8.0, 0.0, "hatchback", "#24518c"], [-22.0, 0.0, "saloon", "#c9ced3"], [-13.0, 3.4, "suv", "#7a1c20"], [-34.0, 3.4, "van", "#eeeeec"]]:
		var o := Art.vehicle(q[2], Color(q[3])) as ArtVehicle; w.add_child(o); o.global_transform = w.spawn_at(2500.0 + q[0]).translated_local(Vector3(q[1], 0, 0))
	if a.size() > 3:
		for s in a[3].split(","): var t := s.split(":"); c.set_mirror(t[0], float(t[1]), float(t[2]))
	for n: String in mir:
		cam.fov = 30; cam.look_at_from_position(cam.global_position, c.mirror_glass(n).global_position, car.global_basis.y)
		for f in 6: 
			for m: String in mir: c.mirror_aim(m, mir[m], cam.global_position, 260.0)
			await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/m_%s_%s.png" % [a[0], tag, n])
		(mir[n] as Camera3D).get_viewport().get_texture().get_image().save_png("%s/m_%s_%s_raw.png" % [a[0], tag, n])
	# the same direction with an ordinary camera: colours to compare the mirror with
	cam.global_transform = (mir["Centre"] as Camera3D).global_transform; cam.fov = 24; cam.cull_mask = 0xFFFFF & ~(3 << 18)
	for f in 4: await process_frame
	await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/m_%s_direct.png" % [a[0], tag]); quit()
