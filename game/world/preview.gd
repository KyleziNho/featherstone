extends Node3D
## Look at a scene without the car.  -- --scene=<id> --cam=x,y,h,headingDeg,pitchDeg --shot=<png>   (map x, y)
## Several views: --cam=a;b;c with --shot=name-%d.png.  Prints frame cost for each view.
func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w: Node3D = load("res://world/world.gd").new()
	add_child(w)
	var t0 := Time.get_ticks_msec()
	w.load_scene(a.get("scene", "vine-island"))
	print("load ", Time.get_ticks_msec() - t0, " ms")
	var c := Camera3D.new()
	c.fov = 75.0; c.near = 0.05; c.far = 1500.0
	add_child(c)
	c.make_current()
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	if a.has("wait"): await get_tree().create_timer(float(a.wait)).timeout
	var views: PackedStringArray = str(a.get("cam", "spawn")).split(";")
	for i in views.size():
		if views[i].begins_with("spawn"):
			var t: Transform3D = w.spawn(views[i].trim_prefix("spawn:") if ":" in views[i] else "")
			c.global_transform = t * Transform3D(Basis(), Vector3(0.35, 1.2, 0))
		elif views[i].begins_with("s"): # s1234 or s1234,yaw: the driver's view at that point on the route
			var q := views[i].substr(1).split_floats(",")
			c.global_transform = w.spawn_at(q[0]) * Transform3D(Basis(Vector3.UP, -deg_to_rad(q[1] if q.size() > 1 else 0.0)), Vector3(0.35, 1.2, 0))
		else:
			var v := views[i].split_floats(",")
			c.global_transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(v[3])) * Basis(Vector3.RIGHT, deg_to_rad(v[4])), Vector3(v[0], v[2], -v[1]))
		var gpu := 0.0
		for k in 24:
			await get_tree().process_frame
			if k > 11: gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid) / 12.0
		await RenderingServer.frame_post_draw
		print("view %d: draws %d, prims %d, gpu %.2f ms, cpu %.2f ms" % [i, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), gpu, RenderingServer.viewport_get_measured_render_time_cpu(rid)])
		if a.has("shot"): get_viewport().get_texture().get_image().save_png(str(a.shot) % i if "%d" in a.shot else a.shot)
	get_tree().quit()
