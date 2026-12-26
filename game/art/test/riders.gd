extends SceneTree
## Pictures and cost of the cyclists and motorcyclists: -s res://art/test/riders.gd -- <out_dir> <close|far|move|cost|road> [celica]
const K := ["cyclist", "cyclist_hivis", "cyclist_unlit", "motorbike", "motorbike_large"]
var vp: SubViewport; var w: Node3D; var cam: Camera3D; var dir := ""
func _initialize() -> void: _run()
func snap(n: String) -> void: await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/r_%s.png" % [dir, n])
## From the driver's seat on the real route, with mirrors: riders behind at 9, 16 and 30 m, ahead at 14, 25 and 60 m.
func road() -> void:
	vp = SubViewport.new(); vp.size = Vector2i(2000, 1125); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	w = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene("rio-10"); w.process_mode = Node.PROCESS_MODE_DISABLED
	var car := Node3D.new(); w.add_child(car); car.global_transform = w.spawn_at(2500.0); cam = Camera3D.new(); cam.near = .05; cam.far = 1500; cam.fov = 60; car.add_child(cam); cam.current = true; cam.position = Vector3(.37, 1.2, .1)
	var car_kind := OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 else "automatic"; var c := Art.cockpit(car_kind) as ArtCockpit; cam.position = c.eye().origin; car.add_child(c); var mir := []
	for n in ArtCockpit.MIRROR:
		var v := SubViewport.new(); v.size = Vector2i(384, int(384 / c.mirror_aspect(n))); v.msaa_3d = Viewport.MSAA_2X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.world_3d = vp.find_world_3d(); root.add_child(v); var k := Camera3D.new(); k.cull_mask = 0xFFFFF & ~(3 << 18); v.add_child(k); k.current = true; c.mirror_show(n, v.get_texture()); mir.append([n, k])
	var at := [[-9.0, 1.3, "cyclist"], [-16.0, -2.6, "motorbike_large"], [-30.0, 0.0, "cyclist_hivis"], [14.0, -.7, "cyclist_unlit"], [25.0, -.7, "motorbike"], [60.0, -.7, "cyclist_hivis"], [40.0, 3.4, "motorbike_large"], [35.0, -.9, "cyclist"]]
	for q in at:
		var o := Art.rider(q[2], Color(0, 0, 0, 0), 7) as ArtRider; w.add_child(o); o.global_transform = w.spawn_at(2500.0 + q[0]).translated_local(Vector3(q[1] if q[0] > 0 else -q[1], 0, 0)); o.process_mode = Node.PROCESS_MODE_ALWAYS; o.set_process(false)
		if q[0] == 40.0: o.rotate_y(PI)
		if q[0] == 14.0: o.set_indicator(1)
		for f in 70: o.roll(.09); o._process(1.0 / 60.0)
	for v in [["ahead", 3.0, 0.0, 60.0], ["mirror_right", 14.0, -58.0, 30.0], ["mirror_left", 12.0, 48.0, 30.0], ["mirror_middle", -3.0, 24.0, 30.0]]:
		cam.rotation = Vector3(-deg_to_rad(v[1]), deg_to_rad(v[2]), 0); cam.fov = v[3]
		for f in 6:
			for m in mir: c.mirror_aim(m[0], m[1], cam.global_position, 260.0)
			await process_frame
		await snap("road_" + v[0] + ("" if car_kind == "automatic" else "_" + car_kind))
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); dir = a[0]; var what := a[1]; root.size = Vector2i(320, 180); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if what == "road": await road(); quit(); return
	vp = SubViewport.new(); vp.size = Vector2i(1600, 900) if what != "cost" else Vector2i(4000, 2040); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp); w = Node3D.new(); vp.add_child(w); w.add_child(Art.sky())
	var pl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); pl.mesh = pm; pl.material_override = Art.plain(Color(.23, .23, .24), .9); w.add_child(pl)
	cam = Camera3D.new(); cam.near = .05; w.add_child(cam); cam.current = true; var R := []
	if what == "cost":
		cam.look_at_from_position(Vector3(0, 1.4, 14), Vector3(0, 1, -20)); cam.fov = 100; RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		# 48 of each, in turn and repeated, so that changes of the graphics card's clock even out
		var sum := {}
		for turn in 4:
			for set: String in ["none", "riders", "cars"]:
				for o in R: o.queue_free()
				R.clear()
				if set != "none":
					for i in 48: var v: Node3D = Art.vehicle(K[i % 5] if set == "riders" else ["hatchback", "saloon", "suv"][i % 3]); w.add_child(v); v.position = Vector3(-14 + (i % 8) * 4.0, 0, 6 - (i / 8) * 13.0); R.append(v)
				var g := []; var cpu := 0.0
				for f in 110:
					var t := Time.get_ticks_usec()
					for o in R: o.roll(.05, .02 * sin(f * .1))
					if set == "riders": for o in R: o._process(.011)
					if f > 30: cpu += Time.get_ticks_usec() - t
					await process_frame
					if f > 30: g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
				g.sort(); if not sum.has(set): sum[set] = [[], [], 0, 0]
				sum[set][0].append(snappedf(g[g.size() / 2], .01)); sum[set][1].append(snappedf(cpu / 79000.0, .01)); sum[set][2] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME); sum[set][3] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		for k in sum: print(k, " gpu ms ", sum[k][0], " script ms ", sum[k][1], " tris ", sum[k][2], " draws ", sum[k][3])
		quit(); return
	for i in 5: var v := Art.rider(K[i], Color(0, 0, 0, 0), 4 + i * 3) as ArtRider; w.add_child(v); v.position = Vector3((i - 2) * 1.7, 0, 0); R.append(v)
	var ride := func(secs: float, v: float, steer: float, act: Callable) -> void:
		for f in int(secs * 60): 
			for o: ArtRider in R: o.roll(v / 60.0, steer); act.call(o, f); o._process(1.0 / 60.0)
	for o in R: o.set_process(false)
	var no := func(_o: ArtRider, _f: int) -> void: pass
	if what == "close":
		var spots := {"front": [Vector3(-3.5, 1.6, -5.5), Vector3(0, .85, 0), 62], "back": [Vector3(3.2, 1.6, 5.8), Vector3(0, .85, 0), 60], "side": [Vector3(-8.0, 1.2, 0.2), Vector3(0, .9, 0), 34]}
		ride.call(1.2, 5.0, 0.0, no)
		for s in ["front", "back"]: cam.look_at_from_position(spots[s][0], spots[s][1]); cam.fov = spots[s][2]; await process_frame; await process_frame; await snap("ride_" + s)
		ride.call(1.0, 0.0, 0.0, no); 
		for s in ["front", "back"]: cam.look_at_from_position(spots[s][0], spots[s][1]); cam.fov = spots[s][2]; await process_frame; await process_frame; await snap("stop_" + s)
		for i in 5: R[i].position = Vector3(0, 0, (i - 2) * 2.4); R[i].rotation.y = 0.0
		ride.call(1.37, 5.0, 0.0, no); cam.look_at_from_position(Vector3(-9.5, 1.2, 0), Vector3(0, .85, 0)); cam.fov = 36; await process_frame; await process_frame; await snap("ride_side")
		for i in 5: R[i].position = Vector3((i - 2) * 1.9, 0, 0)
		cam.look_at_from_position(Vector3(0, 1.7, 6.6), Vector3(0, .9, 0)); cam.fov = 62
		ride.call(.9, 5.0, 0.0, func(o: ArtRider, f: int) -> void: o.set_indicator(-1); if f == 20: o.glance(-1)); await process_frame; await snap("left")
		ride.call(1.6, 5.0, 0.0, func(o: ArtRider, f: int) -> void: o.set_indicator(1); if f == 55: o.glance(1)); await process_frame; await snap("right")
		ride.call(1.2, 6.0, .16, func(o: ArtRider, _f: int) -> void: o.set_indicator(0); o.set_brake(true)); await process_frame; await snap("bend")
	elif what == "far":
		ride.call(1.2, 5.0, 0.0, no); cam.fov = 62
		for d in [20.0, 60.0]:
			for s in [["back", 1.0], ["front", -1.0]]: cam.look_at_from_position(Vector3(0, 1.25, d * s[1]), Vector3(0, 1.0, 0)); cam.fov = 62 if d < 30 else 48; await process_frame; await process_frame; await snap("%d_%s" % [d, s[0]])
	elif what == "move":
		cam.fov = 40; R[1].set_indicator(1)
		for k in 12: ride.call(.1, 4.0, 0.0, no); cam.look_at_from_position(Vector3(-6.5, 1.3, 1.5), Vector3(-1.4, .9, 0)); await process_frame; await process_frame; await snap("m%02d" % k)
	quit()
