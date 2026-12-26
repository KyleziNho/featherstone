extends SceneTree
const COPIES := 30   ## many of the same: the total has to be longer than one screen refresh, or the screen's own pace is all that is measured
## Cost of the mirror pictures alone, in milliseconds each: -s res://art/test/mirror_cost.gd -- [celica|automatic]. All kinds in turn, repeated, so that changes of the graphics card's clock even out.
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); root.size = Vector2i(64, 64); var a := OS.get_cmdline_user_args()
	var hold := SubViewport.new(); hold.size = Vector2i(32, 32); hold.render_target_update_mode = SubViewport.UPDATE_DISABLED; root.add_child(hold); var w: Node3D = load("res://world/world.gd").new(); hold.add_child(w); w.load_scene("rio-10"); w.process_mode = Node.PROCESS_MODE_DISABLED
	var car := Node3D.new(); w.add_child(car); car.global_transform = w.spawn_at(2500.0); var c := Art.cockpit(a[0] if a.size() > 0 else "celica") as ArtCockpit; car.add_child(c); var head := car.to_global(c.eye().origin)
	for q in [[-8.0, 0.0, "hatchback"], [-22.0, 0.0, "saloon"], [-13.0, 3.4, "suv"], [-34.0, 3.4, "van"]]: var o := Art.vehicle(q[2]) as ArtVehicle; w.add_child(o); o.global_transform = w.spawn_at(2500.0 + q[0]).translated_local(Vector3(q[1], 0, 0))
	var kinds := [["before: 448/320 msaa2, main sun", 448, 320, 1, 260.0, 0, 0], ["448/320 msaa2, own sun", 448, 320, 1, 260.0, 17, 1], ["576/352 msaa4, own sun", 576, 352, 2, 260.0, 17, 1], ["640/384 msaa4, own sun", 640, 384, 2, 260.0, 17, 1], ["768/448 msaa4, own sun", 768, 448, 2, 260.0, 17, 1]]; var sum := {}
	for rep in 3:
		for k: Array in kinds:
			var own: bool = k[6] == 1
			if is_instance_valid(ArtCockpit._sun): ArtCockpit._sun.layers = ArtCockpit.LAYER if own else 1; (ArtCockpit._sun.get_node("MirrorSun") as Node3D).visible = own
			for n: String in ArtCockpit.MIRROR:
				var vs: Array = []
				if true:
					for copy in COPIES:
						var px: int = k[1] if n == "Centre" else k[2]; var v := SubViewport.new(); v.size = Vector2i(px, roundi(px / c.mirror_aspect(n))); v.msaa_3d = k[3]; v.positional_shadow_atlas_size = 0; v.world_3d = hold.find_world_3d(); v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(v)
						var m := Camera3D.new(); m.cull_mask = 0xFFFFF & ~(3 << 18) & ~(0 if k[5] == 17 else 1 << 17); v.add_child(m); m.current = true; c.mirror_aim(n, m, head, k[4]); vs.append(v)
				for f in 8: await process_frame
				var t := Time.get_ticks_usec(); for f in 24: await process_frame
				var key := "%s %s" % [k[0], n]; sum[key] = sum.get(key, []) + [(Time.get_ticks_usec() - t) / 24000.0]
				for v in vs: v.queue_free()
				await process_frame
	for k: Array in kinds:
		var s: String = k[0] + ": "
		for n: String in ArtCockpit.MIRROR: var x: Array = sum["%s %s" % [k[0], n]]; x.sort(); s += "%s %.2f  " % [n, x[1] / COPIES]
		print(s, " (per picture)")
	quit()
