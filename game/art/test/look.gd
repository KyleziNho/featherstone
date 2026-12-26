extends SceneTree
## Stills, short moving runs and frame cost on the real map, seen from the driver's eye.
##   -s res://art/test/look.gd -- <out_dir> <scene> <s,s,...> [name] [cockpit] [move] [cost] [side=deg] [back=m] [up=m] [plain]
## move: 12 frames, 0.25 m apart, and prints how much each frame differs after the shift (a shimmer check by eye and number)
## cost: whole-frame and GPU time at two PSVR2 eyes of pixels plus three mirrors; plain: leaves out the scenery node
func _initialize() -> void: _run()
func _opt(a: PackedStringArray, k: String, d: float) -> float:
	for x in a: if x.begins_with(k + "="): return float(x.split("=")[1])
	return d
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var tag := a[3] if a.size() > 3 else "s"; root.size = Vector2i(320, 180); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); var cost := a.has("cost")
	var vp := SubViewport.new(); vp.size = Vector2i(4000, 2040) if cost else Vector2i(1600, 900); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var t0 := Time.get_ticks_msec(); var w: Node3D = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene(a[1]); w.process_mode = Node.PROCESS_MODE_DISABLED; print("loaded in ", Time.get_ticks_msec() - t0, " ms")
	var sc := w.get_node_or_null("Scenery") as Node3D
	if sc == null and not a.has("plain") and ResourceLoader.exists("res://world/scenery.gd"): t0 = Time.get_ticks_msec(); sc = load("res://world/scenery.gd").new(); w.add_child(sc); sc.build(w); print("scenery in ", Time.get_ticks_msec() - t0, " ms")
	if sc and a.has("plain"): sc.visible = false
	var car := Node3D.new(); w.add_child(car); var cam := Camera3D.new(); cam.near = .05; cam.far = 1500; cam.fov = 100 if cost else 62; car.add_child(cam); cam.current = true; cam.position = Vector3(.37, 1.2 + _opt(a, "up", 0), .1 + _opt(a, "back", 0))
	cam.rotation = Vector3(-deg_to_rad(_opt(a, "tilt", 3)), -deg_to_rad(_opt(a, "side", 0)), 0); var mir := []
	if a.has("cockpit") or cost: var c := Art.cockpit() as ArtCockpit; car.add_child(c); c.set_speed(30); c.set_gear("D"); mir = _mirrors(c, vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	for q in a[2].split(","):
		var s := float(q); car.global_transform = w.spawn_at(s)
		for f in 25: _aim(car, mir, cam); await process_frame
		if cost:
			var all := []; var g := []
			for f in 150: _aim(car, mir, cam); var t := Time.get_ticks_usec(); await process_frame; all.append((Time.get_ticks_usec() - t) / 1000.0); g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
			all.sort(); g.sort(); print("s %s frame %.2f ms gpu %.2f ms draws %d tris %d shadow %d" % [q, all[75], g[75], vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]); continue
		if a.has("flick"):      # three frames 1 cm apart: smooth movement cancels out, flicker does not
			var im := []
			for k in 3: car.global_transform = w.spawn_at(s + k * .01); await process_frame; await process_frame; await RenderingServer.frame_post_draw; var i := vp.get_texture().get_image(); i.convert(Image.FORMAT_L8); im.append(i)
			var n := 0; var sum := 0; var out := Image.create(1600, 900, false, Image.FORMAT_L8); var A: PackedByteArray = im[0].get_data(); var B: PackedByteArray = im[1].get_data(); var C: PackedByteArray = im[2].get_data(); var O := out.get_data()
			for i in A.size(): var d := absi(A[i] - 2 * B[i] + C[i]); sum += d; n += int(d > 24); O[i] = mini(255, d * 6)
			print("s %s flicker mean %.3f, strong pixels %d" % [q, float(sum) / A.size(), n]); Image.create_from_data(1600, 900, false, Image.FORMAT_L8, O).save_png("%s/%s_%s.png" % [a[0], tag, q]); continue
		for k in (12 if a.has("move") else 1):
			if k: car.global_transform = w.spawn_at(s + k * .25); await process_frame; await process_frame
			await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s_%s%s.png" % [a[0], tag, q, "_%02d" % k if a.has("move") else ""])
	quit()
func _mirrors(c: ArtCockpit, vp: SubViewport) -> Array:
	var r := []
	for n in ArtCockpit.MIRROR:
		var v := SubViewport.new(); v.size = Vector2i(384, int(384 / c.mirror_aspect(n))); v.msaa_3d = Viewport.MSAA_2X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.world_3d = vp.find_world_3d(); root.add_child(v); var k := Camera3D.new(); k.cull_mask = 0xFFFFF & ~(3 << 18); v.add_child(k); k.current = true; c.mirror_show(n, v.get_texture()); r.append([n, k, c])
	return r
func _aim(_car: Node3D, mir: Array, cam: Camera3D) -> void: for m in mir: m[2].mirror_aim(m[0], m[1], cam.global_position, 260.0)
