extends SceneTree
## The test centre from five fixed places. -s res://art/test/yard.gd -- <out_dir> [name]
const V := [[Vector3(4, 2.0, -34), Vector3(-6, -4, 2)], [Vector3(30, 30, -95), Vector3(-2, 0, 0)], [Vector3(-32, 2.2, -84), Vector3(-6, 1, -20)], [Vector3(20, 2, 20), Vector3(0, 1.5, 0)], [Vector3(-20, 60, 10), Vector3(0, 0, -5)]]
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var vp := SubViewport.new(); vp.size = Vector2i(1600, 900); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w: Node3D = load("res://world/world.gd").new(); vp.add_child(w); w.load_scene("rio-10"); w.process_mode = Node.PROCESS_MODE_DISABLED
	var c := Camera3D.new(); c.far = 1500; c.fov = 62; w.add_child(c); c.current = true; var o: Vector3 = w.get_node("TestCentre").position
	for i in V.size():      # places are metres east, up and north of the yard's middle
		var p: Vector3 = V[i][0]; var q: Vector3 = V[i][1]
		c.look_at_from_position(o + Vector3(p.x, p.y, -p.z), o + Vector3(q.x, q.y, -q.z)); for f in 12: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/%s_%d.png" % [a[0], a[1] if a.size() > 1 else "yard", i])
	quit()
