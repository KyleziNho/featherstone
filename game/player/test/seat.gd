extends SceneTree
## The seat page and "Sit back" before the first drive. --headless ... -s res://player/test/seat.gd -- --simvr --mute --nosave
var main: Node
var bad := 0
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func ids() -> Array: return main.panel.cards.map(func(c): return c.id)
func snap(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			for k in 20: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.trim_prefix("--pics=") + "/seat-" + n + ".png")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func go() -> void:
	await create_timer(1.0).timeout
	var rig = main.rig
	rig.camera.transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.3, 1.0, 0.4)); rig.recentre()
	var eyes := func() -> Vector3: return rig.origin.transform * rig.camera.position
	ok("centred on the driver's eyes", eyes.call().distance_to(VRRig.EYE) < 0.001, eyes.call())
	main._menu(); main._chosen("options"); ok("Options has a Seat card", "seat" in ids(), ids())
	main._chosen("seat"); ok("seat page", ids() == ["seat_f", "seat_b", "seat_u", "seat_d", "seat_c", "seat_done"], ids())
	for k in 2: main._chosen("seat_f")
	main._chosen("seat_u")
	ok("two taps closer, one higher", eyes.call().distance_to(VRRig.EYE + Vector3(0, 0.02, -0.06)) < 0.001, eyes.call())
	ok("says so", main.panel.index == 2); await snap("page")
	main._chosen("seat_c"); ok("centring keeps the player's own seat", eyes.call().distance_to(VRRig.EYE + Vector3(0, 0.02, -0.06)) < 0.001, eyes.call())
	for k in 30: main._chosen("seat_b")
	ok("cannot go back into the headrest", eyes.call().z < 0.19 and rig.seat.z <= VRRig.SEAT_MAX.z, eyes.call())
	for k in 30: main._chosen("seat_f")
	ok("cannot go through the wheel", eyes.call().z > -0.21, eyes.call())
	main._chosen("seat_done"); ok("Done goes back to Options", "seat" in ids())
	main.settings.seat = [0.0, 0.02, -0.06]; ok("kept seat is read back", main._saved_seat().is_equal_approx(Vector3(0, 0.02, -0.06)))
	for junk in [null, [1, 2], ["a", 0, 0], 5]:
		main.settings.seat = junk; ok("a damaged seat is ignored", main._saved_seat() == Vector3.ZERO)
	main.settings.seat = [0, 9, 9]; ok("a silly seat is limited", main._saved_seat() == Vector3(0, 0.2, 0.08))
	var n := [0]
	main._sit_first(func(): n[0] += 1); ok("asks to sit back", ids() == ["seat_skip"] and rig.seat_watch.asked and rig.menu_open); await snap("ask")
	rig.pose_ready.emit(); await process_frame; await process_frame
	ok("then carries on, once", n[0] == 1 and not rig.seat_watch.asked and main._seated)
	rig.pose_ready.emit(); await process_frame; await process_frame; ok("not twice", n[0] == 1)
	main._sit_first(func(): n[0] += 1); main._act("recentre"); await process_frame; await process_frame; ok("Triangle does it too", n[0] == 2)
	main._sit_first(func(): n[0] += 1); main._chosen("seat_skip"); await process_frame; await process_frame; ok("Skip works", n[0] == 3)
	main._sit_first(func(): n[0] += 1); main._menu(); rig.pose_ready.emit(); await process_frame; await process_frame; ok("going back to the menu cancels it", n[0] == 3)
	print("BAD ", bad); quit(bad)
