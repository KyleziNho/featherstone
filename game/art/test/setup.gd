extends SceneTree
## Pictures of everything that can be adjusted: -s res://art/test/setup.gd -- <out_dir>
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180); var vp := SubViewport.new(); vp.size = Vector2i(1200, 800); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w := Node3D.new(); vp.add_child(w); w.add_child(Art.sky()); var c := Art.cockpit("celica") as ArtCockpit; w.add_child(c); var cam := Camera3D.new(); cam.near = .02; w.add_child(cam); cam.current = true; cam.cull_mask = 0xFFFFF & ~(1 << 17); var e := c.eye().origin
	var pad: Vector3 = (c.model.get_node("MirrorPad") as Node3D).global_position; var wh: Vector3 = (c.model.get_node("SteeringWheel") as Node3D).global_position
	for s: Array in [["panel", e, pad, 26, func(): c.set_mirror_switch(-1)], ["panel_close", pad + Vector3(-.16, .13, .16), pad, 60, func(): c.set_mirror_switch(1); c.set_mirror_pad(Vector2(1, 0))], ["off", e, pad, 26, func(): c.set_mirror_switch(0); c.set_mirror_pad(Vector2.ZERO)],
		["col_start", e, wh, 62, func(): pass], ["col_low", e, wh, 62, func(): c.set_column(-.03, -.02, -4)], ["col_high", e, wh, 62, func(): c.set_column(.03, .04, 4)], ["col_side", Vector3(-.12, .95, .02), wh + Vector3(0, -.03, -.12), 60, func(): pass], ["col_side_low", Vector3(-.12, .95, .02), wh + Vector3(0, -.03, -.12), 60, func(): c.set_column(-.03, .04, -4)],
		["lever", Vector3(.12, .62, -.30), wh + Vector3(-.05, -.07, -.1), 50, func(): c.set_column(0, 0, 0)], ["lever_open", Vector3(.12, .62, -.30), wh + Vector3(-.05, -.07, -.1), 50, func(): c.set_tilt_lever(1)],
		["mid_far", e + Vector3(0, 0, -.1), c.mirror_joint("Centre"), 40, func(): c.set_mirror("Centre", 30, 20)], ["mid_far2", e + Vector3(0, 0, -.1), c.mirror_joint("Centre"), 40, func(): c.set_mirror("Centre", -30, -20)], ["mid_back", Vector3(-.25, 1.2, -.75), c.mirror_joint("Centre"), 40, func(): c.set_mirror("Centre", 0, 0)], ["door_far", e, c.mirror_joint("Right"), 22, func(): c.set_mirror("Right", 14, 12)], ["door_far2", e, c.mirror_joint("Right"), 22, func(): c.set_mirror("Right", -14, -12)], ["left", e, c.mirror_joint("Left"), 22, func(): pass]]:
		(s[4] as Callable).call(); cam.look_at_from_position(s[1], s[2]); cam.fov = s[3]; for i in 5: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/s_%s.png" % [a[0], s[0]])
	quit()
