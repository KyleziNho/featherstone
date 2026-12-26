extends SceneTree
## GPU and CPU time of the view from the driver's seat at two PSVR2 eyes' worth of pixels: -s res://art/test/cost.gd -- <scene> <s,s,...> [celica]
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); root.size = Vector2i(320, 180); var vp := SubViewport.new(); vp.size = Vector2i(4000, 2040); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w: Node3D = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene(a[0]); w.process_mode = Node.PROCESS_MODE_DISABLED; var c := Art.cockpit(a[2] if a.size() > 2 else "automatic") as ArtCockpit; w.add_child(c); var cam := Camera3D.new(); cam.near = .05; cam.far = 1500; cam.fov = 100; c.add_child(cam); cam.current = true; cam.position = c.eye().origin
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true); await process_frame
	for s in a[1].split(","):
		c.global_transform = w.spawn_at(float(s)); for f in 30: await process_frame
		var g := 0.0; var u := 0.0; var t0 := Time.get_ticks_usec()
		for f in 60: await process_frame; g += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()); u += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		print("s %s whole frame %.2f ms, reported gpu %.2f ms cpu %.2f ms" % [s, (Time.get_ticks_usec() - t0) / 60000.0, g / 60, u / 60])
	quit()
