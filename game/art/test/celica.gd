extends SceneTree
## Pictures of the manual coupe's cockpit: -s res://art/test/celica.gd -- <out_dir> <view,view,...|gears>
const V := {"eye": [Vector3(.37, 1.085, .10), Vector3(.28, .93, -1), 92], "straight": [Vector3(.37, 1.085, .10), Vector3(.37, 1.07, -1), 92], "dial": [Vector3(.37, 1.03, -.12), Vector3(.37, .77, -.617), 44], "mid": [Vector3(.27, 1.05, .10), Vector3(-.03, .66, -.4), 80], "right": [Vector3(.37, 1.085, .10), Vector3(1.2, .86, -.45), 90], "left": [Vector3(.37, 1.085, .10), Vector3(-1, .84, -.45), 90],
	"shoulderR": [Vector3(.42, 1.09, .08), Vector3(1.3, .95, .75), 90], "shoulderL": [Vector3(.32, 1.09, .06), Vector3(-1.0, .95, 1.1), 90], "back": [Vector3(.10, 1.09, -.10), Vector3(.0, .98, 1.4), 95], "feet": [Vector3(.36, .92, -.05), Vector3(.33, .25, -.75), 70], "lever": [Vector3(.26, .92, .06), Vector3(.02, .54, -.20), 46], "top": [Vector3(-.0, 2.4, -.2), Vector3(0, .5, -.25), 60],
	"driver": [Vector3(.21, 1.10, .36), Vector3(.20, .63, -.42), 72], "wide": [Vector3(.0, 1.13, .42), Vector3(.0, .62, -.45), 92], "photo_lever": [Vector3(-.36, 1.02, .22), Vector3(.13, .66, -.42), 72]}
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); root.size = Vector2i(320, 180); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := SubViewport.new(); vp.size = Vector2i(1600, 1080); vp.msaa_3d = Viewport.MSAA_4X; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp); var w := Node3D.new(); vp.add_child(w); w.add_child(Art.sky())
	var pl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); pl.mesh = pm; pl.material_override = Art.plain(Color(.23, .24, .23), .9); w.add_child(pl)
	var c := Art.cockpit("celica") as ArtCockpit; w.add_child(c); c.set_speed(30); c.set_revs(2200); c.set_indicator(1); var cam := Camera3D.new(); cam.near = .02; w.add_child(cam); cam.current = true
	var views: Array = Array(a[1].split(",")) if a[1] != "gears" else ["N", "1", "2", "3", "4", "5", "6", "R", "brake", "clutch"]
	for k: String in views:
		var v: Array = V.get(k, V["feet"] if k == "clutch" else V["lever"]); cam.look_at_from_position(v[0], v[1]); cam.fov = v[2] * .72
		var g: Vector2 = ArtCockpit.GATE.get(k, Vector2.ZERO); c.set_lever(g.x, g.y); c.set_handbrake(1.0 if k == "brake" else 0.0); c.set_pedals(1.0 if k == "clutch" else 0.0, 0, 0)
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw; vp.get_texture().get_image().save_png("%s/z_%s.png" % [a[0], k])
	quit()
