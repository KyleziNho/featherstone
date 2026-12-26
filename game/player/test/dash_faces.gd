extends SceneTree
## Pictures of the dash screen faces, as drawn. -- --pics=<folder>
func _initialize() -> void: go()
func go() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): out = a.trim_prefix("--pics=")
	var vp := SubViewport.new(); vp.size = Vector2i(768, 432); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	for q in [["test", {"strip": true}], ["test-off-nav", {"strip": true, "help": "off", "nav": {"turn": "left", "exit": 0, "metres": 180.0, "name": "Cat and Kittens Lane"}, "counts": {"driving": 3, "serious": 0, "dangerous": 0, "last": "No mirror before signalling"}}],
		["test-exam", {"strip": true, "help": "exam", "hide_counts": true}], ["test-near", {"strip": true, "near": "help", "streak": 4, "praise": "Good mirrors"}], ["test-tap", {"strip": true, "near": "tap!"}],
		["lesson", {"face": "lesson", "lesson": {"title": "Step 2 of 5", "do": "Full lock right. Creep forward to 45 degrees.", "look": "Stop when the near corner of your bay shows in the left mirror, and keep looking all round.", "note": "Choose reverse", "want": 1.0, "steer": 0.3}}]]:
		var s := DashScreen.new(); s.face = "test"
		for k in q[1]: s.set(k, q[1][k])
		vp.add_child(s)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out + "/dash-" + q[0] + ".png"); s.queue_free(); await process_frame
	quit()
