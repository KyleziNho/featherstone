extends SceneTree
## Trees, street furniture and walkers under the game sky: -s res://art/test/props.gd -- <out_dir>
func _initialize() -> void: _run()
func _put(w: Node3D, m: Mesh, p: Vector3, r := 0.0) -> void: var i := MeshInstance3D.new(); i.mesh = m; w.add_child(i); i.position = p; i.rotation.y = r
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180); var vp := SubViewport.new(); vp.size = Vector2i(1700, 950); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var w := Node3D.new(); vp.add_child(w); w.add_child(Art.sky())
	for q in [["grass", Vector2(300, 300), 0.0], ["road", Vector2(7, 300), 0.02], ["pavement", Vector2(2, 300), 0.03]]:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var x: float = 4.6 if q[0] == "pavement" else 0.0; var s: Vector2 = q[1] / 2
		for c in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]: st.set_normal(Vector3.UP); st.set_color(Color.WHITE); st.set_uv(Vector2(c[0] * s.x + x, c[1] * s.y)); st.add_vertex(Vector3(c[0] * s.x + x, q[2], c[1] * s.y))
		st.generate_tangents(); _put(w, st.commit(), Vector3.ZERO); (w.get_child(-1) as MeshInstance3D).material_override = Art.material(q[0])
	var i := 0
	for k in ["bareLarge", "conifer", "evergreen", "bareSmall"]: _put(w, Art.tree(k), Vector3(-9 + i * 1.0 - i * 5.0, 0, -14)); _put(w, Art.tree(k), Vector3(12 + i * 7, 0, -26 - i * 14), 1.0); i += 1
	_put(w, Art.lamp(), Vector3(4.4, 0, -9), PI); _put(w, Art.signal_head(), Vector3(4.3, 0, -3.5)); _put(w, Art.bollard(), Vector3(-.4, 0, -4.5))
	var p := Art.person() as Node3D; w.add_child(p); p.position = Vector3(2.4, 0.02, -4.5); p.rotation.y = PI / 2; var p2 := Art.person() as Node3D; w.add_child(p2); p2.position = Vector3(5.2, 0.02, -6); p2.rotation.y = PI; var v := Art.vehicle("hatchback", Color("#24518c")) as ArtVehicle; w.add_child(v); v.position = Vector3(-1.8, .02, -11); v.set_brake(true)
	var cam := Camera3D.new(); w.add_child(cam); cam.current = true
	for s in [["wide", Vector3(1.4, 1.5, 4), Vector3(0.6, 2.4, -10), 58], ["near", Vector3(2.6, 1.5, -.6), Vector3(3.4, 1.5, -5), 60], ["trees", Vector3(-9, 1.6, -3), Vector3(-13, 3.8, -14), 70]]:
		cam.look_at_from_position(s[1], s[2]); cam.fov = s[3]
		for f in 25: p.position.x -= .012; p2.position.z += .012; await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/p_%s.png" % [a[0], s[0]])
	quit()
