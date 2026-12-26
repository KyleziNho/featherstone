extends SceneTree
## The parking route on the road: from above, from the seat, over the shoulder and in the mirrors. Uses ParkingGeo's own paths.
## -s res://art/test/route.gd -- <out_dir> [tag] [lesson:leg:part done:view,...]   view: top seat left right rear shoulder. The mirrors also save their own picture (_glass), as seen in the glass, but darker
func _initialize() -> void: _run()
func path(l: Dictionary, k: int) -> PackedVector3Array:
	var out := PackedVector3Array(); var seg: Vector2 = l.segs[k]
	for i in 25: var p := ParkingGeo.step(l.poses[k], seg.x * i / 24.0, seg.y); out.append(ParkingGeo.to_world(ParkingGeo.at(p, ParkingGeo.BASE + ParkingGeo.TAIL if seg.x > 0.0 else -ParkingGeo.TAIL, 0.0)))
	return out
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var tag := a[1] if a.size() > 1 else "now"; root.size = Vector2i(320, 180)
	var shots := (a[2] if a.size() > 2 else "reverse-bay:0:.3:top,reverse-bay:0:.0:seat,reverse-bay:3:.0:top,reverse-bay:3:.1:left,reverse-bay:3:.1:shoulder,reverse-bay:4:.3:rear,parallel:1:0:left,forward-bay:1:0:seat,pull-up-right:2:0:seat").split(",")
	var vp := SubViewport.new(); vp.size = Vector2i(1200, 900); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var lot: ParkingLot; var car: Node3D; var c: ArtCockpit; var cam := Camera3D.new(); cam.near = .05; cam.far = 1500; cam.cull_mask = 0xFFFFF & ~(1 << 17); vp.add_child(cam); var mir := {}; var route: ArtRoute
	for shot in shots:
		var q := shot.split(":"); var k := int(q[1])
		if lot == null or lot.lesson != q[0]:
			if lot: lot.free()
			lot = ParkingLot.new(); vp.add_child(lot); lot.load_scene("park-" + q[0]); car = Node3D.new(); lot.add_child(car); c = Art.cockpit("celica") as ArtCockpit; car.add_child(c); route = Art.route(); lot.add_child(route)
			for m in mir.values(): m.get_parent().free()
			mir = {}
			for n: String in ArtCockpit.MIRROR:
				var px := 640 if n == "Centre" else 384; var v := SubViewport.new(); v.size = Vector2i(px, roundi(px / c.mirror_aspect(n))); v.msaa_3d = Viewport.MSAA_4X; v.positional_shadow_atlas_size = 0; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; v.world_3d = vp.find_world_3d(); root.add_child(v); var kc := Camera3D.new(); kc.cull_mask = 0xFFFFF & ~(3 << 18); v.add_child(kc); kc.current = true; c.mirror_show(n, v.get_texture()); mir[n] = kc
		var l := ParkingGeo.lesson(q[0]); var seg: Vector2 = l.segs[k]; var last: Vector3 = l.poses[-1]; car.global_transform = ParkingGeo.car_at(ParkingGeo.step(l.poses[k], seg.x * float(q[2]), seg.y))
		var pts := path(l, k); var w := func(x: float, y: float) -> Vector3: return ParkingGeo.to_world(Vector2(x, y))
		var d := {"parts": [{"pts": pts, "back": seg.x < 0.0, "now": true}], "width": 1.9, "stop": {"at": pts[-1], "way": pts[-1] - pts[-2], "width": 1.9}, "finish": ParkingGeo.car_at(last), "good": q.size() > 4}
		if k + 1 < l.segs.size(): d.parts.append({"pts": path(l, k + 1), "back": l.segs[k + 1].x < 0.0, "now": false})
		if q[0].ends_with("bay"): d["target"] = PackedVector3Array([w.call(-1.25, 0), w.call(-1.25, -5), w.call(1.25, -5), w.call(1.25, 0)]); d["edges"] = [{"a": w.call(-1.25, 0), "b": w.call(-1.25, -5), "kind": "line"}] if k == l.segs.size() - 1 else []
		elif q[0] == "parallel": d["target"] = PackedVector3Array([w.call(2.6, .1), w.call(8.4, .1), w.call(8.4, 2.1), w.call(2.6, 2.1)]); d["edges"] = [{"a": w.call(2.6, .1), "b": w.call(9, .1), "kind": "kerb"}]
		route.show_route(d); route.move(absf(seg.x) * float(q[2])); var eye := car.global_transform * c.eye().origin; cam.global_transform = Transform3D(car.global_basis, eye); c.visible = q[3] != "top"; for n in ["Left", "Right"]: c.set_mirror(n, 0, -7 if seg.x < 0.0 else 0)      # the game dips them for reversing
		cam.fov = 75
		match q[3]:
			"top": cam.look_at_from_position(Vector3(car.position.x * .5, 13, 4.0), Vector3(car.position.x * .5, 0, -.5), Vector3.FORWARD); cam.fov = 60
			"seat": cam.rotate_object_local(Vector3.RIGHT, -.12)
			"shoulder": cam.look_at_from_position(eye, car.global_transform * Vector3(-1.5, 0, 3.0)); cam.fov = 70
			"left", "right", "rear": cam.look_at_from_position(eye, c.mirror_glass({"left": "Left", "right": "Right", "rear": "Centre"}[q[3]]).global_position); cam.fov = 26
		for f in 45:
			for m: String in mir: c.mirror_aim(m, mir[m], eye, 260.0)
			await create_timer(.012).timeout
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/r_%s_%s.png" % [a[0], tag, shot.replace(":", "_").replace(".", "")])
		if q[3] in ["left", "right", "rear"]: var g: Image = mir[{"left": "Left", "right": "Right", "rear": "Centre"}[q[3]]].get_viewport().get_texture().get_image(); g.flip_x(); g.save_png("%s/r_%s_%s_glass.png" % [a[0], tag, shot.replace(":", "_").replace(".", "")])
	quit()
