extends SceneTree
## Renders check pictures: Godot --path <project> -s res://art/test/shots.gd -- <out_dir> <view,view,...> [sky]
const V := {"eye": [Vector3(.37, 1.2, .10), Vector3(.30, 1.02, -1), 88], "wheel": [Vector3(.37, 1.13, -.04), Vector3(.37, .90, -.6), 64], "dial": [Vector3(.37, 1.10, -.22), Vector3(.37, .885, -.617), 40], "mid": [Vector3(.25, 1.12, 0), Vector3(-.1, .72, -.5), 75],
	"right": [Vector3(.34, 1.2, .12), Vector3(1, .9, -.4), 85], "left": [Vector3(.37, 1.2, .10), Vector3(-1, .9, -.35), 85], "back": [Vector3(.30, 1.22, 0), Vector3(-.25, 1, 1.4), 90], "leandoor": [Vector3(.50, .95, -.10), Vector3(.72, .68, -.35), 60], "leangear": [Vector3(.18, .80, .02), Vector3(-.01, .55, -.25), 60]}
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var out := a[0]; root.size = Vector2i(320, 180)
	var vp := SubViewport.new(); vp.size = Vector2i(1600, 1000); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var world := Node3D.new(); vp.add_child(world)
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := PanoramaSkyMaterial.new(); pm.panorama = load(a[2]); sk.sky_material = pm; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.0; we.environment = e; world.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-24, 150, 0); sun.light_energy = 1.6; sun.light_color = Color(1, .93, .82); sun.shadow_enabled = true; sun.shadow_bias = .04; sun.shadow_normal_bias = 1.6; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; sun.directional_shadow_split_1 = .06; sun.directional_shadow_max_distance = 60; world.add_child(sun)
	var pl := MeshInstance3D.new(); var pm2 := PlaneMesh.new(); pm2.size = Vector2(400, 400); pl.mesh = pm2; var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.2, .21, .2); pl.material_override = gm; world.add_child(pl)
	var c := Art.cockpit() as ArtCockpit; world.add_child(c); c.set_speed(30); c.set_gear("D"); c.set_steer(0.0); c.set_indicator(1)
	var cam := Camera3D.new(); cam.near = .02; world.add_child(cam); cam.current = true
	for i in 8: await process_frame
	for k in a[1].split(","):
		cam.look_at_from_position(V[k][0], V[k][1]); cam.fov = V[k][2] * .72
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png(out + "/g_" + k + ".png")
	print("draws ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " prims ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)); quit()
