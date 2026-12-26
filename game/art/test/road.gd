extends SceneTree
## Pictures from the real map: -s res://art/test/road.gd -- <out_dir> <scene> <s,s,...> . Needs the world folder.
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180)
	var vp := SubViewport.new(); vp.size = Vector2i(1600, 1000); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w: Node3D = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene(a[1]); w.process_mode = Node.PROCESS_MODE_DISABLED
	var c := Art.cockpit() as ArtCockpit; w.add_child(c); var cam := Camera3D.new(); cam.near = .02; cam.far = 1500; cam.fov = 66; c.add_child(cam); cam.current = true; cam.position = c.model.get_node("Eye").position if c.model else Vector3(.37, 1.2, .1)
	var mv := {}
	for n in ArtCockpit.MIRROR:
		var v := SubViewport.new(); v.size = Vector2i(512, int(512 / c.mirror_aspect(n))); v.msaa_3d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.world_3d = vp.find_world_3d(); root.add_child(v); var k := Camera3D.new(); k.cull_mask = 0xFFFFF & ~(3 << 18); v.add_child(k); k.current = true; c.mirror_show(n, v.get_texture()); mv[n] = k
	var cars := []
	for i in 4: var q := Art.vehicle(["hatchback", "van", "saloon", "suv"][i], [Color("#8c1f24"), Color("#eeeeec"), Color("#24518c"), Color("#5b6066")][i]) as ArtVehicle; w.add_child(q); cars.append(q)
	var i := 0; await process_frame
	for s in a[2].split(","):
		var d := float(s); c.global_transform = w.spawn_at(d); c.set_speed([30, 18, 40, 0][i % 4]); c.set_gear("D"); c.set_indicator([-1, 1, 0, 0][i % 4]); c.set_steer([-.25, .4, 0, 0][i % 4])
		for j in 4: cars[j].global_transform = w.spawn_at(d + [16, 38, -9, -26][j]) if j != 9 else Transform3D(); cars[j].set_brake(j == 0); cars[j].set_indicator(-1 if j == 0 else 0)
		cam.look_at(cam.global_position + c.global_basis * Vector3(-.10, -.12, -1))
		for f in 14:
			for n in mv: c.mirror_aim(n, mv[n], cam.global_position, 400.0)
			await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/r_%d.png" % [a[0], i])
		print("s ", s, " draws ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " prims ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), " shadow prims ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)); i += 1
	quit()
